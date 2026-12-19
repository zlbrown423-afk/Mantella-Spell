"""Lint for Papyrus compile pitfalls that have broken builds on the play PC (no game, no compiler needed).

Papyrus ignores case in every name, and the cloud cannot run the real compiler, so these mistakes only
showed up when a build ran on the PC. Each check below is one that actually broke a build:

1. reserved   A variable, parameter, property or function named after a reserved word
              ('int state' in MantellaRepository, e4a8bff; 'length' is reserved too).
2. shadow     A parameter or local with the name of a script variable or property, another parameter or a
              local still in scope, compared case-insensitively ('Float endGt' parameter vs the script's 'EndGt' in
              LWGuardDuty, 8fe0925; 'ObjectReference anchor' vs 'Anchor[]' in LWTerritory, d2542d4).
              Sibling blocks (two separate if-branches) may reuse a name: the compiler allows that.
3. import     An unqualified call to a global function of another script that this script does not
              Import ('Wait(1.0)' with no 'Import Utility'), an Import of a script nobody knows, and
              'Script.Func()' where Func exists in that repository script but is not global.

Names that clash with a type (int weather, Book book, String key) are checked by check_type_name_clash.py.

Usage:
  python Scripts/tests/papyrus_lint.py            all .psc in the repository (exit code 1 on any finding)
  python Scripts/tests/papyrus_lint.py a.psc ...  only these files (the rest are still read for lookups)
"""
from __future__ import annotations

import os
import re
import sys
from dataclasses import dataclass, field

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))

# Folders whose .psc are compile stubs for scripts that exist elsewhere: read for lookups, never linted.
STUB_DIRS = {os.path.normcase(os.path.join(ROOT, "Tools", "MantellaTyping", "stubs"))}

# Papyrus reserved words (Creation Kit wiki, "Papyrus Reserved Words" + the SSE flag keywords).
RESERVED = set("""
as auto autoreadonly betaonly bool conditional debugonly else elseif endevent endfunction endif endproperty
endstate endwhile event extends false float function global hidden if import int length native new none
parent property return scriptname self state string true while
""".split())

# Global functions of scripts that are not in this repository (vanilla, SKSE and common SKSE plugins).
# Only names that are NOT also member functions of common base types are listed, so an unqualified call can
# only mean the global one. A script calling one of these unqualified must Import the owner.
EXTERNAL_GLOBALS: dict[str, set[str]] = {
    "utility": set("""
        wait waitgametime waitmenumode randomint randomfloat getcurrentrealtime getcurrentgametime
        gametimetorealtime realtimetogametime isinmenumode getinisetting getinifloat getiniint getinibool
        getinistring setinifloat setiniint setinibool setinistring createstringarray createintarray
        createfloatarray createboolarray createformarray createaliasarray resizestringarray resizeintarray
        resizefloatarray resizeboolarray resizeformarray resizealiasarray getcurrentstacktrace captureframerate
        startframeratecapture endframeratecapture getaverageframerate getminframerate getmaxframerate
        overbudget getcurrentmemory getbudgetcount getbudgetname
    """.split()),
    "debug": set("""
        notification messagebox trace tracestack traceuser openuserlog closeuserlog traceandbox
        traceconditional debugchannelnotify dumpaliasdata getconfigname getplatformname getversionnumber
        sendanimationevent centeroncell centeroncellandwait playerMovetoandwait quitgame
        setfootik setgodmode togglecollisions toggleai toggleMenus takescreenshot showrefposition
    """.lower().split()),
    "game": set("""
        getplayer getform getformfromfile getformex getformenumbers getplayersLastRiddenHorse
        getplayergrabbedref getcurrentcrosshairref getcurrentconsoleref getdialoguetarget getplayerexperience
        getplayermovementmode getrealhourspassed getcameraState getmodcount getmodbyname getmodname
        getlightmodcount getlightmodbyname isplugininstalled getgamesettingfloat getgamesettingint
        getgamesettingstring setgamesettingfloat setgamesettingint setgamesettingstring getperkpoints
        setperkpoints modperkpoints addachievement addperkpoints advanceskill incrementskill
        incrementskillby incrementstat querystat requestautosave requestmodel requestsave
        serveTime showfirstpersongeometry showlimitedraceMenu showracemenu showtrainingmenu
        fastTravel forcefirstperson forcethirdperson disablePlayercontrols enableplayercontrols
        disablefasttravel enablefasttravel isfasttravelenabled isfasttravelcontrolsenabled
        ismovementcontrolsenabled isfightingcontrolsenabled iscamswitchcontrolsenabled
        islookingcontrolsenabled issneakingcontrolsenabled ismenucontrolsenabled isactivatecontrolsenabled
        isjournalcontrolsenabled isplayersLastRiddenHorse precacheCharGen precacheCharGenClear
        setinchargen setbeastform setcamerarotation sethudcartmode setsittingrotation shakecamera
        shakecontroller triggerscreenblood unlockword teachword clearprison clearTempEffects
        getsunpositionx getsunpositiony getsunpositionz hidetitlesequencemenu starttitlesequence
        playbink fadeoutgame setplayerreportcrime setplayeraiDriven isplayersungazing
        getnumtintmasks getnthtintmaskcolor getnthtintmasktype getnthtintmasktexturepath gettintmaskcolor
        settintmaskcolor getnumtintsbytype getplayerSoul
    """.lower().split()),
    "math": set("""
        abs acos asin atan ceiling cos degreestoradians floor pow radianstodegrees sin sqrt tan
        leftshift rightshift logicaland logicalor logicalxor logicalnot log
    """.split()),
    "stringutil": set("""
        getlength getnthchar isletter isdigit ispunctuation isprintable substring split asord asChar
        hextoint integertohex
    """.lower().split()),
    "papyrusutil": set("""
        stringarray intarray floatarray formarray actorarray objrefarray resizestringarray resizeintarray
        resizefloatarray resizeformarray resizeactorarray pushstring pushint pushfloat pushform pushactor
        mergestringarray mergeintarray mergefloatarray mergeformarray removestring removeint removefloat
        removeform countstring countint countfloat countform clearnone clearnulls slicestringarray
        sliceintarray slicefloatarray sliceformarray stringjoin addstringvalues getscriptversion
    """.split()),
    "miscutil": set("""
        readfromfile writetofile filesindirectory foldersindirectory filesinfolder foldersinfolder
        scancellnpcs scancellobjects scancellnpcsbyfaction getactorsbyprocessinglevel printconsole
        getracename setfreecamera setfreecameraspeed setfreecamerastate togglefreecamera
        setmenus getrace exectueconsole executebat
    """.split()),
}

# Scripts outside the repository that may be imported or called as Script.Func() (their sources live on the
# play PC: vanilla, SKSE, PapyrusUtil, po3, SkyUI, UIExtensions, HIGGS, PLANCK, OStim).
KNOWN_EXTERNAL_SCRIPTS = set(EXTERNAL_GLOBALS) | set("""
skse jsonutil storageutil po3_skseFunctions po3_events_form po3_events_alias po3_events_ame ui uicallback
input modevent netimmerse actorvalueinfo armoraddon colorform headpart wornobject equipslot
ski_configbase ski_widgetbase uiextensions higgsvr planck osexintegrationmain oactor othread
ostimutil
""".lower().split())

IDENT = r"[A-Za-z_]\w*"
DECL_TYPE = rf"{IDENT}(?:\[\])?"
SCRIPTNAME_RE = re.compile(rf"^\s*scriptname\s+({IDENT})(?:\s+extends\s+({IDENT}))?", re.I)
IMPORT_RE = re.compile(rf"^\s*import\s+({IDENT})\s*$", re.I)
FUNC_RE = re.compile(rf"^\s*(?:({DECL_TYPE})\s+)?(function|event)\s+({IDENT})\s*\((.*)\)(.*)$", re.I)
END_FUNC_RE = re.compile(r"^\s*(endfunction|endevent)\b", re.I)
PROP_RE = re.compile(rf"^\s*({DECL_TYPE})\s+property\s+({IDENT})(.*)$", re.I)
END_PROP_RE = re.compile(r"^\s*endproperty\b", re.I)
STATE_RE = re.compile(rf"^\s*(?:auto\s+)?state\s+({IDENT})\s*$", re.I)
END_STATE_RE = re.compile(r"^\s*endstate\b", re.I)
VAR_RE = re.compile(rf"^\s*({DECL_TYPE})\s+({IDENT})\s*(?:=.*)?(?:\s+(?:conditional|hidden))*\s*$", re.I)
PARAM_RE = re.compile(rf"^\s*({DECL_TYPE})\s+({IDENT})\s*(?:=.*)?$")
OPEN_RE = re.compile(r"^\s*(if|while)\b", re.I)
MID_RE = re.compile(r"^\s*(elseif|else)\b", re.I)
CLOSE_RE = re.compile(r"^\s*(endif|endwhile)\b", re.I)
CALL_RE = re.compile(rf"(?<![\w.])({IDENT})\s*\(")
QUAL_CALL_RE = re.compile(rf"(?<![\w.])({IDENT})\s*\.\s*({IDENT})\s*\(")
NOT_TYPES = {"return", "new", "if", "elseif", "while", "else", "endif", "endwhile", "as"}


@dataclass
class Func:
    name: str
    line: int
    is_global: bool
    is_native: bool
    params: list[tuple[str, int]] = field(default_factory=list)          # (name, line)
    body: list[tuple[int, str]] = field(default_factory=list)            # (line, code without comments)


@dataclass
class Script:
    path: str
    name: str = ""
    extends: str = ""
    imports: list[str] = field(default_factory=list)
    variables: dict[str, tuple[str, int]] = field(default_factory=dict)  # lower -> (name, line)
    properties: dict[str, tuple[str, int]] = field(default_factory=dict)
    functions: list[Func] = field(default_factory=list)
    stub: bool = False

    def func_names(self) -> set[str]:
        return {f.name.lower() for f in self.functions}


def clean_lines(text: str) -> list[tuple[int, str]]:
    """Code lines with ; comments, ;/ /; block comments, { } doc comments and string contents removed.
    Lines ending in \\ are joined to the next. Returns (first line number, code)."""
    out: list[tuple[int, str]] = []
    in_block = False   # ;/ ... /;
    in_doc = False     # { ... }
    pending = ""
    pending_line = 0
    for n, raw in enumerate(text.splitlines(), 1):
        code = []
        i = 0
        in_str = False
        while i < len(raw):
            ch = raw[i]
            if in_block:
                if raw.startswith("/;", i):
                    in_block = False
                    i += 2
                    continue
                i += 1
                continue
            if in_doc:
                if ch == "}":
                    in_doc = False
                i += 1
                continue
            if in_str:
                if ch == "\\":
                    i += 2
                    continue
                if ch == '"':
                    in_str = False
                    code.append('"')
                i += 1
                continue
            if ch == '"':
                in_str = True
                code.append('"')
            elif raw.startswith(";/", i):
                in_block = True
                i += 2
                continue
            elif ch == ";":
                break
            elif ch == "{":
                in_doc = True
            else:
                code.append(ch)
            i += 1
        line = "".join(code).rstrip()
        if not pending:
            pending_line = n
        if line.endswith("\\"):
            pending += line[:-1] + " "
            continue
        line = pending + line
        pending = ""
        if line.strip():
            out.append((pending_line, line))
    if pending.strip():
        out.append((pending_line, pending))
    return out


def parse(path: str) -> Script:
    with open(path, encoding="utf-8", errors="replace") as f:
        lines = clean_lines(f.read())
    s = Script(path=path, stub=os.path.normcase(os.path.dirname(path)) in STUB_DIRS)
    cur: Func | None = None
    in_prop = False
    for n, line in lines:
        if cur is not None:
            if END_FUNC_RE.match(line):
                cur = None
            else:
                cur.body.append((n, line))
            continue
        m = SCRIPTNAME_RE.match(line)
        if m:
            s.name, s.extends = m.group(1), (m.group(2) or "")
            continue
        m = IMPORT_RE.match(line)
        if m:
            s.imports.append(m.group(1))
            continue
        m = FUNC_RE.match(line)
        if m:
            flags = m.group(5).lower().split()
            fn = Func(name=m.group(3), line=n, is_global="global" in flags, is_native="native" in flags)
            for part in split_params(m.group(4)):
                p = PARAM_RE.match(part)
                if p:
                    fn.params.append((p.group(2), n))
            s.functions.append(fn)
            # Native functions and functions inside a full property have no body to walk here.
            if not fn.is_native:
                cur = fn
            continue
        if in_prop:
            if END_PROP_RE.match(line):
                in_prop = False
            continue
        m = PROP_RE.match(line)
        if m:
            s.properties[m.group(2).lower()] = (m.group(2), n)
            rest = m.group(3).lower().split()
            if not any(w in ("auto", "autoreadonly") for w in rest):
                in_prop = True   # full property with Get/Set functions until EndProperty
            continue
        if STATE_RE.match(line) or END_STATE_RE.match(line):
            continue
        m = VAR_RE.match(line)
        if m and m.group(1).lower() not in NOT_TYPES:
            s.variables[m.group(2).lower()] = (m.group(2), n)
    if not s.name:
        s.name = os.path.splitext(os.path.basename(path))[0]
    return s


def split_params(text: str) -> list[str]:
    """Split a parameter list on top-level commas (defaults may hold strings with commas: those are emptied)."""
    parts, depth, cur = [], 0, []
    for ch in text:
        if ch in "([":
            depth += 1
        elif ch in ")]":
            depth -= 1
        if ch == "," and depth == 0:
            parts.append("".join(cur))
            cur = []
        else:
            cur.append(ch)
    if "".join(cur).strip():
        parts.append("".join(cur))
    return parts


def rel(path: str) -> str:
    return os.path.relpath(path, ROOT).replace(os.sep, "/")


def check_reserved(s: Script) -> list[str]:
    errs = []
    def bad(kind: str, name: str, line: int):
        if name.lower() in RESERVED:
            errs.append(f"{rel(s.path)}:{line}: reserved: {kind} '{name}' is a reserved Papyrus word")
    for low, (name, line) in s.variables.items():
        bad("script variable", name, line)
    for low, (name, line) in s.properties.items():
        bad("property", name, line)
    for fn in s.functions:
        bad("function", fn.name, fn.line)
        for name, line in fn.params:
            bad("parameter", name, line)
        for line, code in fn.body:
            m = VAR_RE.match(code)
            if m and m.group(1).lower() not in NOT_TYPES:
                bad("variable", m.group(2), line)
    return errs


def check_shadow(s: Script) -> list[str]:
    errs = []
    # Script variables and properties share the script's scope. No script here shadows a property today, so a
    # property name is held to the same rule as a script variable: renaming is cheap, a PC build is not.
    script_vars = {**s.properties, **s.variables}
    for fn in s.functions:
        where = f"{fn.name}()"
        seen_params: dict[str, str] = {}
        for name, line in ([] if fn.is_native else fn.params):
            low = name.lower()
            if low in seen_params:
                errs.append(f"{rel(s.path)}:{line}: shadow: parameter '{name}' of {where} repeats parameter "
                            f"'{seen_params[low]}' (Papyrus ignores case)")
            seen_params[low] = name
            if low in script_vars:
                v, vl = script_vars[low]
                errs.append(f"{rel(s.path)}:{line}: shadow: parameter '{name}' of {where} has the name of script "
                            f"variable/property '{v}' (line {vl}; Papyrus ignores case)")
        # Scope stack: each entry maps lower name -> (name, line). Bottom entry holds the parameters.
        scopes: list[dict[str, tuple[str, int]]] = [{n.lower(): (n, l) for n, l in fn.params}]
        for line, code in fn.body:
            if CLOSE_RE.match(code):
                if len(scopes) > 1:
                    scopes.pop()
                continue
            if MID_RE.match(code):
                if len(scopes) > 1:
                    scopes.pop()
                scopes.append({})
                continue
            if OPEN_RE.match(code):
                scopes.append({})
                continue
            m = VAR_RE.match(code)
            if not m or m.group(1).lower() in NOT_TYPES:
                continue
            name = m.group(2)
            low = name.lower()
            hit = next((sc[low] for sc in scopes if low in sc), None)
            if hit:
                kind = "parameter" if scopes[0].get(low) == hit and hit[1] == fn.line else "variable"
                errs.append(f"{rel(s.path)}:{line}: shadow: variable '{name}' in {where} repeats {kind} "
                            f"'{hit[0]}' (line {hit[1]}) that is still in scope (Papyrus ignores case)")
            elif low in script_vars:
                v, vl = script_vars[low]
                errs.append(f"{rel(s.path)}:{line}: shadow: variable '{name}' in {where} has the name of script "
                            f"variable/property '{v}' (line {vl}; Papyrus ignores case)")
            scopes[-1][low] = (name, line)
    return errs


def chain(s: Script, by_name: dict[str, Script]) -> list[Script]:
    """The script and its parents that are in the repository, nearest first."""
    out, seen = [], set()
    while s and s.name.lower() not in seen:
        out.append(s)
        seen.add(s.name.lower())
        s = by_name.get(s.extends.lower()) if s.extends else None
    return out


def check_imports(s: Script, by_name: dict[str, Script]) -> list[str]:
    errs = []
    imported = {i.lower() for i in s.imports}
    for imp in s.imports:
        low = imp.lower()
        if low not in by_name and low not in KNOWN_EXTERNAL_SCRIPTS:
            errs.append(f"{rel(s.path)}: import: 'Import {imp}' names a script that is neither in the repository nor "
                        f"a known vanilla/SKSE/plugin script (add it to KNOWN_EXTERNAL_SCRIPTS if it is real)")
    # Every global function each candidate owner provides: external tables + repository scripts.
    providers: dict[str, set[str]] = {k: set(v) for k, v in EXTERNAL_GLOBALS.items()}
    for low, other in by_name.items():
        providers.setdefault(low, set()).update(f.name.lower() for f in other.functions if f.is_global)
    own = set()
    for c in chain(s, by_name):
        own |= c.func_names()
    for fn in s.functions:
        reported: set[str] = set()
        for line, code in fn.body:
            for m in QUAL_CALL_RE.finditer(code):
                owner, func = m.group(1).lower(), m.group(2).lower()
                target = by_name.get(owner)
                if target is None or owner in local_names(s, fn):
                    continue
                defs = [f for c in chain(target, by_name) for f in c.functions if f.name.lower() == func]
                if defs and not any(f.is_global for f in defs):
                    errs.append(f"{rel(s.path)}:{line}: import: {m.group(1)}.{m.group(2)}() calls a function that "
                                f"is not global in {target.name} (call it on an instance)")
            for m in CALL_RE.finditer(code):
                func = m.group(1).lower()
                start = m.start(1)
                if func in RESERVED or func in own or func in reported:
                    continue
                if code[:start].rstrip().endswith("."):
                    continue
                if re.search(r"\b(function|event)\s*$", code[:start], re.I):
                    continue
                owners = sorted(o for o, fs in providers.items() if func in fs and o != s.name.lower())
                if not owners or any(o in imported for o in owners):
                    continue
                reported.add(func)
                names = " or ".join((by_name[o].name if o in by_name else o) for o in owners)
                errs.append(f"{rel(s.path)}:{line}: import: {m.group(1)}() is a global function of {names}; add "
                            f"'Import {names.split(' or ')[0]}' or call it as {names.split(' or ')[0]}.{m.group(1)}()")
    return errs


def local_names(s: Script, fn: Func) -> set[str]:
    names = {n.lower() for n, _ in fn.params} | set(s.variables) | set(s.properties)
    for _line, code in fn.body:
        m = VAR_RE.match(code)
        if m and m.group(1).lower() not in NOT_TYPES:
            names.add(m.group(2).lower())
    return names


def all_psc() -> list[str]:
    out = []
    for dirpath, dirnames, filenames in os.walk(ROOT):
        dirnames[:] = [d for d in dirnames if not d.startswith(".")]
        out += [os.path.join(dirpath, f) for f in filenames if f.lower().endswith(".psc")]
    return sorted(out)


def lint(paths: list[str], only: list[str] | None = None) -> list[str]:
    scripts = [parse(p) for p in paths]
    by_name: dict[str, Script] = {}
    for s in scripts:
        # A real script wins over a stub of the same name.
        if s.name.lower() not in by_name or by_name[s.name.lower()].stub:
            by_name[s.name.lower()] = s
    wanted = {os.path.normcase(os.path.abspath(p)) for p in only} if only else None
    errs = []
    for s in scripts:
        if s.stub or (wanted is not None and os.path.normcase(os.path.abspath(s.path)) not in wanted):
            continue
        errs += check_reserved(s) + check_shadow(s) + check_imports(s, by_name)
    return errs


SELF_TEST = {
    # name: (source, expected finding kinds)
    "reserved local": ("Scriptname T extends Quest\nFunction F()\n  int state = 1\nEndFunction\n", ["reserved"]),
    "reserved param": ("Scriptname T extends Quest\nFunction F(int length)\nEndFunction\n", ["reserved"]),
    "param vs script var": ("Scriptname T extends Quest\nFloat EndGt\n"
                            "Event OnX(Float endGt)\n  EndGt = endGt\nEndEvent\n", ["shadow"]),
    "local vs script array": ("Scriptname T extends Quest\nObjectReference[] Anchor\n"
                              "Function F()\n  ObjectReference anchor = None\nEndFunction\n", ["shadow"]),
    "local vs param": ("Scriptname T extends Quest\nFunction F(int count)\n  if count\n    int Count = 2\n"
                       "  endif\nEndFunction\n", ["shadow"]),
    "local vs outer local": ("Scriptname T extends Quest\nFunction F()\n  int i = 0\n  while i < 3\n"
                             "    int I = 1\n  endwhile\nEndFunction\n", ["shadow"]),
    "sibling blocks ok": ("Scriptname T extends Quest\nFunction F(bool b)\n  if b\n    int n = 1\n  else\n"
                          "    int n = 2\n  endif\n  if !b\n    int n = 3\n  endif\nEndFunction\n", []),
    "missing import": ("Scriptname T extends Quest\nFunction F()\n  Wait(1.0)\nEndFunction\n", ["import"]),
    "imported ok": ("Scriptname T extends Quest\nImport Utility\nFunction F()\n  Wait(1.0)\n"
                    "  Utility.Wait(1.0)\nEndFunction\n", []),
    "own function ok": ("Scriptname T extends Quest\nFunction F()\n  Wait(1.0)\nEndFunction\n"
                        "Function Wait(float s)\nEndFunction\n", []),
    "unknown import": ("Scriptname T extends Quest\nImport NoSuchThing\n", ["import"]),
    "comments and strings": ("Scriptname T extends Quest\n; int state = 1\n;/ Wait(1.0)\n int length /;\n"
                             "{ Wait(2.0) }\nFunction F()\n  Debug.Trace(\"Wait(1.0) state\")\nEndFunction\n", []),
    "full property": ("Scriptname T extends Quest\nint Property Count\n  int Function Get()\n    return 1\n"
                      "  EndFunction\nEndProperty\nFunction F(int total)\n  int n = Count\nEndFunction\n", []),
    "param vs property": ("Scriptname T extends Quest\nActor Property Target Auto\n"
                          "Function F(Actor target)\nEndFunction\n", ["shadow"]),
    "native params ok": ("Scriptname T extends Quest\nint x\nFunction N(int x) global native\n", []),
}


def self_test() -> list[str]:
    import tempfile
    errs = []
    with tempfile.TemporaryDirectory() as tmp:
        for label, (src, want) in SELF_TEST.items():
            path = os.path.join(tmp, "T.psc")
            with open(path, "w", encoding="utf-8") as f:
                f.write(src)
            got = sorted(e.split(": ")[1] for e in lint([path]))
            if got != sorted(want):
                errs.append(f"self-test '{label}': expected {sorted(want)}, got {got}: {lint([path])}")
    return errs


def main(argv: list[str]) -> int:
    errors = self_test()
    paths = all_psc()
    only = [os.path.abspath(a) for a in argv] or None
    if only:
        paths = sorted(set(paths) | set(only))
    errors += lint(paths, only)
    for e in errors:
        print("FAIL", e)
    if errors:
        return 1
    n = len(only) if only else len(paths)
    print(f"OK: {n} scripts, no reserved names, shadowed names or missing imports")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
