Scriptname DP_RadiusEffect extends ActiveMagicEffect
{Self spell: calls DP_QuestScript.CastRadius.}

DP_QuestScript Property Main Auto

Event OnEffectStart(Actor akTarget, Actor akCaster)
	If Main && akCaster == Game.GetPlayer()
		Main.CastRadius()
	EndIf
EndEvent
