Scriptname DP_ProtectedAlias extends ReferenceAlias
{On every DP_SessionQuest alias (delegates and nearby hosts). Reports combat and death to DP_QuestScript so a
fight between two protected people is stopped at once instead of at the next 2-second tick.}

DP_QuestScript Property Main Auto

Event OnCombatStateChanged(Actor akTarget, Int aeCombatState)
	If aeCombatState == 1 && akTarget && Main
		Main.OnProtectedCombat(GetActorRef(), akTarget)
	EndIf
EndEvent

Event OnDeath(Actor akKiller)
	If Main
		Main.OnProtectedDeath(GetActorRef())
	EndIf
EndEvent
