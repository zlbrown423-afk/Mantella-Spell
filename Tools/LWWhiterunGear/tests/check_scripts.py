"""Static checks for LWWhiterunGear (no game, no compiler, no PowerShell needed).

The Papyrus compiler on the play PC (build.ps1) is the real compile; tests/verify_ids.py checks the form IDs
against Skyrim.esm. This checks:
1. Block balance in both scripts; every Give() constant is declared; the hands check uses biped slot 33.
2. The plugin YAML that build_yaml.ps1 writes parses, has unique form IDs, attaches the right scripts,
   fills every Auto property of the quest script, and each spell links to the effect with the same target
   type (Self spell -> Self effect, Target spell -> TargetActor effect), with no hostile/detrimental flags.

Usage: python tests/check_scripts.py   (exit code 1 on any failure)
"""
from __future__ import annotations

import os
import re
import sys

import yaml

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
SRC = os.path.join(ROOT, "Source", "Scripts")
errors: list[str] = []


def read(p: str) -> str:
    with open(p, encoding="utf-8") as f:
        return f.read()


def strip(text: str) -> str:
    text = re.sub(r"\{[^}]*\}", "", text, flags=re.S)
    text = re.sub(r'"(?:[^"\\]|\\.)*"', '""', text)
    return "\n".join(line.split(";", 1)[0] for line in text.splitlines())


def balance(name: str, text: str) -> None:
    for opener, closer in (("if", "endif"), ("function", "endfunction"), ("event", "endevent"), ("while", "endwhile")):
        depth = 0
        for line in strip(text).splitlines():
            w = line.strip().lower().split()
            if not w:
                continue
            if w[0] == opener or (opener == "function" and len(w) > 1 and w[1] == "function" and "native" not in w):
                depth += 1
            elif w[0] == closer:
                depth -= 1
            if depth < 0:
                errors.append(f"{name}: {closer} without {opener}")
                depth = 0
        if depth:
            errors.append(f"{name}: {depth} unclosed {opener}")


quest = read(os.path.join(SRC, "LWWhiterunGear_Quest.psc"))
effect = read(os.path.join(SRC, "LWWhiterunGear_Effect.psc"))
balance("Quest", quest)
balance("Effect", effect)
declared = set(re.findall(r"Int Property (\w+) = 0x[0-9A-Fa-f]+ AutoReadOnly", effect))
for used in re.findall(r"Give\(akTarget, (\w+)\)", effect):
    if used not in declared:
        errors.append(f"Effect: Give uses undeclared {used}")
for need in ("CuirassID", "HelmetID", "BootsID", "ShieldID", "MaceID"):
    if f"Give(akTarget, {need})" not in effect:
        errors.append(f"Effect: never gives {need}")
if "HandsSlot = 0x00000008" not in effect:
    errors.append("Effect: hands slot must be 0x00000008 (biped 33)")
if not re.search(r"Give\(akTarget, MaceID\)[\s\S]*Give\(akTarget, ShieldID\)", effect):
    errors.append("Effect: mace must be equipped before the shield")

ps1 = read(os.path.join(ROOT, "build_yaml.ps1"))
vars_ = dict(re.findall(r'^\$(\w+)\s*=\s*"([0-9A-F]{6}):\$M"', ps1, flags=re.M))
docs = {}
for rel, body in re.findall(r'Put "([^"]+)" @"\n(.*?)\n"@', ps1, flags=re.S):
    body = body.replace("$M", "LWWhiterunGear.esp")
    for k, v in vars_.items():
        body = body.replace(f"${k}", f"{v}:LWWhiterunGear.esp")
    if rel.endswith(".yaml"):
        try:
            docs[rel] = yaml.safe_load(body)
        except yaml.YAMLError as e:
            errors.append(f"{rel}: YAML error {e}")
keys = [d["FormKey"] for d in docs.values() if "FormKey" in d]
if len(keys) != len(set(keys)) or len(keys) != 5:
    errors.append(f"expected 5 unique form keys, got {keys}")
by_key = {d["FormKey"]: d for d in docs.values() if "FormKey" in d}
mgefs = {k: d for k, d in by_key.items() if "Archetype" in d}
spells = {k: d for k, d in by_key.items() if d.get("Type") == "Spell"}
quests = [d for d in by_key.values() if d.get("EditorID", "").endswith("_Quest")]
for k, m in mgefs.items():
    if m["VirtualMachineAdapter"]["Scripts"][0]["Name"] != "LWWhiterunGear_Effect":
        errors.append(f"{k}: wrong effect script")
    if {"Hostile", "Detrimental"} & set(m.get("Flags", [])):
        errors.append(f"{k}: hostile/detrimental flag")
targets = set()
for k, s in spells.items():
    eff = s["Effects"][0]["BaseEffect"]
    if eff not in mgefs:
        errors.append(f"{k}: effect {eff} missing")
    elif mgefs[eff]["TargetType"] != s["TargetType"]:
        errors.append(f"{k}: spell target {s['TargetType']} != effect {mgefs[eff]['TargetType']}")
    targets.add(s["TargetType"])
if targets != {"Self", "TargetActor"}:
    errors.append(f"spell target types {targets}")
if len(quests) != 1:
    errors.append("expected one quest")
else:
    filled = {p["Name"]: p["Object"] for p in quests[0]["VirtualMachineAdapter"]["Scripts"][0]["Properties"]}
    for prop in re.findall(r"^Spell Property (\w+) Auto", quest, flags=re.M):
        if filled.get(prop) not in spells:
            errors.append(f"quest property {prop} not filled with a spell")
    if "StartGameEnabled" not in quests[0]["Flags"]:
        errors.append("quest not start-game-enabled")

for e in errors:
    print("FAIL:", e)
print("OK" if not errors else f"{len(errors)} failure(s)")
sys.exit(1 if errors else 0)
