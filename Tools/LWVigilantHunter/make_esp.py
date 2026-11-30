"""Builds LWVigilantHunter.esp: a permanent Vigilant Vampire Hunter who lives in the Frostfruit Inn, Rorikstead.

    python -I make_esp.py <folder with the extracted records> <output .esp> [--template <NPC_ form id>]

Why: the Vigilant the player rescued on day 61 was a road-encounter spawn (runtime reference FF001655 of
Dawnguard.esm 0x034E6, DLC1_WESC_LvlVigilantOfStendarrNoCrimeFemaleEvenToned01). The game deletes those
references once the encounter is over, so she is gone for good. This plugin adds a new, persistent one.

What it writes (masters Skyrim.esm, Update.esm, Dawnguard.esm):
* NPC_ LWVH_VigilantHunter (xx000801): a copy of Dawnguard 0x034E6 with
  - the template pointed at ONE vanilla Vigilant (a female Nord, Female Even Toned, from the same leveled list)
    instead of the leveled list, so her face no longer re-rolls; face and FaceGen come from that vanilla NPC;
  - Unique on, Respawn off; name "Vigilant Vampire Hunter" (same as before, so Mantella keeps the name);
  - her own AI package (a vanilla sandbox around her editor location) instead of the template's packages.
* ACHR LWVH_VigilantHunterRef (xx000802): persistent, placed in RoriksteadFrostfruitInn (Skyrim.esm 0x013870)
  at the cell's heading marker. Mantella sees her as "Vigilant Vampire Hunter - 000802".
Inputs (from extract.py / extract2.py on the play PC): dg_020034E6.bin, rec_*.bin, info.json,
Skyrim.esm_cell_00013870.bin, Skyrim.esm_cellchildren_00013870.bin.
"""
import json, struct, sys, zlib
from pathlib import Path

NAME = b'Vigilant Vampire Hunter'
CELL = 0x00013870
NORD, FEMALE_EVEN = 0x00013746, 0x00013ADD
XMARKER_HEADING, XMARKER = 0x00000034, 0x0000003B
ME = 0x03000000          # this plugin's own records: index 3 after Skyrim, Update, Dawnguard
NPC_ID, REF_ID = ME | 0x801, ME | 0x802
SANDBOX_PREFERENCE = ('DefaultSandboxEditorLocation1024', 'DefaultSandboxEditorLocation768',
                      'DefaultSandboxEditorLocation512', 'DefaultSandboxEditorLocation2048')
TPL_AI_PACKAGES = 0x20
ACBS_FEMALE, ACBS_RESPAWN, ACBS_UNIQUE = 0x01, 0x08, 0x20
REC_PERSISTENT = 0x400
# NPC_ subrecords that come after PKID (xEdit's order), so ours goes in just before the first of them
AFTER_PKID = {b'KSIZ', b'KWDA', b'CNAM', b'FULL', b'SHRT', b'DATA', b'DNAM', b'PNAM', b'HCLF', b'ZNAM', b'GNAM',
              b'NAM5', b'NAM6', b'NAM7', b'NAM8', b'CSCR', b'DOFT', b'SOFT', b'DPLT', b'CRIF', b'FTST', b'QNAM',
              b'NAM9', b'NAMA', b'FTSM', b'TINI'}


def subrecords(data):
    i, out = 0, []
    while i + 6 <= len(data):
        t = data[i:i+4]; size = struct.unpack_from('<H', data, i+4)[0]; i += 6
        if t == b'XXXX':
            raise ValueError('XXXX subrecord not expected here')
        out.append([t, data[i:i+size]]); i += size
    return out


def pack_sub(t, v):
    if len(v) > 0xFFFF:
        raise ValueError('subrecord too large')
    return t + struct.pack('<H', len(v)) + v


def read_rec(path):
    rec = Path(path).read_bytes()
    t = rec[:4]
    dsize, flags, fid = struct.unpack_from('<III', rec, 4)
    body = rec[24:24+dsize]
    if flags & 0x40000:
        body = zlib.decompress(body[4:])
        flags &= ~0x40000
    return t, flags, fid, rec[16:24], body


def record(t, flags, fid, body, tail=b'\0\0\0\0\x2c\0\0\0'):
    return t + struct.pack('<III', len(body), flags, fid) + tail + body


def grup(label, gtype, content):
    return b'GRUP' + struct.pack('<I', 24 + len(content)) + label + struct.pack('<iHHHH', gtype, 0, 0, 0, 0) + content


def sub(subs, t):
    for s in subs:
        if s[0] == t:
            return s[1]
    return None


def pick_template(src, wanted=None):
    """Any NPC_ the leveled list can pick (its own template or not) whose record says female.
    A candidate that itself has a template is fine: Skyrim resolves template chains (the original did too)."""
    cands = []
    for p in sorted(src.glob('rec_*.bin')):
        t, flags, fid, _, body = read_rec(p)
        if t != b'NPC_' or fid == 0x020034E6 or fid == 0x000B3298:
            continue
        s = subrecords(body)
        acbs = sub(s, b'ACBS'); rnam = sub(s, b'RNAM'); vtck = sub(s, b'VTCK')
        edid = (sub(s, b'EDID') or b'').rstrip(b'\0').decode('cp1252')
        tplt = sub(s, b'TPLT')
        if not acbs:
            continue
        a_flags = struct.unpack_from('<I', acbs)[0]
        female = bool(a_flags & ACBS_FEMALE)
        race = struct.unpack('<I', rnam)[0] if rnam else None
        voice = struct.unpack('<I', vtck)[0] if vtck else None
        level = struct.unpack_from('<H', acbs, 8)[0]
        tpl = struct.unpack('<I', tplt)[0] if tplt else None
        tflags = struct.unpack_from('<H', acbs, 18)[0] if len(acbs) >= 20 else None
        cands.append(dict(fid=fid, edid=edid, female=female, race=race, voice=voice, level=level, tplt=tpl,
                          tflags=tflags, has_face=bool(sub(s, b'PNAM') or sub(s, b'HCLF') or sub(s, b'QNAM')), size=len(body)))
    print('template candidates:')
    for c in cands:
        print('  %08X %-52s female=%s race=%s voice=%s level=%s tplt=%s tflags=%s face=%s'
              % (c['fid'], c['edid'], c['female'], c['race'] and hex(c['race']), c['voice'] and hex(c['voice']),
                 c['level'], c['tplt'] and hex(c['tplt']), c['tflags'] is not None and hex(c['tflags']), c['has_face']))
    if wanted is not None:
        hit = [c for c in cands if c['fid'] == wanted]
        if not hit:
            raise SystemExit(f'--template {wanted:08X} is not one of the candidates')
        return hit[0]
    good = [c for c in cands if c['female'] and c['race'] == NORD and c['has_face']]
    good = good or [c for c in cands if c['female'] and c['race'] == NORD] or [c for c in cands if c['female']]
    if not good:
        raise SystemExit('no female Vigilant template found among the candidates listed above')
    # she fought with a mace and shield: prefer melee, then no further template (a concrete face), then the highest level
    good.sort(key=lambda c: ('melee' not in c['edid'].lower(), c['tplt'] is not None, -c['level']))
    return good[0]


def pick_package(info):
    packs = {e: int(f, 16) for f, e in info.get('sandbox_packages', [])}
    for name in SANDBOX_PREFERENCE:
        if name in packs:
            return packs[name], name
    raise SystemExit('no vanilla DefaultSandboxEditorLocation package found: ' + ', '.join(sorted(packs)[:20]))


def build_npc(src, template_fid, package_fid):
    t, flags, fid, _, body = read_rec(src / 'dg_020034E6.bin')
    assert t == b'NPC_' and fid == 0x020034E6, (t, hex(fid))
    out, done_pkid = [], False
    subs = subrecords(body)
    for s in subs:
        tag, v = s
        if tag == b'EDID':
            v = b'LWVH_VigilantHunter\0'
        elif tag == b'ACBS':
            v = bytearray(v)
            f = struct.unpack_from('<I', v)[0]
            f = (f | ACBS_UNIQUE) & ~ACBS_RESPAWN
            struct.pack_into('<I', v, 0, f)
            tf = struct.unpack_from('<H', v, 18)[0]
            struct.pack_into('<H', v, 18, tf & ~TPL_AI_PACKAGES)
            print(f'  ACBS flags -> 0x{f:08X}, template flags 0x{tf:04X} -> 0x{tf & ~TPL_AI_PACKAGES:04X}')
            v = bytes(v)
        elif tag == b'TPLT':
            print(f'  TPLT 0x{struct.unpack("<I", v)[0]:08X} -> 0x{template_fid:08X}')
            v = struct.pack('<I', template_fid)
        elif tag == b'FULL':
            v = NAME + b'\0'
        elif tag == b'PKID':
            continue   # replaced by ours below
        if not done_pkid and tag in AFTER_PKID:
            out.append(pack_sub(b'PKID', struct.pack('<I', package_fid)))
            done_pkid = True
        out.append(pack_sub(tag, v))
    if not any(s[0] == b'FULL' for s in subs):
        # the Dawnguard record takes its name from its template; give her the same name outright so it never depends on that
        full = pack_sub(b'FULL', NAME + b'\0')
        marks = [i for i, x in enumerate(out) if x[:4] in (b'SHRT', b'DATA', b'DNAM', b'PNAM', b'HCLF', b'ZNAM', b'GNAM')]
        if marks:
            out.insert(marks[0], full)
        else:
            out.append(full)
        print('  FULL added: Vigilant Vampire Hunter')
    if not done_pkid:
        out.append(pack_sub(b'PKID', struct.pack('<I', package_fid)))
    return record(b'NPC_', 0, NPC_ID, b''.join(out))


def pick_spot(children):
    """Position + rotation of the cell's heading marker (else any marker, else the first placed ref)."""
    best = {}
    i = 24
    def walk(d, i, end):
        while i < end:
            if d[i:i+4] == b'GRUP':
                size = struct.unpack_from('<I', d, i+4)[0]
                walk(d, i + 24, i + size)
                i += size; continue
            dsize, flags, fid = struct.unpack_from('<III', d, i+4)
            body = d[i+24:i+24+dsize]
            if flags & 0x40000:
                body = zlib.decompress(body[4:])
            if d[i:i+4] in (b'REFR', b'ACHR'):
                s = subrecords(body)
                name, data = sub(s, b'NAME'), sub(s, b'DATA')
                if name and data and len(data) == 24:
                    base = struct.unpack('<I', name)[0]
                    key = {XMARKER_HEADING: 0, XMARKER: 1}.get(base, 2)
                    best.setdefault(key, (fid, base, struct.unpack('<6f', data)))
            i += 24 + dsize
    walk(children, 24, len(children))
    if not best:
        raise SystemExit('no placed reference in the Frostfruit Inn cell')
    k = min(best)
    fid, base, (x, y, z, rx, ry, rz) = best[k]
    print(f'  spot: ref {fid:08X} (base {base:08X}) at {x:.0f},{y:.0f},{z:.0f}')
    return (x, y, z + 5.0, 0.0, 0.0, rz)


def main(src, out_path, wanted=None):
    src = Path(src)
    info = json.loads((src / 'info.json').read_text())
    pick = pick_template(src, wanted)
    tfid, tedid = pick['fid'], pick['edid']
    print(f'face template: {tfid:08X} {tedid} (own template {pick["tplt"] and hex(pick["tplt"])})')
    pfid, pname = pick_package(info)
    print(f'package: {pfid:08X} {pname}')
    npc = build_npc(src, tfid, pfid)
    ct, cflags, cfid, _, cbody = read_rec(src / f'Skyrim.esm_cell_{CELL:08X}.bin')
    assert ct == b'CELL' and cfid == CELL
    children = (src / f'Skyrim.esm_cellchildren_{CELL:08X}.bin').read_bytes()
    spot = pick_spot(children)
    achr_body = (pack_sub(b'EDID', b'LWVH_VigilantHunterRef\0') + pack_sub(b'NAME', struct.pack('<I', NPC_ID))
                 + pack_sub(b'DATA', struct.pack('<6f', *spot)))
    achr = record(b'ACHR', REC_PERSISTENT, REF_ID, achr_body)
    cell = record(b'CELL', cflags, CELL, cbody)
    label = struct.pack('<I', CELL)
    block = struct.unpack('<i', bytes.fromhex([p for p in info['cells'][0]['path'] if p[1] == 2][0][0]))[0]
    subblock = struct.unpack('<i', bytes.fromhex([p for p in info['cells'][0]['path'] if p[1] == 3][0][0]))[0]
    cell_grup = grup(b'CELL', 0, grup(struct.pack('<i', block), 2, grup(struct.pack('<i', subblock), 3,
                     cell + grup(label, 6, grup(label, 8, achr)))))
    npc_grup = grup(b'NPC_', 0, npc)
    hedr = struct.pack('<fII', 1.7, 3, 0x803)   # NPC_, CELL override, ACHR
    head = (pack_sub(b'HEDR', hedr)
            + pack_sub(b'CNAM', b'Living World\0')
            + pack_sub(b'SNAM', b'The Vigilant Vampire Hunter, first Plains Warden of Rorikstead, lives in the Frostfruit Inn.\0'))
    for m in (b'Skyrim.esm', b'Update.esm', b'Dawnguard.esm'):
        head += pack_sub(b'MAST', m + b'\0') + pack_sub(b'DATA', b'\0' * 8)
    head += pack_sub(b'INTV', struct.pack('<I', 1))
    tes4 = b'TES4' + struct.pack('<IIIIHH', len(head), 0, 0, 0, 44, 0) + head
    data = tes4 + npc_grup + cell_grup
    Path(out_path).write_bytes(data)
    print('wrote', out_path, len(data), 'bytes')


if __name__ == '__main__':
    args = sys.argv[1:]
    wanted = None
    if '--template' in args:
        k = args.index('--template'); wanted = int(args[k+1], 16); del args[k:k+2]
    main(args[0], args[1], wanted)
