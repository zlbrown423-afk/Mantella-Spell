# The Last Words of the Empire: Whiterun tribunal (milestone 1)

`LastWords_Tribunal.esp`, prefix `LWT_`. Skyrim VR (1.4.15), vanilla Papyrus only, no SKSE needed.
Master: `Skyrim.esm` only. No vanilla record is overridden (checked by `tests/check_plugin.py`).
Design doc: https://claude.ai/artifact/Lwq9AK4CADfK8YUd5YbUZb

Milestone 1 scope: General Tullius and Olfrid Battle-Born are positioned in Whiterun and the player can hold the
declaration dialogue and give a verdict. No crowd, no guards, no execution yet (milestones 2 to 4).

## How to play it

1. Load a save. A new lesser power, **Convene Tribunal**, is added once (quest `LWT_Setup`).
2. Stand in the Whiterun street where the tribunal should be held (for example in front of the Gildergreen, facing
   the spot) and cast it. It refuses inside buildings, outside Whiterun, during a city battle (`CWSiege` /
   `CWFinale`), if Tullius is dead, or if he was already judged.
3. Two markers are placed in front of you: Tullius stands 300 units ahead, Olfrid 420 ahead and 260 to the right.
4. Tullius is moved, unseen, into the Dragonsreach dungeon (`LWT_TulliusCaptured` = 1). Once you are more than 1500
   units from the jail exit beside Dragonsreach (or after 60 s), he appears there and walks, hands bound, to his
   mark. Olfrid walks to his. A stuck walk is finished by placing Tullius on his mark (180 s if he is out of
   sight, 360 s otherwise).
5. When Tullius reaches his mark (stage 40) talk to him:
   - "General Tullius. Whiterun has gathered to hear you." then the offer, then "Then Whiterun watches you die..."
     After that line he says "the Empire is dead" (`LWT_TulliusDeclared` = 1; `LWT_OlfridWitnessed` = 1 if Olfrid
     is loaded and within 2500 units).
   - Then "I have decided your fate." and pick: release, imprison, or the block.
6. Verdicts:
   - **Release** (`LWT_Verdict` 1, `LWT_TulliusReleased` 1): he walks off toward Castle Dour; once out of the loaded
     area he is sent home and the quest closes.
   - **Imprison** (`LWT_Verdict` 2, `LWT_TulliusImprisoned` 1): he is moved to the Dragonsreach dungeon and held
     there by `LWT_CustodyQuest`.
   - **The block** (`LWT_Verdict` 3): milestone 1 has no execution framework yet, so he is held in the dungeon like
     an imprisoned Tullius, sentence on record. `LWT_TulliusExecuted` stays 0 until milestone 4.
7. Hitting Tullius during the tribunal, or his death, ends it (stage 95, "collapsed into violence").
8. Cast the power again at any time to see where the tribunal stands.

Console helpers: `sqv LWT_TribunalQuest` (Phase, stage, aliases), `getglobalvalue LWT_Verdict`,
`stopquest LWT_CustodyQuest` (frees an imprisoned Tullius; he walks home), `cqf LWT_CustodyQuest FreePrisoner`
(sends him home at once).

## Records

| Record | Form | Purpose |
| --- | --- | --- |
| `LWT_TribunalQuest` | xx000800 | Controller, priority 40 (below Mantella). Aliases Tullius, Olfrid, HoldingMark, ExitMark, TulliusMark, OlfridMark |
| `LWT_Words` | xx000801 | Start-game enabled, holds the dialogue (short editor id so voice file names never truncate) |
| `LWT_CustodyQuest` | xx000802 | Keeps an imprisoned / condemned Tullius in the dungeon |
| `LWT_Setup` | xx000803 | Start-game enabled, gives the power |
| 8 globals | xx000810-817 | Persistent record: Captured, TribunalStarted, Declared, Released, Imprisoned, Executed, OlfridWitnessed, Verdict |
| 5 packages | xx000820-824 | Vanilla Sandbox template, walk then stand; conditions read `::Phase_var` of the quest script |
| `LWT_ConvenePower` / `LWT_ConveneEffect` | xx000831 / xx000830 | Lesser power, script effect |
| 2 branches, 7 topics, 7 infos | xx000840-866 | Declaration dialogue; every line needs the speaker to be Tullius (GetIsID 01327E) and the right Phase |

Phase (script property read by packages and dialogue): 0 idle, 1 in the dungeon, 2 walking to the mark,
3 assembled, 4 declared, 5 released and walking home.
Stages: 10 convened, 20 custody, 30 escort, 40 assembled, 50 offer, 60 declaration, 70 released, 80 imprisoned,
90 condemned, 95 interrupted, 200 closed.

Vanilla forms used (Skyrim.esm): Tullius ref 000198BA / base 0001327E, Olfrid ref 0001A687,
WhiterunPrisonMarker 000267E4, jail exterior marker 000267E5, CWSurrenderTemporaryAllies 00020F73 (alias faction on
Tullius so he does not fight a Stormcloak player), CWSiege 000954E1, CWFinale 000D1444, Whiterun location 00018A56,
XMarkerHeading 00000034, OffsetBoundStandingStart 000B600A, IdleForceDefaultState 00086840, Sandbox package template
0001C254, VoiceEquip 00025BEE. They were read from the play PC's game files or the repo's earlier plugins; see the
design doc for each source.

## Voice

The lines have no recorded voice. `build_yaml.ps1` writes a silent `.wav` per line, sized to the text, under
`Sound\Voice\LastWords_Tribunal.esp\MaleUniqueTullius\` so the subtitle stays up long enough to read. The voice type
name `MaleUniqueTullius` comes from Mantella's character table and is **unverified** against Skyrim.esm: if the lines
flash past in game, that folder name is wrong.

## Build

- Play PC: `powershell -File Tools\LastWordsTribunal\build.ps1` (Spriggit + Papyrus compiler, zip in `Dist\`).
- Static checks (CI): `python Tools/LastWordsTribunal/tests/check_scripts.py`.
- Plugin check (needs pwsh + spriggit, or `--esp Build\LastWords_Tribunal.esp --sound Sound`):
  `python Tools/LastWordsTribunal/tests/check_plugin.py`.

## Not verified yet (needs the game)

- Tullius walking from the jail exterior marker through Whiterun to the mark (navmesh, the Dragonsreach steps).
- The bound idle staying on while he walks and stands; the Sandbox "stand" inputs keeping him in place.
- The voice type folder name (see above) and the declaration lines showing in VR dialogue.
- Placing a released Tullius back at Castle Dour.
