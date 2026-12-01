# Troubleshooting

Everything here was seen on the reference machine. Where a cause is a guess it says so.

| Symptom | Cause and what to do |
|---|---|
| The dongle stays a virtual CD drive and never becomes `3625:010b` | `RTW89Hold.kext` is not loaded, or the USB port is not enabled by your port map. `ioreg -p IOUSB -l \| grep -i -E '0bda\|3625\|13861\|DISK'` |
| Boot hangs or `bluetoothd` restarts in a loop right after enabling Bluetooth | Boot your rescue USB and disable `RTL8851BTFirmware.kext` and `BTEventMaskFix.kext`. If you use a different build of the loader: it must not rename the USB device ([HOW-IT-WORKS](HOW-IT-WORKS.md#bluetooth)) |
| Bluetooth is *On* but a keyboard drops every ~45 s, or reconnects only after 30 s | Patch 2 is not loaded. Boot log: `log show --last boot --predicate 'process == "bluetoothd"' \| grep timedout`. Run `scripts/check-bluetoothd.py` |
| Phone and keyboard work but the mouse never shows up in the list | Patch 3 is not active: `BTEventMaskFix` was built without `--bd-addr` ([INSTALL](INSTALL.md#2-bluetooth) step 2.4), or it does not match this `bluetoothd` |
| The mouse is listed, "Connect" spins and returns | Patch 4 (LE event mask) is not active. `bluetoothd` log: `LE_READY_WAIT_FOR_PHY` in `Le topology` lines |
| After toggling Bluetooth off and on, a keyboard needs ~40 s to come back | The keyboard reconnects by itself; the delay is the keyboard's retry interval, not a fault |
| The fake card does not show (`pci14e4,43ba` not in `ioreg`) | The chosen PCI device has no ACPI node. Use another slot from `scripts/find-fake-card-slot.sh`; check the slot's path with the OpenCore form `PciRoot(0x0)/Pci(0xDEV,0xFN)` (hex) |
| OCLP does not list "Modern Wireless" | The fake card is not seen (above), `AMFIPass` is not loaded, or SIP/`SecureBootModel` differ from [INSTALL](INSTALL.md#requirements) |
| After the root patch `diskutil info /` says `Sealed: Broken` | Expected: the volume is patched and a new snapshot was made |
| The first boot after the root patch is slow, the load average is above 100 for a minute | Indexing; it settles within a few minutes |
| The Wi-Fi menu appears but no networks | `tail -f /var/log/rtw89d.log`; make sure the daemon runs in menu mode (`wifi-mode.sh status`) and that you ran `try` after a reboot |
| Connected, but no internet for ~10 s, then works | The first DHCP/ARP takes a while; normal here. If it never works the log says `no IPv4 address ... bouncing the link` |
| The Wi-Fi interface is `en1`, not `en3` | The name is assigned by macOS; the daemon finds the interface by its MAC address |
| AirDrop is on, but nothing is found | AirDrop needs AWDL, which this driver does not have. Switch it to "No one" |
| Ping to the router jumps (1 ms to 260 ms) | Not investigated; probably scanning in the daemon and Wi-Fi/Bluetooth sharing one radio. Throughput is not affected much |
| Shutdown stalls (`shutdown_stall` reports in `/Library/Logs/DiagnosticReports`) | Seen after every restart on the reference machine; the cause was not investigated |
| Mouse motion is "steppy" over Bluetooth | The connection interval; Bluetooth cannot go beyond about 133 Hz. For 1000 Hz use the mouse's 2.4 GHz receiver or a cable |

## Useful commands

```bash
echo status | nc -U /var/run/rtw89d.sock                       # daemon state as JSON
tail -f /var/log/rtw89d.log
system_profiler SPBluetoothDataType                            # controller state, paired devices
log show --last boot --info --predicate 'process == "bluetoothd"' | less
ioreg -p IOUSB -l | grep -B2 -A12 -i '3625'                    # the dongle
```

## Reporting a problem

Include: macOS build (`sw_vers`), the output of `scripts/check-bluetoothd.py`, the relevant lines of `/var/log/rtw89d.log`, and the
kext list of your `config.plist`. **Remove addresses, serial numbers, SSIDs and anything from `PlatformInfo` first.**
