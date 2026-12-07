#!/bin/bash
# Install the staged Cocon build into / (run as root).
set -e
cd "$(dirname "$0")"
while read -r f; do
  install -D -o root -g root -m "$(stat -c %a "stage$f")" "stage$f" "$f"
done < cocon-files.txt
install -D -m644 cocon-files.txt /usr/share/cocon/installed-files.txt
gtk-update-icon-cache -q -f /usr/share/icons/hicolor 2>/dev/null || true
update-desktop-database -q /usr/share/applications 2>/dev/null || true
echo "Cocon installed. Log out, pick 'Cocon Desktop' with the gear icon on the login screen."
