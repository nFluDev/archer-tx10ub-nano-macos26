# Installation

Do the steps in order and **test after each one**. Each step can be undone, see [ROLLBACK.md](ROLLBACK.md).
Steps 1 to 3 give you Bluetooth and Wi-Fi. Step 4 (the native Wi-Fi menu) is the risky one; you can stop before it.

## Requirements

* macOS 26 on an Intel Hackintosh booting with OpenCore. **Tested only with macOS 26.7.3 (25G342).**
* [Lilu](https://github.com/acidanthera/Lilu) already enabled in your OpenCore config.
* The dongle on a USB port that your port map (USBMap/USBToolBox) enables.
* Xcode command line tools (`xcode-select --install`); tested with SDK 26.5. No full Xcode needed.
* For step 4: `csr-active-config` = `030a0000`, `Misc > Security > SecureBootModel` = `Disabled`, FileVault off.
* A way to edit your EFI partition: OpenCore Configurator or `diskutil mount`. Disk numbers change between boots; identify your
  internal EFI by its content, not by its number.

## 0. Before anything else

1. **Copy your whole `EFI` folder somewhere safe.** Better: onto a USB stick's EFI partition that also boots.
2. Keep a **rescue**: a USB OpenCore that you know boots, and a macOS installer. The installer's Terminal is how you undo the system
   volume patch in step 4 (see [ROLLBACK.md](ROLLBACK.md)).
3. Know how to pick the USB in the OpenCore menu (press Space to show more entries if needed).

## 1. Build

```bash
scripts/fetch-sources.sh        # pinned upstream sources, SHA-256 checked; safe to repeat
scripts/build-wifi.sh
scripts/build-bluetooth.sh
```

Outputs are in `build/out/` (`kexts/`, `bin/rtw89d`, `firmware/`). `build-bluetooth.sh` also runs
`scripts/check-bluetoothd.py`. On macOS 26.7.3 (25G342) it must end with `all 10 patterns match exactly once`.
**If it does not, do not load `BTEventMaskFix.kext`** (see [HOW-IT-WORKS.md](HOW-IT-WORKS.md#porting-the-bluetoothd-patches)).

## 2. Bluetooth

1. Mount your EFI. Show what would change, then apply (a timestamped backup of `config.plist` is written next to it, and the
   kexts are copied into `EFI/OC/Kexts`):

   ```bash
   scripts/oc-apply.py --config /Volumes/EFI/EFI/OC/config.plist --bluetooth
   scripts/oc-apply.py --config /Volumes/EFI/EFI/OC/config.plist --bluetooth --apply
   ```

   This adds `RTW89Hold`, `BlueToolFixup`, `RTL8851BTFirmware`, `BTEventMaskFix` and three NVRAM keys. `RTW89Hold` is what keeps macOS
   from claiming the dongle's virtual CD drive (`0bda:1a2b`) so that it can switch to its real USB identity (`3625:010b`).
2. Reboot. **If the machine hangs or `bluetoothd` loops, boot your rescue USB**, mount the EFI and restore the backup.
3. Check: System Information > Bluetooth shows a controller with state *On*; pair a keyboard or phone.
   ```bash
   ioreg -p IOUSB -l | grep -i -E '3625|13861'        # the dongle in its Bluetooth/Wi-Fi mode
   ```
4. **Bluetooth LE devices (mice) need one more build.** `bluetoothd` uses an address the controller never receives; the patch
   supplies the controller's real address, which is only known now that Bluetooth works. Rebuild and install:

   ```bash
   scripts/build-bluetooth.sh            # reads the controller address from System Information
   scripts/oc-apply.py --config /Volumes/EFI/EFI/OC/config.plist --bluetooth --apply
   ```
   If the address is not detected, pass it: `scripts/build-bluetooth.sh --bd-addr AA:BB:CC:DD:EE:FF`. Reboot, pair the mouse.

## 3. Wi-Fi without the menu ("utun" mode)

```bash
sudo scripts/install-wifi.sh        # daemon + firmware + LaunchDaemon (starts at boot)
scripts/wifi-connect.sh             # asks for SSID and password
echo status | nc -U /var/run/rtw89d.sock
```

This needs `RTW89Hold` from step 2 and nothing else in the EFI. macOS sees a `utun` interface, not a Wi-Fi card, so the
Wi-Fi menu stays disabled. Log: `/var/log/rtw89d.log`.

## 4. Wi-Fi in System Settings (native path)

Needs steps 2 and 3 working and an Ethernet connection (or another way online) while Wi-Fi is down.

**4.1. Kexts and the fake card.** OpenCore Legacy Patcher only offers its "Modern Wireless" patch when it sees a Broadcom Wi-Fi
card. Present an unused PCI device as one:

```bash
scripts/find-fake-card-slot.sh          # pick a device with an ACPI node and no driver (on the reference machine: the SMBus controller)
scripts/oc-apply.py --config /Volumes/EFI/EFI/OC/config.plist --native-wifi --fake-card-path 'PciRoot(0x0)/Pci(0x1f,0x4)'
scripts/oc-apply.py --config /Volumes/EFI/EFI/OC/config.plist --native-wifi --fake-card-path 'PciRoot(0x0)/Pci(0x1f,0x4)' --apply
```

This adds `IOSkywalkFamily` (with a `Kernel > Block` entry for Apple's own), `IO80211FamilyLegacy`, `AMFIPass` (and boot-arg
`-amfipassbeta`), and `RTW89Airport` **disabled**. Reboot and check that the slot now reports the Broadcom IDs:

```bash
ioreg -rc IOPCIDevice -w0 | grep -B2 -A6 '"IOName" = "pci14e4,43ba"'
```

If it does not, the device has no ACPI node (OpenCore only injects properties into devices that have one). Choose another slot.

**4.2. OpenCore Legacy Patcher.** Install [OpenCore-Patcher 3.0.0-rc.5](https://github.com/dortania/OpenCore-Legacy-Patcher/releases/tag/3.0.0-rc.5)
(`OpenCore-Patcher.pkg`, SHA-256 `0a604e738b83ca36a7392cad20e329057033122261db9dc4d8e9135fc5d8430c`; it is a pre-release). Open it and choose
**Post-Install Root Patch**. The list must contain only **Networking: Modern Wireless**. Do not press **Start Root Patching** yet.

> **This changes the system volume and a USB rescue does not undo it.** Have your files backed up and the rollback from
> [ROLLBACK.md](ROLLBACK.md) saved where you can read it without this Mac.

Press **Start Root Patching**, wait for "Patching complete", then restart. The first boot afterwards is slow (indexing); the
Wi-Fi menu is still empty. After it, `diskutil info /` reports the new snapshot as `Sealed: Broken`; that is expected.

**4.3. Enable the kext, safely.** The daemon starts `RTW89Airport` by itself, even in utun mode, so a kext that panics would
panic at every boot. `prepare` therefore stops the daemon from starting at boot *before* it enables the kext:

```bash
sudo scripts/wifi-mode.sh prepare --config /Volumes/EFI/EFI/OC/config.plist
# reboot
sudo scripts/wifi-mode.sh try          # starts the daemon once in menu mode; not persistent
```

Wi-Fi should appear in the menu bar with a network list. Join a network from the menu. If the machine panics, restart: nothing
starts the kext. If all works for a while:

```bash
sudo scripts/wifi-mode.sh keep         # menu mode at every boot; then reboot once more and check it connects by itself
```

`sudo scripts/wifi-mode.sh back` returns to utun mode and `off` is the emergency switch.

## After installing

* Turn **off** automatic macOS updates and never install one without reading [ROLLBACK.md](ROLLBACK.md#updating-macos).
* Remove `-v` from `boot-args` when you no longer want the verbose boot.
* AirDrop shows as enabled but does not work.
