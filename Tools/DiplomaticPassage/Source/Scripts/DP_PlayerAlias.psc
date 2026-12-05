Scriptname DP_PlayerAlias extends ReferenceAlias
{Player alias on DP_Quest: load-game repair (interrupted restore, stopped session, missing spells), an immediate
re-check on every location change, and a full restore if the player dies.}

DP_QuestScript Property Main Auto

Event OnPlayerLoadGame()
	If Main
		Main.OnGameLoaded()
	EndIf
EndEvent

Event OnLocationChange(Location akOldLoc, Location akNewLoc)
	If Main
		Main.OnPlayerMoved()
	EndIf
EndEvent

Event OnDeath(Actor akKiller)
	If Main
		Main.OnPlayerDied()
	EndIf
EndEvent
