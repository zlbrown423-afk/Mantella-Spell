Scriptname DP_DelegationEffect extends ActiveMagicEffect
{Self spell: calls DP_QuestScript.CastDelegation.}

DP_QuestScript Property Main Auto

Event OnEffectStart(Actor akTarget, Actor akCaster)
	If Main && akCaster == Game.GetPlayer()
		Main.CastDelegation()
	EndIf
EndEvent
