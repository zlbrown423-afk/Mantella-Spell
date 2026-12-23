"""Static checks for the Last Words tribunal Papyrus sources and build_yaml.ps1 (runs in CI, no game needed).

1. Block balance (If/EndIf, While/EndWhile, Function/EndFunction, Event/EndEvent) per script.
2. Every Tribunal.<Function>(...) call exists in LWT_TribunalQuestScript with the same number of arguments.
3. Only vanilla Papyrus functions are called (allow-list; no SKSE / PapyrusUtil / Papyrus Extender).
4. Every script attached in build_yaml.ps1 has a source file and every source file is attached.
5. Every Auto property without a default value is filled somewhere in build_yaml.ps1 (else it is None in game).
6. The Phase values used by package / dialogue conditions (::Phase_var) are ones the quest script assigns.

Usage: python tests/check_scripts.py   (exit code 1 on any failure)
"""
from __future__ import annotations

import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
SRC = os.path.join(ROOT, "Source", "Scripts")
YAML_PS1 = os.path.join(ROOT, "build_yaml.ps1")
MAIN = "LWT_TribunalQuestScript"

VANILLA = {
    # Quest / Alias
    "Start", "Stop", "IsRunning", "SetStage", "GetStage", "GetStageDone", "SetObjectiveDisplayed",
    "SetObjectiveCompleted", "ForceRefTo", "Clear", "GetReference", "GetActorRef", "TryToEvaluatePackage",
    # Actor / ObjectReference
    "MoveTo", "MoveToMyEditorLocation", "PlaceAtMe", "SetAngle", "GetAngleZ", "GetDistance", "Is3DLoaded",
    "IsDead", "IsInLocation", "IsInInterior", "EvaluatePackage", "PlayIdle", "Delete", "HasSpell", "AddSpell",
    # Global / Game / Debug / Math / Utility
    "GetValueInt", "SetValueInt", "GetPlayer", "Notification", "sin", "cos",
    "RegisterForSingleUpdate", "UnregisterForUpdate",
}
FORBIDDEN = {"ModEvent", "SendModEvent", "RegisterForModEvent", "GetName", "GetFormID", "StorageUtil",
             "JsonUtil", "PO3_SKSEFunctions", "ActorUtil", "GetNumAliases", "GetNthAlias", "SetEnemy", "SetAlly"}
BLOCKS = [("If", "EndIf"), ("While", "EndWhile"), ("Function", "EndFunction"), ("Event", "EndEvent")]


def strip(text):
    text = re.sub(r"\{[^}]*\}", "", text, flags=re.S)
    text = re.sub(r'"(?:[^"\\]|\\.)*"', '""', text)
    return "\n".join(line.split(";", 1)[0] for line in text.splitlines())


def functions_of(code):
    out = {}
    for m in re.finditer(r"^\s*(?:[\w\[\]]+\s+)?(?:Function|Event)\s+(\w+)\s*\(([^)]*)\)", code, re.M | re.I):
        out[m.group(1).lower()] = len([x for x in m.group(2).split(",") if x.strip()])
    return out


def count_args(text):
    depth, n, cur = 0, 0, ""
    for ch in text:
        depth += ch == "("
        depth -= ch == ")"
        if ch == "," and depth == 0:
            n, cur = n + 1, ""
        else:
            cur += ch
    return n + (1 if cur.strip() else 0)


def main():
    errors = []
    scripts = {}
    for f in sorted(os.listdir(SRC)):
        if f.lower().endswith(".psc"):
            scripts[f[:-4]] = strip(open(os.path.join(SRC, f), encoding="utf-8").read())
    ps1 = open(YAML_PS1, encoding="utf-8").read()
    main_funcs = functions_of(scripts[MAIN])

    for name, code in scripts.items():
        for opener, closer in BLOCKS:
            opens = len(re.findall(rf"^\s*(?:[\w\[\]]+\s+)?{opener}\b", code, re.M | re.I)) if opener == "Function" \
                else len(re.findall(rf"^\s*{opener}\b", code, re.M | re.I))
            closes = len(re.findall(rf"^\s*{closer}\b", code, re.M | re.I))
            if opens != closes:
                errors.append(f"{name}: {opener} x{opens}, {closer} x{closes}")
        own = functions_of(code)
        for m in re.finditer(r"\bTribunal\.(\w+)\s*\(([^()]*(?:\([^()]*\)[^()]*)*)\)", code):
            fn = m.group(1).lower()
            if fn in VANILLA_LOWER:
                continue
            if fn not in main_funcs:
                errors.append(f"{name}: calls Tribunal.{m.group(1)}, not defined in {MAIN}")
            elif main_funcs[fn] != count_args(m.group(2)):
                errors.append(f"{name}: Tribunal.{m.group(1)} gets {count_args(m.group(2))} args, takes {main_funcs[fn]}")
        for call in re.findall(r"(?:\.|^|[^\w.])(\w+)\s*\(", code, re.M):
            low = call.lower()
            if low in ("if", "elseif", "while", "return", "function", "event", "not") or low in own:
                continue
            if call in FORBIDDEN:
                errors.append(f"{name}: calls {call} (SKSE-only or forbidden)")
            elif low not in VANILLA_LOWER and low not in main_funcs and low not in {"max", "abs"}:
                errors.append(f"{name}: calls {call}, not in the vanilla allow-list")

        attached = re.search(rf"Name: {name}\b", ps1)
        if not attached:
            errors.append(f"{name}: not attached to any record in build_yaml.ps1")
        for m in re.finditer(r"^\s*[\w\[\]]+\s+Property\s+(\w+)\s+Auto\s*$", code, re.M | re.I):
            prop = m.group(1)
            if not re.search(rf"(Name: {prop}\b|@\('{prop}')", ps1):
                errors.append(f"{name}: property {prop} is never filled in build_yaml.ps1 (would be None)")

    for m in re.finditer(r"- Name: (LWT_\w+)\s*$", ps1, re.M):
        if m.group(1) not in scripts:
            errors.append(f"build_yaml.ps1 attaches {m.group(1)}, which has no source file")

    assigned = {int(v) for v in re.findall(r"\bPhase\s*=\s*(\d+)", scripts[MAIN])}
    for v in re.findall(r"PhaseCond \$\w+ '\w+' (\d+)", ps1):
        if int(v) not in assigned:
            errors.append(f"build_yaml.ps1 tests Phase {v}, which {MAIN} never assigns")
    for v in re.findall(r"^Info '[^']+' \$\w+ \"[^\"]+\" \$\w+ '(?:[^']|'')*' '\w+' (\d+)", ps1, re.M):
        if int(v) not in assigned:
            errors.append(f"dialogue tests Phase {v}, which {MAIN} never assigns")

    if errors:
        print("FAILED")
        for e in errors:
            print("  -", e)
        return 1
    print(f"OK: {len(scripts)} scripts, {len(main_funcs)} {MAIN} functions, all calls vanilla, all properties filled")
    return 0


VANILLA_LOWER = {v.lower() for v in VANILLA}

if __name__ == "__main__":
    sys.exit(main())
