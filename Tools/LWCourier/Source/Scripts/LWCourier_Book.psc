Scriptname LWCourier_Book extends ObjectReference
{The Sealed Letter a courier brings (LWCourier.esp). Opening it asks the Mantella server for the letters delivered to
the player; LWCourier_Quest shows them once the book is closed, and offers an answer for each that asks for one.}

Event OnRead()
	Int handle = ModEvent.Create("LivingWorld_CourierRead")
	If handle
		ModEvent.Send(handle)
	EndIf
EndEvent
