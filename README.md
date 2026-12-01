# TP-Link Archer TX10UB Nano on macOS 26 (Hackintosh): Wi-Fi 6 + Bluetooth 5.3

Makes the **TP-Link Archer TX10UB Nano** (Realtek **RTL8851BU**, USB `3625:010b`) work on a macOS 26 "Tahoe"
Hackintosh: **Wi-Fi in System Settings** and **Bluetooth** (keyboards, mice, phones, file transfer).
TP-Link ships Windows drivers only. This repository contains the glue that was needed to get both halves of the
dongle running on macOS, build scripts that reproduce the working setup from scratch, and the documentation of
what was found along the way.

> **Experimental. Read [Safety](#safety) first.** It loads kernel extensions, patches `bluetoothd` in memory and modifies
> the system volume (through OpenCore Legacy Patcher). Tested on one machine and one macOS build.

## What works

| | Status |
|---|---|
| Wi-Fi: scanning on both bands, connecting (WPA2) from the macOS Wi-Fi menu | works. Connecting was tested on 5 GHz only: 93 Mbit/s down / 19 Mbit/s up next to the access point, with latency spikes (ping up to about 260 ms) |
| Wi-Fi without the menu ("utun" mode), joined with a script | works; needs no OpenCore Legacy Patcher |
| Bluetooth classic (keyboards, phones), pairing, reconnect after power cycle | works |
| Bluetooth LE (mouse), pairing, reconnect | works. Motion is visibly less smooth than with the mouse's 2.4 GHz receiver (connection interval about 15 to 30 ms, not measured precisely). Bluetooth cannot do more than about 133 Hz |
| Bluetooth file transfer, both directions | works, about 80 KB/s |
| AirDrop, Handoff, Continuity | **do not work** (the Wi-Fi driver has no AWDL); the AirDrop switch is still shown |
| WPA3-only access points | untested; the daemon only implements WPA3 transition mode |
| Sleep and wake, Bluetooth audio, Wi-Fi roaming, USB hot-unplug | **not tested** |
| Any other macOS build than **26.7.3 (25G342)** | **not tested.** The `bluetoothd` patches are specific to that build, see [Updating macOS](docs/ROLLBACK.md#updating-macos) |

Reference machine: Intel Core i5-9400F, AMD RX 580, `MacPro7,1` SMBIOS, OpenCore 1.0.6, macOS 26.7.3 (25G342), the dongle
on a USB 3 port.

## How it works, in one paragraph

The dongle is a composite USB device: after a mode switch it shows two Bluetooth interfaces and one Wi-Fi interface.
Wi-Fi: the Linux `rtw89` driver runs unmodified in a **userspace daemon** (`rtw89d`) on top of a small macOS compatibility
layer, built on [Long0823-1/rtw89-macos](https://github.com/Long0823-1/rtw89-macos), which targets the sibling RTL8852B; this repository adds the RTL8851B
chip. To appear in System Settings, a small kext (`RTW89Airport`) registers an IO80211 interface and hands frames to the
daemon; Apple's private IO80211 stack is brought back with OpenCore Legacy Patcher's "Modern Wireless" patch and two legacy
kexts. Bluetooth: a kext uploads the Realtek firmware over USB, and a [Lilu](https://github.com/acidanthera/Lilu) plugin
patches `bluetoothd` so that macOS drives this controller correctly. Details and evidence: [docs/HOW-IT-WORKS.md](docs/HOW-IT-WORKS.md).

## Quick start

```bash
git clone https://github.com/nFluDev/archer-tx10ub-nano-macos26.git && cd archer-tx10ub-nano-macos26
scripts/fetch-sources.sh        # downloads pinned upstream sources and firmware (SHA-256 checked)
scripts/build-wifi.sh
scripts/build-bluetooth.sh      # reads the dongle's Bluetooth address when Bluetooth already works, see docs/INSTALL.md
```

Then follow **[docs/INSTALL.md](docs/INSTALL.md)**: it goes in small, individually testable steps (EFI backup, Bluetooth,
Wi-Fi in utun mode, then the native Wi-Fi menu). Every step has a way back: **[docs/ROLLBACK.md](docs/ROLLBACK.md)**.

Reinstalling macOS, or coming back to this later: **[docs/RESTORE.md](docs/RESTORE.md)** (also written so that an AI coding agent
can follow it).

## Repository layout

| Path | Content |
|---|---|
| `scripts/` | download, build, EFI editing, Wi-Fi mode switching, `check-bluetoothd.py` |
| `patches/` | our changes to `rtw89-macos` and `airportRTL`, checksums of the Linux files that are fetched |
| `bluetooth/btemfix/` | source of `BTEventMaskFix.kext`, the `bluetoothd` patches (GPL-3.0) |
| `bluetooth/loader/` | `Info.plist` of the Bluetooth firmware loader (its source comes from `airportRTL`) |
| `config/` | the LaunchDaemon definition |
| `docs/` | installation, rollback, how it works, troubleshooting, compatibility |

Nothing third-party is stored here: `scripts/fetch-sources.sh` downloads every input at the revision listed in
`scripts/pins.env` and verifies its SHA-256. Apple's `IOSkywalkFamily` and `IO80211FamilyLegacy` are used as published by
OpenCore Legacy Patcher and are not redistributed.

## Safety

* **Back up your EFI and keep a bootable rescue** (a USB OpenCore and a macOS installer) before anything else.
* A wrong kext can stop the machine from booting. This project keeps risky steps reversible and tells you the order that
  keeps it so; follow the order.
* The OCLP root patch changes the system volume. The way back is `bless --last-sealed-snapshot` from the installer's Terminal.
* The `bluetoothd` patch is byte-pattern based and exists for one macOS build. `scripts/check-bluetoothd.py` tells you whether
  the patterns still match; if it does not say "all patterns match exactly once", do not load the kext.
* Don't let macOS update on its own. An update loses the root patch and may break the Bluetooth patch.
* No warranty. Use at your own risk.

## Credits and licences

This work stands on [rtw89-macos](https://github.com/Long0823-1/rtw89-macos) (Long0823-1), [airportRTL](https://github.com/HungLe17/airportRTL)
(HungLe17), [RealtekBluetoothFirmware](https://github.com/thegwchr/RealtekBluetoothFirmware), the Linux `rtw89` driver and
`btrtl`, [Lilu](https://github.com/acidanthera/Lilu), [BrcmPatchRAM](https://github.com/acidanthera/BrcmPatchRAM) (BlueToolFixup),
[AMFIPass](https://github.com/dhinakg/AMFIPass) and [OpenCore Legacy Patcher](https://github.com/dortania/OpenCore-Legacy-Patcher).
See [THIRD_PARTY.md](THIRD_PARTY.md). The material in this repository is GPL-3.0 unless a file says otherwise ([LICENSE](LICENSE));
the patches for `rtw89-macos` stay under that project's GPL-2.0 / BSD-3-Clause terms.

Issue #1 of `rtw89-macos` (by klismann47) points to the three fixes that an 8851B needs in that code (NULL checks around channel-context
assignment, keeping the SNonce on a repeated message 1, opening only the Wi-Fi USB interface); they are part of
`patches/rtw89-macos/0001-rtl8851bu-port.patch`.
