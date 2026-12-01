#!/usr/bin/env python3
"""Summarises an Apple PacketLogger trace written by bluetoothd (bluetoothd-hci-latest.pklg).

Turn tracing on (root):
  sudo defaults write /Library/Preferences/com.apple.MobileBluetooth.debug HCITraces -dict StackDebugEnabled -bool true UnlimitedHCIFileSize -bool true
then restart bluetoothd or reboot, reproduce the problem and find the file (it is root-owned):
  sudo find /var/root /Library/Logs /private/var -name "*.pklg"
Turn it off again afterwards (sudo defaults delete /Library/Preferences/com.apple.MobileBluetooth.debug HCITraces).

The trace contains pairing keys and everything typed on a Bluetooth keyboard. Never share it and delete it when done.
This tool prints only counts of LE/vendor commands and the commands that failed, with their parameters (usage: hci-pklg.py FILE).
"""
import struct,sys,collections
d=open(sys.argv[1],'rb').read(); p=0; recs=[]
be = struct.unpack('>I',d[:4])[0] < 0x10000
while p+13<=len(d):
    n=struct.unpack('>I' if be else '<I',d[p:p+4])[0]
    if n<9 or p+4+n>len(d): break
    sec,us=struct.unpack('>II' if be else '<II',d[p+4:p+12]); t=d[p+12]; recs.append((sec+us/1e6,t,d[p+13:p+4+n])); p+=4+n
# commands and their status only; never print ACL data, keys or addresses of key commands
err=collections.Counter(); last={}; cnt=collections.Counter()
for ts,t,b in recs:
    if t==0 and len(b)>=3:
        op=struct.unpack('<H',b[:2])[0]; cnt[op]+=1
        last[op]=b[3:] if (op>>8==0x20 or op>>10==0x3f) else b''
    elif t==1 and len(b)>=2:
        code=b[0]
        if code==0x0e and len(b)>=6: op=struct.unpack('<H',b[3:5])[0]; st=b[5]
        elif code==0x0f and len(b)>=6: op=struct.unpack('<H',b[4:6])[0]; st=b[2]
        else: continue
        if st: err[(op,st,last.get(op,b'').hex(' ')[:140])]+=1
print('records',len(recs),'types',dict(collections.Counter(t for _,t,_ in recs)))
print('LE/vendor commands sent:',{('%04x'%k):v for k,v in sorted(cnt.items()) if k>>8==0x20 or k>>10==0x3f})
print('failed commands (opcode, status, count, params):')
for (op,st,pa),n in err.most_common(25): print('  %04x st=0x%02x x%d  %s'%(op,st,n,pa))
adv=collections.Counter(b[2] for _,t,b in recs if t==1 and len(b)>2 and b[0]==0x3e); print('LE meta subevents:',dict(adv))
