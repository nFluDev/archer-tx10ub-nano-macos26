#!/bin/bash
# Downloads every third-party input at the exact revision this project was tested with and applies our patches.
# Nothing third-party is stored in this repository. Safe to run again.
set -euo pipefail
. "$(dirname "$0")/lib.sh"
require_macos_tools

say "rtw89-macos @ $RTW89_MACOS_REV (Wi-Fi daemon and kexts)"
clone_at "$RTW89_MACOS_URL" "$RTW89_MACOS_REV" "$SRC/rtw89-macos"
say "airportRTL @ $AIRPORTRTL_REV (Bluetooth loader, Lilu headers)"
clone_at "$AIRPORTRTL_URL" "$AIRPORTRTL_REV" "$SRC/airportRTL"
say "MacKernelSDK @ $MACKERNELSDK_REV"
clone_at "$MACKERNELSDK_URL" "$MACKERNELSDK_REV" "$SRC/MacKernelSDK"

say "Linux $LINUX_TAG rtw8851b driver files"
while read -r sum name; do
  fetch "https://raw.githubusercontent.com/torvalds/linux/$LINUX_TAG/drivers/net/wireless/realtek/rtw89/$name" \
        "$DL/linux/$name" "$sum"
  cp "$DL/linux/$name" "$SRC/rtw89-macos/rtw89/src/$name"
done < "$ROOT/patches/rtw89-macos/linux-v7.3-files.sha256"

say "firmware (linux-firmware)"
LF=https://git.kernel.org/pub/scm/linux/kernel/git/firmware/linux-firmware.git/plain
fetch "$LF/rtl_bt/rtl8851bu_fw.bin" "$DL/fw/rtl8851bu_fw.bin" "$FW_BT_SHA256"
fetch "$LF/rtw89/rtw8851b_fw.bin"   "$DL/fw/rtw8851b_fw.bin"   "$FW_WIFI_SHA256"
fetch "$LF/rtw89/rtw8851b_fw-1.bin" "$DL/fw/rtw8851b_fw-1.bin" "$FW_WIFI1_SHA256"
cp "$DL"/fw/rtw8851b_fw*.bin "$SRC/rtw89-macos/rtw89/"

say "applying patches"
apply() { # dir patch
  if patch -p1 -N --dry-run -s -d "$1" < "$2" >/dev/null 2>&1; then patch -p1 -N -s -d "$1" < "$2"; echo "applied $(basename "$2")"
  elif patch -p1 -R --dry-run -s -d "$1" < "$2" >/dev/null 2>&1; then echo "already applied: $(basename "$2")"
  else die "cannot apply $2 (upstream changed? expected the revision in scripts/pins.env)"; fi
}
apply "$SRC/rtw89-macos" "$ROOT/patches/rtw89-macos/0001-rtl8851bu-port.patch"
apply "$SRC/airportRTL"  "$ROOT/patches/airportRTL/0001-rtl8851bu-bluetooth.patch"

say "kext payloads used by the native Wi-Fi path and Bluetooth (not redistributed here)"
OC="https://raw.githubusercontent.com/dortania/OpenCore-Legacy-Patcher/$OCLP_PAYLOADS_REV/payloads/Kexts"
fetch "$OC/Wifi/IOSkywalkFamily-v1.2.0.zip"        "$DL/kexts/IOSkywalkFamily-v1.2.0.zip"        "$IOSKYWALK_SHA256"
fetch "$OC/Wifi/IO80211FamilyLegacy-v1.0.0.zip"    "$DL/kexts/IO80211FamilyLegacy-v1.0.0.zip"    "$IO80211LEGACY_SHA256"
fetch "$OC/Acidanthera/AMFIPass-v1.4.1-RELEASE.zip" "$DL/kexts/AMFIPass-v1.4.1-RELEASE.zip"     "$AMFIPASS_SHA256"
fetch "$BRCMPATCHRAM_URL"                           "$DL/kexts/BrcmPatchRAM-2.7.2-RELEASE.zip"   "$BRCMPATCHRAM_SHA256"
mkdir -p "$OUT/kexts"
for z in IOSkywalkFamily-v1.2.0 IO80211FamilyLegacy-v1.0.0 AMFIPass-v1.4.1-RELEASE; do unzip -oq "$DL/kexts/$z.zip" -d "$OUT/kexts"; done
unzip -oq "$DL/kexts/BrcmPatchRAM-2.7.2-RELEASE.zip" 'BlueToolFixup.kext/*' -d "$OUT/kexts" 2>/dev/null \
  || { unzip -oq "$DL/kexts/BrcmPatchRAM-2.7.2-RELEASE.zip" -d "$DL/kexts/brcm" && cp -R "$DL/kexts/brcm/BlueToolFixup.kext" "$OUT/kexts/"; }
rm -rf "$OUT/kexts/__MACOSX"
say "done. Next: scripts/build-bluetooth.sh and scripts/build-wifi.sh"
