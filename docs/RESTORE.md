# Restoring the setup after a reinstall (for you, or for an AI coding agent)

Use this when macOS was reinstalled or formatted and you want the dongle back quickly. The target: the same state as before, in the
fewest safe steps. **Do not skip the order**: Bluetooth first (it can hang a boot), Wi-Fi in utun mode, then the native menu.

## Facts an agent needs

* Everything third-party is downloaded by `scripts/fetch-sources.sh` at pinned revisions with SHA-256 checks. Do not substitute other versions.
* Tested only on **macOS 26.7.3 (25G342), x86_64**. First run `python3 scripts/check-bluetoothd.py`. If the build is different and it reports
  missing patterns, **stop** and tell the owner: the `bluetoothd` patches must be ported ([HOW-IT-WORKS.md](HOW-IT-WORKS.md#porting-the-bluetoothd-patches)).
* Hardware: dongle `3625:010b` (virtual CD `0bda:1a2b` before the switch). The EFI is edited with `scripts/oc-apply.py`; it is a dry run unless `--apply` is given and it
  writes a backup. Never edit `PlatformInfo`.
* Do not write the owner's Wi-Fi password, Bluetooth address, serial numbers or SSIDs into files that are committed, or into logs you share.
* Ask the owner before: mounting or editing the EFI, running anything with `sudo`, pressing "Start Root Patching" in OpenCore Legacy Patcher, and every reboot.
  The owner must do the reboots and the boot picker choices.

## Checklist

1. `git clone` this repository; `scripts/fetch-sources.sh && scripts/build-wifi.sh && scripts/build-bluetooth.sh`.
2. Owner mounts the internal EFI. `scripts/oc-apply.py --config <config.plist> --bluetooth` (dry run), show the output, then `--apply`. Reboot.
3. Verify Bluetooth (System Information shows a controller, a keyboard pairs). Then `scripts/build-bluetooth.sh` again (it reads the controller's address), `--apply` again, reboot, pair the mouse.
4. `sudo scripts/install-wifi.sh`, then `scripts/wifi-connect.sh` (owner types SSID and password). Verify the connection.
5. Native Wi-Fi menu (optional): `scripts/find-fake-card-slot.sh`, `oc-apply.py --native-wifi --fake-card-path ...`, reboot, check `ioreg` for `pci14e4,43ba`,
   install OpenCore Legacy Patcher 3.0.0-rc.5, confirm that **only "Networking: Modern Wireless" is listed**, have the owner start the root patch, reboot,
   then `sudo scripts/wifi-mode.sh prepare --config ...`, reboot, `try`, test, `keep`.
6. Owner turns automatic macOS updates off.

If something goes wrong, [ROLLBACK.md](ROLLBACK.md) and [TROUBLESHOOTING.md](TROUBLESHOOTING.md).

## What to save from the old system before wiping it

Nothing from this project is needed: it is rebuilt from the repository. Keep your own EFI (`config.plist`, `Kexts/`, `ACPI/`) and the rescue USB.
Saved networks of utun mode live in `/var/db/rtw89d/known.conf` (readable by root only); you will re-enter the password after a reinstall anyway.
