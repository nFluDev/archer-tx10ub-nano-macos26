# Third-party code and licences

This repository contains **no third-party source or binaries**. `scripts/fetch-sources.sh` downloads them from their original
locations at the revisions in `scripts/pins.env` and verifies SHA-256 checksums. What they are and under which terms they are published:

| Component | Used for | Source | Licence (as published upstream) |
|---|---|---|---|
| rtw89-macos @ `3ff8be0` | userspace Wi-Fi daemon, `RTW89Hold`, `RTW89Airport` | https://github.com/Long0823-1/rtw89-macos | GPL-2.0 combined work; its own parts also BSD-3-Clause (see its `COPYING`, `THIRD_PARTY.md`) |
| Linux `rtw89` driver, `v7.3` files `rtw8851b*` | the RTL8851B chip support | https://github.com/torvalds/linux | GPL-2.0 OR BSD-3-Clause |
| airportRTL @ `8e5b48a` | Bluetooth firmware loader sources, Lilu headers | https://github.com/HungLe17/airportRTL | GPL-2.0 / GPL-3.0 per file, see the upstream tree |
| RealtekBluetoothFirmware | origin of the loader inside airportRTL | https://github.com/thegwchr/RealtekBluetoothFirmware | GPL-2.0-or-later / GPL-3.0 per file |
| Lilu (headers) | plugin framework of `BTEventMaskFix` | https://github.com/acidanthera/Lilu | GPL-3.0 |
| MacKernelSDK | kernel headers for building kexts | https://github.com/acidanthera/MacKernelSDK | see upstream |
| BrcmPatchRAM 2.7.2 (BlueToolFixup) | accept third-party Bluetooth controllers | https://github.com/acidanthera/BrcmPatchRAM | see upstream |
| AMFIPass 1.4.1 | Native Wi-Fi path | https://github.com/dhinakg/AMFIPass (binary via OCLP's payloads) | see upstream |
| IOSkywalkFamily 1.2.0, IO80211FamilyLegacy 1.0.0 | Native Wi-Fi path | binaries published in OpenCore Legacy Patcher's `payloads` | contain Apple code; not redistributed here |
| OpenCore Legacy Patcher 3.0.0-rc.5 | "Modern Wireless" root patch | https://github.com/dortania/OpenCore-Legacy-Patcher | see upstream; installed by you from its release page |
| linux-firmware: `rtl_bt/rtl8851bu_fw.bin`, `rtw89/rtw8851b_fw*.bin` | firmware for the chip | https://git.kernel.org/pub/scm/linux/kernel/git/firmware/linux-firmware.git | Realtek's redistribution licence, see linux-firmware `WHENCE` and `LICENCE.rtlwifi_firmware.txt` |

The sources in this repository (`bluetooth/btemfix/`, `scripts/`, `tools/`, `config/`, documentation) are published under the GPL-3.0
(`LICENSE`); `BTEventMaskFix` links Lilu's headers, which are GPL-3.0. The patches in `patches/rtw89-macos/` and `patches/airportRTL/`
are changes to those projects and follow their licences. If you are the author of a project above and want something changed, open an issue.
