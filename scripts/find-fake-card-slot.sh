#!/bin/bash
# Lists PCI devices that are good candidates for being presented to macOS as a Broadcom Wi-Fi card (only needed so that
# OpenCore Legacy Patcher offers its "Modern Wireless" patch). A good slot is a device that
#   - has an ACPI node (OpenCore only injects properties into devices that have one),
#   - has no driver attached (no children in the I/O registry) and
#   - is not something you use (GPU, NVMe, Ethernet, audio, USB).
# On the reference machine this was the SMBus controller. Print the PCI path in OpenCore form and pick one yourself.
python3 - <<'PY'
import plistlib, struct, subprocess
raw = subprocess.run(["ioreg", "-arc", "IOPCIDevice", "-d2"], capture_output=True).stdout
tree = plistlib.loads(raw)
seen = set()
def ident(b): return f"{struct.unpack('<I', b[:4])[0]:04x}"
def walk(node):
    if "vendor-id" in node and node.get("IORegistryEntryID") not in seen:
        seen.add(node["IORegistryEntryID"])
        dbg = node.get("pcidebug", "")
        acpi = node.get("acpi-path", "")
        kids = node.get("IORegistryEntryChildren", [])
        cls = struct.unpack("<I", node["class-code"][:4])[0]
        try:
            bus, dev, fn = (int(x) for x in dbg.split("(")[0].split(":"))
        except ValueError:
            bus = dev = fn = -1
        good = bool(acpi) and not kids and bus == 0
        path = f"PciRoot(0x0)/Pci(0x{dev:x},0x{fn:x})" if bus == 0 else "-"
        print(f"{'candidate' if good else '         '}  {path:<28} {ident(node['vendor-id'])}:{ident(node['device-id'])}  "
              f"class {cls:06x}  {node.get('IORegistryEntryName','')}")
    for c in node.get("IORegistryEntryChildren", []):
        walk(c)
for n in tree:
    walk(n)
PY
