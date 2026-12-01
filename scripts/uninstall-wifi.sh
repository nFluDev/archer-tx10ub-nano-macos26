#!/bin/bash
# Removes the Wi-Fi daemon and its saved networks. The kexts in your EFI are not touched (see docs/ROLLBACK.md).
#   sudo scripts/uninstall-wifi.sh
set -u
[ "$(id -u)" = 0 ] || { echo "run: sudo $0"; exit 1; }
launchctl bootout system/local.rtw89d.trial 2>/dev/null
launchctl bootout system/local.rtw89d 2>/dev/null
launchctl enable system/local.rtw89d 2>/dev/null
rm -f /Library/LaunchDaemons/local.rtw89d.plist /var/run/local.rtw89d.trial.plist
rm -rf /usr/local/libexec/rtw89 /usr/local/share/rtw89 /var/db/rtw89d
rm -f /var/run/rtw89d.sock /var/log/rtw89d.log
echo "removed"
