Scriptname LWT_ConveneEffectScript extends ActiveMagicEffect
{Script effect of the Convene Tribunal lesser power: starts the tribunal where the player stands, or shows where it is.}

LWT_TribunalQuestScript Property Tribunal Auto

Event OnEffectStart(Actor akTarget, Actor akCaster)
	Tribunal.OnPowerCast()
EndEvent
