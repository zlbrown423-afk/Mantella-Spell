# LWRadiantToggle

A tiny companion plugin for the Living World build of Mantella: one lesser power, **Radiant Chatter**, given to the
player automatically. Casting it switches Mantella's **radiant dialogue** (nearby NPCs starting conversations among
themselves) on or off, with a notification:

* `Radiant chatter ON: nearby NPCs will talk among themselves.`
* `Radiant chatter OFF: nearby NPCs stay quiet.` If a radiant talk is already going on near you, it ends at once.
  A conversation **you** are part of is never touched.

It flips the very same switch as the MCM *Radiant Dialogue* toggle and the radiant hotkey, so the MCM page always shows
the true state, and the choice is saved with your game. Distance, frequency and "NPCs approach the player" stay in the
MCM; the power only turns radiant chatter on and off.

Put it on the Spell Wheel: it is a power, so it sits in the voice slot and never takes a weapon or spell out of your
hands. Spell Wheel VR (Shizof) only shows favorited items by default: favorite *Radiant Chatter* in the Magic menu and
turn on *Favorite Powers* (or *All Powers*) for your hand in its MCM, *Types* page.

The power only sends the mod event `LivingWorld_RadiantToggle`; `MantellaRepository` (Mantella-Spell,
`OnLwRadiantToggle` / `LwToggleRadiant`) does the rest. No server change. Master: Skyrim.esm only.

Build on the play PC: `powershell -ExecutionPolicy Bypass -File build.ps1` (Spriggit + Papyrus Compiler, the
same tools as LWToneWheel). The zip lands in `Dist\` for Vortex. Also compile `MantellaRepository.psc`.

Static checks (any machine with Python 3): `python tests/check_scripts.py`.
