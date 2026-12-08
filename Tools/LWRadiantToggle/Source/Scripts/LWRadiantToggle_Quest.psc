Scriptname LWRadiantToggle_Quest extends Quest
{Living World radiant chatter toggle: gives the player the "Radiant Chatter" lesser power once, so it can go on the
Spell Wheel. Casting it switches Mantella's radiant NPC-to-NPC conversations on or off.}

Spell Property RadiantChatter Auto

Event OnInit()
	If !IsRunning()
		Return
	EndIf
	Actor player = Game.GetPlayer()
	If RadiantChatter && !player.HasSpell(RadiantChatter)
		player.AddSpell(RadiantChatter, False)
	EndIf
EndEvent
