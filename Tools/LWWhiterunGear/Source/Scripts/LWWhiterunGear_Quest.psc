Scriptname LWWhiterunGear_Quest extends Quest
{"Whiterun Gear": gives the player both spells once (self + target), so they can go on the Spell Wheel.}

Spell Property GearSelf Auto
Spell Property GearTarget Auto

Event OnInit()
	If !IsRunning()
		Return
	EndIf
	Actor player = Game.GetPlayer()
	If GearSelf && !player.HasSpell(GearSelf)
		player.AddSpell(GearSelf, True)
	EndIf
	If GearTarget && !player.HasSpell(GearTarget)
		player.AddSpell(GearTarget, True)
	EndIf
EndEvent
