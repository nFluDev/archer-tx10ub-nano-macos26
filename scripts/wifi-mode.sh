#!/bin/bash
# Switches the Wi-Fi daemon between "utun" mode (works without the native menu) and "menu" mode (the adapter appears in
# System Settings > Wi-Fi through RTW89Airport.kext). The daemon starts that kext by itself, even in utun mode, so the
# order below matters: a kext that panics must never be started at boot before it has been proven.
#
#   sudo scripts/wifi-mode.sh prepare --config /Volumes/EFI/EFI/OC/config.plist
#        stop the daemon, keep it from starting at boot, then enable RTW89Airport.kext in the OpenCore config. Reboot.
#   sudo scripts/wifi-mode.sh try      start the daemon once in menu mode. Not persistent: a reboot undoes it.
#   sudo scripts/wifi-mode.sh keep     make menu mode permanent
#   sudo scripts/wifi-mode.sh back     return to utun mode
#   sudo scripts/wifi-mode.sh off      emergency: daemon will not start at boot (nothing starts the Wi-Fi kext)
#   sudo scripts/wifi-mode.sh status
set -euo pipefail
P=/Library/LaunchDaemons/local.rtw89d.plist
SAVED=/usr/local/share/rtw89/local.rtw89d.utun.plist
TRIAL=/var/run/local.rtw89d.trial.plist
[ "$(id -u)" = 0 ] || { echo "run with sudo"; exit 1; }
cmd="${1:-}"; shift || true

stop() {
  launchctl bootout system/local.rtw89d.trial 2>/dev/null || true
  launchctl bootout system/local.rtw89d 2>/dev/null || true
  sleep 2
}

case "$cmd" in
  prepare)
    CONFIG=""
    while [ $# -gt 0 ]; do case "$1" in --config) CONFIG="$2"; shift 2;; *) echo "unknown option $1"; exit 1;; esac; done
    [ -f "$CONFIG" ] || { echo "give the OpenCore config of the mounted EFI: --config /Volumes/EFI/EFI/OC/config.plist"; exit 1; }
    [ -f "$SAVED" ] || cp "$P" "$SAVED"
    launchctl disable system/local.rtw89d
    stop
    /usr/bin/python3 -I - "$CONFIG" <<'PY'
import plistlib, sys
p = sys.argv[1]
c = plistlib.load(open(p, "rb"))
hit = [k for k in c["Kernel"]["Add"] if k["BundlePath"] == "RTW89Airport.kext"]
if not hit:
    sys.exit("RTW89Airport.kext is not in the config: run scripts/oc-apply.py first")
for k in hit:
    k["Enabled"] = True
plistlib.dump(c, open(p, "wb"), sort_keys=False)
PY
    plutil -lint "$CONFIG" >/dev/null; sync
    echo "PREPARED: the daemon will not start at boot and the kext is enabled. Reboot, then run: sudo $0 try" ;;
  try)
    [ -f "$SAVED" ] || { echo "run prepare first"; exit 1; }
    stop
    cp "$SAVED" "$TRIAL"
    /usr/libexec/PlistBuddy -c 'Set :Label local.rtw89d.trial' -c 'Delete :EnvironmentVariables:RTW89_UTUN' -c 'Set :KeepAlive false' "$TRIAL"
    chown root:wheel "$TRIAL"; chmod 644 "$TRIAL"; sync
    launchctl bootstrap system "$TRIAL"
    sleep 8
    tail -n 12 /var/log/rtw89d.log
    echo "TRIAL STARTED: look for Wi-Fi in the menu bar. A reboot undoes this." ;;
  keep)
    stop
    cp "$SAVED" "$P"
    /usr/libexec/PlistBuddy -c 'Delete :EnvironmentVariables:RTW89_UTUN' "$P"
    chown root:wheel "$P"; chmod 644 "$P"
    launchctl enable system/local.rtw89d
    launchctl bootstrap system "$P"
    echo "menu mode is now permanent" ;;
  back)
    stop
    [ -f "$SAVED" ] && cp "$SAVED" "$P"
    chown root:wheel "$P"; chmod 644 "$P"
    launchctl enable system/local.rtw89d
    launchctl bootstrap system "$P"
    echo "back to utun mode" ;;
  off)
    launchctl disable system/local.rtw89d
    stop
    echo "OFF: the daemon will not start at boot. Undo with: keep (menu mode) or back (utun mode)" ;;
  status)
    launchctl print-disabled system | grep rtw89 || true
    launchctl list | grep rtw89 || echo "daemon not running"
    tail -n 8 /var/log/rtw89d.log ;;
  *) sed -n '2,16p' "$0"; exit 1 ;;
esac
