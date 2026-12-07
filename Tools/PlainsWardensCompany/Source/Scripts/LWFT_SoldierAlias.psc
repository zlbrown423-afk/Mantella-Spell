Scriptname LWFT_SoldierAlias extends ReferenceAlias
{The First Ten: activating one of the company opens his menu (inspect him, present armour, present a ring).}

LWFT_Quest Property Main Auto

Event OnActivate(ObjectReference akActionRef)
	If akActionRef == Game.GetPlayer()
		Main.SoldierMenuShow(GetActorReference())
	EndIf
EndEvent
