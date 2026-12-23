Scriptname LWT_CustodyQuestScript extends Quest
{LWT_CustodyQuest: keeps an imprisoned or condemned Tullius in the Dragonsreach dungeon with one alias package.
Console: stopquest LWT_CustodyQuest frees him (he walks home); cqf LWT_CustodyQuest FreePrisoner sends him home at once.}

ReferenceAlias Property Prisoner Auto

Function FreePrisoner()
	Actor p = Prisoner.GetActorRef()
	Stop()
	If p && !p.IsDead()
		p.MoveToMyEditorLocation()
	EndIf
EndFunction
