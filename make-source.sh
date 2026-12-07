#!/bin/bash
# Make the Debian source package (and, unless -S, the binary package) of
# Cocon from a Mercurial checkout.
#
# Usage: ./make-source.sh [-S] [path-to-cocon-hg-checkout]
#   -S   build the source package only (.dsc, .orig.tar.xz, .debian.tar.xz)
#
# The upstream revision is read from debian/changelog
# (version 0~hgYYYYMMDD.rNNN-N -> hg revision NNN).
# Extra arguments for dpkg-buildpackage can go in DPKG_BUILD_ARGS
# (default: -us -uc, i.e. unsigned).
set -euo pipefail

SOURCE_ONLY=0
if [ "${1:-}" = "-S" ]; then SOURCE_ONLY=1; shift; fi

HERE="$(cd "$(dirname "$0")" && pwd)"
HG_REPO="${1:-$(cd "$(dirname "$0")/../upstream/cocon" && pwd)}"
HG="$(command -v hg || echo "$HOME/.local/bin/hg")"
OUT="$HERE/dist"

FULL_VERSION="$(dpkg-parsechangelog -l "$HERE/debian/changelog" -S Version)"
UPSTREAM="${FULL_VERSION%-*}"
REV="${UPSTREAM##*.r}"

echo ">> cocon $FULL_VERSION from hg revision $REV"
mkdir -p "$OUT"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

ORIG="$OUT/cocon_${UPSTREAM}.orig.tar.xz"
if [ ! -f "$ORIG" ]; then
  "$HG" -R "$HG_REPO" --config ui.archivemeta=false archive -r "$REV" --no-decode \
    -t tar -p "cocon-$UPSTREAM" "$WORK/orig.tar"
  # Reproducible tarball: fixed owner, order and mtime.
  mkdir "$WORK/x"
  tar -C "$WORK/x" -xf "$WORK/orig.tar"
  MTIME="$("$HG" -R "$HG_REPO" log -r "$REV" --template '{date|hgdate}' | cut -d' ' -f1)"
  tar -C "$WORK/x" --sort=name --owner=0 --group=0 --numeric-owner \
    --mtime="@$MTIME" -cJf "$ORIG" "cocon-$UPSTREAM"
  rm -rf "$WORK/x" "$WORK/orig.tar"
fi

tar -C "$WORK" -xJf "$ORIG"
cp -a "$HERE/debian" "$WORK/cocon-$UPSTREAM/debian"
cp "$ORIG" "$WORK/"

cd "$WORK/cocon-$UPSTREAM"
if [ "$SOURCE_ONLY" = 1 ]; then
  dpkg-buildpackage -S -d ${DPKG_BUILD_ARGS:--us -uc}
else
  dpkg-buildpackage ${DPKG_BUILD_ARGS:--us -uc}
fi

cd "$WORK"
cp -v cocon_${FULL_VERSION#*:}* "$OUT"/ 2>/dev/null || true
cp -v cocon_${UPSTREAM}-*.dsc cocon_${UPSTREAM}-*.debian.tar.* "$OUT"/ 2>/dev/null || true
cp -v cocon-dbgsym_* "$OUT"/ 2>/dev/null || true
echo ">> Output in $OUT"
