# LWCourier

A small companion plugin for the Living World build of Mantella: the game side of the **courier network**
(MantellaExtension `livingworld/courier`, design doc https://claude.ai/artifact/2DCCBcZnpLRFFJEfFZXg5t).

People in the world decide on their own to write to you: Ulfric wanting your counsel on a Legion proposal, the Jarl
summoning his clerk after a bad week at court, a Wardens soldier who saw your camp fall, an old friend you have not
seen in three weeks. The server decides who writes, why, and when a letter could reach you. This plugin is the
courier service:

* On each **location change** it asks the server which letters are ready (at most twice a minute).
* It puts one **Sealed Letter** in the **vanilla courier's** satchel (`WICourier`). Every ready letter rides with it,
  and the courier finds you at a later location change, outside dungeons, like any vanilla letter. More letters
  ready while one is on the road ride with that one.
* When the Sealed Letter reaches you, every letter it carries is delivered. A **critical** letter is shown at once.
* **Read the Sealed Letter** and close it: each letter follows as a message box. For a letter that asks for an
  answer you choose: *I will come*, *Ask for a later meeting*, *Decline*, *Write back* (*I agree*, *Urge caution*,
  *I disagree*, *Ask for more facts*) or *Set it aside*. Unanswered past its deadline, the sender takes it as
  ignored. Reading again later shows letters still waiting for an answer, or the last few.
* A summons you accepted is a journal objective, **Summons: Answer the summons of <name>**, with a map marker on the
  sender. Talk to them (a normal Mantella conversation) and it is settled; they bring up why they wrote.
* A Sealed Letter still with the courier after 5 days is sent again; the server counts the tries (lost after three).
* With no vanilla courier quest to be found (a mod replaced it) the letter is handed over at once with
  "A courier finds you."

How it fits together: at each conversation start the server sends `mantella_lw_courier_on`; `MantellaConversation`
passes the world id and port on as `LivingWorld_CourierHello`. From then on `LWCourier_Quest` sends its own requests
(`mantella_lw_courier`, step in `mantella_lw_courier_op`: poll, dispatched, received, read, answer) and reads the
replies (`mantella_lw_courier_reply`) straight from SKSE_HTTP, outside conversations. Master: Skyrim.esm only.
`MANTELLA_LW_COURIER=1` on the server switches the network on (off by default: nothing is ever ready).

Records (ESL-sized, form IDs from 0x800): quest `LWCourier_Quest` (start-game enabled, player alias with
`LWCourier_PlayerAlias`), book `LWCourier_Letter` ("Sealed Letter"), messages `LWCourier_Answer` and
`LWCourier_Stance`, journal quest `LWCourier_Summons` (three sender aliases, objectives 10/20/30).

Build on the play PC: `powershell -ExecutionPolicy Bypass -File build.ps1`. It reads Skyrim.esm once with
`find_courier.py` (the `WICourier` quest's form ID and a vanilla letter's look, kept in `courier.json`, so neither is
guessed), then Spriggit + Papyrus Compiler as for LWStewardLedger; `WICourierScript.psc` must be among the vanilla
script sources. The zip lands in `Dist\` for Vortex. It needs the Mantella-Spell build with `LivingWorldCourierHello`
in `MantellaConversation`.

Checks without the game: `python tests/check_scripts.py` (block balance, calls, SKSE_HTTP functions, YAML-filled
properties, mod events, server keys).

Server test commands, said in a conversation: `debug courier write counsel` (the person you talk to writes you a
letter, ready at once; also royal, military, invitation, warning, emergency, private, personal), `debug courier
status`, `debug courier tick`. Change location to make the courier come.

Console: `help "Sealed Letter" 4`, `player.additem <prefix>000801 1` (reading it then shows the delivered letters).
