#!/bin/bash
# Build an unofficial Debian binary package of Cocon, the SliTaz desktop.
#
# Usage: ./build-deb.sh [path-to-cocon-hg-checkout]
#
# Environment:
#   MAINTAINER  "Name <email>" written to the control file (required)
#   DEB_REV     Debian revision suffix (default: 1)
#
# Build deps: build-essential pkg-config gettext libgtk-3-dev libx11-dev
#   libxft-dev libxrandr-dev libxtst-dev libxext-dev libxss-dev
#   libasound2-dev libavformat-dev libavcodec-dev libswscale-dev
#   libswresample-dev libavutil-dev dpkg-dev fakeroot mercurial
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
SRC_IN="${1:-$(cd "$(dirname "$0")/../upstream/cocon" && pwd)}"
DEB_REV="${DEB_REV:-1}"
: "${MAINTAINER:?Set MAINTAINER=\"Your Name <you@example.org>\"}"

# Tools built for Debian. Skipped: dm (would replace GDM), su (needs doas),
# lock (setuid root, needs review before shipping).
TOOLS="ctrl dash dock edit files image logout mon panel player prefs remote shot welcome"

HG="$(command -v hg || echo "$HOME/.local/bin/hg")"
REV="$("$HG" -R "$SRC_IN" log -r . --template '{rev}')"
NODE="$("$HG" -R "$SRC_IN" log -r . --template '{node|short}')"
DATE="$("$HG" -R "$SRC_IN" log -r . --template '{date|shortdate}' | tr -d -)"
VERSION="0~hg${DATE}.r${REV}-${DEB_REV}"
ARCH="$(dpkg --print-architecture)"

WORK="$HERE/build"
SRC="$WORK/src"
PKG="$WORK/pkg"
rm -rf "$WORK"
mkdir -p "$WORK" "$HERE/dist"

echo ">> Exporting clean source r$REV ($NODE)"
"$HG" -R "$SRC_IN" archive -r . "$SRC"

echo ">> Applying patches"
for p in "$HERE"/patches/*.patch; do
  patch -d "$SRC" -p1 --forward --quiet < "$p"
done

echo ">> Building"
for t in $TOOLS; do
  make -C "$SRC/$t/src" FFMPEG_PC= >/dev/null
  make -C "$SRC/$t/po" >/dev/null
done
make -C "$SRC/session" >/dev/null
make -C "$SRC/icons" >/dev/null

echo ">> Staging"
for t in $TOOLS; do
  make -C "$SRC/$t/src" install DESTDIR="$PKG" PREFIX=/usr FFMPEG_PC= >/dev/null
  make -C "$SRC/$t/po" install DESTDIR="$PKG" PREFIX=/usr >/dev/null
done
make -C "$SRC/session" install DESTDIR="$PKG" PREFIX=/usr >/dev/null
make -C "$SRC/icons" install DESTDIR="$PKG" PREFIX=/usr >/dev/null

echo ">> Debian adjustments"
# Keep Cocon-only entries out of other desktops (GNOME, KDE, ...).
grep -q '^OnlyShowIn=' "$PKG/etc/xdg/autostart/cocon-welcome.desktop" \
  || echo 'OnlyShowIn=Cocon;' >> "$PKG/etc/xdg/autostart/cocon-welcome.desktop"
for a in cocon-logout cocon-ctrl; do
  grep -q '^NotShowIn=' "$PKG/usr/share/applications/$a.desktop" \
    || echo 'NotShowIn=GNOME;KDE;XFCE;' >> "$PKG/usr/share/applications/$a.desktop"
done

# Strip binaries.
find "$PKG/usr/bin" "$PKG/usr/libexec" -type f -exec sh -c \
  'file -b "$1" | grep -q ELF && strip --strip-unneeded "$1"' _ {} \;

# Docs: copyright, changelog.
DOC="$PKG/usr/share/doc/cocon"
mkdir -p "$DOC"
cat > "$DOC/copyright" <<EOF
Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/
Upstream-Name: cocon
Upstream-Contact: SliTaz GNU/Linux <https://forum.slitaz.org>
Source: https://hg.slitaz.org/cocon

Files: *
Copyright: 2026 SliTaz GNU/Linux, Christophe Lincoln <pankso@slitaz.org>
License: BSD
$(sed 's/^$/./; s/^/ /' "$SRC/LICENSE")

Files: patches/*
Copyright: $(date +%Y) $MAINTAINER
License: BSD
 Same terms as the upstream code.
EOF
cat > "$WORK/changelog" <<EOF
cocon ($VERSION) unstable; urgency=medium

  * Unofficial Debian build of Cocon hg r$REV ($NODE).
  * Port cocon-player to the FFmpeg 5.1+ channel layout API.
  * Not shipped: cocon-dm, cocon-su, cocon-lock.

 -- $MAINTAINER  $(date -R)
EOF
gzip -9n -c "$WORK/changelog" > "$DOC/changelog.Debian.gz"

echo ">> Control files"
mkdir -p "$PKG/DEBIAN"
find "$PKG/etc" -type f | sed "s|^$PKG||" | sort > "$PKG/DEBIAN/conffiles"

# Shared library dependencies.
mkdir -p "$WORK/shlib/debian"
echo "Source: cocon" > "$WORK/shlib/debian/control"
ELFS=$(find "$PKG/usr/bin" "$PKG/usr/libexec" -type f -exec sh -c \
  'file -b "$1" | grep -q ELF && echo "$1"' _ {} \;)
SHLIBS=$(cd "$WORK/shlib" && dpkg-shlibdeps -O $ELFS 2>/dev/null \
  | sed -n 's/^shlibs:Depends=//p')

SIZE=$(du -sk --exclude=DEBIAN "$PKG" | cut -f1)
cat > "$PKG/DEBIAN/control" <<EOF
Package: cocon
Version: $VERSION
Architecture: $ARCH
Maintainer: $MAINTAINER
Installed-Size: $SIZE
Depends: $SHLIBS, openbox, dbus-x11, xserver-xorg | xorg
Recommends: obconf, hicolor-icon-theme
Section: x11
Priority: optional
Homepage: https://lab.slitaz.org/cocon/
Description: Cocon, the light GTK3 desktop of SliTaz (unofficial build)
 Cocon is a small desktop built on Openbox: a top panel, a dock, a
 fullscreen app menu, quick settings, a file manager that draws the
 desktop, and small tools (text editor, image viewer, media player,
 system monitor, screenshot, SSH remote, preferences).
 .
 It adds a "Cocon Desktop" X11 session to the login manager, next to
 existing desktops.
 .
 This is an unofficial Debian build. The login manager, cocon-su and
 the screen locker are not included, so actions that need root from
 the quick settings or the file manager are not available.
EOF

# Fix permissions.
find "$PKG" -type d -exec chmod 755 {} +
chmod 644 "$PKG/DEBIAN/control" "$PKG/DEBIAN/conffiles"

echo ">> Building .deb"
OUT="$HERE/dist/cocon_${VERSION}_${ARCH}.deb"
fakeroot dpkg-deb --root-owner-group -Zxz --build "$PKG" "$OUT" >/dev/null
echo "Built: $OUT"
