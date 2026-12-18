# LWWhiterunGear

A small standalone plugin: two spells, given to the player automatically, for the Spell Wheel.

* **Whiterun Gear (Self)**: you put on the full Whiterun guard kit.
* **Whiterun Gear (Target)**: the NPC you cast it at puts on the same kit (up to about 40 m).

The kit: Whiterun Guard's Armor, Whiterun Guard's Helmet (full), the boots Whiterun guards wear, the
Whiterun Guard's Shield and an Elven Mace. Gauntlets are added only if the armour leaves the hands bare.
Items already in the inventory are equipped instead of duplicated; everything is added silently and
equipped straight away. Conjuration, no magicka, either hand. The target is not angered.

Notes
* NPCs keep the gear in their inventory. A follower may switch back to their own outfit after a door or
  cell change (vanilla outfit reset; the Living World outfit manager handles that for followers).
* Vanilla items only. Master: Skyrim.esm. Needs SKSE (Actor.GetWornForm). No Mantella dependency.

Build on the play PC: `powershell -ExecutionPolicy Bypass -File build.ps1`. It first runs
`tests\verify_ids.py` against the game's Skyrim.esm (stops on a wrong form ID), then Spriggit + Papyrus
Compiler; the zip lands in `Dist\` for Vortex.

Static checks anywhere: `python tests/check_scripts.py`.
