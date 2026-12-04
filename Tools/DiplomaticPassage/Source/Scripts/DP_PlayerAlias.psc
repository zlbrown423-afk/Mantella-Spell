Scriptname DP_PlayerAlias extends ReferenceAlias
{Player alias on DP_Quest: runs the load-game repair (interrupted restore, stopped session, missing spells).}

DP_QuestScript Property Main Auto

Event OnPlayerLoadGame()
	If Main
		Main.OnGameLoaded()
	EndIf
EndEvent
