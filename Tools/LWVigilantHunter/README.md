# LWVigilantHunter

Brings back the Vigilant Vampire Hunter from the ZacharyLex1 playthrough as a permanent resident of the
Frostfruit Inn in Rorikstead, with her memory.

**Why she vanished.** She was a Dawnguard road-encounter spawn (runtime reference `FF001655` of
`Dawnguard.esm 0x034E6`, `DLC1_WESC_LvlVigilantOfStendarrNoCrimeFemaleEvenToned01`). The game deletes those
references once the encounter ends, so she cannot be resurrected or enabled from the console. Her memory was
never lost: Living World keeps her as npc 218 and Mantella keeps `ZacharyLex1/Vigilant Vampire Hunter - 001655`.

**What the plugin adds** (masters Skyrim.esm, Update.esm, Dawnguard.esm; no scripts):
* `LWVH_VigilantHunter` (NPC_, `xx000801`): a copy of `0x034E6`, Unique, no Respawn, the same name. Her template
  points at one vanilla Vigilant from the same leveled list (a female Nord with the Female Even Toned voice,
  melee preferred) instead of the list itself, so her face no longer re-rolls and comes with vanilla FaceGen.
  Her AI is a vanilla `DefaultSandboxEditorLocation` package: she sits, eats and wanders around the inn,
  and Mantella's Follow still overrides it.
* `LWVH_VigilantHunterRef` (ACHR, `xx000802`, persistent) in `RoriksteadFrostfruitInn` (`0x013870`), at the
  cell's heading marker.

**Her memory.** `rebind_vigilant.py` adds one `npc_ref_alias` row (the new reference is npc 218), copies the
save-timeline notes of her summary, and copies her Mantella folder to `Vigilant Vampire Hunter - 000802`.
`livingworld/memory/plants/ZacharyLex1_vigilant.json` (MantellaExtension) plants that the inn is now her post
and home. Nothing old is moved or deleted.

**Build** (anywhere with Python 3): `python -I extract.py "<SkyrimVR>\Data" out` reads the masters (read only),
then `python -I make_esp.py out LWVigilantHunter.esp [--template <NPC_ id>]` writes the plugin. `--template`
picks another face from the candidates it prints.

**Off switch:** disable the plugin. The old memory stays as it was.
