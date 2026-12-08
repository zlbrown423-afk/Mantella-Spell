Scriptname LWCourier_PlayerAlias extends ReferenceAlias
{Player alias on LWCourier_Quest: each location change is the courier network's heartbeat (a poll, at most twice a
minute), and a Sealed Letter arriving in the player's inventory is the courier's hand-over.}

LWCourier_Quest Property Main Auto

Event OnPlayerLoadGame()
	If Main
		Main.Listen()
	EndIf
EndEvent

Event OnLocationChange(Location akOldLoc, Location akNewLoc)
	If Main
		String where = ""
		If akNewLoc
			where = akNewLoc.GetName()
		EndIf
		Main.Poll(where)
	EndIf
EndEvent

Event OnItemAdded(Form akBaseItem, Int aiItemCount, ObjectReference akItemReference, ObjectReference akSourceContainer)
	If Main && akBaseItem == Main.Letter
		Main.Received()
	EndIf
EndEvent
