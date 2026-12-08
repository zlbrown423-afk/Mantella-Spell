"""Static checks for the LWCourier Papyrus sources and build_yaml.ps1 (no game, no compiler needed).

It does NOT replace the Papyrus compiler; it catches what the compiler can't see or what would only show in game:

1. Block balance (If/EndIf, While/EndWhile, Function/EndFunction, Event/EndEvent) per script.
2. Every Main.<Function>(...) the alias script calls exists in LWCourier_Quest with the same number of arguments.
3. Every SKSE_HTTP function used exists in Mantella's SKSE_HTTP.psc.
4. Every Auto property of LWCourier_Quest (not Hidden) is filled in build_yaml.ps1, and the YAML fills nothing else.
5. The mod events the plugin listens for are the ones MantellaConversation / the book send.
6. The request and reply keys are the server's (``KEYS`` below = livingworld/courier/__init__.py in MantellaExtension).

Usage: python tests/check_scripts.py   (exit code 1 on any failure)
"""
from __future__ import annotations

import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
SRC = os.path.join(ROOT, "Source", "Scripts")
REPO = os.path.dirname(os.path.dirname(ROOT))
SKSE_HTTP = os.path.join(REPO, "Scripts", "Source", "SKSE_HTTP.psc")
CONVERSATION = os.path.join(REPO, "Scripts", "Source", "MantellaConversation.psc")
KEYS = {"mantella_lw_courier", "mantella_lw_courier_reply", "mantella_lw_courier_op", "mantella_lw_courier_world_id",
        "mantella_lw_courier_game_days", "mantella_lw_courier_location", "mantella_lw_courier_ids",
        "mantella_lw_courier_id", "mantella_lw_courier_response", "mantella_lw_courier_stance",
        "mantella_lw_courier_retry", "mantella_lw_courier_senders", "mantella_lw_courier_urgency",
        "mantella_lw_courier_texts", "mantella_lw_courier_needs", "mantella_lw_courier_notice",
        "mantella_lw_courier_popup", "mantella_lw_courier_summons_names", "mantella_lw_courier_summons_forms",
        "mantella_lw_courier_summons_plugins", "mantella_lw_courier_summons_places", "mantella_lw_courier_unread",
        "mantella_lw_courier_on"}
BLOCKS = [("If", "EndIf"), ("While", "EndWhile"), ("Function", "EndFunction"), ("Event", "EndEvent")]


def strip(text: str) -> str:
    text = re.sub(r"\{[^}]*\}", "", text, flags=re.S)
    text = re.sub(r'"(?:[^"\\]|\\.)*"', '""', text)
    return "\n".join(line.split(";", 1)[0] for line in text.splitlines())


def scripts() -> dict[str, str]:
    return {n[:-4]: open(os.path.join(SRC, n), encoding="utf-8").read() for n in sorted(os.listdir(SRC)) if n.endswith(".psc")}


def check() -> list[str]:
    bad = []
    src = scripts()
    for name, text in src.items():
        body = strip(text)
        for open_, close in BLOCKS:
            opens = len(re.findall(rf"^\s*(?:\w+(?:\[\])?\s+)?{open_}\b", body, re.M | re.I)) if open_ in ("Function",) \
                else len(re.findall(rf"^\s*{open_}\b", body, re.M | re.I))
            closes = len(re.findall(rf"^\s*{close}\b", body, re.M | re.I))
            if opens != closes:
                bad.append(f"{name}: {open_} {opens} vs {close} {closes}")
    quest = strip(src["LWCourier_Quest"])
    defs = {m.group(1): len([a for a in m.group(2).split(",") if a.strip()])
            for m in re.finditer(r"^\s*(?:\w+(?:\[\])?\s+)?Function\s+(\w+)\s*\(([^)]*)\)", quest, re.M)}
    for name, text in src.items():
        for m in re.finditer(r"\bMain\.(\w+)\s*\(([^)]*)\)", strip(text)):
            if m.group(1) not in defs:
                bad.append(f"{name}: Main.{m.group(1)} is not defined in LWCourier_Quest")
            elif len([a for a in m.group(2).split(",") if a.strip()]) != defs[m.group(1)]:
                bad.append(f"{name}: Main.{m.group(1)} called with the wrong number of arguments")
    http = open(SKSE_HTTP, encoding="utf-8").read()
    have = set(re.findall(r"function\s+(\w+)\s*\(", http, re.I))
    for name, text in src.items():
        for fn in set(re.findall(r"SKSE_HTTP\.(\w+)\s*\(", text)):
            if fn not in have:
                bad.append(f"{name}: SKSE_HTTP.{fn} does not exist")
    props = set(re.findall(r"^\s*\w+\s+Property\s+(\w+)\s+Auto\s*(?:;.*)?$", src["LWCourier_Quest"], re.M))
    yaml = open(os.path.join(ROOT, "build_yaml.ps1"), encoding="utf-8").read()
    quest_yaml = yaml[yaml.index('Put "Quests\\LWCourier_Quest'):]
    quest_vm = quest_yaml[:quest_yaml.index("  Versioning:")]
    filled = set(re.findall(r"Name: (\w+)\n\s+Object:", quest_vm))
    for p in sorted(props - filled):
        bad.append(f"LWCourier_Quest.{p} is never filled by build_yaml.ps1")
    for p in sorted(filled - props):
        bad.append(f"build_yaml.ps1 fills LWCourier_Quest.{p}, which the script does not declare")
    listened = set(re.findall(r'RegisterForModEvent\("(\w+)"', src["LWCourier_Quest"]))
    sent = set(re.findall(r'ModEvent\.Create\("(\w+)"\)', open(CONVERSATION, encoding="utf-8").read() + src["LWCourier_Book"]))
    for ev in sorted(listened - sent - {"SKSE_HTTP_OnHttpReplyReceived"}):
        bad.append(f"nobody sends the mod event {ev}")
    for name, text in src.items():
        for key in set(re.findall(r'"(mantella_lw_courier\w*)"', text)):
            if key not in KEYS:
                bad.append(f"{name}: key {key} is not one the server uses")
    if "mantella_lw_courier_on" not in open(CONVERSATION, encoding="utf-8").read():
        bad.append("MantellaConversation does not pass mantella_lw_courier_on on")
    return bad


if __name__ == "__main__":
    problems = check()
    for p in problems:
        print("FAIL", p)
    print("ok" if not problems else f"{len(problems)} problem(s)")
    sys.exit(1 if problems else 0)
