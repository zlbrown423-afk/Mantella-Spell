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
| **Diplomatic Radius** | yourself | Turns the diplomatic radius on or off (see below). |
| **End Safe Conduct** | yourself | Ends safe conduct **and** the diplomatic radius and puts everything back exactly as it was. |

Typical use: cast *Designate Delegate* at Ulfric, Galmar and the Stormcloak guards who travel with you (and
Tullius, Rikke or an Imperial escort if they are part of the talks), then cast *Delegation Safe Conduct* before
you reach the city gate. Cast *End Safe Conduct* when the talks are over.

## Diplomatic Radius (proximity mode)

While the radius is on, every Imperial and Stormcloak person within **150 feet** of you (about 46 m; change with
`set DP_ZoneRadiusFeet to 200`) is protected from the other side: neither starts a fight with the other while
both are inside. Someone who walks out of the radius, unloads with a cell change, dies, or is blacklisted is
released at once and behaves normally again. It follows you as you move.

* Protects up to 40 people at a time; nobody is registered twice.
* Same-side fights, fights with creatures, bandits, the Thalmor or anyone outside the radius are left alone.
* Delegates count too: a delegate is protected from everyone in the radius.
* Whitelist (always eligible, e.g. a companion or envoy who is in neither faction) and blacklist (never
  protected), by actor or base record: `cqf DP_Quest WhitelistAdd <ref>`, `WhitelistRemove`, `BlacklistAdd`,
  `BlacklistRemove` (in the console, click the person first and use `cqf DP_Quest WhitelistAdd` with their
  ref id, which `prid` shows).
* A registry keeps, for each person, their side, their ranks in `CWImperialFaction` / `CWSonsFaction` and their
  aggression when they entered. On release the ranks are compared; the mod never changes them, so a difference
  means another mod or quest did, and it is logged as a restoration failure (not undone).
* There is no MCM: an MCM needs SkyUI and SKSE, and this mod is kept free of both. Settings are the console
  globals below (they are saved in your save game).

Debug logging (Papyrus log, `Documents\My Games\Skyrim VR\Logs\Script\Papyrus.0.log`, needs
`bEnableLogging=1` and `bEnableTrace=1` under `[Papyrus]` in `SkyrimVR.ini`). Every line starts with
`[DiplomaticPassage]`: `zone: detected`, `zone: registered ... side, ranks, aggression`,
`zone: protection activated`, `zone: ... left the radius` / `unloaded (cell change)` / `died`,
`zone: original behaviour restored`, `restored ... aggression`, and `RESTORATION FAILURE ...` if a value did
not come back. `set DP_Debug to 1` also shows a short on-screen count as people enter.

## How the hostility works (checked on the play PC, 2026-12-05)

Read-only check of `Skyrim.esm` and all 44 active plugins with `Tools/inspect_hostility.py`, plus a search of the
14,301 vanilla script sources:

* **The cause is one faction pair.** The only Imperial-vs-Stormcloak Enemy relation in the game is
  `CWImperialFactionNPC` (01C9FC) <-> `CWSonsFactionNPC` (01C9FD). `CWImperialFaction` (02BF9A) and
  `CWSonsFaction` (02BF9B), the factions dialogue and quests check, are **not** enemies of each other.
  `CWMissionScript` says it outright: "The xxxFactionNPCs are hostile to each other, often you may create
  soldiers who are not in the NPC faction so they don't aggro on each other".
* **Who is in them.** Ulfric (01414D) and Galmar (014128) are in `CWSonsFactionNPC`; Tullius (01327E) and Rikke
  (0132A1) in `CWImperialFactionNPC`. Every Solitude / Haafingar guard base (29 records, e.g.
  `GuardSolitudeImperialDay` 02E1F0) is in `CWImperialFactionNPC` plus `CWImperialFaction`, `IsGuardFaction`,
  `GuardFactionSolitude` and the Haafingar/Imperial crime factions. Elisif is in no civil-war faction.
* **Why they attack on sight.** The leaders are Aggressive/Foolhardy; guards take their aggression from the
  `LvlGuardImperial` / `LvlGuardSons` templates. Per the Creation Kit, Aggressive actors attack Enemy actors on
  sight. It is not crime (no bounty is involved) and not the player's relationship with Ulfric.
* **Personal grudges exist too.** `Relationship` records: Ulfric <-> Tullius **Foe**, Ulfric <-> Elisif Foe,
  Ulfric <-> Elenwen Foe (Ulfric <-> Galmar Ally, Tullius <-> Rikke Ally). The mod lifts a Foe to neutral while
  both are protected and puts it back afterwards.
* **No load-order surprises.** None of your 44 plugins overrides any of these factions or NPCs (only HearthFires
  touches two shop factions and SimpleStart touches Ralof).
* **Vanilla does the same thing this mod does.** `CWScript.pacifyAliasForSurrender` adds a surrendering soldier
  to `CWSurrenderTemporaryAllies` (Ally of both CW factions), stops combat, and leaves them in their `...NPC`
  faction; the sieges remove the faction again at the end. The civil-war finale is the only place vanilla
  removes someone from the `...NPC` factions (the defeated leader). `MQ302` (the peace council) only changes
  `MQ302CouncilFaction` toward the player. So this mod uses the surrender pattern: temporary **Ally** factions
  added through quest aliases, no removal, no `SetEnemy`/`SetAlly` on vanilla factions.

## What the mod does

All of it is actor-specific and undone when safe conduct ends:

1. **Alias factions (main mechanism).** Delegates are put into a quest alias that adds `DP_DelegateFaction`;
   Imperial and Stormcloak people near you are put into aliases that add `DP_HostFaction`. Delegates are allies
   of each other and of hosts (the same Ally pattern as vanilla's surrender faction). Hosts are **not** friends of each other, so an unregistered Stormcloak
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
* **Cell change / leaving**: people who unload or leave range are released at the next check (2 s), and a
  location change triggers a check at once.
* **Player death**: everything is restored on the spot; loading a save then brings back that save's own state.
* **Restores are verified**: after restoring aggression or a relationship the value is read back; a mismatch is
  counted (`Status` shows it) and logged as `RESTORATION FAILURE`.

## Settings (console)

| Global | Default | Meaning |
|---|---|---|
| `DP_CalmDelegates` | 1 | Delegates Unaggressive while protected |
| `DP_CalmHosts` | 0 | Nearby other-side personnel Unaggressive while in range |
| `DP_ScanRadius` | 6000 | How far from you (units, ~85 m) counterparts are covered. Max 8000 |
| `DP_MaxHours` | 0 | Auto-end safe conduct after this many game hours (0 = never) |
| `DP_ZoneRadiusFeet` | 150 | Diplomatic radius in feet (21.33 units per foot; capped at 8000 units = 375 ft) |
| `DP_CalmZone` | 0 | People inside the radius Unaggressive while inside |
| `DP_Debug` | 0 | 1 = short on-screen notes as people enter the radius |

Console functions: `cqf DP_Quest Status`, `Diagnose`, `StartDelegation`, `ToggleRadius`, `EndSafeConduct`,
`EmergencyRestore`, `ClearRoster`, `WhitelistAdd/Remove <ref>`, `BlacklistAdd/Remove <ref>`.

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

1. Save first. Go to Ulfric (`coc PalaceOfTheKings01`, or walk in).
2. Cast **Designate Delegate** at Ulfric (and Galmar). Expect "Joined the delegation (n delegates)".
3. Bring them to Solitude: make them follow (Mantella "follow me" or your follower framework), or for a quick
   test `prid <Ulfric ref>` then `moveto player` once you stand inside the Solitude gate.
4. **Control run first**: without safe conduct, the guards should attack Ulfric (confirms the problem in your
   load order). Reload the save.
5. Cast **Delegation Safe Conduct**. Expect "Delegation Safe Conduct in force for 2 delegates." Walk through
   the gate and down to Castle Dour. Expect: no guard draws on Ulfric or Galmar; they don't draw on guards.
6. Open the console and run `cqf DP_Quest Diagnose`. Expect "... none hostile". If it says some pairings are
   still enemies, run `set DP_CalmHosts to 1` and test again (report this result: it decides the default).
7. Unaffiliated check: find a Stormcloak soldier base with `help "Stormcloak Soldier" 4` and
   `player.placeatme <id>` near the guards. Expect the guards to attack *him* as normal.
8. Save, quit to desktop, reload: safe conduct still in force (step 5 behaviour), `cqf DP_Quest Status` shows
   the same counts.
9. Cast **End Safe Conduct**. Expect "Safe conduct ended". Ulfric's aggression is back
   (`prid <Ulfric>`, `getav aggression` shows the original value), and the guards attack him again.
10. Bilateral: register Tullius, take him to Windhelm with safe conduct, expect the same from the Stormcloak
    guards.
11. Diplomatic Radius: End Safe Conduct, cast **Diplomatic Radius**, place a Stormcloak soldier next to two
    Solitude guards. Expect no fight while all three are within 150 ft of you. Walk away (or
    `set DP_ZoneRadiusFeet to 20`): the log shows "left the radius" and "original behaviour restored", and they
    fight. Place a wolf (`player.placeatme 00023ABE`): the guards still kill it.

## Uninstall and save recovery

1. In game: cast **End Safe Conduct** (or `cqf DP_Quest EmergencyRestore`), wait for the message, save.
2. Quit, disable the mod in Vortex, Deploy. Load the save made in step 1.

If you removed the mod while safe conduct or the radius was still on: the two factions vanish with the plugin, so nobody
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
