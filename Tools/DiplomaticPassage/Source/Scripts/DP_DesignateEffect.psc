Scriptname DP_DesignateEffect extends ActiveMagicEffect
{Target spell: hands the actor it hit to DP_QuestScript.CastDesignate. Not hostile: nobody is angered.}

DP_QuestScript Property Main Auto

Event OnEffectStart(Actor akTarget, Actor akCaster)
	If Main && akCaster == Game.GetPlayer()
		Main.CastDesignate(akTarget)
	EndIf
EndEvent
