"""Regression checks: followers keep following through a Mantella conversation.

Static checks over the Mantella-Spell fork (no game needed):
  python check_follower_talk.py <path to mantella-spell checkout>

1. Plugin invariants (Spriggit_data): which conversation packages the participant aliases carry, and the
   conditions that decide follower vs "stop to talk".
2. A model of those conditions: for each kind of follower (vanilla, Mantella Follow action, NFF teammate,
   plain NPC), which Mantella package would run during the conversation, with and without the fix.
3. Script wiring in MantellaConversation.psc: followers are exempted before the aliases fill, released when
   they leave or the conversation ends, and their own packages are re-evaluated after the quest stops.
"""
import re
import sys
from pathlib import Path

CURRENT_FOLLOWER = "05C84E:Skyrim.esm"
GIA_FOLLOWING = "003806:Mantella.esp"
GIA_ALLOW_FOLLOWER = "03D416:Mantella.esp"
SUPER_FOLLOWER_KW = "153B3B:Mantella.esp"
FOLLOW_PKG = "0DF436:Mantella.esp"
STOP_PKG = "0D5234:Mantella.esp"
SIT_PKG = "1B8F45:Mantella.esp"

fails = []


def check(ok, msg):
    print(("PASS " if ok else "FAIL ") + msg)
    if not ok:
        fails.append(msg)


def conditions(yaml_text):
    """[(operator, kind, operand, or_flag)] from a Spriggit package/quest condition list."""
    out = []
    block = yaml_text.split("Conditions:", 1)[1].split("\nOwnerQuest", 1)[0]
    for item in re.split(r"\n- MutagenObjectType: ConditionFloat", block)[1:]:
        op = "NotEqualTo" if "CompareOperator: NotEqualTo" in item else "EqualTo"
        is_or = re.search(r"Flags:\s*\n\s*- OR", item) is not None
        kind = re.search(r"MutagenObjectType: (\w+)ConditionData", item).group(1)
        operand = re.search(r"(?:Faction|Keyword|VariableName|FurnitureAnimType|Reference): (\S+)", item)
        value = "1" if "ComparisonValue: 1" in item else "0"
        out.append((op, kind, operand.group(1) if operand else "", value, is_or))
    return out


def evaluate(conds, actor):
    """Skyrim condition lists: an OR flag joins a condition with the next one; groups are ANDed."""
    def one(c):
        op, kind, operand, value, _ = c
        if kind == "GetInFaction":
            got = 1 if operand in actor["factions"] else 0
        elif kind == "HasKeyword":
            got = 1 if operand in actor["keywords"] else 0
        elif kind == "GetVMQuestVariable":
            got = 1  # NPCs Stop to Talk on (the default)
        elif kind == "IsInFurnitureState":
            got = 0  # standing
        elif kind == "IsRidingMount":
            got = 0  # player on foot
        else:
            raise ValueError(kind)
        same = got == int(value)
        return same if op == "EqualTo" else not same

    group, result = [], True
    for c in conds:
        group.append(c)
        if not c[4]:
            result = result and any(one(g) for g in group)
            group = []
    if group:
        result = result and any(one(g) for g in group)
    return result


def main(root):
    sp = root / "Spriggit_data"
    quest = next((sp / "Quests").glob("MantellaConversationParticipantsQuest*")).read_text(encoding="utf-8")
    follow = next((sp / "Packages").glob("MantellaFollowerConversationParticipantPackage*")).read_text(encoding="utf-8")
    stop = next((sp / "Packages").glob("MantellaNonFollowerConversationParticipantPackage - *")).read_text(encoding="utf-8")

    # 1. plugin invariants
    check("Priority: 90" in quest, "participants quest priority 90 (outranks most follower frameworks)")
    check(quest.count(f"- {STOP_PKG}") >= 12 and quest.count(f"- {FOLLOW_PKG}") >= 12,
          "every participant alias carries the follow and stop-to-talk packages")
    fc, sc = conditions(follow), conditions(stop)
    check(any(c[2] == CURRENT_FOLLOWER for c in fc) and any(c[2] == GIA_FOLLOWING for c in fc),
          "follow package accepts CurrentFollowerFaction and giafac_Following")
    check(not any(c[1] == "GetPlayerTeammate" for c in fc + sc),
          "packages do not test player-teammate status (why NFF teammates fall through)")
    check(any(c[2] == GIA_ALLOW_FOLLOWER and c[0] == "NotEqualTo" for c in sc),
          "stop package skips giafac_AllowFollower (the exemption the fix uses)")

    # 2. model of which Mantella package runs
    src = (root / "Scripts/Source/MantellaConversation.psc").read_text(encoding="utf-8")
    fixed = "LwKeepFollowing(" in src
    cases = {
        "vanilla follower": dict(factions={CURRENT_FOLLOWER}, keywords=set(), teammate=True),
        "Mantella Follow action": dict(factions={GIA_FOLLOWING}, keywords=set(), teammate=False),
        "NFF teammate, no vanilla faction": dict(factions=set(), keywords=set(), teammate=True),
        "plain NPC": dict(factions=set(), keywords=set(), teammate=False),
    }
    for name, actor in cases.items():
        if fixed and (actor["teammate"] or GIA_FOLLOWING in actor["factions"]):
            actor["factions"] = actor["factions"] | {GIA_ALLOW_FOLLOWER}
        # an alias runs the first package in its list whose conditions pass
        order = re.findall(r"PackageData:\n((?:  - \S+\n)+)", quest)[0].split()
        order = [x for x in order if x != "-"]
        winner = None
        for pkg in order:
            if pkg == STOP_PKG and evaluate(sc, actor):
                winner = "stop to talk"
            elif pkg == FOLLOW_PKG and evaluate(fc, actor):
                winner = "Mantella follow package"
            if winner:
                break
        winner = winner or "own framework follow package"
        if name == "plain NPC":
            check(winner == "stop to talk", f"{name}: stops to talk (unchanged)")
        else:
            check(winner != "stop to talk", f"{name}: keeps following -> {winner}")

    # 3. script wiring
    add = src.split("Function AddActors(", 1)[1].split("EndFunction", 1)[0]
    check("LwKeepFollowing(" in add and add.find("LwKeepFollowing(") < add.find("CauseReassignmentOfParticipantAlias()"),
          "AddActors exempts followers before the participant aliases refill")
    keep = src.split("Function LwKeepFollowing(", 1)[1].split("EndFunction", 1)[0] if fixed else ""
    check("LwOutfitFollows(a)" in keep and "!a.IsInFaction(allow)" in keep and "AddToFaction(allow)" in keep,
          "only followers (teammate or giafac_Following) not already in giafac_AllowFollower are marked (and remembered)")
    rem = src.split("Function RemoveActors(", 1)[1].split("EndFunction", 1)[0]
    check("LwReleaseFollowing(" in rem, "an actor leaving the conversation is released")
    clean = src.split("Function CleanupConversation()", 1)[1].split("EndFunction", 1)[0]
    stop_at = clean.find("MantellaConversationParticipantsQuest.Stop()")
    check("LwReleaseAllFollowing()" in clean and "LwEvaluateAll(" in clean and clean.find("LwEvaluateAll(") > stop_at > 0,
          "conversation end releases followers and re-evaluates packages after the quest stops")
    check("LwParticipantsSnapshot()" in clean and clean.find("LwParticipantsSnapshot()") < clean.find("ClearParticipants()"),
          "participants are captured before ClearParticipants empties the list")
    release_all = src.split("Function LwReleaseAllFollowing()", 1)[1].split("EndFunction", 1)[0] if fixed else ""
    check("_lwFollowKept" in release_all and "RemoveFromFaction" in release_all,
          "only the actors this conversation marked are taken out of giafac_AllowFollower")

    print(f"\n{len(fails)} failed")
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main(Path(sys.argv[1] if len(sys.argv) > 1 else ".")))
