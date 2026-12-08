Scriptname LWRadiantToggle_Effect extends ActiveMagicEffect
{The "Radiant Chatter" lesser power was cast: ask the Living World build of Mantella to flip its Radiant Dialogue
switch (nearby NPCs talking among themselves). MantellaRepository (OnLwRadiantToggle) does the flip and shows
"Radiant chatter ON/OFF".}

Event OnEffectStart(Actor akTarget, Actor akCaster)
	Actor player = Game.GetPlayer()
	If akCaster != player
		Return
	EndIf
	player.SendModEvent("LivingWorld_RadiantToggle")
EndEvent
