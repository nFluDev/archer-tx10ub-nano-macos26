#!/bin/bash
# Builds the Wi-Fi parts into build/out:
#   bin/rtw89d             userspace daemon (Linux rtw89 driver on a small macOS compatibility layer)
#   firmware/              rtw8851b_fw*.bin
#   kexts/RTW89Hold.kext   keeps macOS mass storage off the dongle's virtual CD so the Wi-Fi/Bluetooth mode switch works
#   kexts/RTW89Airport.kext  makes the adapter appear in System Settings > Wi-Fi (native path only)
set -euo pipefail
. "$(dirname "$0")/lib.sh"
require_macos_tools
W="$SRC/rtw89-macos"
[ -d "$W/port" ] || die "run scripts/fetch-sources.sh first"

say "rtw89d"
mkdir -p "$W/port/build"
make -C "$W/port" -j"$(sysctl -n hw.ncpu)" >/dev/null
mkdir -p "$OUT/bin" "$OUT/firmware" "$OUT/kexts"
cp "$W/port/rtw89d" "$OUT/bin/rtw89d"
cp "$W"/rtw89/rtw8851b_fw*.bin "$OUT/firmware/"

say "RTW89Hold.kext"
( cd "$W/kext" && ./build.sh )
rm -rf "$OUT/kexts/RTW89Hold.kext"; cp -R "$W/kext/RTW89Hold.kext" "$OUT/kexts/"

say "RTW89Airport.kext"
# Built against MacKernelSDK's headers, not the system SDK's (the author's own airport/build.sh): that is the build that was
# tested here. The two give different binaries, they differ in how IONetworkController's reserved vtable slots are used.
K="$SRC/MacKernelSDK"; SDK="$(xcrun --show-sdk-path)"
A="$BUILD/airport"; rm -rf "$A"; cp -R "$W/airport" "$A"; rm -rf "$A/build"; mkdir -p "$A/build" "$A/RTW89Airport.kext/Contents/MacOS"
( cd "$A"
  F="-arch x86_64 -mmacosx-version-min=12.0 -std=c++17 -mkernel -fapple-kext -fno-builtin -fno-exceptions -fno-rtti -fno-stack-protector -nostdinc -DKERNEL -DKERNEL_PRIVATE -DDRIVER_PRIVATE -DAPPLE -DNeXT -D__IO80211_TARGET=120000 -Wno-everything -include src/prefix.h -I. -Iinclude -Iinclude/Airport -I$K/Headers"
  for s in RTW89Airport RTW89AirportUserClient; do xcrun clang++ $F -c "src/$s.cpp" -o "build/$s.o"; done
  awk '/cat > build\/kmod.c/{f=1;next} /^C$/{f=0} f' "$W/airport/build.sh" > build/kmod.c
  xcrun clang -arch x86_64 -mmacosx-version-min=12.0 -mkernel -nostdinc -DKERNEL -I"$K/Headers" -c build/kmod.c -o build/kmod.o
  xcrun clang++ -arch x86_64 -mmacosx-version-min=12.0 -nostdlib -Xlinker -kext -Xlinker -no_data_const -isysroot "$SDK" build/*.o \
    -L"$K/Library/x86_64" -lkmod -lkmodc++ -o RTW89Airport.kext/Contents/MacOS/RTW89Airport
  codesign -s - --force RTW89Airport.kext )
rm -rf "$OUT/kexts/RTW89Airport.kext"; cp -R "$A/RTW89Airport.kext" "$OUT/kexts/"

say "built:"; ls -l "$OUT/bin/rtw89d"; ls -d "$OUT"/kexts/RTW89Hold.kext "$OUT"/kexts/RTW89Airport.kext
