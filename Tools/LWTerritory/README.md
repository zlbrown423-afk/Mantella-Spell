# LWTerritory

Companion plugin for the Living World build of Mantella: **who holds the Whiterun camps**, owned by the game.
The server (`livingworld/territory/`, flag `MANTELLA_LW_TERRITORY=1`) only mirrors what this reports and never
moves a soldier or changes an owner.

## What it does
* The 8 Whiterun sites (Halted Stream, Silent Moons, White River Watch, Redoran's Retreat, Valtheim Keep,
  Swindler's Den, Rannveig's Fast, Graywinter Watch) start as bandit-held. When a camp is cleared
  (`Location.IsCleared`) it is empty for 3-7 game days, then a roll per site weight decides whether the **Thalmor**
  take it (retries every 3 days). A garrison is 4 soldiers (slot 0 an officer, the one with an identity on the
  server), banner and rod placed, the vanilla bandit refs in the cell disabled so the camp does not refill.
* **Warn first**: Thalmor are wary, not hostile. Stay 60 s (or attack, or kill one) and they all turn on you.
* **Clearing** them again records a 14-day reclamation cooldown (+ up to 7 days); nobody comes back before it,
  then the Thalmor reclaim. Away from a site the Thalmor reinforce (+1 per 3 days up to 4) as numbers only; a
  thin forgotten garrison (<= 2 after 40 days) withdraws.
* **Plains Wardens**: the power **Raise the Standard** (Powers menu) opens a menu: raise the standard on a cleared
  camp you stand in, stand down, inspect, post the person you face (up to 6 per holding), make them commander
  (one per holding), release, send to another holding. One slot per person across all holdings, so no
  duplicates. State lives in this quest's script variables, so it travels with the save.
* Soldiers are only put in the world while you are at the site. Between visits a garrison is numbers.

## Reports to the server
Mod event `LivingWorld_Territory` (string = record body, float 1 = add witnesses, form = the soldier) handled by
`MantellaRepository.OnLivingWorldTerritory`, which adds the header and queues it in `mantella_lw_events`.
Site vias: occupied, reinforced, cleared, withdrawn, established, contested, abandoned. Garrison vias: assign,
recall, dead, transfer.

## Testing
Skyrim VR's console has no `cqf`, so there are two ways in:
* **Say it** in any Mantella conversation (0.4.0, needs the server with `MANTELLA_LW_TERRITORY=1`; the NPC does not
  hear it): `debug territory occupy halted stream` (any camp name; none named = the camp you stand in, else Halted
  Stream), `debug territory clear <camp>`, `debug territory status`, `debug territory reset`. The server sends
  `verb|site index` with the NPC's next line; `MantellaConversation` passes it on as mod event
  `LivingWorld_TerritoryDo`, which this quest handles (`DoOrder`). The plugin record is unchanged from 0.3.0.
* The power's menu has **Debug tools** (show every camp, occupy this camp now, drive the Thalmor out, reset all camps).

Old console notes (do not work without `cqf`):
`cqf LWTerritory_Quest DebugStatus` | `DebugSetOwner <site 0-7> <0 none, 2 thalmor, 3 wardens>` |
`DebugOccupyNow <site>` | `DebugReset` (removes every soldier and prop this made, camps back to bandit).
Tunables are script properties: `Enabled`, `ThalmorStrength`, `CooldownDays`, `ReclaimExtraDays`,
`OccupyDelayMinDays/MaxDays`, `ReinforceEveryDays`, `WithdrawAfterDays`, `WarnSeconds`, `SpawnRing`.

## Known limits (first build, untested in game)
* Posted people and soldiers are leashed: further than `LeashRadius` (1400) from the camp marker, not fighting and not following you, they walk back; they also patrol within `PatrolRadius` (450). The anchor is the camp's map marker, matched by name; Swindler's Den and Rannveig's Fast are interiors, so their
  garrison stands at the entrance. A site whose marker is not found simply gets no bodies (numbers only).
* The Wardens' banner art and the 8-soldier musterable pool are not in yet (banner needs a texture-swapped static
  from the heraldry plugin; the pool needs a guard base to be looked up). Posted people walk to the holding and
  then follow their own AI; full duty packages come later.
* Thalmor tent and supply chest are not placed (no verified vanilla forms); supplies are not modelled.

Build on the play PC: `powershell -ExecutionPolicy Bypass -File build.ps1` (generates the YAML, Spriggit, Papyrus
compile, zip in `Dist\`). Needs the Mantella-Spell build with `OnLivingWorldTerritory` in MantellaRepository
(compile MantellaRepository). Master: Skyrim.esm only. Turn off: disable the plugin in Vortex.
