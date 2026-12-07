#!/bin/bash
# Remove every file installed by install.sh (run as root).
set -e
list=/usr/share/cocon/installed-files.txt
[ -f "$list" ] || { echo "No manifest at $list"; exit 1; }
xargs -d '\n' rm -f < "$list"
rm -f "$list"
rmdir --ignore-fail-on-non-empty /usr/share/cocon /usr/share/cocon-edit /usr/share/cocon-image /etc/cocon 2>/dev/null || true
gtk-update-icon-cache -q -f /usr/share/icons/hicolor 2>/dev/null || true
echo "Cocon removed."
