#!/bin/bash
# utun mode only: join a network through the daemon's control socket. In menu mode use System Settings > Wi-Fi instead.
# The password is read here and never appears on a command line.
S=/var/run/rtw89d.sock
[ -S "$S" ] || { echo "the daemon is not running (sudo scripts/install-wifi.sh)"; exit 1; }
hex() { printf %s "$1" | xxd -p | tr -d '\n'; }
read -r -p "Network name (SSID): " ssid
read -r -s -p "Wi-Fi password (empty for an open network): " psk; echo
printf 'connect %s %s\n' "$(hex "$ssid")" "$(hex "$psk")" | nc -U "$S"
for _ in $(seq 1 20); do
  sleep 2
  st=$(echo status | nc -U "$S")
  case "$st" in *'"state":"connected"'*|*'"state":"failed"'*) break;; esac
done
echo "$st"
