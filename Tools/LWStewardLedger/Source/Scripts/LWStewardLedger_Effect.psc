Scriptname LWStewardLedger_Effect extends ActiveMagicEffect
{The "Court Business" power: a menu of the ledger's sections (VR-friendly: a message box with buttons), then the
chosen section's pages from the Mantella server.}

Message Property SectionMenu Auto   ; LWStewardLedger_Menu: Treasury, Petitions, Standing, Reports, News, Close

Event OnEffectStart(Actor akTarget, Actor akCaster)
	If !SectionMenu
		Return
	EndIf
	Int pick = SectionMenu.Show()
	String section = ""
	If pick == 0
		section = "treasury"
	ElseIf pick == 1
		section = "petitions"
	ElseIf pick == 2
		section = "standing"
	ElseIf pick == 3
		section = "reports"
	ElseIf pick == 4
		section = "news"
	EndIf
	If section == ""
		Return
	EndIf
	Int handle = ModEvent.Create("LivingWorld_GovLedgerOpen")
	If handle
		ModEvent.PushString(handle, section)
		ModEvent.PushBool(handle, False)
		ModEvent.Send(handle)
	EndIf
EndEvent
