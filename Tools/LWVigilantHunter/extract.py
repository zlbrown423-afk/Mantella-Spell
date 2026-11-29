"""Read-only: pulls the few records needed for LWVigilantHunter out of the game's master files.

    python -I extract.py "<SkyrimVR Data folder>" "<output folder>"

Writes small files to the output folder: the Vigilant Vampire Hunter NPC record (Dawnguard.esm 0x034E6) and
whatever it templates from, the Frostfruit Inn cell with its placed objects, and a list of sandbox packages.
Touches nothing in the Data folder.
"""
import json, struct, sys, zlib
from pathlib import Path


def subrecords(data):
    i, out, big = 0, [], None
    while i + 6 <= len(data):
        t = data[i:i+4]; size = struct.unpack_from('<H', data, i+4)[0]; i += 6
        if t == b'XXXX':
            big = struct.unpack_from('<I', data, i)[0]; i += size; continue
        if big is not None:
            size, big = big, None
        out.append((t, data[i:i+size])); i += size
    return out


def body(rec):
    dsize, flags, fid = struct.unpack_from('<III', rec, 4)
    b = rec[24:24+dsize]
    if flags & 0x40000:
        b = zlib.decompress(b[4:])
    return b


def edid(b):
    for t, v in subrecords(b):
        if t == b'EDID':
            return v.rstrip(b'\0').decode('cp1252', 'replace')
    return ''


def scan(d, on_record, on_grup=None):
    size = struct.unpack_from('<I', d, 4)[0]
    stack = [(24 + size, len(d), ())]
    while stack:
        i, end, path = stack.pop()
        while i < end:
            if d[i:i+4] == b'GRUP':
                gsize = struct.unpack_from('<I', d, i+4)[0]
                label = d[i+8:i+12]; gtype = struct.unpack_from('<i', d, i+12)[0]
                if on_grup is None or on_grup(i, label, gtype, path) is not False:
                    stack.append((i + gsize, end, path))
                    path = path + ((i, label, gtype),)
                    end = i + gsize
                    i += 24
                    continue
                i += gsize
                continue
            dsize, flags, fid = struct.unpack_from('<III', d, i+4)
            on_record(i, d[i:i+4], flags, fid, path)
            i += 24 + dsize
        # path restored from stack on pop


def main(data_dir, out_dir):
    data_dir, out = Path(data_dir), Path(out_dir)
    out.mkdir(parents=True, exist_ok=True)
    info = {}

    # 1. Dawnguard: the NPC and everything its template chain points at (NPC_ or LVLN)
    dg = (data_dir / 'Dawnguard.esm').read_bytes()
    want = {0x020034E6, 0x010034E6}
    recs = {}

    def grab_dg(i, t, flags, fid, path):
        if t in (b'NPC_', b'LVLN', b'OTFT') and (fid & 0xFFFFFF) in {w & 0xFFFFFF for w in want}:
            dsize = struct.unpack_from('<I', dg, i+4)[0]
            recs[fid] = dg[i:i+24+dsize]
    for _ in range(4):
        scan(dg, grab_dg)
        new = set()
        for fid, rec in recs.items():
            for t, v in subrecords(body(rec)):
                if t in (b'TPLT', b'DOFT', b'LVLO') and len(v) >= 4:
                    ref = struct.unpack_from('<I', v, 0 if t != b'LVLO' else 4)[0]
                    new.add(ref)
        if new <= want:
            break
        want |= new
    for fid, rec in recs.items():
        (out / f'dg_{fid:08X}.bin').write_bytes(rec)
    info['dawnguard_records'] = {f'{f:08X}': (rec[:4].decode(), edid(body(rec))) for f, rec in recs.items()}
    dg_masters = [v.rstrip(b'\0').decode() for t, v in subrecords(body(dg[:24 + struct.unpack_from('<I', dg, 4)[0]])) if t == b'MAST']
    info['dawnguard_masters'] = dg_masters

    # 2. Skyrim.esm: Frostfruit Inn cell, its group path and children; sandbox packages; also Update.esm override
    for esm in ('Skyrim.esm', 'Update.esm'):
        d = (data_dir / esm).read_bytes()
        cells, packs = [], []

        def grab(i, t, flags, fid, path, d=d, esm=esm):
            if t == b'CELL':
                dsize = struct.unpack_from('<I', d, i+4)[0]
                rec = d[i:i+24+dsize]
                e = edid(body(rec))
                if 'frostfruit' in e.lower():
                    cells.append((fid, e, i, rec, [(p[1].hex(), p[2]) for p in path]))
            elif t == b'PACK' and esm == 'Skyrim.esm':
                dsize = struct.unpack_from('<I', d, i+4)[0]
                e = edid(body(d[i:i+24+dsize]))
                if 'sandbox' in e.lower():
                    packs.append((f'{fid:08X}', e))
        scan(d, grab)
        for fid, e, i, rec, path in cells:
            (out / f'{esm}_cell_{fid:08X}.bin').write_bytes(rec)
            # children group follows the CELL record directly
            j = i + len(rec)
            if d[j:j+4] == b'GRUP' and struct.unpack_from('<i', d, j+12)[0] == 6:
                gsize = struct.unpack_from('<I', d, j+4)[0]
                (out / f'{esm}_cellchildren_{fid:08X}.bin').write_bytes(d[j:j+gsize])
            info.setdefault('cells', []).append({'esm': esm, 'fid': f'{fid:08X}', 'edid': e, 'path': path})
        if packs:
            info['sandbox_packages'] = packs
    (out / 'info.json').write_text(json.dumps(info, indent=1))
    print(json.dumps({k: v for k, v in info.items() if k != 'sandbox_packages'}, indent=1))
    print('sandbox packages:', len(info.get('sandbox_packages', [])))


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2])
