"""Static checks for LWRadiantToggle (no game, no compiler, no PowerShell needed).

The Papyrus compiler on the play PC (build.ps1) is still the real compile; this catches what it cannot see:

1. Block balance (If/EndIf, Function/EndFunction, Event/EndEvent) in both plugin scripts, and in the radiant
   section of MantellaRepository.psc.
2. The mod event the power's effect sends is the one MantellaRepository registers, and the handler it names is an
   Event with the four ModEvent parameters.
3. LwToggleRadiant flips Mantella's own radiantEnabled property (the MCM / hotkey switch), never ends a
   conversation the player is in, and only ends one when switching off.
4. The plugin YAML that build_yaml.ps1 writes (here-strings read straight from the .ps1) parses, has unique form
   IDs, attaches the right scripts, fills every Auto property of the quest script, links spell -> effect, and the
   spell is a lesser power in the voice slot.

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
REPO_SRC = os.path.join(ROOT, "..", "..", "Scripts", "Source")

errors: list[str] = []


def fail(msg: str) -> None:
    errors.append(msg)


def read(path: str) -> str:
    with open(path, encoding="utf-8") as f:
        return f.read()


def strip(text: str) -> str:
    """Drop {doc comments}, string contents and ; comments."""
    text = re.sub(r"\{[^}]*\}", "", text, flags=re.S)
    text = re.sub(r'"(?:[^"\\]|\\.)*"', '""', text)
    return "\n".join(line.split(";", 1)[0] for line in text.splitlines())


def balance(name: str, text: str) -> None:
    lines = [l.strip().lower() for l in strip(text).splitlines()]
    pairs = [("if ", "endif"), ("function ", "endfunction"), ("event ", "endevent"), ("while ", "endwhile")]
    for opener, closer in pairs:
        opened = 0
        for l in lines:
            words = l.split()
            if not words:
                continue
            first = words[0]
            if opener.strip() == "function" and "function" in words and first != "endfunction":
                if words.index("function") <= 1 and "native" not in words:
                    opened += 1
                continue
            if first == opener.strip():
                opened += 1
            elif first == closer:
                opened -= 1
                if opened < 0:
                    fail(f"{name}: stray {closer}")
                    opened = 0
        if opened:
            fail(f"{name}: {opened} unclosed {opener.strip()}")


# --- 1. plugin scripts ---------------------------------------------------------------------------------------------
scripts = {os.path.splitext(n)[0]: read(os.path.join(SRC, n)) for n in os.listdir(SRC) if n.endswith(".psc")}
for want in ("LWRadiantToggle_Effect", "LWRadiantToggle_Quest"):
    if want not in scripts:
        fail(f"missing script {want}.psc")
for name, text in scripts.items():
    header = text.lstrip().splitlines()[0]
    if not re.match(rf"(?i)scriptname\s+{name}\s+extends\s+\w+", header):
        fail(f"{name}: Scriptname line does not match the file name: {header!r}")
    balance(name, text)

effect = strip(scripts.get("LWRadiantToggle_Effect", ""))
raw_effect = scripts.get("LWRadiantToggle_Effect", "")
m = re.search(r'SendModEvent\("([^"]+)"', raw_effect)
event_name = m.group(1) if m else None
if not event_name:
    fail("effect script sends no mod event")
if "akCaster != player" not in effect:
    fail("effect script must ignore casters other than the player")

# --- 2. MantellaRepository wiring ----------------------------------------------------------------------------------
repo = read(os.path.join(REPO_SRC, "MantellaRepository.psc"))
reg = re.findall(r'RegisterForModEvent\("([^"]+)",\s*"([^"]+)"\)', repo)
handlers = [h for ev, h in reg if ev == event_name]
if len(handlers) != 1:
    fail(f"MantellaRepository registers {event_name!r} {len(handlers)} times (want 1)")
else:
    h = handlers[0]
    sig = re.search(rf"(?im)^Event\s+{h}\s*\(([^)]*)\)", repo)
    if not sig:
        fail(f"MantellaRepository has no Event {h}")
    elif len([p for p in sig.group(1).split(",") if p.strip()]) != 4:
        fail(f"Event {h} must take the four ModEvent parameters")
    if len(re.findall(rf"(?im)^Event\s+{h}\b", repo)) != 1:
        fail(f"Event {h} defined more than once")

# The registration must sit in a function that runs on every load (LwRegisterArousalAndEyes, called from the
# repository's load path).
reg_fn = re.search(r"(?is)function LwRegisterArousalAndEyes\(\)(.*?)endFunction", repo)
if not reg_fn or event_name not in (reg_fn.group(1) if reg_fn else ""):
    fail("radiant toggle registration is not in LwRegisterArousalAndEyes (the per-load registrations)")

# --- 3. the toggle itself ------------------------------------------------------------------------------------------
sec = re.search(r"(?is)\nfunction LwToggleRadiant\(\)(.*?)\nendFunction", repo)
if not sec:
    fail("MantellaRepository has no function LwToggleRadiant()")
else:
    body = sec.group(1)
    balance("LwToggleRadiant", "function LwToggleRadiant()" + body + "\nendFunction")
    code = strip(body)
    if not re.search(r"radiantEnabled\s*=\s*!\s*radiantEnabled", code):
        fail("LwToggleRadiant must flip radiantEnabled")
    if not re.search(r"(?m)^bool property radiantEnabled auto", repo):
        fail("radiantEnabled is no longer a repository property")
    if "!conv.IsPlayerInConversation()" not in code.replace(" ", "").replace("conv.IsRunning()&&", "") and \
            "!conv.IsPlayerInConversation()" not in body:
        fail("LwToggleRadiant must leave a conversation the player is in alone")
    # EndConversation only after the ON branch returned
    on_ret = code.find("return")
    end_at = code.find("EndConversation")
    if end_at == -1 or on_ret == -1 or end_at < on_ret:
        fail("EndConversation must only run when switching OFF")
    conv = read(os.path.join(REPO_SRC, "MantellaConversation.psc"))
    for fn in ("IsPlayerInConversation", "EndConversation"):
        if not re.search(rf"(?im)^(bool\s+)?Function\s+{fn}\s*\(\s*\)", conv):
            fail(f"MantellaConversation has no {fn}()")

# The MCM toggle and the hotkey must still drive the same property (the power is a third way, not a second switch).
if "repository.radiantEnabled =! repository.radiantEnabled" not in read(os.path.join(REPO_SRC, "MantellaMCM_GeneralSettings.psc")):
    fail("MCM radiant toggle no longer flips repository.radiantEnabled")
if "if repository.radiantEnabled" not in read(os.path.join(REPO_SRC, "MantellaListenerScript.psc")):
    fail("MantellaListenerScript no longer gates radiant starts on repository.radiantEnabled")

# --- 4. plugin YAML from build_yaml.ps1 ----------------------------------------------------------------------------
ps1 = read(os.path.join(ROOT, "build_yaml.ps1"))
variables = dict(re.findall(r"(?m)^\$(\w+)\s*=\s*'([^']*)'", ps1))
variables.update({k: v for k, v in re.findall(r'(?m)^\$(\w+)\s*=\s*"([^"]*)"', ps1)})
for _ in range(3):  # expand nested references ($Quest -> "000800:$M")
    variables = {k: re.sub(r"\$(\w+)", lambda mm: variables.get(mm.group(1), mm.group(0)), v) for k, v in variables.items()}


def expand(s: str) -> str:
    return re.sub(r"\$(\w+)", lambda mm: variables.get(mm.group(1), mm.group(0)), s)


files = {expand(p): expand(body) for p, body in re.findall(r'Put\s+"([^"]+)"\s+@"\n(.*?)\n"@', ps1, flags=re.S)}
files.update({p: expand(body) for p, body in re.findall(r"Put\s+'([^']+)'\s+@\"\n(.*?)\n\"@", ps1, flags=re.S)})
records = {}
for path, body in files.items():
    if "$" in body:
        fail(f"{path}: unexpanded variable left: {re.findall(r'[$][A-Za-z_]+', body)}")
    if path.endswith(".json"):
        continue
    try:
        doc = yaml.safe_load(body)
    except yaml.YAMLError as e:
        fail(f"{path}: YAML does not parse: {e}")
        continue
    if isinstance(doc, dict) and "FormKey" in doc:
        records[doc["EditorID"]] = doc
        fid = doc["FormKey"].split(":")[0]
        if not path.split("\\")[-1].startswith(f"{doc['EditorID']} - {fid}_"):
            fail(f"{path}: file name does not match EditorID/FormKey")

keys = [r["FormKey"] for r in records.values()]
if len(keys) != len(set(keys)):
    fail("duplicate FormKeys in plugin YAML")
for want in ("LWRadiantToggle_Quest", "LWRadiantToggle_Effect", "LWRadiantToggle_Power"):
    if want not in records:
        fail(f"plugin YAML lacks record {want}")

if not errors:
    quest, fx, power = records["LWRadiantToggle_Quest"], records["LWRadiantToggle_Effect"], records["LWRadiantToggle_Power"]
    for rec in (quest, fx):
        for s in rec["VirtualMachineAdapter"]["Scripts"]:
            if s["Name"] not in scripts:
                fail(f"{rec['EditorID']} attaches unknown script {s['Name']}")
    qs = quest["VirtualMachineAdapter"]["Scripts"][0]
    filled = {p["Name"]: p["Object"] for p in qs.get("Properties", [])}
    declared = re.findall(r"(?im)^\s*(\w+)\s+Property\s+(\w+)\s+Auto\s*$", strip(scripts[qs["Name"]]))
    for _type, prop in declared:
        if prop not in filled:
            fail(f"{qs['Name']}.{prop} is never filled in the YAML")
    for prop in filled:
        if prop not in [p for _, p in declared]:
            fail(f"YAML fills {prop}, which {qs['Name']} does not declare")
    if filled.get("RadiantChatter") != power["FormKey"]:
        fail("quest property RadiantChatter does not point at the power")
    if "StartGameEnabled" not in quest.get("Flags", []):
        fail("quest must be StartGameEnabled so the power is given on load")
    if power["Effects"][0]["BaseEffect"] != fx["FormKey"]:
        fail("power's effect is not LWRadiantToggle_Effect")
    if power.get("Type") != "LesserPower" or power.get("EquipmentType") != "025BEE:Skyrim.esm":
        fail("power must be a LesserPower in the voice slot (025BEE)")
    if power.get("TargetType") != "Self" or fx.get("TargetType") != "Self":
        fail("power and effect must target Self")
    if fx["Archetype"]["Type"] != "Script":
        fail("effect archetype must be Script")

if errors:
    print("FAIL")
    for e in errors:
        print(" -", e)
    sys.exit(1)
print(f"OK: event {event_name!r}, records {sorted(records)}")
