"""Lint: no variable, property or parameter may be named like a Papyrus type or script.

Papyrus resolves `Weather.GetCurrentWeather()` against locals first, so `int weather = -1` in the same
function makes the compiler read `Weather` as the int and fail ("int is not a known user-defined script
type" / "cannot call a function on a non-object"). Names are case-insensitive in Papyrus, so `weather`,
`Weather` and `WEATHER` all clash. This happened in MantellaConversation.psc (Spell #95).

Checked: every .psc in the repository (parameters of native declarations are skipped: no body, no clash). Forbidden names: the vanilla/SKSE script types below plus the
basename of every .psc in the repository.

Usage: python Scripts/tests/check_type_name_clash.py   (exit code 1 on any clash)
"""
from __future__ import annotations

import os
import re
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))

# Vanilla Skyrim + SKSE script types (the ones a mod script can call or declare).
KNOWN_TYPES = """
Action Activator ActiveMagicEffect Actor ActorBase ActorValueInfo Alias Ammo Apparatus Armor ArmorAddon
Art AssociationType Book Cell Class ColorComponent ColorForm CombatStyle ConstructibleObject Container
Debug DefaultObjectManager Door EffectShader Enchantment EncounterZone EquipSlot Explosion Faction Flora
Form FormList FormType Furniture Game GlobalVariable Hazard HeadPart Idle ImageSpaceModifier
ImpactDataSet Ingredient Input Key Keyword LeveledActor LeveledItem LeveledSpell Light Location
LocationAlias LocationRefType MagicEffect Math Message MiscObject ModEvent MusicType NetImmerse ObjectReference
Outfit Package Perk Potion Projectile Quest Race ReferenceAlias Scene Scroll Shout SKSE SoulGem Sound
SoundCategory SoundDescriptor Spell Static StringUtil TalkingActivator TextureSet Topic TopicInfo
TreeObject UI UICallback Utility VisualEffect VoiceType Weapon Weather WordOfPower WorldSpace
JsonUtil StorageUtil PapyrusUtil MiscUtil PO3_SKSEFunctions SKSE_HTTP OSexIntegrationMain OActor OThread
""".split()

DECL_TYPE = r"[A-Za-z_]\w*(?:\[\])?"
KEYWORDS = {"if", "elseif", "else", "endif", "while", "endwhile", "return", "function", "endfunction",
            "event", "endevent", "state", "endstate", "auto", "scriptname", "import", "property",
            "endproperty", "new", "as", "none", "true", "false", "self", "parent", "global", "native"}

LOCAL_RE = re.compile(rf"^\s*({DECL_TYPE})\s+([A-Za-z_]\w*)\s*(?:=|$)")
PROP_RE = re.compile(rf"^\s*({DECL_TYPE})\s+Property\s+([A-Za-z_]\w*)", re.I)
SIG_RE = re.compile(rf"^\s*(?:{DECL_TYPE}\s+)?(?:function|event)\s+\w+\s*\((.*?)\)", re.I)
PARAM_RE = re.compile(rf"^\s*({DECL_TYPE})\s+([A-Za-z_]\w*)\s*(?:=.*)?$")


def psc_files() -> list[str]:
    out = []
    for dirpath, dirnames, filenames in os.walk(ROOT):
        dirnames[:] = [d for d in dirnames if d != ".git"]
        out += [os.path.join(dirpath, f) for f in filenames if f.lower().endswith(".psc")]
    return sorted(out)


def strip_comment(line: str) -> str:
    # Drop ; comments outside string literals.
    in_str = False
    for i, ch in enumerate(line):
        if ch == '"':
            in_str = not in_str
        elif ch == ";" and not in_str:
            return line[:i]
    return line


def declarations(line: str):
    """Yield (kind, declared_type, name) for every declaration on one line."""
    m = SIG_RE.match(line)
    if m:
        # Native declarations (SKSE_HTTP, MantellaSubtitles: "Actor actor", "String key") have no body,
        # so the name can never shadow the type there; the compiler accepts them.
        if re.search(r"\bnative\b", line[m.end():], re.I):
            return
        for part in m.group(1).split(","):
            p = PARAM_RE.match(part)
            if p:
                yield "parameter", p.group(1), p.group(2)
        return
    m = PROP_RE.match(line)
    if m:
        yield "property", m.group(1), m.group(2)
        return
    m = LOCAL_RE.match(line)
    if m and m.group(1).lower() not in KEYWORDS and m.group(2).lower() not in KEYWORDS:
        yield "variable", m.group(1), m.group(2)


def find_clashes(files: list[str], forbidden: set[str]) -> list[str]:
    errors = []
    for path in files:
        with open(path, encoding="utf-8", errors="replace") as f:
            lines = f.read().splitlines()
        in_block_comment = False
        for n, raw in enumerate(lines, 1):
            line = raw
            if in_block_comment:
                if "/;" in line:
                    in_block_comment = False
                    line = line.split("/;", 1)[1]
                else:
                    continue
            if ";/" in line:
                before, _, rest = line.partition(";/")
                if "/;" not in rest:
                    in_block_comment = True
                line = before
            line = strip_comment(line)
            if line.lstrip().lower().startswith(("scriptname", "import")):
                continue
            for kind, _typ, name in declarations(line):
                if name.lower() in forbidden:
                    rel = os.path.relpath(path, ROOT)
                    errors.append(f"{rel}:{n}: {kind} '{name}' has the name of a Papyrus type/script")
    return errors


def self_test(forbidden: set[str]) -> list[str]:
    bad = ["    int weather = -1", "Actor Property actor Auto", "function Foo(int Form, Quest q = None)", "Function Baz(Actor actor)",
           "    float[] Location", "    Weather WEATHER = None"]
    good = ["    int weatherClass = -1", "    Weather sky = Weather.GetCurrentWeather()",
            "    weatherClass = sky.GetClassification()", "Actor Property PlayerRef Auto",
            "function Bar(Actor akActor, Form akForm)", "Function Nat(Actor actor) global native", "    return weather", "    if (weather)"]
    errs = []
    for line in bad:
        if not any(n.lower() in forbidden for _k, _t, n in declarations(line)):
            errs.append(f"self-test: missed clash in {line!r}")
    for line in good:
        if any(n.lower() in forbidden for _k, _t, n in declarations(line)):
            errs.append(f"self-test: false positive in {line!r}")
    return errs


def main() -> int:
    files = psc_files()
    forbidden = {t.lower() for t in KNOWN_TYPES}
    forbidden |= {os.path.splitext(os.path.basename(p))[0].lower() for p in files}
    errors = self_test(forbidden) + find_clashes(files, forbidden)
    for e in errors:
        print("FAIL", e)
    if errors:
        return 1
    print(f"OK: {len(files)} scripts, no variable/property/parameter named like a type or script")
    return 0


if __name__ == "__main__":
    sys.exit(main())
