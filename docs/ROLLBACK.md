# Rollback and recovery

Save this page (or a photo of it) somewhere you can read when the Mac does not boot.

## Machine does not boot after an EFI change (steps 2 and 4.1/4.3 of INSTALL)

The EFI is outside macOS, so a rescue USB fixes it.

1. Boot your **rescue USB** (OpenCore on a stick) and start macOS from the internal disk.
2. Mount the internal EFI and restore `config.plist` from the `config.plist.bak-<date>` that `scripts/oc-apply.py` wrote, or
   put back the copy of your EFI folder from step 0.
3. Or just disable the entries: set `Enabled` to `false` for `RTW89Airport.kext`, `BTEventMaskFix.kext`, `RTL8851BTFirmware.kext`.
   (A rescue config that does not contain these kexts boots the same system without them. After the OCLP root patch of step 4.2 this was not
   tried on the reference machine; if the rescue boot misbehaves then, use the system-volume rollback below.)

## Wi-Fi misbehaves (native menu)

```bash
sudo scripts/wifi-mode.sh back     # utun mode, the first working setup
sudo scripts/wifi-mode.sh off      # emergency: nothing starts the Wi-Fi kext at boot
sudo scripts/uninstall-wifi.sh     # remove the daemon completely
```

If the machine panics at boot because of `RTW89Airport`: boot the rescue USB, then from macOS run `sudo scripts/wifi-mode.sh off`.
(The daemon lives on the internal volume, so this should work from a rescue boot as well; not tried after the root patch.) Then boot from the internal disk normally.

## Bluetooth misbehaves

* Set `Enabled` to `false` for `BTEventMaskFix.kext` (or boot with `-btemfixoff`): the dongle then works as a plain USB device
  without Bluetooth, and nothing else is affected.
* `bluetoothd` crash loop right after a change: disable `RTL8851BTFirmware.kext` and `BTEventMaskFix.kext` in the EFI and reboot.

## The system volume (after OpenCore Legacy Patcher's root patch)

**A rescue USB with OpenCore does not undo this patch.** It is on the system volume, which both EFIs boot.

* Easiest, if macOS boots: open OpenCore Legacy Patcher > **Post-Install Menu > Revert Root Patches**.
* If macOS does not boot after the patch: boot a **macOS installer** USB (it must be the same or a newer macOS than the one installed),
  open **Utilities > Terminal** and run (the volume is usually named `Macintosh HD`; use the name you see):

  ```bash
  diskutil list                       # find the system volume's name
  diskutil mount "Macintosh HD"
  bless --mount "/Volumes/Macintosh HD" --bootefi --last-sealed-snapshot
  ```

  Restart and boot the internal disk from the OpenCore on the USB. This returns the system volume to its last sealed
  snapshot, which OpenCore Legacy Patcher keeps; your data volume is not touched.
* Last resort: reinstall macOS from the same installer onto the system volume, **without erasing the disk**. Your files stay.

## Updating macOS

Do not update casually.

1. The OCLP root patch is lost with an update. Wi-Fi in the menu stops working until you patch again with a matching OCLP.
2. `BTEventMaskFix` patches bytes of `bluetoothd`. After any update run `python3 scripts/check-bluetoothd.py` **before** the first
   boot of the new system if you can (from the installer it cannot run; so keep `BTEventMaskFix` disabled in the EFI for the
   first boot after an update), then enable it only if it reports `all 10 patterns match exactly once`.
   If it does not, the patches must be ported ([HOW-IT-WORKS.md](HOW-IT-WORKS.md#porting-the-bluetoothd-patches)).
3. Bluetooth keyboards and mice stop working when the patch is missing: keep a wired or 2.4 GHz keyboard at hand.

## Starting over completely

Set `Enabled` to `false` for every kext this project added, remove the `RTW89Airport` and fake-card entries, run
`sudo scripts/uninstall-wifi.sh`, and revert the root patches. The dongle then behaves as it did before (a virtual CD drive).
