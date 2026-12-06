Scriptname LWStewardLedger_Book extends ObjectReference
{The Court Ledger of Dragonsreach. Opening it asks the Mantella server for the court's pages (treasury, petitions,
standing, reports, news); LWStewardLedger_Quest shows them once the book is closed.}

Event OnRead()
	Int handle = ModEvent.Create("LivingWorld_GovLedgerOpen")
	If handle
		ModEvent.PushString(handle, "all")
		ModEvent.PushBool(handle, True)   ; from the book: wait until it is closed
		ModEvent.Send(handle)
	EndIf
EndEvent
