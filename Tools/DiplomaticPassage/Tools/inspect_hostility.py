"""Read-only inspector: why do Imperial guards attack Ulfric?

Reads Skyrim.esm (and optionally every active plugin, for overrides) straight from disk, standard library
only, and prints the records that decide Imperial / Stormcloak hostility:

* FACT records whose EditorID matches the civil-war / guard / crime patterns, with every interfaction
  relation (XNAM: target faction + combat reaction) and the faction flags.
* NPC_ records for the named delegates (Ulfric, Galmar, Tullius, Rikke, Elisif ...) and every guard / soldier
  base whose EditorID matches the patterns: factions + ranks, aggression, confidence, assistance,
  template + template flags (so a templated guard's factions are followed to the template).
* RELA (relationship) records that involve any of the named delegates.
* Which later plugins override any of those records (load order from plugins.txt), so an override that
  changes a relation is not missed.

Nothing is written to the game. Usage:
  python inspect_hostility.py --data "D:\\SteamLibrary\\steamapps\\common\\SkyrimVR\\Data"
         [--plugins "C:\\Users\\<you>\\AppData\\Local\\Skyrim VR\\plugins.txt"] [--out report.txt]
"""
from __future__ import annotations

import argparse
import os
import re
import struct
import sys
import zlib
from dataclasses import dataclass, field

REACTIONS = {0: "Neutral", 1: "Enemy", 2: "Ally", 3: "Friend"}
AGGRESSION = {0: "Unaggressive", 1: "Aggressive", 2: "VeryAggressive", 3: "Frenzied"}
CONFIDENCE = {0: "Cowardly", 1: "Cautious", 2: "Average", 3: "Brave", 4: "Foolhardy"}
RELA_RANKS = {0: "Lover", 1: "Ally", 2: "Confidant", 3: "Friend", 4: "Acquaintance",
              5: "Rival", 6: "Foe", 7: "Enemy", 8: "Archnemesis"}
FACT_FLAGS = {0x1: "HiddenFromPC", 0x2: "SpecialCombat", 0x40: "TrackCrime", 0x80: "IgnoreMurder",
              0x100: "IgnoreAssault", 0x200: "IgnoreStealing", 0x400: "IgnoreTrespass",
              0x800: "DoNotReportCrimesAgainstMembers", 0x1000: "CrimeGoldUseDefaults",
              0x2000: "IgnorePickpocket", 0x4000: "Vendor", 0x8000: "CanBeOwner",
              0x10000: "IgnoreWerewolf"}
TEMPLATE_FLAGS = {0x1: "Traits", 0x2: "Stats", 0x4: "Factions", 0x8: "Spells", 0x10: "AIData",
                  0x20: "AIPackages", 0x80: "BaseData", 0x100: "Inventory", 0x200: "Script",
                  0x400: "DefPackList", 0x800: "AttackData", 0x1000: "Keywords"}

# EditorID patterns (case-insensitive) of the records worth printing.
FACTION_PATTERNS = [r"^CW", r"Guard", r"^CrimeFaction", r"MQ302", r"Truce", r"Surrender",
                    r"Stormcloak", r"Imperial", r"Sons", r"Penitus", r"Solitude", r"Haafingar",
                    r"Windhelm", r"Eastmarch", r"Disguise", r"Thalmor", r"PlayerFaction$",
                    r"CurrentFollower", r"PlayerAlly"]
NPC_PATTERNS = [r"^Ulfric", r"^Galmar", r"^GeneralTullius|^Tullius", r"^Rikke", r"^Elisif",
                r"^Falk", r"^Bryling", r"^Erikur", r"Guard.*(Solitude|Haafingar)|(Solitude|Haafingar).*Guard",
                r"^GuardSolitude", r"^CWSoldier", r"^EncCWSoldier", r"^CWBattle", r"^Stormcloak",
                r"^Imperial(Soldier|Guard|Legate|Officer)", r"Penitus", r"^Aldis", r"^Hadvar", r"^Ralof",
                r"^Jordis", r"^Yrsarald", r"^Brunwulf", r"^Jorleif"]
NAMED_NPC_PATTERNS = [r"^Ulfric", r"^Galmar", r"^GeneralTullius|^Tullius", r"^Rikke", r"^Elisif",
                      r"^Aldis", r"^Falk"]


def _compile(patterns):
    return [re.compile(p, re.I) for p in patterns]


@dataclass
class Record:
    plugin: str
    rtype: str
    formid: int          # load-order-independent: (master name, local id)
    origin: str
    local_id: int
    flags: int
    subs: list = field(default_factory=list)   # [(type, bytes)]

    def first(self, t):
        for st, d in self.subs:
            if st == t:
                return d
        return None

    def all(self, t):
        return [d for st, d in self.subs if st == t]

    @property
    def edid(self):
        d = self.first("EDID")
        return d.rstrip(b"\0").decode("cp1252", "replace") if d else ""

    @property
    def key(self):
        return (self.origin.lower(), self.local_id)


def parse_subrecords(data: bytes):
    subs, pos, big = [], 0, None
    n = len(data)
    while pos + 6 <= n:
        t = data[pos:pos + 4].decode("ascii", "replace")
        size = struct.unpack_from("<H", data, pos + 4)[0]
        pos += 6
        if t == "XXXX":
            big = struct.unpack_from("<I", data, pos)[0]
            pos += size
            continue
        if big is not None:
            size, big = big, None
        subs.append((t, data[pos:pos + size]))
        pos += size
    return subs


class Plugin:
    WANT = {b"FACT", b"NPC_", b"RELA", b"LVLN", b"QUST"}

    def __init__(self, path: str):
        self.path = path
        self.name = os.path.basename(path)
        self.masters: list[str] = []
        self.records: list[Record] = []
        self._read()

    def _resolve(self, raw_id: int):
        idx = raw_id >> 24
        local = raw_id & 0xFFFFFF
        if idx < len(self.masters):
            return self.masters[idx], local
        return self.name, local

    def ref(self, raw_id: int):
        return self._resolve(raw_id)

    def _read(self):
        with open(self.path, "rb") as fh:
            buf = fh.read()
        # TES4 header
        if buf[:4] != b"TES4":
            raise ValueError(f"{self.path}: not a TES4 plugin")
        hsize = struct.unpack_from("<I", buf, 4)[0]
        for t, d in parse_subrecords(buf[24:24 + hsize]):
            if t == "MAST":
                self.masters.append(d.rstrip(b"\0").decode("cp1252"))
        self._walk(buf, 24 + hsize, len(buf))

    def _walk(self, buf, pos, end):
        while pos + 24 <= end:
            tag = buf[pos:pos + 4]
            size = struct.unpack_from("<I", buf, pos + 4)[0]
            if tag == b"GRUP":
                label = buf[pos + 8:pos + 12]
                gtype = struct.unpack_from("<I", buf, pos + 12)[0]
                # top groups: only descend into the record types we want (cells/worlds are skipped)
                if gtype != 0 or label in self.WANT:
                    if gtype == 0:
                        self._walk(buf, pos + 24, pos + size)
                pos += size
                continue
            flags = struct.unpack_from("<I", buf, pos + 8)[0]
            raw_id = struct.unpack_from("<I", buf, pos + 12)[0]
            data = buf[pos + 24:pos + 24 + size]
            pos += 24 + size
            if tag not in self.WANT:
                continue
            if flags & 0x00040000:
                data = zlib.decompress(data[4:])
            origin, local = self._resolve(raw_id)
            self.records.append(Record(self.name, tag.decode(), raw_id, origin, local, flags,
                                       parse_subrecords(data)))


def read_load_order(data_dir: str, plugins_txt: str | None):
    order = ["Skyrim.esm", "Update.esm", "Dawnguard.esm", "HearthFires.esm", "Dragonborn.esm",
             "SkyrimVR.esm"]
    if plugins_txt and os.path.exists(plugins_txt):
        with open(plugins_txt, encoding="utf-8", errors="replace") as fh:
            for line in fh:
                line = line.strip()
                if line.startswith("*"):
                    name = line[1:]
                    if name.lower() not in (o.lower() for o in order):
                        order.append(name)
    return [p for p in order if os.path.exists(os.path.join(data_dir, p))]


class World:
    def __init__(self, plugins):
        self.plugins = plugins
        self.winning: dict = {}        # key -> Record (last plugin wins)
        self.history: dict = {}        # key -> [plugin names]
        self.by_edid: dict = {}
        for p in plugins:
            for r in p.records:
                self.winning[r.key] = (p, r)
                self.history.setdefault(r.key, []).append(p.name)
        for key, (p, r) in self.winning.items():
            if r.edid:
                self.by_edid.setdefault(r.edid.lower(), key)

    def name_of(self, plugin, raw_id):
        key = tuple(x.lower() if isinstance(x, str) else x for x in plugin.ref(raw_id))
        hit = self.winning.get(key)
        label = hit[1].edid if hit else "?"
        return f"{label} [{key[0]}:{key[1]:06X}]"


def describe_faction(world, p, r, out):
    data = r.first("DATA")
    flags = struct.unpack_from("<I", data)[0] if data and len(data) >= 4 else 0
    names = [v for k, v in FACT_FLAGS.items() if flags & k]
    out.append(f"FACT {r.edid} [{r.origin}:{r.local_id:06X}] winner={p.name} history={world.history[r.key]}")
    out.append(f"    flags: {', '.join(names) or '-'}")
    for x in r.all("XNAM"):
        if len(x) >= 12:
            fid, mod, react = struct.unpack_from("<IiI", x)
            out.append(f"    relation -> {world.name_of(p, fid)}  {REACTIONS.get(react, react)}  (mod {mod})")
    if r.first("JAIL") or r.first("CRVA"):
        out.append("    (crime faction data present)")


def describe_npc(world, p, r, out):
    acbs = r.first("ACBS")
    aidt = r.first("AIDT")
    tplt = r.first("TPLT")
    tflags = struct.unpack_from("<H", acbs, 18)[0] if acbs and len(acbs) >= 20 else 0
    base_flags = struct.unpack_from("<I", acbs, 0)[0] if acbs else 0
    out.append(f"NPC_ {r.edid} [{r.origin}:{r.local_id:06X}] winner={p.name} history={world.history[r.key]}")
    out.append(f"    essential={bool(base_flags & 0x2)} protected={bool(base_flags & 0x800)} "
               f"unique={bool(base_flags & 0x20)}")
    if aidt and len(aidt) >= 6:
        out.append(f"    aggression={AGGRESSION.get(aidt[0], aidt[0])} confidence={CONFIDENCE.get(aidt[1], aidt[1])}"
                   f" morality={aidt[3]} assistance={aidt[5]}")
    if tplt:
        t = struct.unpack_from("<I", tplt)[0]
        used = [v for k, v in TEMPLATE_FLAGS.items() if tflags & k]
        out.append(f"    template={world.name_of(p, t)} uses: {', '.join(used) or '-'}")
    for s in r.all("SNAM"):
        if len(s) >= 5:
            fid = struct.unpack_from("<I", s)[0]
            rank = struct.unpack_from("<b", s, 4)[0]
            out.append(f"    faction {world.name_of(p, fid)} rank {rank}")


def describe_rela(world, p, r, out):
    d = r.first("DATA")
    if not d or len(d) < 10:
        return
    parent, child = struct.unpack_from("<II", d)
    rank = struct.unpack_from("<H", d, 8)[0]
    out.append(f"RELA {r.edid} [{r.origin}:{r.local_id:06X}] {world.name_of(p, parent)} <-> "
               f"{world.name_of(p, child)} rank={RELA_RANKS.get(rank, rank)} winner={p.name}")


def run(data_dir, plugins_txt, only_master=False):
    order = ["Skyrim.esm"] if only_master else read_load_order(data_dir, plugins_txt)
    plugins = []
    for name in order:
        try:
            plugins.append(Plugin(os.path.join(data_dir, name)))
        except Exception as exc:   # one broken plugin must not hide the rest
            print(f"! skipped {name}: {exc}", file=sys.stderr)
    world = World(plugins)
    fpat, npat, named = _compile(FACTION_PATTERNS), _compile(NPC_PATTERNS), _compile(NAMED_NPC_PATTERNS)
    out = [f"Load order read ({len(plugins)}): " + ", ".join(p.name for p in plugins), ""]

    facts, npcs, relas = [], [], []
    named_keys = set()
    for key, (p, r) in world.winning.items():
        if r.rtype == "FACT" and any(x.search(r.edid) for x in fpat):
            facts.append((p, r))
        elif r.rtype == "NPC_" and any(x.search(r.edid) for x in npat):
            npcs.append((p, r))
            if any(x.search(r.edid) for x in named):
                named_keys.add(key)
    for key, (p, r) in world.winning.items():
        if r.rtype != "RELA":
            continue
        d = r.first("DATA")
        if not d or len(d) < 8:
            continue
        a, b = struct.unpack_from("<II", d)
        ka = tuple(x.lower() if isinstance(x, str) else x for x in p.ref(a))
        kb = tuple(x.lower() if isinstance(x, str) else x for x in p.ref(b))
        if ka in named_keys or kb in named_keys:
            relas.append((p, r))

    out.append(f"=== FACTIONS ({len(facts)}) ===")
    for p, r in sorted(facts, key=lambda t: t[1].edid.lower()):
        describe_faction(world, p, r, out)
    out += ["", f"=== NPCS ({len(npcs)}) ==="]
    for p, r in sorted(npcs, key=lambda t: t[1].edid.lower()):
        describe_npc(world, p, r, out)
    out += ["", f"=== RELATIONSHIPS involving named delegates ({len(relas)}) ==="]
    for p, r in relas:
        describe_rela(world, p, r, out)
    # who lists CWSons*/CWImperial* as an Enemy anywhere (all factions, not just matched ones)
    out += ["", "=== Every faction relation of type Enemy that targets a CW / guard faction ==="]
    for key, (p, r) in world.winning.items():
        if r.rtype != "FACT":
            continue
        for x in r.all("XNAM"):
            if len(x) >= 12:
                fid, _mod, react = struct.unpack_from("<IiI", x)
                tgt = world.name_of(p, fid)
                if react == 1 and re.search(r"CW|Guard|Sons|Imperial", tgt, re.I):
                    out.append(f"    {r.edid} -> {tgt} Enemy  (winner {p.name})")
    return "\n".join(out)


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--data", required=True, help="Skyrim VR Data folder")
    ap.add_argument("--plugins", help="plugins.txt (active load order); omit to read Skyrim.esm etc. only")
    ap.add_argument("--only-master", action="store_true", help="read Skyrim.esm alone")
    ap.add_argument("--out", help="write the report here as well as stdout")
    a = ap.parse_args(argv)
    text = run(a.data, a.plugins, a.only_master)
    if a.out:
        with open(a.out, "w", encoding="utf-8") as fh:
            fh.write(text)
    print(text)


if __name__ == "__main__":
    main()
