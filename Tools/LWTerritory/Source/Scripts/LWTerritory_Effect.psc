Scriptname LWTerritory_Effect extends ActiveMagicEffect
{"Raise the Standard": opens the Plains Wardens holdings menu (LWTerritory_Quest.OpenMenu).}

Quest Property TerritoryQuest Auto

Event OnEffectStart(Actor akTarget, Actor akCaster)
	If akCaster != Game.GetPlayer()
		Return
	EndIf
	LWTerritory_Quest q = TerritoryQuest as LWTerritory_Quest
	If q
		q.OpenMenu()
	EndIf
EndEvent
