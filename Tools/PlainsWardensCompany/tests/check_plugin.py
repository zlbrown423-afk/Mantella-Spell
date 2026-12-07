"""Static checks for PlainsWardensCompany: Papyrus sources against the generated plugin YAML.

Runs anywhere with Python 3 + PyYAML (no game, no compiler). It does NOT replace the Papyrus compiler (build.ps1
on the play PC); it catches what the compiler cannot see or what would only show up in game:

1. Block balance (If/EndIf, While/EndWhile, Function/EndFunction, Event/EndEvent) per script.
2. Every Main.<Function>(...) call made by the alias / effect scripts exists in LWFT_Quest with the same arity.
3. Every property the YAML fills exists in that script, and every Auto (non-ReadOnly) property is filled.
4. Each menu the quest shows has as many buttons in the YAML as the script expects, and its %.0f placeholders
   match the arguments passed to Show().
5. The ten soldier records match the server roster (MantellaExtension livingworld/company/data/company.json,
   if that checkout sits next to this one): same form IDs, names, Legion first.
6. Every stage the script sets and every objective it shows exists in the quest YAML.

7. With --roundtrip (on the PC, after build.ps1): no key we wrote was dropped by Spriggit.

Usage: python tests/check_plugin.py [--roundtrip]   (run build_yaml.ps1 first; exit code 1 on any failure)
"""
from __future__ import annotations

import glob
import json
import os
import re
import sys

import yaml

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
SRC = os.path.join(ROOT, "Source", "Scripts")
PLUGIN = os.path.join(ROOT, "Plugin")
COMPANY_JSON = os.environ.get("LWFT_COMPANY_JSON") or os.path.join(ROOT, "..", "..", "..", "mantellaextension", "livingworld", "company", "data", "company.json")

errors: list[str] = []


def fail(msg: str) -> None:
    errors.append(msg)


def strip(text: str) -> str:
    text = re.sub(r"\{[^}]*\}", "", text, flags=re.S)
    text = re.sub(r'"(?:[^"\\]|\\.)*"', '""', text)
    return "\n".join(line.split(";", 1)[0] for line in text.splitlines())


scripts = {os.path.splitext(n)[0]: open(os.path.join(SRC, n), encoding="utf-8").read() for n in os.listdir(SRC) if n.endswith(".psc")}
code = {k: strip(v) for k, v in scripts.items()}
records = {}
for f in glob.glob(os.path.join(PLUGIN, "**", "*.yaml"), recursive=True):
    doc = yaml.safe_load(open(f, encoding="utf-8"))
    if isinstance(doc, dict) and "FormKey" in doc:
        records[doc["EditorID"]] = doc
if not records:
    print("no plugin YAML: run build_yaml.ps1 first")
    sys.exit(1)

# 1. blocks
for name, text in code.items():
    for open_kw, close_kw in [("If", "EndIf"), ("While", "EndWhile"), ("Function", "EndFunction"), ("Event", "EndEvent")]:
        opens = len(re.findall(rf"^\s*{open_kw}\b", text, flags=re.M | re.I))
        if open_kw == "Function":   # "Int Function X()" etc.
            opens = len(re.findall(r"^\s*(?:\w+(?:\[\])?\s+)?Function\b", text, flags=re.M | re.I))
        closes = len(re.findall(rf"^\s*{close_kw}\b", text, flags=re.M | re.I))
        if opens != closes:
            fail(f"{name}: {opens} {open_kw} vs {closes} {close_kw}")

# 2. Main.X(...) calls
quest = code["LWFT_Quest"]
defs = {}
for m in re.finditer(r"^\s*(?:\w+(?:\[\])?\s+)?Function\s+(\w+)\s*\(([^)]*)\)", quest, flags=re.M):
    args = [a for a in m.group(2).split(",") if a.strip()]
    defs[m.group(1).lower()] = (len([a for a in args if "=" not in a]), len(args))
for name, text in code.items():
    for m in re.finditer(r"\bMain\.(\w+)\(([^()]*(?:\([^()]*\))?[^()]*)\)", text):
        fn = m.group(1).lower()
        n = len([a for a in m.group(2).split(",") if a.strip()])
        if fn not in defs:
            fail(f"{name}: Main.{m.group(1)} is not a function of LWFT_Quest")
        elif not defs[fn][0] <= n <= defs[fn][1]:
            fail(f"{name}: Main.{m.group(1)} called with {n} arguments")

# 3. properties
def script_props(text: str) -> set[str]:
    return {m.group(1) for m in re.finditer(r"^\s*\w+(?:\[\])?\s+Property\s+(\w+)\s+Auto\s*$", text, flags=re.M | re.I)}

filled: dict[str, set[str]] = {}
def collect(vm: dict) -> None:
    for s in vm.get("Scripts", []) or []:
        filled.setdefault(s["Name"], set()).update(p["Name"] for p in s.get("Properties", []) or [])
    for a in vm.get("Aliases", []) or []:
        for s in a.get("Scripts", []) or []:
            filled.setdefault(s["Name"], set()).update(p["Name"] for p in s.get("Properties", []) or [])
for doc in records.values():
    if "VirtualMachineAdapter" in doc:
        collect(doc["VirtualMachineAdapter"])
for name, text in code.items():
    want = script_props(text)
    got = filled.get(name)
    if got is None:
        fail(f"{name}: no record in the plugin carries this script")
        continue
    for p in want - got:
        fail(f"{name}: property {p} is never filled by the YAML (None in game)")
    for p in got - want:
        fail(f"{name}: the YAML fills {p}, which the script does not declare")

# 4. menus
menu_props = {"QuoteMenu": "LWFT_QuoteMenu", "BusinessMenu": "LWFT_BusinessMenu", "SoldierMenu": "LWFT_SoldierMenu",
              "PayMenu": "LWFT_PayMenu", "RingMenu": "LWFT_RingMenu"}
expect_buttons = {"LWFT_QuoteMenu": 4, "LWFT_BusinessMenu": 6, "LWFT_SoldierMenu": 4, "LWFT_PayMenu": 2, "LWFT_RingMenu": 3}
for prop, edid in menu_props.items():
    rec = records.get(edid)
    if rec is None:
        fail(f"menu {edid} missing")
        continue
    if len(rec.get("MenuButtons", [])) != expect_buttons[edid]:
        fail(f"{edid}: {len(rec.get('MenuButtons', []))} buttons, script expects {expect_buttons[edid]}")
    holes = rec["Description"]["Value"].count("%.0f")
    for m in re.finditer(rf"\b{prop}\.Show\(([^)]*)\)", quest):
        n = len([a for a in m.group(1).split(",") if a.strip()])
        if n != holes:
            fail(f"{edid}: text has {holes} placeholders, Show() passes {n}")

# 5. roster
npcs = sorted((d for d in records.values() if "Template" in d), key=lambda d: d["FormKey"])
if len(npcs) != 10:
    fail(f"{len(npcs)} soldier records, not 10")
if os.path.exists(COMPANY_JSON):
    roster = json.load(open(COMPANY_JSON, encoding="utf-8"))
    soldiers = roster["soldiers"] if isinstance(roster.get("soldiers"), list) else list(roster["soldiers"].values())
    by_id = {int(s["base_id"], 16): s for s in soldiers}
    for d in npcs:
        fid = int(d["FormKey"].split(":")[0], 16)
        s = by_id.get(fid)
        if s is None:
            fail(f"{d['EditorID']}: form {fid:#x} is not in company.json")
            continue
        if s["name"] != d["Name"]["Value"]:
            fail(f"{d['EditorID']}: name {d['Name']['Value']!r} vs server {s['name']!r}")
        legion = fid < 0x815
        if (s["origin"] == "legion") != legion:
            fail(f"{d['EditorID']}: script treats {fid:#x} as {'Legion' if legion else 'Stormcloak'}, server says {s['origin']}")
else:
    print(f"(company.json not found at {COMPANY_JSON}; roster check skipped)")
for d in npcs:
    if "Factions" not in d or any("Skyrim.esm" in f["Faction"] for f in d["Factions"]):
        fail(f"{d['EditorID']}: must be in the company faction only (no vanilla crime or civil-war faction)")

# 6. stages and objectives
q = records["LWFT_Quest"]
stages = {s["Index"] for s in q["Stages"]}
objectives = {o["Index"] for o in q["Objectives"]}
for m in re.finditer(r"\bSetStage\((\d+)\)", quest):
    if int(m.group(1)) not in stages:
        fail(f"SetStage({m.group(1)}) but the quest has no such stage")
for m in re.finditer(r"\bSetObjective\w+\((\d+)\)", quest):
    if int(m.group(1)) not in objectives:
        fail(f"objective {m.group(1)} used but not in the quest")
for m in re.finditer(r"objectives\[\d+\]\s*=\s*(\d+)", quest):
    if int(m.group(1)) not in objectives:
        fail(f"objective {m.group(1)} listed in OnStageSet but not in the quest")
for s in stages:
    if s < 100 and s not in objectives:
        fail(f"stage {s} shows objective {s}, which is missing")
if len(q["Aliases"]) != q["NextAliasID"]:
    fail("NextAliasID does not match the alias count")

# Spriggit leaves enum fields at their default (0) out of the YAML it writes back: not a dropped key.
DEFAULTS = {("TargetType", "Self"), ("PreferredSpeed", "Walk")}

# 7. optional: after build.ps1 on the PC, every key we wrote must survive Spriggit's round trip
if "--roundtrip" in sys.argv:
    back = {}
    for f in glob.glob(os.path.join(ROOT, "Build", "roundtrip", "**", "*.yaml"), recursive=True):
        doc = yaml.safe_load(open(f, encoding="utf-8"))
        if isinstance(doc, dict) and "FormKey" in doc:
            back[doc.get("EditorID")] = doc
    if not back:
        fail("no Build/roundtrip YAML (run build.ps1 first)")
    for edid, doc in records.items():
        got = back.get(edid)
        if got is None:
            fail(f"round trip lost record {edid}")
            continue
        for key in doc:
            if key not in got and (key, doc[key]) not in DEFAULTS:
                fail(f"round trip dropped {edid}.{key} (Spriggit ignored it: wrong key name?)")
        conf, conf_back = doc.get("Configuration") or {}, got.get("Configuration") or {}
        for key in conf:
            if key not in conf_back:
                fail(f"round trip dropped {edid}.Configuration.{key}")

if errors:
    print("\n".join("FAIL " + e for e in errors))
    sys.exit(1)
print(f"ok: {len(code)} scripts, {len(records)} records")
