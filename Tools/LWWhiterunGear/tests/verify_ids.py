"""Check the Skyrim.esm form IDs hard-coded in LWWhiterunGear_Effect.psc against the game's own Skyrim.esm.

Read-only. Usage: python -I tests/verify_ids.py "<...>\\Data\\Skyrim.esm"   (exit 1 on a mismatch)

For each constant it checks the record type and editor ID; on a mismatch it prints the record(s) that do
match, so the constant can be corrected. Boots must be the boots the vanilla Whiterun guard outfit uses.
"""
from __future__ import annotations

import os
import re
import struct
import sys
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
PSC = os.path.join(HERE, "..", "Source", "Scripts", "LWWhiterunGear_Effect.psc")

# constant -> (record type, editor ID regex)
WANT = {
    "CuirassID": ("ARMO", r"^ArmorGuardCuirassWhiterun$"),
    "HelmetID": ("ARMO", r"^ArmorGuardHelmetFullWhiterun$"),
    "ShieldID": ("ARMO", r"^ArmorGuardShieldWhiteRun$"),
    "BootsID": ("ARMO", r"boots"),
    "GauntletsID": ("ARMO", r"gauntlets"),
    "MaceID": ("WEAP", r"^ElvenMace$"),
}


def constants() -> dict[str, int]:
    text = open(PSC, encoding="utf-8").read()
    return {m.group(1): int(m.group(2), 16)
            for m in re.finditer(r"Int Property (\w+ID) = 0x([0-9A-Fa-f]+) AutoReadOnly", text)}


def subs(data: bytes):
    i, big, out = 0, None, []
    while i + 6 <= len(data):
        t = data[i:i + 4].decode("ascii", "replace")
        size = struct.unpack_from("<H", data, i + 4)[0]
        i += 6
        if t == "XXXX":
            big = struct.unpack_from("<I", data, i)[0]
            i += size
            continue
        if big is not None:
            size, big = big, None
        out.append((t, data[i:i + size]))
        i += size
    return out


def load(path: str) -> dict[int, tuple[str, list]]:
    d = open(path, "rb").read()
    recs: dict[int, tuple[str, list]] = {}

    def walk(s: int, e: int) -> None:
        i = s
        while i < e:
            if d[i:i + 4] == b"GRUP":
                size = struct.unpack_from("<I", d, i + 4)[0]
                walk(i + 24, i + size)
                i += size
                continue
            rt = d[i:i + 4].decode("ascii", "replace")
            ds, fl, fid = struct.unpack_from("<III", d, i + 4)
            if rt in ("ARMO", "WEAP", "OTFT"):
                body = d[i + 24:i + 24 + ds]
                if fl & 0x40000:
                    body = zlib.decompress(body[4:])
                recs[fid & 0xFFFFFF] = (rt, subs(body))
            i += 24 + ds

    walk(0, len(d))
    return recs


def edid(sb) -> str:
    return next((v.rstrip(b"\0").decode("cp1252", "replace") for t, v in sb if t == "EDID"), "")


def outfit_items(recs, name: str) -> list[int]:
    for _fid, (rt, sb) in recs.items():
        if rt == "OTFT" and edid(sb) == name:
            for t, v in sb:
                if t == "INAM":
                    return [x & 0xFFFFFF for x in struct.unpack(f"<{len(v) // 4}I", v)]
    return []


def main(esm: str) -> int:
    recs = load(esm)
    ids = constants()
    bad = 0
    for name, (rt, pat) in WANT.items():
        fid = ids.get(name)
        got = recs.get(fid) if fid is not None else None
        ok = bool(got) and got[0] == rt and re.search(pat, edid(got[1]), re.I)
        if name == "BootsID" and ok:
            ok = fid in outfit_items(recs, "GuardWhiterunOutfitNoHelmetNoShield")
        label = f"{got[0]} {edid(got[1])}" if got else "no such record"
        print(f"{'OK ' if ok else 'BAD'} {name} 0x{(fid or 0):06X} = {label}")
        if not ok:
            bad += 1
            for f, (t, sb) in sorted(recs.items()):
                if t == rt and re.search(pat, edid(sb), re.I):
                    print(f"      candidate 0x{f:06X} {edid(sb)}")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
