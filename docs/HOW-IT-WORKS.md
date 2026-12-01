# How it works

What was found while getting this dongle running, with the evidence. Useful if you want to port the work to another macOS
build or another Realtek combo chip.

## The device

The TX10UB Nano is a composite USB device (RTL8851BU). On plug-in it appears as a virtual CD drive (`0bda:1a2b`, "DISK") that
carries the Windows driver; after a mode switch it becomes `3625:010b` with interface 0 and 1 = Bluetooth (class `0xE0`) and
interface 2 = Wi-Fi (class `0xFF`). macOS claims the virtual CD with its mass storage driver and the switch never happens, so
`RTW89Hold.kext` outbids the mass storage driver for that ID. The Wi-Fi daemon must open **only interface 2**; opening the whole
device takes the Bluetooth interfaces away from the Bluetooth kext (this is one of the changes in
`patches/rtw89-macos/0001-rtl8851bu-port.patch`).

## Wi-Fi

```
System Settings > Wi-Fi  <->  RTW89Airport.kext (IO80211 interface, "en1" here)  <->  shared queue / IORegistry  <->  rtw89d
                                                                                                     |
                                                       Linux rtw89 driver (unmodified, v7.3), kcompat layer, small mac80211,
                                                       MLME, WPA2/WPA3 supplicant, IOKit USB shim
```

* `rtw89d` is the userspace daemon of [rtw89-macos](https://github.com/Long0823-1/rtw89-macos). That project targets the RTL8852B.
  The RTL8851B is added by building the `rtw8851b*` files of Linux v7.3 instead of the `rtw8852b*` ones (the file list and
  SHA-256 are in `patches/rtw89-macos/`), plus the small code changes in the patch.
* **utun mode** (`RTW89_UTUN=1`): the daemon does DHCP itself and exposes a `utun` interface. No Apple IO80211 involved.
* **Menu mode**: `RTW89Airport.kext` is an `IO80211Controller` subclass built against the *legacy* IO80211 family; macOS then does
  DHCP, ARP and IPv6 on the interface itself and the daemon only moves frames. The kext's personality matches
  `IOResources` with `IOResourceMatch = RTW89Airport`, so it is started by the daemon publishing that resource, **at every
  daemon start, in utun mode too**. That is why [INSTALL.md](INSTALL.md#4-wi-fi-in-system-settings-native-path) stops the daemon
  from starting at boot before it lets OpenCore load the kext for the first time.
* Apple's private IO80211 stack is not in macOS 26 any more. It comes back from three places: OpenCore Legacy Patcher's
  **Modern Wireless** root patch (userspace frameworks and `wifip2pd`), and two kexts injected through OpenCore:
  `IO80211FamilyLegacy` and a patched `IOSkywalkFamily` (the system's is excluded with a `Kernel > Block` entry), plus `AMFIPass`.
* **The fake card.** OCLP only offers that patch when it detects a Broadcom card. Its probe (`wifi_probe`) takes PCI devices of
  class `0x028000` and reads vendor and device ID; with its `anti_spoof` option it prefers the registry `IOName`
  (`pciVVVV,DDDD`) over `vendor-id`/`device-id`. So the unused device gets all four properties through OpenCore
  `DeviceProperties`: `IOName=pci14e4,43ba`, `vendor-id=e4140000`, `device-id=ba430000`, `class-code=00800200`
  (a Broadcom 14e4:43ba, one of the IDs that OCLP maps to its "Modern Wireless" patch). On the reference machine nothing attached to the
  fake device: the system has no matching Broadcom driver and none is injected. **Only devices with an ACPI node receive the injected properties**: on the reference
  machine the first choice (a GMM device without ACPI node) silently stayed unchanged, the SMBus controller worked.

## Bluetooth

1. `RTL8851BTFirmware.kext` (from [airportRTL](https://github.com/HungLe17/airportRTL), itself adapted from
   [RealtekBluetoothFirmware](https://github.com/thegwchr/RealtekBluetoothFirmware)) downloads the Realtek firmware over USB. The
   changes: profile for the 8851B (HCI revision `0x000b`, project ID 36, `rtl8851bu_fw.bin`), the Realtek firmware embedded at build
   time after a SHA-256 check, and **no rename of the device**. The upstream code renamed it to "Bluetooth USB Host Controller",
   which `bluetoothd` treats as an internal controller, and then restart-loops.
2. [BlueToolFixup](https://github.com/acidanthera/BrcmPatchRAM) makes macOS 12+ accept third-party controllers; three NVRAM keys
   (`bluetoothExternalDongleFailed`, `bluetoothInternalControllerInfo`, `bluetoothHostControllerSwitchBehavior`) stop `bluetoothd` from
   remembering a failed external dongle.
3. `BTEventMaskFix.kext` patches `/usr/sbin/bluetoothd`. It is a Lilu plugin that routes the kernel's `cs_validate_page` and edits
   the bytes of that file's pages as they are validated; nothing is written to disk. Every patch below was found by reading the
   HCI traffic and the disassembly (`otool -arch x86_64 -tvV /usr/sbin/bluetoothd`). The controller reports Bluetooth 5.3 (LMP 12) and
   does **not** implement some commands that `bluetoothd` assumes.

| # | Symptom | Cause | Patch |
|---|---|---|---|
| 1 | `bluetoothd` gives up initialising the controller, falls back to a UART transport | `HCI Set Event Mask Page 2` (`0x0C63`) cannot be sent | On that send error continue with the next init step |
| 2 | With a Bluetooth keyboard: every 46 s `HCI expected event 89 with opcode 0x00000413 timedout`, a "simulated" Bluetooth error and a lost link; reconnecting fails after 30 s ("Incoming connection security failed") | Before sending page 2, `bluetoothd` sets the expected completion event of `Set Connection Encryption` (`0x0413`) and `LE Enable Encryption` (`0x2019`) to *Encryption Change v2* (`0x59`). Without page 2 the controller sends v1 (`0x08`) | Keep `0x08` in both table entries (one byte) |
| 3 | No Bluetooth LE device is ever found; `Scan stopped improperly with result 718` | The trace shows `LE Set Scan Parameters` (`0x200B`) succeeding with own address type `1` (random) and `LE Set Scan Enable` (`0x200C`) failing with `0x12` every time (125 of 125). `LE Set Random Address` (`0x2005`) is never sent, and a random own address that was never set is invalid | The local-address getter returns the controller's public address, type `0` (that is why `build-bluetooth.sh` needs the address) |
| 4 | An LE mouse is found and connects, but never becomes usable ("Connect" spins, then returns) | `LE Set Event Mask` (`0x2001`) is sent with `0x1f`; `bluetoothd` then waits in `LE_READY_WAIT_FOR_PHY` for *PHY Update Complete* (bit 11) that is masked | Mask `0x085f` (adds Data Length Change, bit 6, and PHY Update Complete, bit 11) |
| 5 | Older workarounds for scan reset steps and the status `718` | Same root cause as 3 | Tolerate those errors; harmless once 3 works |
| 6 | Mouse moves at 15 to 26 ms steps | `bluetoothd` raises a peripheral's requested minimum interval to 15 ms, widens min..max to 15 ms apart, and a built-in 7.5 ms mode for third-party LE mice is disabled by a platform check | Optional: three small patches; the mouse got smoother, still not 7.5 ms steady |

The command table of `bluetoothd` (24 bytes per entry: opcode, ..., expected event) and strings such as
`initCmdWriteEventMaskPage2Cb`, `Remote side (peripheral) wants a min interval` and
`Moving LE Mouse to LowLatency is un-supported on this platform` are the landmarks to find these places.

### Reading the HCI traffic

`bluetoothd` can write an Apple PacketLogger trace. See the header of [`tools/hci-pklg.py`](../tools/hci-pklg.py) for how to switch it on and
what it prints. The trace contains pairing keys and typed text: delete it when you are done.

### Porting the `bluetoothd` patches

The patches are byte patterns of one build (`macOS 26.7.3`, `25G342`). `scripts/check-bluetoothd.py` extracts every `k*Find` array
from `bluetooth/btemfix/kern_btemfix.cpp` and counts it in the x86_64 slice. For a new build:

1. Run the checker; note which patterns no longer match.
2. Find the same code with `otool -arch x86_64 -tvV /usr/sbin/bluetoothd` using the landmarks above, and the table below as a guide for the
   meaning of each patch; edit the pattern and replacement bytes (same length). Patch 3's find is the first 22 bytes of the
   "current local address" getter (`push rbp; mov rbp,rsp; movzx eax,[rip+..]; ...`).
3. Re-run the checker until every pattern matches once, build with `scripts/build-bluetooth.sh`, and test with a USB rescue ready.

A pattern that matches once but is the wrong code is the dangerous case; read the disassembly around it.

## Why the build uses MacKernelSDK for `RTW89Airport`

The author's `airport/build.sh` compiles against the system SDK's `Kernel.framework` headers. The kext that was tested here was built
against [MacKernelSDK](https://github.com/acidanthera/MacKernelSDK)'s headers (the two produce different binaries because the reserved
virtual slots of `IONetworkController`/`IONetworkInterface` differ). `scripts/build-wifi.sh` uses MacKernelSDK so the result
is byte-identical to the tested one.

## Not investigated

AWDL (AirDrop), power management and sleep, WPA3-only networks, Wi-Fi and Bluetooth coexistence on the shared chip (probably the
source of the ping spikes), the macOS shutdown stalls that were logged on the reference machine, and any macOS other than 26.7.3.
