# LWRiftenWatch 0.1.0 build spec

Built on the play PC (dolphin) in one Remote Control step, with Skyrim VR and Mantella closed. Nothing here is
guessed from memory: every vanilla form is read from Skyrim.esm first (SSEEdit 4.1.5f or the lw-tools Python
reader), and written into `scan/riften_guard.json` with the plugin file it came from.

## 1. Read from Skyrim.esm (scan)

1. The vanilla Riften city guard actor template the generic guards use (search NPC_ records whose name is
   "Riften Guard"; take the one the leveled list LCharGuardRiften* points at). Record: race(s), class, voice
   types (male/female), the full faction list with ranks, crime faction, default outfit, sleeping outfit, AI data
   (aggression, confidence, assistance, morality), combat style, and any template flags.
2. The faction whose membership vanilla guard dialogue tests (expected: IsGuardFaction, check the conditions of a
   generic guard line such as "I used to be an adventurer like you"). It must be in the list from step 1.
3. Seven references in RiftenWorld, all persistent and navmeshed, for the posts in the data file's order:
   marketplace, canal_docks (lower canal walkway near the docks gate), mistveil_keep (courtyard outside the keep
   doors), bee_and_barb (square outside the inn), ratway_entrance (canal walkway by the Ratway door), city_gate
   (inside the main gate), plus one off-duty spot (near the Bee and Barb or the guard barracks door). Prefer
   existing XMarkerHeading / patrol idle markers; record FormID, cell, position. Write the post FormIDs back into
   `livingworld/wardens/data/detachments.json` ("marker") in the server repo.

## 2. Records (local IDs, master Skyrim.esm)

| ID | Type | EditorID | Notes |
| --- | --- | --- | --- |
| 0x800 | QUST | LWRW_Quest | start game enabled, run once off, script LWRW_Quest (properties below), alias 0 Player (unique actor PlayerRef, script LWRW_PlayerAlias) |
| 0x801 | FACT | LWRW_CovertFaction | no relations, no flags besides "hidden from PC" |
| 0x802 | CELL | LWRW_HoldingCell | small interior (copy of an empty vanilla test cell shell), lighting template default |
| 0x803 | STAT ref | LWRW_HoldingMarker | XMarkerHeading placed in 0x802 |
| 0x804-0x80A | PACK | LWRW_PostPkg0..5, LWRW_OffDutyPkg | Sandbox, radius 384, location = the post's reference from step 1.3; conditions on the subject: GetActorValue Variable06 == K+1 AND GetActorValue Variable07 == 1 (posts); off duty: Variable07 == 0 |
| 0x810-0x81B | NPC_ | LWRW_Warden01..12 | names from detachments.json; copy of step 1 (factions + ranks, crime faction, class, voice type by sex, outfits, AI data) + LWRW_CovertFaction rank 0; Unique + Essential OFF + Protected ON; no template link (so a guard overhaul cannot rewrite them); packages 0x804-0x80A in that order, then the guard's own packages |
| 0x830-0x83B | ACHR | refs of 0x810-0x81B | placed in 0x802 at the holding marker, Persistent, Initially Disabled |

`LWRW_Quest` properties: Wardens = 0x830..0x83B in order; PostMarkers = the six post references (step 1.3, order
as the data file); OffDutyMarker = the off-duty reference; HoldingMarker = 0x803; CovertFaction = 0x801.

## 3. Build

Same toolchain as LWGuardDuty: write the records as Spriggit YAML under `Plugin/`, `spriggit` deserialize to
`LWRiftenWatch.esp`, compile `Source/Scripts/*.psc` against the vanilla script sources
(`D:\ModdingTools\VanillaScripts`) plus SKSE's StringUtil, zip `LWRiftenWatch-0.1.0.zip` with `Scripts/*.pex`
and the .esp into `Dist\`, install through Vortex (Data copies are hardlinks), enable after Mantella.esp.

Also compile `MantellaConversation.psc` from this repo (adds `LivingWorldWardens`), into the Mantella Vortex
staging folder, backup first.

## 4. In-game test (needs the player)

1. Start the server with `MANTELLA_LW_WARDENS=1`, talk to anyone, say "debug wardens deploy". Next conversation
   start sends the shifts.
2. Go to Riften: eight Wardens at their posts in Riften guard kit, two at the market (one by day, one by night).
3. Watch one at a post through a shift change: the night Warden comes on at 8 pm, the day one goes off duty.
4. Commit a small crime near a Warden: they react like a guard (bounty in the Rift), real guards do not fight them.
5. Talk to a Warden alone: they speak as a Warden to you. Talk with Mjoll present: they stay a plain guard.
6. Save, load: the Wardens stay at their posts; "debug wardens recall" then a new conversation disables them.
