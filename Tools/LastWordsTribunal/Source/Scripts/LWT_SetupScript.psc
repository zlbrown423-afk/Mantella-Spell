Scriptname LWT_SetupScript extends Quest
{LWT_Setup (start-game enabled): gives the player the Convene Tribunal lesser power once, on a new game or the first
load with this plugin installed.}

Spell Property LWT_ConvenePower Auto

Event OnInit()
	Actor player = Game.GetPlayer()
	If !player.HasSpell(LWT_ConvenePower)
		player.AddSpell(LWT_ConvenePower, False)
	EndIf
EndEvent
