Scriptname DP_EndEffect extends ActiveMagicEffect
{Self spell: calls DP_QuestScript.CastEnd.}

DP_QuestScript Property Main Auto

Event OnEffectStart(Actor akTarget, Actor akCaster)
	If Main && akCaster == Game.GetPlayer()
		Main.CastEnd()
	EndIf
EndEvent
