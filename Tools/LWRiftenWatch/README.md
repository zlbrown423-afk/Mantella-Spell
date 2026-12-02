# LWRiftenWatch

Companion plugin for the Living World build of Mantella: the **Plains Wardens' Riften detachment**, undercover
Wardens who pass in public as Riften city guards (design doc
https://claude.ai/artifact/6YQwSqDFkZqA6KCFUkAFKH, phase 1).

* 12 persistent Warden actors (local IDs 0x810-0x81B, references 0x830-0x83B), waiting disabled in a small holding
  cell until the server posts them. The server posts 8 by default (`debug wardens deploy [N]`).
* Each Warden copies a vanilla Riften guard's factions, crime faction, class, voice type and outfit, so real guards
  treat them as one of their own, crimes go to the Rift's crime faction, and vanilla guard lines fire.
* One extra faction, `LWRW_CovertFaction`, with no reactions: scripts use it only to recognise a Warden. Their true
  allegiance, commander and secrets live in the Living World database, never in a game faction.
* Patrols: each actor has six "on duty at post K" sandbox packages and one "off duty" package. `LWRW_Quest` sets
  Variable06 (post + 1) and Variable07 (on duty) from the shifts the server sends at each conversation start
  (mod event `LivingWorld_WardensShifts`), and re-checks the hour once per game hour. No per-frame work.
* A Warden the server has not posted (or recalled, missing, dead) is disabled.

Master: Skyrim.esm only. Needs the Mantella-Spell build whose `MantellaConversation` sends
`LivingWorld_WardensShifts`, and the server with `MANTELLA_LW_WARDENS=1`.

Build: see `BUILD.md` (records are written from vanilla data read on the play PC, then Spriggit + Papyrus Compiler,
like LWGuardDuty). Not yet built or tested in game.
