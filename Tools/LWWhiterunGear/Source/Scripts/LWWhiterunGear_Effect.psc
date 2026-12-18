Scriptname LWWhiterunGear_Effect extends ActiveMagicEffect
{"Whiterun Gear": the target (the player for the self spell, the NPC for the target spell) gets the full
Whiterun guard kit (armour, full helmet, boots, Whiterun Guard's Shield) plus an Elven Mace, all equipped.
Items they already carry are equipped, not duplicated. Gauntlets are only added when the armour leaves the
hands bare. Vanilla items only (Skyrim.esm); form IDs checked against Skyrim.esm by tests/verify_ids.py.}

Int Property CuirassID = 0x02150D AutoReadOnly   ; ArmorGuardCuirassWhiterun    "Whiterun Guard's Armor"
Int Property HelmetID = 0x021615 AutoReadOnly    ; ArmorGuardHelmetFullWhiterun "Whiterun Guard's Helmet"
Int Property BootsID = 0x0A6D7F AutoReadOnly     ; ArmorStormcloakBoots, the boots in GuardWhiterunOutfitNoHelmetNoShield
Int Property GauntletsID = 0x0A6D7D AutoReadOnly ; ArmorStormcloakGauntlets, only when the hands slot is still empty
Int Property ShieldID = 0x0214E0 AutoReadOnly    ; ArmorGuardShieldWhiteRun     "Whiterun Guard's Shield"
Int Property MaceID = 0x0139A0 AutoReadOnly      ; ElvenMace "Elven Mace"

Int Property HandsSlot = 0x00000008 AutoReadOnly ; biped slot 33

Event OnEffectStart(Actor akTarget, Actor akCaster)
	If !akTarget || akTarget.IsDead() || akCaster != Game.GetPlayer()
		Return
	EndIf
	; weapon first so the one-handed mace takes the right hand and the shield the left
	Give(akTarget, MaceID)
	Give(akTarget, CuirassID)
	Give(akTarget, HelmetID)
	Give(akTarget, BootsID)
	If !akTarget.GetWornForm(HandsSlot)
		Give(akTarget, GauntletsID)
	EndIf
	Give(akTarget, ShieldID)
	If akTarget != akCaster
		Debug.Notification(akTarget.GetDisplayName() + " is kitted out in Whiterun gear.")
	EndIf
EndEvent

Function Give(Actor a, Int id)
	Form f = Game.GetFormFromFile(id, "Skyrim.esm")
	If !f
		Debug.Trace("[LWWhiterunGear] missing Skyrim.esm form " + id)
		Return
	EndIf
	If a.GetItemCount(f) < 1
		a.AddItem(f, 1, True)
	EndIf
	a.EquipItem(f, False, True)
EndFunction
