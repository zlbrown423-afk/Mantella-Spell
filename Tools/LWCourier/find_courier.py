"""Read-only: find, in Skyrim.esm, the vanilla courier quest (WICourier) and a vanilla letter's look.

Usage:  python -I find_courier.py "<Data folder>" "<output.json>"
Writes {"courier_quest": "039F82:Skyrim.esm", "letter": {"edid", "model", "inventory_art", "keywords",
"pickup_sound", "putdown_sound"}}. build_yaml.ps1 points the plugin at that quest (so a wrong form ID can never be
baked in) and gives the Sealed Letter that look. Fails if WICourier is not found.
"""
import json
import re
import struct
import sys
import zlib
from pathlib import Path

LETTER = re.compile(r'letter|note', re.I)


def subs(data):
    i, big, out = 0, None, []
    while i + 6 <= len(data):
        t = data[i:i + 4].decode('ascii', 'replace')
        size = struct.unpack_from('<H', data, i + 4)[0]
        i += 6
        if t == 'XXXX':
            big = struct.unpack_from('<I', data, i)[0]
            i += size
            continue
        if big is not None:
            size, big = big, None
        out.append((t, data[i:i + size]))
        i += size
    return out


def fkey(raw):
    fid = struct.unpack_from('<I', raw, 0)[0] if len(raw) >= 4 else 0
    if not fid or fid >> 24 != 0:
        return None
    return f'{fid & 0xFFFFFF:06X}:Skyrim.esm'


def walk(d, start, end, cb):
    i = start
    while i < end:
        if d[i:i + 4] == b'GRUP':
            size = struct.unpack_from('<I', d, i + 4)[0]
            walk(d, i + 24, i + size, cb)
            i += size
            continue
        rtype = d[i:i + 4].decode('ascii', 'replace')
        dsize, flags, fid = struct.unpack_from('<III', d, i + 4)
        cb(rtype, fid, flags, d, i + 24, dsize)
        i += 24 + dsize


def main(data_dir, out_path):
    d = (Path(data_dir) / 'Skyrim.esm').read_bytes()
    found = {'courier_quest': None}
    letters = []

    def cb(rtype, fid, flags, d, off, size):
        if rtype not in ('QUST', 'BOOK') or fid >> 24 != 0:
            return
        raw = d[off:off + size]
        if flags & 0x40000:
            raw = zlib.decompress(raw[4:])
        g = {}
        for t, v in subs(raw):
            g.setdefault(t, v)
        edid = g.get('EDID', b'').rstrip(b'\0').decode('cp1252', 'replace')
        if rtype == 'QUST' and edid == 'WICourier':
            found['courier_quest'] = f'{fid & 0xFFFFFF:06X}:Skyrim.esm'
        elif rtype == 'BOOK':
            model = g.get('MODL', b'').rstrip(b'\0').decode('cp1252', 'replace')
            if model and LETTER.search(edid) and 'note' in model.lower():
                kwda = g.get('KWDA', b'')
                letters.append({'edid': edid, 'model': model, 'inventory_art': fkey(g.get('INAM', b'')),
                                'keywords': [k for k in (fkey(kwda[i:i + 4]) for i in range(0, len(kwda) - 3, 4)) if k],
                                'pickup_sound': fkey(g.get('YNAM', b'')), 'putdown_sound': fkey(g.get('ZNAM', b''))})

    walk(d, 0, len(d), cb)
    if not found['courier_quest']:
        raise SystemExit('WICourier not found in Skyrim.esm')
    counts = {}
    for b in letters:
        counts[b['model']] = counts.get(b['model'], 0) + 1
    letter = None
    if counts:
        model = max(counts, key=counts.get)
        same = [b for b in letters if b['model'] == model]
        letter = max(same, key=lambda b: (bool(b['inventory_art']), bool(b['pickup_sound']), len(b['keywords'])))
    result = {'courier_quest': found['courier_quest'], 'letter': letter}
    Path(out_path).write_text(json.dumps(result, indent=1), encoding='utf-8')
    print('courier quest:', found['courier_quest'], '| letter:', json.dumps(letter))


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2])
