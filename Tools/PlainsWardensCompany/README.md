# PlainsWardensCompany: The First Ten (Phase B)

The Whiterun Company of the Plains Wardens: ten soldiers, five of the Legion (silver rings) and five Stormcloaks
(gold rings), in Whiterun guard armour. Phase B covers the armour commission with Adrianne Avenicci, the muster,
the presentation of armour and rings, the address, and Idolaf Battle-Born's first lesson (a fist bout).

The plugin works on its own (no Mantella needed) through the lesser power **Company Business**. With the Living
World build of Mantella and `MANTELLA_LW_COMPANY=1` on the server, every step also becomes a "company" record
(each person remembers only what they saw or were told), and the player's words can ask for a step.

## Records (master: Skyrim.esm only)

| Form | Record | What |
|---|---|---|
| xx000800 | QUST `LWFT_Quest` | "The First Ten". Aliases: 0 Player, 1-10 soldiers (camp package), 11 muster ground, 12 instructor |
| xx000801 | FACT `LWFT_CompanyFaction` | Friend to PlayerFaction and GuardFactionWhiterun. Not a crime faction, not a civil-war faction |
| xx000802-808 | GLOB | `LWFT_PricePerSet` (0 = from item values), `LWFT_LabourMult` 1.25, `LWFT_LeadDays` 7, `LWFT_MatsDiscount` 0.25, `LWFT_HaggleMax` 0.15, `LWFT_Notify` 1, `LWFT_Camp` 1 |
| xx000809-80D | MESG | quote, business, soldier, pay, ring menus |
| xx00080E / 80F | MGEF / SPEL | Company Business (lesser power) |
| xx000810-819 | NPC_ | the ten (same IDs as the server's `company.json`), each templated (Use Traits) on a vanilla NPC that has FaceGen |
| xx000820 | PACK `LWFT_CampPkg` | sandbox 1500 units around the muster ground while `LWFT_Camp` = 1 |

Change a global with the console, e.g. `set LWFT_LeadDays to 3`, `set LWFT_Notify to 0`.

## How it plays

1. **Commission** (stage 10-40). Near Adrianne at Warmaiden's: Company Business > Commission. Quote = Whiterun
   guard set (cuirass, helmet, boots, shield, steel sword) at the items' value x 1.25, x10, plus 5 silver and
   5 gold rings (3,025 gold with vanilla values). "With my own steel" (30 steel ingots, 10 iron, 20 leather
   strips) takes 25% off and 2 days. One haggle (Speech decides). Half paid on accepting; a game-time timer
   (no polling) marks it ready; pay the balance and inspect at Warmaiden's.
2. **Muster** (stage 40-50). Outdoors in Whiterun Hold: Company Business > Muster. The ten are placed once
   (persistent; never a second copy) in two mixed ranks facing you, held still for the ceremony. A marker at
   the spot becomes the muster ground and camp.
3. **Presentation** (stage 50-60). Activate each man: present armour (his old Legion or Stormcloak kit is taken
   off) and a ring. Which ring is your choice: giving a Stormcloak a silver ring is noticed.
4. **Address** (stage 60-70). With at least 3 of them within 15 m: Company Business > Address (or say it to them
   in a Mantella conversation). They are released to camp.
5. **Idolaf** (stage 70-100). Near Idolaf: Company Business > Training (or ask him in a Mantella conversation).
   He comes to the muster ground at 8 the next morning (moved there only while not loaded). Training again
   there starts the brawl (the game's own favour brawl). The lower health share decides who won.

## Mantella hooks (in this repository's MantellaRepository / MantellaConversation)

* Plugin to server: `SendModEvent("LivingWorld_Company", "via=...|...", 1.0 = with witnesses)` on the person the
  step is about. `MantellaRepository.OnLivingWorldCompany` queues it as a `type=company` record.
* Server to plugin: response key `mantella_lw_company_do` (quote / session / muster / address) becomes the mod
  event `LivingWorld_CompanyDo` with the step as strArg.

## Build (play PC)

`powershell -ExecutionPolicy Bypass -File build.ps1` > `Dist\PlainsWardensCompany-0.1.0.zip` for Vortex.
Before that, `python tests\check_plugin.py` (static checks; also runs in the cloud). After the build,
`python tests\check_plugin.py --roundtrip` checks Spriggit kept every key.

## Assumptions and limits

* Rings are the vanilla Silver Ring and Gold Ring; no new ARMO and no OTFT records. Kit is given with
  AddItem/EquipItem; old kit is removed (not handed to the player).
* The template NPCs' races are expected to match the roster (Imperial x3, Breton x1, Nord x6). Verify on the PC;
  Mantella's character overrides match by race.
* The bout winner is read from the lowest health share each side fell to (the brawl quest does not report it).
* Phase C (drills, patrols, evaluation) adds stages after 100; the quest is never stopped (that would clear the
  soldiers' aliases).
