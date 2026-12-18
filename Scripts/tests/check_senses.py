"""Static checks for the senses patch (no game, no compiler needed).

1. BuildNearbyActorsContext sends "los", "angle" and "asleep" for each nearby person, the keys the server's sense
   gate reads (MantellaExtension livingworld/perception/senses.py nearby_from_context).
2. LivingWorldWitnesses sends line of sight as "<0|1>;<angle>;<0|1>" (records.py _witness parses it).
3. Only vanilla calls already used elsewhere in these scripts: HasLOS, GetHeadingAngle, GetSleepState, Math.abs.
4. Block balance in the two touched functions.

Usage: python Scripts/tests/check_senses.py   (exit code 1 on any failure)
"""
from __future__ import annotations

import os
import re
import sys

SRC = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Source")
errors: list[str] = []


def read(name: str) -> str:
    with open(os.path.join(SRC, name), encoding="utf-8", errors="replace") as f:
        return f.read()


def function(text: str, name: str) -> str:
    m = re.search(rf"^\s*\S*\s*function\s+{name}\b.*?^\s*endFunction", text, re.I | re.M | re.S)
    if not m:
        errors.append(f"function {name} not found")
        return ""
    return m.group(0)


def balanced(body: str, name: str) -> None:
    lines = [l.split(";", 1)[0] for l in body.splitlines()]
    for opener, closer in (("if", "endif"), ("while", "endwhile")):
        opens = sum(1 for l in lines if re.match(rf"\s*{opener}\b", l, re.I))
        closes = sum(1 for l in lines if re.match(rf"\s*{closer}\b", l, re.I))
        if opens != closes:
            errors.append(f"{name}: {opener} {opens} vs {closer} {closes}")


conv = read("MantellaConversation.psc")
nearby = function(conv, "BuildNearbyActorsContext")
for key in ("los", "angle", "asleep"):
    if f'"{key}"' not in nearby:
        errors.append(f"BuildNearbyActorsContext does not send {key!r}")
for call in ("HasLOS(PlayerRef)", "GetHeadingAngle(PlayerRef)", "GetSleepState() == 3"):
    if call not in nearby:
        errors.append(f"BuildNearbyActorsContext: expected {call}")
balanced(nearby, "BuildNearbyActorsContext")

repo = read("MantellaRepository.psc")
wit = function(repo, "LivingWorldWitnesses")
if not re.search(r'los \+= ";" \+ Math\.abs\(w\.GetHeadingAngle\(center\)\) \+ ";" \+ \(\(w\.GetSleepState\(\) == 3\) as int\)', wit):
    errors.append("LivingWorldWitnesses: line of sight not sent as los;angle;asleep")
if wit.find("los +=") > wit.find('result += "|w="'):
    errors.append("LivingWorldWitnesses: angle added after the witness entry was written")
balanced(wit, "LivingWorldWitnesses")

for call in ("GetHeadingAngle(", "HasLOS(", "Math.abs("):
    if repo.count(call) < 2:
        errors.append(f"{call} is not otherwise used in MantellaRepository.psc: check it compiles")

if errors:
    print("\n".join(errors))
    sys.exit(1)
print("ok")
