"""Static checks for the companion initiative game side (no game, no compiler needed).

1. Block balance (If/EndIf, While/EndWhile, Function/EndFunction, Event/EndEvent) in the three scripts touched.
2. Every key the poll sends is one the server reads (livingworld/initiative/__init__.py and observe.py names,
   copied here), and the reply keys the game reads are the server's.
3. The 16 QueryStat names are in the server's order.
4. No variable named like a Papyrus keyword (state, self, parent ...) in the new functions, and no local declared
   twice in one function.

Usage: python Tools/LWInitiative/tests/check_scripts.py   (exit code 1 on any failure)
"""
from __future__ import annotations

import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "..", "..", "..", "Scripts", "Source")
errors: list[str] = []

POLL_KEYS = {"mantella_lw_init_world_id", "mantella_lw_init_game_days", "mantella_lw_init_real_time",
             "mantella_lw_init_location", "mantella_lw_init_location_prev", "mantella_lw_init_location_ago",
             "mantella_lw_init_interior", "mantella_lw_init_weather", "mantella_lw_init_loaded_ago",
             "mantella_lw_init_state", "mantella_lw_init_stats", "mantella_lw_init_companions",
             "mantella_lw_init_people", "mantella_lw_init_watchers", "mantella_lw_init_dist", "mantella_lw_init_los",
             "mantella_lw_init_busy", "mantella_lw_init_seen_by", "mantella_lw_init_hostile", "mantella_lw_init_dead"}
REPLY_KEYS = {"mantella_lw_init_speak", "mantella_lw_init_speaker", "mantella_lw_init_approach",
              "mantella_lw_init_poll_after", "mantella_lw_init_notice"}
STATES = {"in_combat", "sneaking", "weapon_drawn", "swimming", "mounted", "menu", "quiet"}
STATS = ["Chests Looted", "Items Stolen", "Pockets Picked", "Locks Picked", "People Killed", "Animals Killed",
         "Creatures Killed", "Undead Killed", "Daedra Killed", "Quests Completed", "Misc Objectives Completed",
         "Dungeons Cleared", "Locations Discovered", "Murders", "Assaults", "Trespasses"]
KEYWORDS = {"state", "self", "parent", "event", "function", "property", "auto", "native", "global", "new", "none"}


def read(name: str) -> str:
    with open(os.path.join(SRC, name), encoding="utf-8", errors="replace") as f:
        return f.read()


def balance(name: str, text: str) -> None:
    stack: list[tuple[str, int]] = []
    pairs = {"endif": "if", "endwhile": "while", "endfunction": "function", "endevent": "event"}
    for n, raw in enumerate(text.splitlines(), 1):
        line = re.sub(r'"[^"]*"', '""', raw).split(";")[0].strip().lower()
        tok = re.split(r"[\s(]+", line)
        if not tok or not tok[0]:
            continue
        head = tok[0]
        if head in ("if", "while"):
            stack.append((head, n))
        elif head in ("function", "event") or (len(tok) > 1 and tok[1] in ("function", "event")
                                               and head not in ("endfunction", "endevent")):
            stack.append((head if head in ("function", "event") else tok[1], n))
        elif head in pairs:
            if not stack or stack[-1][0] != pairs[head]:
                errors.append(f"{name}:{n}: {head} without its {pairs[head]}")
                return
            stack.pop()
    if stack:
        errors.append(f"{name}: unclosed {stack[-1][0]} from line {stack[-1][1]}")


def function_body(text: str, name: str) -> str:
    m = re.search(rf"^\s*(?:\w+(?:\[\])?\s+)?function\s+{name}\b.*?^\s*endfunction", text, re.S | re.M | re.I)
    if not m:
        errors.append(f"function {name} missing")
        return ""
    return m.group(0)


def locals_ok(fn: str, body: str) -> None:
    seen: set[str] = set()
    for m in re.finditer(r"^\s*(?:int|float|bool|string|actor|form|weather|location)(?:\[\])?\s+(\w+)\s*(?:=|$)",
                         body, re.M | re.I):
        v = m.group(1).lower()
        if v in KEYWORDS:
            errors.append(f"{fn}: local '{v}' is a Papyrus keyword")
        if v in seen:
            errors.append(f"{fn}: local '{v}' declared twice")
        seen.add(v)


def main() -> int:
    conv, listener, repo = read("MantellaConversation.psc"), read("MantellaListenerScript.psc"), read("MantellaRepository.psc")
    for name, text in (("MantellaConversation.psc", conv), ("MantellaListenerScript.psc", listener),
                       ("MantellaRepository.psc", repo)):
        balance(name, text)
    poll = function_body(conv, "LivingWorldInitiativePoll")
    reply = function_body(conv, "LivingWorldInitiativeReply")
    tick = function_body(listener, "LivingWorldInitiativeTick")
    for fn, body in (("LivingWorldInitiativePoll", poll), ("LivingWorldInitiativeReply", reply),
                     ("LivingWorldInitiativeTick", tick)):
        locals_ok(fn, body)
    sent = set(re.findall(r'"(mantella_lw_init_\w+)"', poll))
    if sent - POLL_KEYS:
        errors.append(f"poll sends keys the server does not read: {sorted(sent - POLL_KEYS)}")
    if POLL_KEYS - sent:
        errors.append(f"poll never sends: {sorted(POLL_KEYS - sent)}")
    states = set(re.findall(r'flags\[ns\] = "(\w+)"', poll))
    if states != STATES:
        errors.append(f"player states differ from the server's: {sorted(states ^ STATES)}")
    stats = re.findall(r'_lwInitStats\[(\d+)\] = "([^"]+)"', conv)
    if [s for _, s in sorted(stats, key=lambda x: int(x[0]))] != STATS:
        errors.append("QueryStat names are not in the server's order")
    read_keys = set(re.findall(r'"(mantella_lw_init_\w+)"', reply))
    if read_keys - REPLY_KEYS:
        errors.append(f"reply reads keys the server never sends: {sorted(read_keys - REPLY_KEYS)}")
    if '"mantella_lw_initiative"' not in poll or '"mantella_lw_initiative_reply"' not in conv:
        errors.append("request or reply type missing")
    if '"mantella_lw_remark_unanswered"' not in conv:
        errors.append("the unanswered-remark reply is not handled")
    if '"mantella_lw_initiative_on"' not in conv:
        errors.append("the start reply's switch is not read")
    if "LivingWorldInitiativeTick()" not in listener.split("event OnUpdate()")[-1][:2000]:
        errors.append("the tick is not called from the listener's update")
    if "conversation.IsRunning()" not in tick:
        errors.append("the tick must not poll while a conversation runs")
    if "IsChild()" not in poll or "IsChild()" not in reply:
        errors.append("children must be left out")
    for e in errors:
        print("FAIL:", e)
    print("ok" if not errors else f"{len(errors)} problem(s)")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
