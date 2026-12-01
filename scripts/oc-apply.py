#!/usr/bin/env python3
"""Adds this project's kexts and settings to an OpenCore config.plist. Dry run unless --apply is given.

  scripts/oc-apply.py --config /Volumes/EFI/EFI/OC/config.plist [--bluetooth] [--native-wifi --fake-card-path PATH] [--apply]

With --apply a timestamped backup of config.plist is written next to it and the built kexts from build/out/kexts are
copied into EFI/OC/Kexts. It never touches PlatformInfo, ACPI, Drivers or anything it does not list below.
Lilu must already be in your config (it is a dependency of BTEventMaskFix and BlueToolFixup).
"""
import argparse
import plistlib
import shutil
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
KEXTS = ROOT / "build" / "out" / "kexts"
NVRAM_GUID = "7C436110-AB2A-4BBB-A880-FE41995C9F82"


def kext(name, comment, min_kernel, max_kernel="", enabled=True):
    n = name[:-5]
    return {"Arch": "x86_64", "BundlePath": name, "Comment": comment, "Enabled": enabled,
            "ExecutablePath": f"Contents/MacOS/{n}", "MaxKernel": max_kernel, "MinKernel": min_kernel,
            "PlistPath": "Contents/Info.plist"}


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--config", required=True, help="path to the config.plist of the mounted EFI")
    ap.add_argument("--bluetooth", action="store_true", help="Bluetooth kexts and NVRAM keys")
    ap.add_argument("--native-wifi", action="store_true", help="Wi-Fi menu: Skywalk/IO80211 kexts, AMFIPass, fake card")
    ap.add_argument("--fake-card-path", help="PCI path of an unused device to present as a Broadcom card, e.g. "
                    "PciRoot(0x0)/Pci(0x1f,0x4) (see scripts/find-fake-card-slot.sh); required with --native-wifi")
    ap.add_argument("--apply", action="store_true", help="write the changes (default: only show them)")
    a = ap.parse_args()
    if not (a.bluetooth or a.native_wifi):
        a.bluetooth = a.native_wifi = True
    if a.native_wifi and not a.fake_card_path:
        sys.exit("--native-wifi needs --fake-card-path (run scripts/find-fake-card-slot.sh)")

    path = Path(a.config)
    cfg = plistlib.load(open(path, "rb"))
    add = cfg["Kernel"]["Add"]
    log = []

    if not any(k["BundlePath"] == "Lilu.kext" and k["Enabled"] for k in add):
        sys.exit("Lilu.kext is not enabled in this config; add Lilu first")

    wanted = [kext("RTW89Hold.kext", "TX10UB: keep mass storage off the virtual CD", "25.0.0")]
    if a.bluetooth:
        wanted += [kext("BlueToolFixup.kext", "Bluetooth: third-party controller", "21.0.0"),
                   kext("RTL8851BTFirmware.kext", "Bluetooth: TX10UB firmware loader", "25.0.0"),
                   kext("BTEventMaskFix.kext", "TX10UB: bluetoothd patches (macOS 26.7.3 / 25G342 only)", "25.0.0", "25.99.99")]
    if a.native_wifi:
        wanted += [kext("IOSkywalkFamily.kext", "Native Wi-Fi: replacement Skywalk", "23.0.0"),
                   kext("IO80211FamilyLegacy.kext", "Native Wi-Fi", "23.0.0"),
                   kext("AMFIPass.kext", "Native Wi-Fi: AMFI", "20.0.0"),
                   # left disabled on purpose: scripts/wifi-mode.sh prepare enables it once the daemon cannot start it at boot
                   kext("RTW89Airport.kext", "Native Wi-Fi menu", "25.0.0", "25.99.99", enabled=False)]
    have = {k["BundlePath"] for k in add}
    for k in wanted:
        if k["BundlePath"] in have:
            log.append(f"keep    Kernel>Add {k['BundlePath']} (already present)")
        else:
            add.append(k); log.append(f"add     Kernel>Add {k['BundlePath']}" + ("  [disabled]" if not k["Enabled"] else ""))

    nv = cfg["NVRAM"]["Add"].setdefault(NVRAM_GUID, {})
    dele = cfg["NVRAM"].setdefault("Delete", {}).setdefault(NVRAM_GUID, [])

    def nvram(key, value):
        if nv.get(key) != value:
            nv[key] = value; log.append(f"set     NVRAM {key}")
        if key not in dele:
            dele.append(key)

    if a.bluetooth:
        nvram("bluetoothExternalDongleFailed", b"\x00")
        nvram("bluetoothInternalControllerInfo", b"\x00" * 14)
        nvram("bluetoothHostControllerSwitchBehavior", "always")
    if a.native_wifi:
        args = nv.get("boot-args", "").split()
        if "-amfipassbeta" not in args:
            args.append("-amfipassbeta"); nv["boot-args"] = " ".join(args); log.append("set     NVRAM boot-args += -amfipassbeta")
        if "boot-args" not in dele:
            dele.append("boot-args")
        blk = cfg["Kernel"].setdefault("Block", [])
        if not any(b.get("Identifier") == "com.apple.iokit.IOSkywalkFamily" for b in blk):
            blk.append({"Arch": "x86_64", "Comment": "Native Wi-Fi: use the replacement Skywalk", "Enabled": True,
                        "Identifier": "com.apple.iokit.IOSkywalkFamily", "MaxKernel": "", "MinKernel": "23.0.0", "Strategy": "Exclude"})
            log.append("add     Kernel>Block com.apple.iokit.IOSkywalkFamily (Exclude)")
        dp = cfg["DeviceProperties"].setdefault("Add", {})
        if a.fake_card_path not in dp or "IOName" not in dp[a.fake_card_path]:
            dp.setdefault(a.fake_card_path, {}).update({"IOName": "pci14e4,43ba", "vendor-id": bytes.fromhex("e4140000"),
                                                       "device-id": bytes.fromhex("ba430000"), "class-code": bytes.fromhex("00800200")})
            log.append(f"add     DeviceProperties {a.fake_card_path} = Broadcom 14e4:43ba, class 0x028000")
        csr = nv.get("csr-active-config")
        if csr != bytes.fromhex("030a0000"):
            log.append(f"WARNING csr-active-config is {csr.hex() if csr else 'unset'}; OCLP's patcher needs 030a0000 (SIP partly off)")
        if cfg["Misc"]["Security"].get("SecureBootModel") != "Disabled":
            log.append("WARNING Misc>Security>SecureBootModel should be Disabled")

    print("\n".join(log) or "nothing to do")
    if not a.apply:
        print("\ndry run: nothing written. Add --apply to write the changes.")
        return
    backup = path.with_name(f"{path.name}.bak-{time.strftime('%Y%m%d-%H%M%S')}")
    shutil.copy2(path, backup)
    plistlib.dump(cfg, open(path, "wb"), sort_keys=False)
    kdir = path.parent / "Kexts"
    for k in wanted:
        src = KEXTS / k["BundlePath"]
        if not src.exists():
            print(f"missing build output: {src} (build the project first)", file=sys.stderr); continue
        dst = kdir / k["BundlePath"]
        if dst.exists():
            shutil.rmtree(dst)
        shutil.copytree(src, dst)
    print(f"\nwritten. Backup: {backup}\nKexts copied to {kdir}")


if __name__ == "__main__":
    main()
