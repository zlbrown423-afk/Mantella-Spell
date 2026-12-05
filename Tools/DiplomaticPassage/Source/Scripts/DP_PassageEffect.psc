Scriptname DP_PassageEffect extends ActiveMagicEffect
{Target spell: hands the actor it hit to DP_QuestScript.CastPassage. Not hostile: nobody is angered.}

DP_QuestScript Property Main Auto

Event OnEffectStart(Actor akTarget, Actor akCaster)
	If Main && akCaster == Game.GetPlayer()
		Main.CastPassage(akTarget)
	EndIf
EndEvent
