#!/bin/bash
# Installs the Wi-Fi daemon (rtw89d) as a LaunchDaemon, starting in "utun" mode: it needs no kext beyond RTW89Hold
# and works without the native Wi-Fi menu. The native menu is switched on later with scripts/wifi-mode.sh.
#   sudo scripts/install-wifi.sh
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "run: sudo $0"; exit 1; }
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/build/out"
[ -x "$OUT/bin/rtw89d" ] || { echo "build first: scripts/build-wifi.sh"; exit 1; }

install -d -o root -g wheel /usr/local/libexec/rtw89 /usr/local/share/rtw89 /var/db/rtw89d
install -o root -g wheel -m 755 "$OUT/bin/rtw89d" /usr/local/libexec/rtw89/rtw89d
install -o root -g wheel -m 644 "$OUT"/firmware/rtw8851b_fw*.bin /usr/local/share/rtw89/

P=/Library/LaunchDaemons/local.rtw89d.plist
install -o root -g wheel -m 644 "$ROOT/config/local.rtw89d.utun.plist" "$P"
cp "$P" /usr/local/share/rtw89/local.rtw89d.utun.plist
launchctl bootout system "$P" 2>/dev/null || true
launchctl enable system/local.rtw89d
launchctl bootstrap system "$P"
echo "installed. Log: /var/log/rtw89d.log   Control: echo status | nc -U /var/run/rtw89d.sock"
echo "join a network (utun mode): scripts/wifi-connect.sh"
