"""Builds LastWords_Tribunal.esp from the YAML (pwsh + Spriggit) and checks the binary record by record.

Needs `pwsh` and `spriggit` on PATH, or pass --esp (and --sound) for a plugin already built by build.ps1.
Checks what the game will actually read:
* master list is Skyrim.esm only, header version 1.7, no vanilla record overridden;
* record counts: 4 QUST, 8 GLOB, 5 PACK, 1 MGEF, 1 SPEL, 2 DLBR, 7 DIAL, 7 INFO;
* LWT_TribunalQuest: priority 40, not start-game enabled, 6 aliases, Tullius forced to 000198BA with the
  CWSurrenderTemporaryAllies alias faction and 3 packages, Olfrid forced to 0001A687, alias script attached;
* LWT_Words / LWT_Setup start-game enabled, LWT_CustodyQuest not;
* every INFO checks GetIsID (General Tullius) and the tribunal Phase; 5 carry LWT_DeclarationInfo;
* every INFO has its silent voice file under Sound\\Voice\\LastWords_Tribunal.esp\\MaleUniqueTullius, and quest +
  topic editor ids stay short enough (<= 25 characters together) that the file name is never truncated.
Usage: python tests/check_plugin.py [--esp path --sound dir]  (exit 1 on failure)
"""
from __future__ import annotations

import argparse
import os
import struct
import subprocess
import sys
import tempfile
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
PLUGIN = "LastWords_Tribunal.esp"


class Record:
    def __init__(self, rtype, flags, form_id, subs):
        self.rtype, self.flags, self.form_id, self.subs = rtype, flags, form_id, subs

    def first(self, name):
        for t, d in self.subs:
            if t == name:
                return d
        return None

    def all(self, name):
        return [d for t, d in self.subs if t == name]

    @property
    def edid(self):
        d = self.first("EDID")
        return d.rstrip(b"\0").decode("cp1252") if d else ""


def subrecords(data):
    out, i, big = [], 0, None
    while i < len(data):
        t = data[i:i + 4].decode("ascii")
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


def read_plugin(path):
    with open(path, "rb") as fh:
        raw = fh.read()
    records = []

    def walk(buf, start, end):
        i = start
        while i < end:
            t = buf[i:i + 4].decode("ascii")
            size = struct.unpack_from("<I", buf, i + 4)[0]
            if t == "GRUP":
                walk(buf, i + 24, i + size)
                i += size
                continue
            flags, form_id = struct.unpack_from("<II", buf, i + 8)
            data = buf[i + 24:i + 24 + size]
            if flags & 0x40000:
                data = zlib.decompress(data[4:])
            records.append(Record(t, flags, form_id, subrecords(data)))
            i += 24 + size

    walk(raw, 0, len(raw))
    return records


def build(tmp):
    subprocess.run(["pwsh", "-NoProfile", "-File", os.path.join(ROOT, "build_yaml.ps1")], check=True,
                   stdout=subprocess.DEVNULL)
    out = os.path.join(tmp, PLUGIN)
    subprocess.run(["spriggit", "deserialize", "-i", os.path.join(ROOT, "Plugin"), "-o", out], check=True,
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return out


def aliases(rec):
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


def u32(d):
    return struct.unpack_from("<I", d)[0]


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("--esp")
    ap.add_argument("--sound", help="folder that holds Voice\\LastWords_Tribunal.esp (default: .\\Sound)")
    a = ap.parse_args(argv)
    errors = []
    esp = a.esp or build(tempfile.mkdtemp())
    sound = a.sound or os.path.join(ROOT, "Sound")
    recs = read_plugin(esp)
    header, recs = recs[0], recs[1:]

    masters = [d.rstrip(b"\0").decode() for d in header.all("MAST")]
    if [m.lower() for m in masters] != ["skyrim.esm"]:
        errors.append(f"masters should be Skyrim.esm only, got {masters}")
    version = struct.unpack_from("<f", header.first("HEDR"))[0]
    if abs(version - 1.7) > 0.001:
        errors.append(f"header version {version:.2f}, want 1.70 (Skyrim VR)")
    if header.flags & 0x1:
        errors.append("plugin is flagged as a master")
    overrides = [(r.rtype, hex(r.form_id)) for r in recs if r.form_id >> 24 != len(masters)]
    if overrides:
        errors.append(f"plugin overrides vanilla records: {overrides}")

    counts = {}
    for r in recs:
        counts[r.rtype] = counts.get(r.rtype, 0) + 1
    want = {"QUST": 4, "GLOB": 8, "PACK": 5, "MGEF": 1, "SPEL": 1, "DLBR": 2, "DIAL": 7, "INFO": 7}
    if counts != want:
        errors.append(f"record counts {counts} != {want}")

    by_edid = {r.edid: r for r in recs if r.edid}
    quests = {e: r for e, r in by_edid.items() if r.rtype == "QUST"}

    def quest_flags(r):
        return struct.unpack_from("<H", r.first("DNAM"))[0]

    def priority(r):
        return r.first("DNAM")[2]

    t = quests.get("LWT_TribunalQuest")
    if t is None:
        errors.append("LWT_TribunalQuest missing")
    else:
        if quest_flags(t) & 0x1:
            errors.append("LWT_TribunalQuest must not be start-game enabled (the power starts it)")
        if priority(t) != 40:
            errors.append(f"LWT_TribunalQuest priority {priority(t)}, want 40 (below Mantella)")
        blocks = aliases(t)
        names = [dict(b).get("ALID", b"").rstrip(b"\0").decode() for b in blocks]
        if names != ["Tullius", "Olfrid", "HoldingMark", "ExitMark", "TulliusMark", "OlfridMark"]:
            errors.append(f"LWT_TribunalQuest aliases {names}")
        else:
            tul = dict(blocks[0])
            if u32(tul.get("ALFR", b"\0" * 4)) != 0x000198BA:
                errors.append("Tullius alias is not forced to 000198BA")
            if [u32(d) for tt, d in blocks[0] if tt == "ALFC"] != [0x00020F73]:
                errors.append("Tullius alias needs the CWSurrenderTemporaryAllies faction (00020F73)")
            if len([d for tt, d in blocks[0] if tt == "ALPC"]) != 3:
                errors.append("Tullius alias needs 3 packages (hold, stand, leave)")
            if u32(dict(blocks[1]).get("ALFR", b"\0" * 4)) != 0x0001A687:
                errors.append("Olfrid alias is not forced to 0001A687")
            if u32(dict(blocks[2]).get("ALFR", b"\0" * 4)) != 0x000267E4:
                errors.append("HoldingMark alias is not forced to 000267E4")
        vmad = t.first("VMAD") or b""
        for s in (b"LWT_TribunalQuestScript", b"LWT_TulliusAliasScript"):
            if s not in vmad:
                errors.append(f"LWT_TribunalQuest VMAD lacks {s.decode()}")
    for e, start in (("LWT_Words", True), ("LWT_Setup", True), ("LWT_CustodyQuest", False)):
        q = quests.get(e)
        if q is None:
            errors.append(f"{e} missing")
        elif bool(quest_flags(q) & 0x1) != start:
            errors.append(f"{e}: start-game enabled should be {start}")

    # dialogue: INFO records follow their DIAL inside the topic group, so track the current topic.
    topic, scripted = None, 0
    words = quests.get("LWT_Words")
    voice_dir = os.path.join(sound, "Voice", PLUGIN, "MaleUniqueTullius")
    for r in recs:
        if r.rtype == "DIAL":
            topic = r
            if words is not None and len(words.edid) + len(r.edid) > 25:
                errors.append(f"{r.edid}: quest + topic editor id longer than 25 characters (voice name truncates)")
        elif r.rtype == "INFO":
            funcs = [struct.unpack_from("<H", c, 8)[0] for c in r.all("CTDA")]
            if 72 not in funcs or 629 not in funcs:   # GetIsID, GetVMQuestVariable
                errors.append(f"INFO {r.form_id:08X} conditions {funcs}: needs GetIsID and GetVMQuestVariable")
            if not r.all("NAM1"):
                errors.append(f"INFO {r.form_id:08X} has no response text")
            if b"LWT_DeclarationInfo" in (r.first("VMAD") or b""):
                scripted += 1
            wav = f"LWT_Words_{topic.edid}_{r.form_id & 0xFFFFFF:08X}_1.wav"
            if not os.path.isfile(os.path.join(voice_dir, wav)) and \
                    not os.path.isfile(os.path.join(voice_dir, wav.lower())):
                errors.append(f"missing voice file {wav}")
    if scripted != 5:
        errors.append(f"{scripted} INFOs carry LWT_DeclarationInfo, want 5")

    if errors:
        print("FAILED")
        for e in errors:
            print("  -", e)
        return 1
    print(f"OK: {esp}: {sum(counts.values())} records, masters {masters}, header {version:.2f}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
