#!/bin/bash
# Builds the two Bluetooth kexts into build/out/kexts:
#   RTL8851BTFirmware.kext  loads the Realtek firmware over USB (adapted from airportRTL / RealtekBluetoothFirmware)
#   BTEventMaskFix.kext     Lilu plugin that patches bluetoothd (macOS 26.7.3 / 25G342 only, see check-bluetoothd.py)
#
# usage: scripts/build-bluetooth.sh [--bd-addr AA:BB:CC:DD:EE:FF]
#   --bd-addr  the dongle's own Bluetooth address. It is read from System Information when Bluetooth already works.
#              Without it the BLE-scan patch is left out: keyboards and phones work, Bluetooth LE mice do not.
set -euo pipefail
. "$(dirname "$0")/lib.sh"
require_macos_tools
[ -d "$SRC/airportRTL" ] || die "run scripts/fetch-sources.sh first"

ADDR=""
while [ $# -gt 0 ]; do case "$1" in --bd-addr) ADDR="$2"; shift 2;; *) die "unknown option $1";; esac; done
if [ -z "$ADDR" ]; then
  ADDR="$(system_profiler SPBluetoothDataType 2>/dev/null | awk '/Address:/ {print $2; exit}' || true)"
  [ -n "$ADDR" ] && say "using the controller address $ADDR from System Information (override with --bd-addr)"
fi
case "$ADDR" in ""|*[!0-9A-Fa-f:]*) [ -z "$ADDR" ] || die "bad address: $ADDR";; esac

K="$SRC/MacKernelSDK"; SDK="$(xcrun --show-sdk-path)"
mkdir -p "$OUT/kexts" "$BUILD/loader/obj" "$BUILD/btemfix/obj"

# ---------------------------------------------------------------- firmware loader
say "RTL8851BTFirmware.kext"
L="$BUILD/loader"; rm -rf "$L"; mkdir -p "$L/obj" "$L/gen" "$L/RTL8851BTFirmware.kext/Contents/MacOS"
cp "$SRC"/airportRTL/src/bluetooth/*.{cpp,hpp,h,c} "$L/"
python3 "$SRC/airportRTL/tools/embed_bt_firmware.py" "$DL/fw/rtl8851bu_fw.bin" "$L/gen/bt_firmware.cpp"
F="-arch x86_64 -mmacosx-version-min=13.0 -isysroot $SDK -nostdinc -std=gnu++17 -O2 -fno-strict-aliasing -mkernel -fapple-kext -fno-rtti -fno-exceptions -fno-builtin -fno-common -fno-stack-protector -DKERNEL -DKERNEL_PRIVATE -DDRIVER_PRIVATE -DAPPLE -DNeXT -D__PRIVATE_SPI__ -I$K/Headers -I$L -Wall -Wframe-larger-than=1024"
for s in RTW89BluetoothFirmware BtRtl USBDeviceController; do xcrun clang++ $F -c "$L/$s.cpp" -o "$L/obj/$s.o"; done
xcrun clang++ $F -c "$L/gen/bt_firmware.cpp" -o "$L/obj/bt_firmware.o"
xcrun clang -arch x86_64 -mmacosx-version-min=13.0 -isysroot "$SDK" -nostdinc -mkernel -fno-stack-protector -DKERNEL -I"$K/Headers" -c "$L/kmod_info.c" -o "$L/obj/kmod_info.o"
xcrun clang++ -arch x86_64 -mmacosx-version-min=13.0 -isysroot "$SDK" -nostdlib -Xlinker -kext -L"$K/Library/x86_64" "$L"/obj/*.o -lkmod -lcc_kext \
  -o "$L/RTL8851BTFirmware.kext/Contents/MacOS/RTL8851BTFirmware"
cp "$ROOT/bluetooth/loader/Info.plist" "$L/RTL8851BTFirmware.kext/Contents/Info.plist"
plutil -lint "$L/RTL8851BTFirmware.kext/Contents/Info.plist" >/dev/null
codesign --force --sign - "$L/RTL8851BTFirmware.kext"
rm -rf "$OUT/kexts/RTL8851BTFirmware.kext"; cp -R "$L/RTL8851BTFirmware.kext" "$OUT/kexts/"

# ---------------------------------------------------------------- bluetoothd patch
say "BTEventMaskFix.kext"
P="$BUILD/btemfix"; rm -rf "$P"; mkdir -p "$P/obj" "$P/BTEventMaskFix.kext/Contents/MacOS"
if [ -n "$ADDR" ]; then
  IFS=: read -r a0 a1 a2 a3 a4 a5 <<<"$ADDR"
  printf '#define BD_ADDR_0 0x%s\n#define BD_ADDR_1 0x%s\n#define BD_ADDR_2 0x%s\n#define BD_ADDR_3 0x%s\n#define BD_ADDR_4 0x%s\n#define BD_ADDR_5 0x%s\n' \
    "$a0" "$a1" "$a2" "$a3" "$a4" "$a5" > "$P/bdaddr.h"
else
  warn "no Bluetooth address known yet: building WITHOUT the BLE patch. Rebuild with --bd-addr once Bluetooth works."
  printf '#define BTEMFIX_NO_ADDR 1\n#define BD_ADDR_0 0\n#define BD_ADDR_1 0\n#define BD_ADDR_2 0\n#define BD_ADDR_3 0\n#define BD_ADDR_4 0\n#define BD_ADDR_5 0\n' > "$P/bdaddr.h"
fi
LILU="$SRC/airportRTL/third_party/BroadTek/third_party/Lilu/Lilu"
[ -d "$LILU/Headers" ] || die "Lilu headers not found at $LILU"
F="-arch x86_64 -mmacosx-version-min=13.0 -isysroot $SDK -nostdinc -std=gnu++17 -O2 -fno-strict-aliasing -mkernel -fapple-kext -fno-rtti -fno-exceptions -fno-builtin -fno-common -fno-stack-protector -DKERNEL -DKERNEL_PRIVATE -DDRIVER_PRIVATE -DAPPLE -DNeXT -I$K/Headers -isystem $LILU -I$P -I$ROOT/bluetooth/btemfix -DPRODUCT_NAME=BTEventMaskFix -DMODULE_VERSION=1.0.0"
xcrun clang++ $F -c "$ROOT/bluetooth/btemfix/kern_btemfix.cpp" -o "$P/obj/kern.o"
xcrun clang++ $F -c "$LILU/Library/plugin_start.cpp" -o "$P/obj/plugin_start.o"
xcrun clang -arch x86_64 -mmacosx-version-min=13.0 -isysroot "$SDK" -nostdinc -mkernel -fno-stack-protector -DKERNEL -I"$K/Headers" -c "$ROOT/bluetooth/btemfix/kmod_info.c" -o "$P/obj/kmod_info.o"
xcrun clang++ -arch x86_64 -mmacosx-version-min=13.0 -isysroot "$SDK" -nostdlib -Xlinker -kext -L"$K/Library/x86_64" "$P"/obj/*.o -lkmod \
  -o "$P/BTEventMaskFix.kext/Contents/MacOS/BTEventMaskFix"
cp "$ROOT/bluetooth/btemfix/Info.plist" "$P/BTEventMaskFix.kext/Contents/Info.plist"
codesign --force --sign - "$P/BTEventMaskFix.kext"
rm -rf "$OUT/kexts/BTEventMaskFix.kext"; cp -R "$P/BTEventMaskFix.kext" "$OUT/kexts/"

say "built:"; ls -d "$OUT"/kexts/RTL8851BTFirmware.kext "$OUT"/kexts/BTEventMaskFix.kext
python3 "$ROOT/scripts/check-bluetoothd.py" || warn "this bluetoothd does not match; do not load BTEventMaskFix"
