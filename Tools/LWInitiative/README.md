# Companion initiative (game side)

Companions speak up on their own: about the city you just walked into, the rain, the fifth chest you emptied, the
pocket you picked in front of a guard, a face they know across the square, or something you said yesterday. The
server decides (MantellaExtension `livingworld/initiative`, switch `MANTELLA_LW_INITIATIVE=1`); this side only
measures and starts the talk. There is no plugin: the code lives in Mantella's own scripts.

* `MantellaListenerScript.LivingWorldInitiativeTick` (in the listener's update, every radiant interval): while no
  conversation runs and the server said the feature is on, sends a poll at most as often as the server asks.
  `OnLocationChange` and `OnPlayerLoadGame` note the place change and the load time.
* `MantellaConversation.LivingWorldInitiativePoll`: the place, weather class, player state (combat, sneaking,
  weapon drawn, swimming, mounted, menu, intimate scene nearby), 16 `Game.QueryStat` counters, up to 3 followers
  near the player (distance, line of sight to the player, busy) and up to 8 people within 20 m (who of the
  followers can see each one, hostile, dead), and how many bystanders can see the player. Children are left out.
* `MantellaConversation.LivingWorldInitiativeReply`: when the server picks a companion, starts the one-on-one
  conversation (the server makes the companion speak first) and walks them over when they are more than 6 m off.
* Reply `mantella_lw_remark_unanswered` (to a player input request): the player let the remark pass, so the game
  sends its normal end request.
* `MantellaRepository`: `LivingWorldInitiativeOn` (from the conversation start reply key
  `mantella_lw_initiative_on`), `LwInitNextPoll`, `LwInitPeopleNear`, `LwInitQuiet`.

Install: compile `MantellaListenerScript.psc`, `MantellaConversation.psc` and `MantellaRepository.psc` (no ESP
change). Static checks: `python Tools/LWInitiative/tests/check_scripts.py`.

Unverified until played: the `Game.QueryStat` names in VR (names from the General Stats menu; an unknown name
reads 0), `HasLOS` from a follower, and the remark ending after a few seconds of silence (mic input only: with
push-to-talk or typed input an unanswered remark stays open until you walk away or end it).
