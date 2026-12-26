#!/usr/bin/env python3
"""Schreibt in eine lokale Signatur ein erfundenes Team: team.py <Programm>. Nur für den Simulator.

iOS sucht die App hinter den Knöpfen vom Wecker über ihr Team. Ohne Zertifikat hat die Signatur keins, dann reagieren sie im Simulator nicht.
Als Team dient das Ende der Kennung (de.nicnocc.ascend → ascend), so bleibt alles gleich lang. Die Prüfsummen vom Programm ändern sich dadurch nicht."""
import struct, sys

path = sys.argv[1]
d = bytearray(open(path, 'rb').read())

def be(o): return struct.unpack_from('>I', d, o)[0]

def slices():
    m = be(0)
    if m in (0xcafebabe, 0xcafebabf):
        for i in range(be(4)):
            yield be(8 + i * 20 + 8) if m == 0xcafebabe else struct.unpack_from('>Q', d, 8 + i * 32 + 8)[0]
    else:
        yield 0

done = 0
for base in slices():
    if struct.unpack_from('<I', d, base)[0] != 0xfeedfacf: continue
    n, at = struct.unpack_from('<I', d, base + 16)[0], base + 32
    for _ in range(n):
        cmd, size = struct.unpack_from('<II', d, at)
        if cmd == 0x1d:
            sig = base + struct.unpack_from('<I', d, at + 8)[0]
            if be(sig) != 0xfade0cc0: continue
            for k in range(be(sig + 8)):
                cd = sig + be(sig + 12 + k * 8 + 4)
                if be(cd) != 0xfade0c02: continue
                version, ident, team = be(cd + 8), be(cd + 20), be(cd + 48)
                name = bytes(d[cd + ident:d.index(0, cd + ident)])
                print(path.split('/')[-1], hex(version), name.decode(), 'Team bisher', team)
                if version < 0x20200 or team: continue
                struct.pack_into('>I', d, cd + 48, ident + name.rindex(b'.') + 1)
                done += 1
        at += size
open(path, 'wb').write(d)
print('Team eingetragen:', done)
sys.exit(0 if done else 1)
