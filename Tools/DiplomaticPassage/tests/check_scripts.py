"""Static checks for the Diplomatic Passage Papyrus sources and the generated plugin YAML.

Runs anywhere with Python 3 (no game, no compiler). It does NOT replace the Papyrus compiler; it catches the
mistakes the compiler can't see or that would only show up in game:

1. Block balance (If/EndIf, While/EndWhile, Function/EndFunction, Event/EndEvent) per script.
2. Every Main.<Function>(...) call made by the effect / alias scripts exists in DP_QuestScript with the same
   number of arguments.
3. Only vanilla Papyrus natives are called (no SKSE / Papyrus Extender / PapyrusUtil functions).
4. Every script property the plugin YAML fills exists in that script, and every Auto property a script
   declares is filled by the YAML (an unfilled property is None in game).
5. Array sizes used with `new` match the alias counts in the YAML (20 delegates, 40 hosts, 40 scan slots).

Usage: python tests/check_scripts.py [--plugin-dir Plugin]   (exit code 1 on any failure)
"""
from __future__ import annotations

import argparse
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
SRC = os.path.join(ROOT, "Source", "Scripts")

# Vanilla (non-SKSE) Papyrus functions this mod is allowed to call on game objects.
VANILLA_NATIVES = {
    # Quest / Alias
    "GetAlias", "ForceRefTo", "Clear", "GetActorRef", "GetReference", "IsRunning", "Start", "Stop", "IsStopped",
    "GetOwningQuest",
    # Actor / ObjectReference
    "HasSpell", "AddSpell", "IsDead", "IsInFaction", "GetFactionReaction", "GetRelationshipRank",
    "SetRelationshipRank", "GetActorValue", "GetBaseActorValue", "SetActorValue", "StopCombat", "IsInCombat",
    "GetCombatTarget", "GetDistance", "Is3DLoaded", "GetActorBase", "IsUnique", "GetFactionRank",
    "HasForm", "AddForm", "RemoveAddedForm", "GetSize", "GetAt",
    # Form / Global / Debug / Utility / Game / arrays
    "GetValue", "Notification", "Trace", "Wait", "GetCurrentGameTime", "GetPlayer", "Find",
    "RegisterForSingleUpdate", "UnregisterForUpdate",
}
# Functions that exist only with SKSE or SKSE plugins: must never appear.
SKSE_ONLY = {"GetName", "GetDisplayName", "SetDisplayName", "GetFormID", "ModEvent", "GetNumAliases",
             "GetNthAlias", "RegisterForModEvent", "SendModEvent", "GetActorsByProcessingLevel",
             "FindAllReferencesOfType", "SetLinkedRef", "StorageUtil", "JsonUtil", "PO3_SKSEFunctions",
             "SetEnemy", "SetAlly", "SetReaction", "RemoveFromFaction", "RemoveFromAllFactions"}
# SetEnemy/SetAlly/RemoveFromFaction ARE vanilla, but this mod must not use them (no global faction changes,
# no faction removal). They are listed here so the check fails if someone adds them.

BLOCKS = [("If", "EndIf"), ("While", "EndWhile"), ("Function", "EndFunction"), ("Event", "EndEvent")]


def strip_comments(text: str) -> str:
    text = re.sub(r"\{[^}]*\}", "", text, flags=re.S)           # doc comments
    text = re.sub(r'"(?:[^"\\]|\\.)*"', '""', text)              # string contents
    return "\n".join(line.split(";", 1)[0] for line in text.splitlines())


def load_scripts():
    out = {}
    for name in sorted(os.listdir(SRC)):
        if name.lower().endswith(".psc"):
            with open(os.path.join(SRC, name), encoding="utf-8") as fh:
                out[name[:-4]] = fh.read()
    return out


def check_blocks(name, code, errors):
    for opener, closer in BLOCKS:
        opens = len(re.findall(rf"^\s*(?:[\w\[\]]+\s+)?{opener}\b", code, re.M | re.I)) if opener in ("Function",) \
            else len(re.findall(rf"^\s*{opener}\b", code, re.M | re.I))
        closes = len(re.findall(rf"^\s*{closer}\b", code, re.M | re.I))
        if opener == "Function":
            # native functions have no EndFunction
            opens -= len(re.findall(r"^\s*(?:[\w\[\]]+\s+)?Function\b.*\bnative\b", code, re.M | re.I))
        if opens != closes:
            errors.append(f"{name}: {opener} x{opens} but {closer} x{closes}")


def functions_of(code):
    funcs = {}
    for m in re.finditer(r"^\s*(?:[\w\[\]]+\s+)?(?:Function|Event)\s+(\w+)\s*\(([^)]*)\)", code, re.M | re.I):
        args = [a for a in m.group(2).split(",") if a.strip()]
        funcs[m.group(1).lower()] = len(args)
    return funcs


def calls_in(code):
    # obj.Method(  -> Method
    return re.findall(r"\.\s*(\w+)\s*\(", code)


def count_args(argtext: str) -> int:
    depth, n, cur = 0, 0, ""
    for ch in argtext:
        if ch == "(":
            depth += 1
        elif ch == ")":
            depth -= 1
        if ch == "," and depth == 0:
            n += 1
            cur = ""
        else:
            cur += ch
    return n + (1 if cur.strip() else 0)


def properties_of(code):
    return {m.group(2).lower(): m.group(1) for m in
            re.finditer(r"^\s*([\w\[\]]+)\s+Property\s+(\w+)\s+Auto\s*$", code, re.M | re.I)}


def yaml_properties(plugin_dir):
    """script name (lower) -> set of property names filled anywhere in the plugin YAML."""
    found: dict[str, set] = {}
    for dirpath, _dirs, files in os.walk(plugin_dir):
        for f in files:
            if not f.endswith(".yaml"):
                continue
            current, expect_prop = None, False
            with open(os.path.join(dirpath, f), encoding="utf-8") as fh:
                for line in fh:
                    m = re.match(r"^\s*- Name: (DP_\w+)\s*$", line)
                    if m:
                        current = m.group(1).lower()
                        found.setdefault(current, set())
                        continue
                    if re.match(r"^\s*- MutagenObjectType: Script\w*Property\s*$", line):
                        expect_prop = True
                        continue
                    m = re.match(r"^\s*Name: (\w+)\s*$", line)
                    if m and current and expect_prop:
                        found[current].add(m.group(1).lower())
                    expect_prop = False
    return found


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("--plugin-dir", default=os.path.join(ROOT, "Plugin"))
    a = ap.parse_args(argv)
    errors: list[str] = []
    scripts = load_scripts()
    stripped = {n: strip_comments(c) for n, c in scripts.items()}
    main_funcs = functions_of(stripped["DP_QuestScript"])

    for name, code in stripped.items():
        check_blocks(name, code, errors)
        own = functions_of(code)
        for m in re.finditer(r"\bMain\.(\w+)\s*\(([^()]*(?:\([^()]*\)[^()]*)*)\)", code):
            fn, argtext = m.group(1).lower(), m.group(2)
            if fn not in main_funcs:
                errors.append(f"{name}: calls Main.{m.group(1)} which DP_QuestScript does not define")
            elif main_funcs[fn] != count_args(argtext):
                errors.append(f"{name}: Main.{m.group(1)} called with {count_args(argtext)} args, "
                              f"defined with {main_funcs[fn]}")
        for call in calls_in(code):
            if call in SKSE_ONLY:
                errors.append(f"{name}: calls {call} (SKSE-only or forbidden for this mod)")
            elif call not in VANILLA_NATIVES and call.lower() not in main_funcs and call.lower() not in own:
                errors.append(f"{name}: calls {call}, not in the vanilla allow-list")
        for word in SKSE_ONLY:
            if re.search(rf"\b{word}\b", code):
                errors.append(f"{name}: mentions {word}")

    if os.path.isdir(a.plugin_dir):
        filled = yaml_properties(a.plugin_dir)
        for name, code in stripped.items():
            declared = properties_of(code)
            got = filled.get(name.lower())
            if got is None:
                errors.append(f"{name}: not attached to any record in the plugin YAML")
                continue
            for p in got:
                if p not in declared:
                    errors.append(f"{name}: YAML fills property {p} which the script does not declare")
            for p in declared:
                if p not in got:
                    errors.append(f"{name}: property {p} is never filled by the YAML (would be None)")
        quests = os.path.join(a.plugin_dir, "Quests")
        sess = [f for f in os.listdir(quests) if f.startswith("DP_SessionQuest")]
        scan = [f for f in os.listdir(quests) if f.startswith("DP_ScanQuest")]
        if sess:
            text = open(os.path.join(quests, sess[0]), encoding="utf-8").read()
            if len(re.findall(r"Name: Delegate\d\d", text)) != 20 or len(re.findall(r"Name: Host\d\d", text)) != 40:
                errors.append("DP_SessionQuest must have 20 Delegate and 40 Host aliases")
            if text.count("DP_ProtectedAlias") != 60:
                errors.append("every DP_SessionQuest alias needs DP_ProtectedAlias")
        zone = [f for f in os.listdir(quests) if f.startswith("DP_ZoneQuest")]
        if zone:
            text = open(os.path.join(quests, zone[0]), encoding="utf-8").read()
            if len(re.findall(r"Name: Zone\d\d", text)) != 40 or text.count("DP_ProtectedAlias") != 40:
                errors.append("DP_ZoneQuest must have 40 Zone aliases, each with DP_ProtectedAlias")
        else:
            errors.append("DP_ZoneQuest missing")
        if scan:
            text = open(os.path.join(quests, scan[0]), encoding="utf-8").read()
            if len(re.findall(r"Name: Scan\d\d", text)) != 40:
                errors.append("DP_ScanQuest must have 40 aliases")
    else:
        print(f"(plugin YAML not generated at {a.plugin_dir}; property checks skipped)")

    q = stripped["DP_QuestScript"]
    for arr, size in (("Roster", 20), ("Delegates", 20), ("Hosts", 40), ("Zone", 40), ("AggActor", 128), ("RelA", 128)):
        m = re.search(rf"{arr}\s*=\s*new\s+\w+\[(\d+)\]", q)
        if not m or int(m.group(1)) != size:
            errors.append(f"DP_QuestScript: {arr} must be created with size {size}")

    if errors:
        print("FAILED")
        for e in errors:
            print("  -", e)
        return 1
    print(f"OK: {len(scripts)} scripts, {len(main_funcs)} DP_QuestScript functions, all calls vanilla")
    return 0


if __name__ == "__main__":
    sys.exit(main())
