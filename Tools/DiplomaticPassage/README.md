# Diplomatic Passage

A small, standalone Skyrim VR plugin: temporary, reversible **safe conduct** between registered Imperial and
Stormcloak delegates, so Ulfric (and a delegation) can walk into Solitude without the guards attacking, and
Imperial delegates can do the same in Windhelm.

* Master: `Skyrim.esm` only. Vanilla Papyrus only: no SKSE, no SKSE plugins, no Mantella dependency.
* It never removes anyone from a faction, never changes a vanilla record, and never makes the two sides
  friendly in general. Only the people you register are protected, and only while safe conduct is in force.
* **VR status: not yet tested in Skyrim VR.** It is built only from functions and record types that exist in
  Skyrim VR 1.4.15, but nobody has run it in the headset yet. See "In-game test" below.

## Spells (given to you automatically, Illusion, no magicka)

| Spell | Cast at | What it does |
|---|---|---|
| **Diplomatic Passage** | one NPC (e.g. Ulfric) | Places that one person under safe conduct now. Casting again says "already under safe conduct". |
| **Designate Delegate** | an NPC | Adds them to your delegation list, or removes them if they are already on it. While safe conduct is in force they are protected (or released) at once. Up to 20. |
| **Delegation Safe Conduct** | yourself | Places everyone on the delegation list under safe conduct. Cast again while it runs: adds anyone missing and shows the count. |
| **End Safe Conduct** | yourself | Ends it and puts everything back exactly as it was. |

Typical use: cast *Designate Delegate* at Ulfric, Galmar and the Stormcloak guards who travel with you (and
Tullius, Rikke or an Imperial escort if they are part of the talks), then cast *Delegation Safe Conduct* before
you reach the city gate. Cast *End Safe Conduct* when the talks are over.

## How the hostility works (what was checked)

Read-only investigation before building, from the UESP record tables of `Skyrim.esm` and the vanilla
`CWScript` source:

* `CWImperialFaction` (0002BF9A) and `CWSonsFaction` (0002BF9B) are **not** enemies of each other in the
  records. Each only lists itself, its civilian allies faction and `CWSurrenderTemporaryAllies` (Ally).
  Solitude guards are members of `CWImperialFaction` (and `CrimeFactionImperial`).
* The hostility comes from the separate soldier factions `CWImperialFactionNPC` / `CWSonsFactionNPC`.
  `CWScript.getFaction(..., ReturnNPCFaction = true)` documents them as "the NPC faction that makes them
  hostile to members of the opposite NPC faction". Imperial soldiers carry both `CWImperialFaction` and
  `CWImperialFactionNPC`.
* It is a faction combat reaction, not crime (Ulfric has no bounty; NPCs cannot carry one) and not the player's
  relationship with Ulfric. Guards and soldiers are *Aggressive*, and per the Creation Kit "Enemy actors are
  attacked on sight by Aggressive, Very Aggressive and Frenzied actors".
* Vanilla already solves the same problem the same way: surrendering soldiers are put into
  `CWSurrenderTemporaryAllies`, a faction that is an Ally of both sides, instead of being taken out of their own
  faction.
* The exact membership of the `...NPC` factions for Ulfric, Galmar, Tullius and the Solitude guard bases, any
  `Relationship` records between the leaders, and any later plugin in your load order that overrides these
  records are read from your own files by `Tools/inspect_hostility.py` (see "Record check" below). Its report is
  added to this README when run.

## What the mod does

All of it is actor-specific and undone when safe conduct ends:

1. **Alias factions (main mechanism).** Delegates are put into a quest alias that adds `DP_DelegateFaction`;
   Imperial and Stormcloak people near you are put into aliases that add `DP_HostFaction`. Delegates are allies
   of each other and friends of hosts. Hosts are **not** friends of each other, so an unregistered Stormcloak
   soldier and an Imperial guard still fight. The engine itself removes alias factions when an alias is cleared
   or the quest stops, so this part cannot be left behind.
2. **Delegates don't start fights.** While protected a delegate's Aggression is set to Unaggressive (they still
   defend themselves). Setting `DP_CalmDelegates` to 0 turns this off.
3. **Old grudges.** If a delegate and someone on the other side have a *negative* personal relationship
   (rival to archnemesis), it is lifted to acquaintance for the session. Positive relationships are never touched.
4. **Watchdog.** If a protected person still targets a protected counterpart, they are told to stop combat at
   once (alias combat event) and again on every 2-second check.
5. **Optional: calm hosts.** `DP_CalmHosts` 1 also makes the nearby Imperial/Stormcloak personnel Unaggressive
   while they are in range. Off by default; turn it on only if *Diagnose* still reports hostile pairings.

Every change in 2, 3 and 5 is written to a journal **before** it is made, and restored from the journal. The
journal and state are saved in your save game.

### Failsafes

* **End Safe Conduct**, a delegate dying, or the last delegate leaving: everything restored.
* **Session quest stopped by anything else** (console, another mod): detected on the next check or the next
  load; the journal is restored.
* **Save made in the middle of a restore**: the restore finishes on load.
* **Time limit**: `set DP_MaxHours to 6` ends safe conduct after 6 game hours (0 = no limit, default).
* **Emergency**: `cqf DP_Quest EmergencyRestore` restores everything no matter what state the mod is in.
* **Duplicate casts**: casting any spell twice never double-applies (one alias and one journal entry per person).

## Settings (console)

| Global | Default | Meaning |
|---|---|---|
| `DP_CalmDelegates` | 1 | Delegates Unaggressive while protected |
| `DP_CalmHosts` | 0 | Nearby other-side personnel Unaggressive while in range |
| `DP_ScanRadius` | 6000 | How far from you (units, ~85 m) counterparts are covered. Max 8000 |
| `DP_MaxHours` | 0 | Auto-end after this many game hours (0 = never) |

Console functions: `cqf DP_Quest Status`, `cqf DP_Quest Diagnose`, `cqf DP_Quest StartDelegation`,
`cqf DP_Quest EndSafeConduct`, `cqf DP_Quest EmergencyRestore`, `cqf DP_Quest ClearRoster`.

## Install (Vortex)

1. Close Skyrim VR. Back up your save folder (`Documents\My Games\Skyrim VR\Saves`).
2. Vortex > Mods > *Install From File* > `DiplomaticPassage-0.1.0.zip` > Enable > Deploy.
3. Plugins tab: make sure `DiplomaticPassage.esp` is enabled (anywhere after `Skyrim.esm`; it overrides
   nothing, so load order position doesn't matter).
4. Start the game and load a save. The four spells appear in your Illusion list within a few seconds.

Mod Organizer 2 users: install the same zip with *Install a new mod from an archive*, tick the plugin in the
right pane. Nothing else differs.

## In-game test (Ulfric + Solitude guards)

Not yet run. This is the test that decides whether the VR build works:

1. Save first. Then `player.moveto 0001414D`? No: use `prid` with Ulfric's reference from the record check, or
   travel to the Palace of the Kings.
2. Cast **Designate Delegate** at Ulfric (and Galmar). Expect "Joined the delegation (n delegates)".
3. Bring them to Solitude: make them follow (Mantella "follow me" or your follower framework), or for a quick
   test `prid <Ulfric ref>` then `moveto player` once you stand inside the Solitude gate.
4. **Control run first**: without safe conduct, the guards should attack Ulfric (confirms the problem in your
   load order). Reload the save.
5. Cast **Delegation Safe Conduct**. Expect "Delegation Safe Conduct in force for 2 delegates." Walk through
   the gate and down to Castle Dour. Expect: no guard draws on Ulfric or Galmar; they don't draw on guards.
6. Open the console and run `cqf DP_Quest Diagnose`. Expect "... none hostile". If it says some pairings are
   still enemies, run `set DP_CalmHosts to 1` and test again (report this result: it decides the default).
7. Unaffiliated check: `player.placeatme` a Stormcloak soldier (`000AA8D7` or any Stormcloak base) near the
   guards. Expect the guards to attack *him* as normal.
8. Save, quit to desktop, reload: safe conduct still in force (step 5 behaviour), `cqf DP_Quest Status` shows
   the same counts.
9. Cast **End Safe Conduct**. Expect "Safe conduct ended". Ulfric's aggression is back
   (`prid <Ulfric>`, `getav aggression` shows the original value), and the guards attack him again.
10. Bilateral: register Tullius, take him to Windhelm with safe conduct, expect the same from the Stormcloak
    guards.

## Uninstall and save recovery

1. In game: cast **End Safe Conduct** (or `cqf DP_Quest EmergencyRestore`), wait for the message, save.
2. Quit, disable the mod in Vortex, Deploy. Load the save made in step 1.

If you removed the mod while safe conduct was still on: the two factions vanish with the plugin, so nobody
stays in them. What can stay behind is a delegate's Aggression of 0 (and, rarely, a lifted grudge). Fix in the
console for each delegate: `prid <ref>` then `setav aggression 1` (1 = Aggressive, the usual value for Ulfric,
Galmar, guards and soldiers). Papyrus will log "cannot find script DP_..." warnings once; they are harmless and
stop after a new save.

## Build (play PC)

`powershell -ExecutionPolicy Bypass -File build.ps1` (Spriggit + Papyrus Compiler, the same tools as
LWTerritory). The zip lands in `Dist\`. Checks that need no game: `python tests\check_scripts.py` and
`python tests\check_plugin.py --esp Build\DiplomaticPassage.esp`.

## Record check

`python Tools\inspect_hostility.py --data "<SkyrimVR>\Data" --plugins "%LOCALAPPDATA%\Skyrim VR\plugins.txt"
--out report.txt` prints every civil-war / guard faction with its relations, the factions, aggression and
template of Ulfric, Galmar, Tullius, Rikke, Elisif and the guard bases, the relationship records between them,
and which plugin last overrides each. Read-only.
