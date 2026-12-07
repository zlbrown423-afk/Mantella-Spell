Scriptname LWFT_BusinessEffect extends ActiveMagicEffect
{The First Ten: the "Company Business" power. Every step of Phase B can be done from here, without Mantella.}

LWFT_Quest Property Main Auto

Event OnEffectStart(Actor akTarget, Actor akCaster)
	Main.BusinessMenuShow()
EndEvent
