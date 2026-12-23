Scriptname LWT_TribunalQuestScript extends Quest
{The Last Words of the Empire, milestone 1 - Whiterun tribunal controller (LWT_TribunalQuest in LastWords_Tribunal.esp).
The Convene Tribunal power starts it where the player stands; the dialogue lines on General Tullius call OnDialogue.
Vanilla Papyrus only: no SKSE, no master besides Skyrim.esm.
Stages (journal + record only, no stage fragments): 10 convened, 20 Tullius in custody, 30 escort under way,
40 tribunal assembled, 50 bargain offered, 60 declaration made, 70 released, 80 imprisoned,
90 condemned, 95 interrupted, 200 closed.
Phase is read by the alias packages and the dialogue conditions through GetVMQuestVariable (::Phase_var):
0 idle, 1 held in Dragonsreach, 2 escort to the tribunal ground, 3 assembled, 4 declared, 5 released and walking home.}

Int Property Phase = 0 Auto Hidden

; ---- persistent political record (0/1, kept after this quest stops) ----
GlobalVariable Property LWT_TulliusCaptured Auto
GlobalVariable Property LWT_TribunalStarted Auto
GlobalVariable Property LWT_TulliusDeclared Auto
GlobalVariable Property LWT_TulliusReleased Auto
GlobalVariable Property LWT_TulliusImprisoned Auto
GlobalVariable Property LWT_TulliusExecuted Auto
{Stays 0 in milestone 1: the Solitude execution framework comes later; a death sentence holds him in custody.}
GlobalVariable Property LWT_OlfridWitnessed Auto
GlobalVariable Property LWT_Verdict Auto
{0 none, 1 release, 2 imprison, 3 death sentence}

; ---- aliases ----
ReferenceAlias Property Tullius Auto
ReferenceAlias Property Olfrid Auto
ReferenceAlias Property HoldingMark Auto
{Skyrim.esm WhiterunPrisonMarker 000267E4, inside a cell of the Dragonsreach dungeon}
ReferenceAlias Property ExitMark Auto
{Skyrim.esm 000267E5, the jail's exterior marker beside Dragonsreach: the escort starts here}
ReferenceAlias Property TulliusMark Auto
ReferenceAlias Property OlfridMark Auto
{Both filled at run time with markers placed in front of the player when the power is cast}

; ---- vanilla forms ----
Actor Property GeneralTulliusRef Auto
Quest Property CWSiege Auto
Quest Property CWFinale Auto
Location Property WhiterunLocation Auto
Static Property XMarkerHeading Auto
Idle Property OffsetBoundStandingStart Auto
{Skyrim.esm 000B600A, the bound-hands pose the Solitude opening uses for Roggvir}
Idle Property IdleForceDefaultState Auto
Quest Property LWT_CustodyQuest Auto

Float Property TulliusMarkDistance = 300.0 Auto
Float Property OlfridMarkDistance = 420.0 Auto
Float Property OlfridMarkSide = 260.0 Auto
Float Property ArriveDistance = 200.0 Auto
Float Property WitnessDistance = 2500.0 Auto
Float Property ExitClearDistance = 1500.0 Auto
{The escort waits until the player is this far from the exit marker, so Tullius never appears in view}
Float Property EscortFallbackSeconds = 180.0 Auto
{Real seconds of walking before a stuck escort is finished by placing Tullius on his mark}

Int _ticks = 0

; ============================================================ the power

Function OnPowerCast()
	If IsRunning()
		ShowStatus()
		Return
	EndIf
	Actor player = Game.GetPlayer()
	If !CanConvene(player)
		Return
	EndIf
	If !Start()
		Debug.Notification("The tribunal could not be convened (General Tullius could not be found).")
		Return
	EndIf
	PlaceMarks(player)
	SetStage(10)
	LWT_TribunalStarted.SetValueInt(1)
	SetObjectiveDisplayed(10)
	TakeIntoCustody()
EndFunction

Bool Function CanConvene(Actor akPlayer)
	If CWSiege.IsRunning() || CWFinale.IsRunning()
		Debug.Notification("No tribunal while a battle for a city is under way.")
		Return False
	EndIf
	If GeneralTulliusRef == None || GeneralTulliusRef.IsDead()
		Debug.Notification("General Tullius is beyond any tribunal.")
		Return False
	EndIf
	If LWT_Verdict.GetValueInt() != 0
		Debug.Notification("General Tullius has already been judged.")
		Return False
	EndIf
	If !akPlayer.IsInLocation(WhiterunLocation) || akPlayer.IsInInterior()
		Debug.Notification("Cast this in the streets of Whiterun, where the tribunal should stand.")
		Return False
	EndIf
	Return True
EndFunction

Function ShowStatus()
	If Phase == 1 || Phase == 2
		Debug.Notification("Tribunal: General Tullius is being brought up from the Dragonsreach dungeon.")
	ElseIf Phase == 3
		Debug.Notification("Tribunal: Whiterun is waiting. Speak with General Tullius.")
	ElseIf Phase == 4
		Debug.Notification("Tribunal: Tullius has spoken. Tell him your decision.")
	Else
		Debug.Notification("Tribunal: judgment has been given.")
	EndIf
EndFunction

; Tullius stands TulliusMarkDistance in front of the player, facing back toward where the player stood;
; Olfrid stands further out and to the player's right.
Function PlaceMarks(Actor akPlayer)
	Float a = akPlayer.GetAngleZ()
	Float s = Math.sin(a)
	Float c = Math.cos(a)
	ObjectReference t = akPlayer.PlaceAtMe(XMarkerHeading, 1, True)
	t.MoveTo(akPlayer, TulliusMarkDistance * s, TulliusMarkDistance * c, 0.0, False)
	t.SetAngle(0.0, 0.0, a + 180.0)
	TulliusMark.ForceRefTo(t)
	ObjectReference o = akPlayer.PlaceAtMe(XMarkerHeading, 1, True)
	o.MoveTo(akPlayer, OlfridMarkDistance * s + OlfridMarkSide * c, OlfridMarkDistance * c - OlfridMarkSide * s, 0.0, False)
	o.SetAngle(0.0, 0.0, a + 180.0)
	OlfridMark.ForceRefTo(o)
EndFunction

; ============================================================ custody and escort

Function TakeIntoCustody()
	Actor t = Tullius.GetActorRef()
	Phase = 1
	t.MoveTo(HoldingMark.GetReference())
	t.EvaluatePackage()
	LWT_TulliusCaptured.SetValueInt(1)
	SetStage(20)
	_ticks = 0
	RegisterForSingleUpdate(3.0)
EndFunction

Function StartEscort()
	Actor t = Tullius.GetActorRef()
	Phase = 2
	t.MoveTo(ExitMark.GetReference())
	SetStage(30)
	SetObjectiveCompleted(10)
	SetObjectiveDisplayed(30)
	EvaluateAll()
	PlayBound()
	_ticks = 0
	RegisterForSingleUpdate(2.0)
EndFunction

Event OnUpdate()
	If Phase == 1
		; Out of sight before he is brought up: wait until the player is clear of the exit marker.
		If Game.GetPlayer().GetDistance(ExitMark.GetReference()) > ExitClearDistance || _ticks >= 20
			StartEscort()
		Else
			_ticks += 1
			RegisterForSingleUpdate(3.0)
		EndIf
	ElseIf Phase == 2
		Actor t = Tullius.GetActorRef()
		ObjectReference mark = TulliusMark.GetReference()
		_ticks += 1
		If t.GetDistance(mark) <= ArriveDistance
			Assemble()
		ElseIf (_ticks * 2.0 >= EscortFallbackSeconds) && (!t.Is3DLoaded() || _ticks * 2.0 >= EscortFallbackSeconds * 2.0)
			; Stuck at a door or on the navmesh: finish the walk for him, unseen if possible.
			t.MoveTo(mark)
			Assemble()
		Else
			RegisterForSingleUpdate(2.0)
		EndIf
	ElseIf Phase == 5
		Actor r = Tullius.GetActorRef()
		_ticks += 1
		If !r.Is3DLoaded() || _ticks >= 120
			r.MoveToMyEditorLocation()
			Close()
		Else
			RegisterForSingleUpdate(5.0)
		EndIf
	EndIf
EndEvent

Function Assemble()
	Phase = 3
	SetStage(40)
	SetObjectiveCompleted(30)
	SetObjectiveDisplayed(40)
	EvaluateAll()
	PlayBound()
EndFunction

; ============================================================ dialogue

; Called by LWT_DeclarationInfo when one of the player's lines to Tullius ends.
; 1 offer made, 2 Tullius declares, 3 release, 4 imprison, 5 death sentence.
Function OnDialogue(Int aiAction)
	If aiAction == 1
		SetStage(50)
	ElseIf aiAction == 2
		OnDeclaration()
	ElseIf aiAction == 3
		OnRelease()
	ElseIf aiAction == 4
		OnImprison(2, 80)
	ElseIf aiAction == 5
		OnImprison(3, 90)
	EndIf
EndFunction

Function OnDeclaration()
	Phase = 4
	LWT_TulliusDeclared.SetValueInt(1)
	If OlfridHeardIt()
		LWT_OlfridWitnessed.SetValueInt(1)
	EndIf
	SetStage(60)
	SetObjectiveCompleted(40)
	SetObjectiveDisplayed(60)
	Debug.Notification("General Tullius has declared the Empire dead before Whiterun.")
EndFunction

Bool Function OlfridHeardIt()
	Actor o = Olfrid.GetActorRef()
	Actor t = Tullius.GetActorRef()
	If o == None || o.IsDead() || !o.Is3DLoaded()
		Return False
	EndIf
	Return o.GetDistance(t) <= WitnessDistance
EndFunction

Function OnRelease()
	Phase = 5
	LWT_Verdict.SetValueInt(1)
	LWT_TulliusReleased.SetValueInt(1)
	SetStage(70)
	SetObjectiveCompleted(60)
	Actor t = Tullius.GetActorRef()
	t.PlayIdle(IdleForceDefaultState)
	t.EvaluatePackage()
	; He keeps the alias (and its truce faction) while his Phase 5 package walks him toward Castle Dour.
	; Once he is out of the loaded area he is sent home and the quest closes.
	_ticks = 0
	RegisterForSingleUpdate(5.0)
EndFunction

Function OnImprison(Int aiVerdict, Int aiStage)
	Phase = 5
	LWT_Verdict.SetValueInt(aiVerdict)
	If aiVerdict == 2
		LWT_TulliusImprisoned.SetValueInt(1)
	EndIf
	SetStage(aiStage)
	SetObjectiveCompleted(60)
	Actor t = Tullius.GetActorRef()
	t.MoveTo(HoldingMark.GetReference())
	; A separate quest keeps him in the Dragonsreach dungeon after this one stops.
	LWT_CustodyQuest.Start()
	Close()
EndFunction

; ============================================================ interruption and close

Function OnInterrupted()
	If Phase >= 2 && Phase <= 4
		Debug.Notification("The tribunal has collapsed into violence.")
		SetStage(95)
		Close()
	EndIf
EndFunction

Function Close()
	UnregisterForUpdate()
	Actor t = Tullius.GetActorRef()
	If t && Phase < 5
		t.PlayIdle(IdleForceDefaultState)
	EndIf
	DeleteMark(TulliusMark)
	DeleteMark(OlfridMark)
	Phase = 0
	SetStage(200)
	Stop()
EndFunction

Function DeleteMark(ReferenceAlias akMark)
	ObjectReference m = akMark.GetReference()
	akMark.Clear()
	If m
		m.Delete()
	EndIf
EndFunction

; ============================================================ helpers

Function PlayBound()
	Actor t = Tullius.GetActorRef()
	If t && t.Is3DLoaded() && Phase >= 1 && Phase <= 4
		t.PlayIdle(OffsetBoundStandingStart)
	EndIf
EndFunction

Function EvaluateAll()
	Tullius.TryToEvaluatePackage()
	Olfrid.TryToEvaluatePackage()
EndFunction
