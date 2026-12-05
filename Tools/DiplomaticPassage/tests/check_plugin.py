"""Builds DiplomaticPassage.esp from the YAML (pwsh + Spriggit) and checks the binary record by record.

Needs `pwsh` and `spriggit` on PATH (on the play PC: run after build.ps1 and pass --esp Build\\DiplomaticPassage.esp).
Checks what the game will actually read:
* master list is Skyrim.esm only; 3 FACT, 4 QUST, 5 MGEF, 5 SPEL, 7 GLOB, 2 FLST, no vanilla record overridden;
* faction relations: delegate<->delegate Ally, delegate<->host Ally, delegate<->zone Ally, zone<->zone
  Ally (as vanilla CWSurrenderTemporaryAllies), host<->host none, host<->zone none;
* DP_ZoneQuest: 40 aliases with DP_ZoneFaction + DP_ProtectedAlias;
* DP_SessionQuest: 60 aliases, the first 20 carry DP_DelegateFaction, the other 40 DP_HostFaction (ALFC),
  and every alias has the DP_ProtectedAlias script in the quest's VMAD;
* DP_ScanQuest: 40 aliases, each with 5 fill conditions (CTDA) and no factions;
* DP_Quest: start game enabled, player alias forced to PlayerRef, DP_PlayerAlias + DP_QuestScript attached.
Usage: python tests/check_plugin.py [--esp path]  (exit 1 on failure)
"""
from __future__ import annotations

import argparse
import os
import shutil
import struct
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, os.path.join(ROOT, "Tools"))
import inspect_hostility as ih  # noqa: E402

ih.Plugin.WANT = {b"FACT", b"QUST", b"MGEF", b"SPEL", b"GLOB", b"FLST", b"NPC_", b"RELA", b"LVLN"}
M = "diplomaticpassage.esp"


def build(tmp):
    subprocess.run(["pwsh", "-NoProfile", "-File", os.path.join(ROOT, "build_yaml.ps1")], check=True,
                   stdout=subprocess.DEVNULL)
    out = os.path.join(tmp, "DiplomaticPassage.esp")
    subprocess.run(["spriggit", "deserialize", "-i", os.path.join(ROOT, "Plugin"), "-o", out], check=True,
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return out


def aliases(rec):
    """Split a QUST record's subrecords into alias blocks (ALST ... ALED)."""
    blocks, cur = [], None
    for t, d in rec.subs:
        if t == "ALST":
            cur = [(t, d)]
        elif cur is not None:
            cur.append((t, d))
            if t == "ALED":
                blocks.append(cur)
                cur = None
    return blocks


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("--esp")
    a = ap.parse_args(argv)
    tmp = tempfile.mkdtemp()
    errors = []
    try:
        esp = a.esp or build(tmp)
        p = ih.Plugin(esp)
        if [m.lower() for m in p.masters] != ["skyrim.esm"]:
            errors.append(f"masters should be Skyrim.esm only, got {p.masters}")
        overrides = [r for r in p.records if r.origin.lower() != M]
        if overrides:
            errors.append(f"plugin overrides vanilla records: {[(r.rtype, hex(r.local_id)) for r in overrides]}")
        by_edid = {r.edid: r for r in p.records}
        counts = {}
        for r in p.records:
            counts[r.rtype] = counts.get(r.rtype, 0) + 1
        want = {"FACT": 3, "QUST": 4, "MGEF": 5, "SPEL": 5, "GLOB": 7, "FLST": 2}
        if counts != want:
            errors.append(f"record counts {counts} != {want}")

        def fid(edid):
            return by_edid[edid].local_id

        def relations(edid):
            rel = {}
            for x in by_edid[edid].all("XNAM"):
                f, _m, react = struct.unpack_from("<IiI", x)
                rel[f & 0xFFFFFF] = ih.REACTIONS[react]
            return rel

        dele, host, zonef = fid("DP_DelegateFaction"), fid("DP_HostFaction"), fid("DP_ZoneFaction")
        if relations("DP_ZoneFaction") != {dele: "Ally", zonef: "Ally"}:
            errors.append(f"DP_ZoneFaction relations wrong: {relations('DP_ZoneFaction')}")
        if relations("DP_DelegateFaction") != {dele: "Ally", host: "Ally", zonef: "Ally"}:
            errors.append(f"DP_DelegateFaction relations wrong: {relations('DP_DelegateFaction')}")
        if relations("DP_HostFaction") != {dele: "Ally"}:
            errors.append(f"DP_HostFaction relations wrong (hosts must not ally each other): "
                          f"{relations('DP_HostFaction')}")

        sess = by_edid["DP_SessionQuest"]
        blocks = aliases(sess)
        if len(blocks) != 60:
            errors.append(f"DP_SessionQuest has {len(blocks)} aliases, want 60")
        for i, b in enumerate(blocks):
            alfc = [struct.unpack_from("<I", d)[0] & 0xFFFFFF for t, d in b if t == "ALFC"]
            want_f = dele if i < 20 else host
            if alfc != [want_f]:
                errors.append(f"session alias {i}: factions {alfc}, want [{want_f:#x}]")
        vmad = sess.first("VMAD") or b""
        if vmad.count(b"DP_ProtectedAlias") != 60:
            errors.append(f"DP_ProtectedAlias attached {vmad.count(b'DP_ProtectedAlias')} times, want 60")

        scan = by_edid["DP_ScanQuest"]
        sblocks = aliases(scan)
        if len(sblocks) != 40:
            errors.append(f"DP_ScanQuest has {len(sblocks)} aliases, want 40")
        for i, b in enumerate(sblocks):
            n = sum(1 for t, _ in b if t == "CTDA")
            if n != 5 or any(t == "ALFC" for t, _ in b):
                errors.append(f"scan alias {i}: {n} conditions (want 5), factions present={any(t == 'ALFC' for t, _ in b)}")

        zq = by_edid["DP_ZoneQuest"]
        zblocks = aliases(zq)
        if len(zblocks) != 40:
            errors.append(f"DP_ZoneQuest has {len(zblocks)} aliases, want 40")
        for i, b in enumerate(zblocks):
            alfc = [struct.unpack_from("<I", d)[0] & 0xFFFFFF for t, d in b if t == "ALFC"]
            if alfc != [zonef]:
                errors.append(f"zone alias {i}: factions {alfc}, want [{zonef:#x}]")
        if (zq.first("VMAD") or b"").count(b"DP_ProtectedAlias") != 40:
            errors.append("DP_ProtectedAlias must be on all 40 zone aliases")
        main_q = by_edid["DP_Quest"]
        dnam = main_q.first("DNAM")
        if not dnam or not (struct.unpack_from("<H", dnam)[0] & 0x1):
            errors.append("DP_Quest is not Start Game Enabled")
        vm = main_q.first("VMAD") or b""
        for s in (b"DP_QuestScript", b"DP_PlayerAlias"):
            if s not in vm:
                errors.append(f"DP_Quest VMAD lacks {s.decode()}")
        pb = aliases(main_q)
        if len(pb) != 1 or not any(t == "ALFR" and struct.unpack_from("<I", d)[0] == 0x14 for t, d in pb[0]):
            errors.append("DP_Quest player alias is not forced to PlayerRef (000014)")
        for e in ("DP_SessionQuest", "DP_ScanQuest", "DP_ZoneQuest"):
            d = by_edid[e].first("DNAM")
            if d and struct.unpack_from("<H", d)[0] & 0x1:
                errors.append(f"{e} must not be Start Game Enabled")
    finally:
        shutil.rmtree(tmp, ignore_errors=True)

    if errors:
        print("FAILED")
        for e in errors:
            print("  -", e)
        return 1
    print("OK: plugin records, alias factions, alias scripts and scan conditions as designed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
