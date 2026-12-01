#!/usr/bin/env python3
"""Check that every byte pattern used by BTEventMaskFix still matches this Mac's /usr/sbin/bluetoothd.

Run it after every macOS update (and before loading the kext on any build other than 25G342).
Exit status 0: all patterns match exactly once in the x86_64 slice. Anything else: do NOT load BTEventMaskFix.
"""
import re
import struct
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "bluetooth" / "btemfix" / "kern_btemfix.cpp"
TARGET = Path(sys.argv[1] if len(sys.argv) > 1 else "/usr/sbin/bluetoothd")


def x86_64_slice(data: bytes) -> bytes:
    magic = struct.unpack(">I", data[:4])[0]
    if magic == 0xCAFEBABE:  # universal binary
        n = struct.unpack(">I", data[4:8])[0]
        for i in range(n):
            cpu, _, off, size, _ = struct.unpack(">IIIII", data[8 + i * 20: 28 + i * 20])
            if cpu == 0x01000007:
                return data[off: off + size]
        sys.exit("no x86_64 slice in " + str(TARGET))
    return data


def main() -> int:
    text = SOURCE.read_text()
    pats = re.findall(r"static const uint8_t (k\w*Find)\[\]\s*=\s*\{(.*?)\};", text, re.S)
    if not pats:
        sys.exit("no patterns found in " + str(SOURCE))
    data = x86_64_slice(TARGET.read_bytes())
    version = subprocess.run(["sw_vers", "-productVersion"], capture_output=True, text=True).stdout.strip()
    build = subprocess.run(["sw_vers", "-buildVersion"], capture_output=True, text=True).stdout.strip()
    print(f"{TARGET}  (macOS {version}, build {build})")
    bad = 0
    for name, body in pats:
        pat = bytes(int(x, 16) for x in re.findall(r"0x([0-9a-fA-F]{2})", body))
        n = data.count(pat)
        ok = n == 1
        bad += not ok
        print(f"  {'ok     ' if ok else 'MISSING' if n == 0 else 'AMBIGUOUS'}  {name:<18} {len(pat):>3} bytes  matches: {n}")
    if bad:
        print(f"\n{bad} of {len(pats)} patterns do not match. This bluetoothd is not the one the patch was written for.")
        print("Do not load BTEventMaskFix; see docs/HOW-IT-WORKS.md for how to port the patches.")
        return 1
    print(f"\nall {len(pats)} patterns match exactly once")
    return 0


if __name__ == "__main__":
    sys.exit(main())
