Scriptname LWFT_Quest extends Quest
{The First Ten, Phase B: the Whiterun Company of the Plains Wardens (PlainsWardensCompany.esp).

Ten soldiers, five of the Legion (silver rings) and five Stormcloaks (gold rings), in Whiterun guard armour.
The game side owns everything that happens in the world: the armour commission with Adrianne Avenicci (quote,
materials, haggle, half deposit, a timer, collection and inspection), the muster where the player stands, the
presentation of armour and rings to each man, the address, and Idolaf Battle-Born's first bout.

Everything works without Mantella, from the lesser power "Company Business". When the Living World build of
Mantella runs, each step is also sent to the server as a "company" record (the LivingWorld_Company mod event,
which MantellaRepository queues), and the server can ask for a step by the player's words (the
LivingWorld_CompanyDo mod event: quote, session, muster, address). Without Mantella nobody hears either event.

Journal stages: 10 commission, 20 armour being made, 30 armour ready, 40 muster, 50 presentation, 60 address,
70 find Idolaf, 80 first lesson, 100 Phase B done.}

Actor Property PlayerRef Auto
Faction Property CompanyFaction Auto
Spell Property BusinessPower Auto
GlobalVariable Property LWFT_PricePerSet Auto     ; 0 = priced from the items' values x LWFT_LabourMult
GlobalVariable Property LWFT_LabourMult Auto
GlobalVariable Property LWFT_LeadDays Auto
GlobalVariable Property LWFT_MatsDiscount Auto
GlobalVariable Property LWFT_HaggleMax Auto
GlobalVariable Property LWFT_Notify Auto
GlobalVariable Property LWFT_Camp Auto
Message Property QuoteMenu Auto          ; Accept / Accept, with my materials / Haggle / Decline
Message Property BusinessMenu Auto       ; Status / Commission / Muster / Address / Training / Close
Message Property SoldierMenu Auto        ; Inspect / Present armour / Present ring / Close
Message Property PayMenu Auto            ; Pay the balance / Not now
Message Property RingMenu Auto           ; Silver ring / Gold ring / Cancel

String Property PluginName = "PlainsWardensCompany.esp" AutoReadOnly
Int Property SoldierCount = 10 AutoReadOnly
Int Property FirstSoldierId = 0x810 AutoReadOnly
Int Property AnchorAliasId = 11 AutoReadOnly
Int Property InstructorAliasId = 12 AutoReadOnly
Int Property MatsSteel = 3 AutoReadOnly      ; per set
Int Property MatsIron = 1 AutoReadOnly
Int Property MatsLeather = 2 AutoReadOnly
Float Property BoutSeconds = 180.0 AutoReadOnly

; ---- saved state ----
Actor[] Soldiers
Bool[] HasKit
String[] RingGiven         ; "", "silver", "gold"
ObjectReference Anchor
Int Price = 0              ; the price quoted, after materials and haggling
Int Paid = 0
Float LeadDays = 7.0
Bool Mats = False
Bool Haggled = False
Float DueAt = 0.0          ; game days (GetCurrentGameTime)
Int KitsLeft = 0
Int SilverLeft = 0
Int GoldLeft = 0
Float SessionAt = 0.0
Bool Busy = False

; ---- the bout ----
Bool BoutOn = False
Bool BoutSeenRunning = False
Float BoutStart = 0.0
Float MinPlayer = 1.0
Float MinIdolaf = 1.0

; =====================================================================================================
; start, load, listen
; =====================================================================================================

Event OnInit()
	If IsRunning()
		Setup()
	EndIf
EndEvent

; Also called by LWFT_PlayerAlias on each game load (mod event registrations do not survive a load).
Function Setup()
	If !Soldiers
		Soldiers = new Actor[10]
		HasKit = new Bool[10]
		RingGiven = new String[10]
	EndIf
	If BusinessPower && !PlayerRef.HasSpell(BusinessPower)
		PlayerRef.AddSpell(BusinessPower, False)
	EndIf
	RegisterForModEvent("LivingWorld_CompanyDo", "OnCompanyDo")
	If GetStage() == 20 && DueAt > 0.0
		WaitForArmour()
	ElseIf GetStage() == 70 && SessionAt > 0.0
		WaitForSession()
	EndIf
	If BoutOn
		BoutOn = False          ; a bout cannot run across a load: it is not counted
	EndIf
	Busy = False
EndFunction

; The journal: each stage ticks off the objectives before it and shows its own. The quest is never stopped
; (that would clear the soldiers' aliases and their camp package); later phases add stages after 100.
Event OnStageSet(Int auiStageID, Int auiItemID)
	Int[] objectives = new Int[9]
	objectives[0] = 10
	objectives[1] = 20
	objectives[2] = 30
	objectives[3] = 40
	objectives[4] = 50
	objectives[5] = 60
	objectives[6] = 70
	objectives[7] = 75
	objectives[8] = 80
	Int i = 0
	While i < objectives.Length
		If objectives[i] < auiStageID && IsObjectiveDisplayed(objectives[i]) && !IsObjectiveCompleted(objectives[i])
			SetObjectiveCompleted(objectives[i])
		EndIf
		i += 1
	EndWhile
	If auiStageID < 100
		SetObjectiveDisplayed(auiStageID)
	EndIf
EndEvent

; The Mantella server, from the player's words in a conversation (company/words.py).
Event OnCompanyDo(String eventName, String strArg, Float numArg, Form sender)
	If strArg == "quote"
		If GetStage() < 20 && Near(Smith(), 1200.0)
			Commission()
		EndIf
	ElseIf strArg == "session"
		If GetStage() == 70 && SessionAt <= 0.0 && Near(Idolaf(), 1200.0)
			AskForSession(True)
		EndIf
	ElseIf strArg == "muster"
		If GetStage() == 40
			Muster()
		EndIf
	ElseIf strArg == "address"
		If GetStage() == 60
			Address(True)
		EndIf
	EndIf
EndEvent

; =====================================================================================================
; vanilla forms (looked up so the plugin carries no hard properties on them)
; =====================================================================================================

Actor Function Smith()
	Return Game.GetFormFromFile(0x01A67C, "Skyrim.esm") as Actor     ; Adrianne Avenicci
EndFunction

Actor Function Idolaf()
	Return Game.GetFormFromFile(0x01A689, "Skyrim.esm") as Actor     ; Idolaf Battle-Born
EndFunction

Form Function Vanilla(Int id)
	Return Game.GetFormFromFile(id, "Skyrim.esm")
EndFunction

Int Function GuardKitValue()
	; cuirass, helmet, boots, shield, steel sword: the set Whiterun's guards wear
	Return Vanilla(0x02150D).GetGoldValue() + Vanilla(0x021615).GetGoldValue() + Vanilla(0x0A6D7F).GetGoldValue() + Vanilla(0x0214E0).GetGoldValue() + Vanilla(0x013989).GetGoldValue()
EndFunction

Bool Function Near(Actor a, Float units)
	Return a && !a.IsDead() && a.Is3DLoaded() && a.GetDistance(PlayerRef) <= units
EndFunction

Function Say(String text)
	If LWFT_Notify == None || LWFT_Notify.GetValue() > 0.5
		Debug.Notification(text)
	EndIf
EndFunction

; A company record for the Mantella server: from = the person it is about (or None), witnesses = people near.
Function Send(Form from, String fields, Bool witnesses)
	Float n = 0.0
	If witnesses
		n = 1.0
	EndIf
	If from
		from.SendModEvent("LivingWorld_Company", fields, n)
	Else
		SendModEvent("LivingWorld_Company", fields, n)
	EndIf
EndFunction

Float Function Now()
	Return Utility.GetCurrentGameTime() + 1.0     ; the same clock as the Living World record header
EndFunction

; =====================================================================================================
; the Company Business power
; =====================================================================================================

Function BusinessMenuShow()
	If Busy
		Return
	EndIf
	Busy = True
	Int b = BusinessMenu.Show()
	Busy = False
	If b == 0
		ShowStatus()
	ElseIf b == 1
		Commission()
	ElseIf b == 2
		Muster()
	ElseIf b == 3
		Address(False)
	ElseIf b == 4
		Training()
	EndIf
EndFunction

Function ShowStatus()
	Int s = GetStage()
	String t = "The Whiterun Company of the Plains Wardens\n\n"
	If s < 20
		t += "No armour ordered yet. Adrianne Avenicci at Warmaiden's can quote for ten sets."
	ElseIf s == 20
		t += "Adrianne is making the armour: " + Price + " gold, " + Paid + " paid, ready in about " + DaysLeft() + " days."
	ElseIf s == 30
		t += "The armour is ready at Warmaiden's. Balance due: " + (Price - Paid) + " gold."
	ElseIf s == 40
		t += "The armour is delivered. Muster the company outdoors in Whiterun Hold."
	Else
		t += "Mustered: " + CountSoldiers() + " men. Armour presented: " + CountKits() + " of 10. Rings presented: " + CountRings() + " of 10."
		If s == 60
			t += "\nAddress the company while at least three of them are near."
		ElseIf s == 70
			If SessionAt > 0.0
				t += "\nIdolaf Battle-Born expects you at the muster ground at 8 in the morning."
			Else
				t += "\nAsk Idolaf Battle-Born to train the company."
			EndIf
		ElseIf s >= 80
			t += "\nIdolaf has given the first lesson."
		EndIf
	EndIf
	t += "\n\n(With Mantella, ask the men themselves how the company stands.)"
	Debug.MessageBox(t)
EndFunction

Int Function DaysLeft()
	Float d = DueAt - Now()
	If d < 0.0
		Return 0
	EndIf
	Return Math.Ceiling(d)
EndFunction

; =====================================================================================================
; the commission
; =====================================================================================================

Function Commission()
	Int s = GetStage()
	Actor smith = Smith()
	If s >= 40
		Say("Adrianne has delivered the company's armour.")
		Return
	ElseIf !Near(smith, 600.0)
		Say("Speak to Adrianne Avenicci at Warmaiden's about the armour.")
		If s < 10
			SetStage(10)
		EndIf
		Return
	EndIf
	If s < 10
		SetStage(10)
	EndIf
	If s == 20
		Say("Adrianne: \"It's on the anvil. About " + DaysLeft() + " more days.\"")
	ElseIf s == 30
		Collect(smith)
	Else
		Quote(smith)
	EndIf
EndFunction

Int Function BasePrice()
	Int per = LWFT_PricePerSet.GetValueInt()
	If per <= 0
		per = (GuardKitValue() * LWFT_LabourMult.GetValue()) as Int
	EndIf
	Int rings = 5 * Vanilla(0x03B97C).GetGoldValue() + 5 * Vanilla(0x01CF2B).GetGoldValue()
	Return per * SoldierCount + rings
EndFunction

Bool Function HasMaterials()
	Return PlayerRef.GetItemCount(Vanilla(0x05ACE5)) >= MatsSteel * SoldierCount && PlayerRef.GetItemCount(Vanilla(0x05ACE4)) >= MatsIron * SoldierCount && PlayerRef.GetItemCount(Vanilla(0x0800E4)) >= MatsLeather * SoldierCount
EndFunction

Function Quote(Actor smith)
	Busy = True
	Price = BasePrice()
	LeadDays = LWFT_LeadDays.GetValue()
	Mats = False
	Haggled = False
	Send(smith, "via=quote|price=" + Price + "|days=" + LeadDays + "|mats=0", False)
	Bool done = False
	While !done
		Int b = QuoteMenu.Show(Price, LeadDays)
		If b == 0
			done = Accept(smith)
		ElseIf b == 1
			If Mats
				Say("You have already offered your own steel.")
			ElseIf !HasMaterials()
				Say("You need " + MatsSteel * SoldierCount + " steel ingots, " + MatsIron * SoldierCount + " iron ingots and " + MatsLeather * SoldierCount + " leather strips.")
			Else
				Mats = True
				Price = (Price * (1.0 - LWFT_MatsDiscount.GetValue())) as Int
				LeadDays = LeadDays - 2.0
				If LeadDays < 3.0
					LeadDays = 3.0
				EndIf
				Send(smith, "via=quote|price=" + Price + "|days=" + LeadDays + "|mats=1", False)
			EndIf
		ElseIf b == 2
			If Haggled
				Say("Adrianne: \"That's my price. I've already come down once.\"")
			Else
				Haggle(smith)
			EndIf
		Else
			Send(smith, "via=decline|price=" + Price, False)
			Say("You leave the commission for another day.")
			done = True
		EndIf
	EndWhile
	Busy = False
EndFunction

; One try: the better the player's Speech, the likelier and the bigger the discount (at most LWFT_HaggleMax).
Function Haggle(Actor smith)
	Haggled = True
	Float speech = PlayerRef.GetActorValue("Speechcraft")
	Float chance = 0.3 + speech / 200.0
	Bool ok = Utility.RandomFloat(0.0, 1.0) < chance
	If ok
		Float share = speech / 100.0
		If share < 0.33
			share = 0.33
		ElseIf share > 1.0
			share = 1.0
		EndIf
		Price = (Price * (1.0 - LWFT_HaggleMax.GetValue() * share)) as Int
		Say("Adrianne: \"For the Jarl's own men... fine, " + Price + ".\"")
		Send(smith, "via=haggle|ok=1|price=" + Price, False)
	Else
		Say("Adrianne: \"Steel costs what it costs. " + Price + ".\"")
		Send(smith, "via=haggle|ok=0|price=" + Price, False)
	EndIf
EndFunction

Bool Function Accept(Actor smith)
	Form gold = Vanilla(0x00000F)
	Int deposit = Price / 2
	If PlayerRef.GetItemCount(gold) < deposit
		Say("Adrianne wants half up front: " + deposit + " gold. You don't have it.")
		Return False
	EndIf
	PlayerRef.RemoveItem(gold, deposit, False, smith)
	If Mats
		PlayerRef.RemoveItem(Vanilla(0x05ACE5), MatsSteel * SoldierCount, False, smith)
		PlayerRef.RemoveItem(Vanilla(0x05ACE4), MatsIron * SoldierCount, False, smith)
		PlayerRef.RemoveItem(Vanilla(0x0800E4), MatsLeather * SoldierCount, False, smith)
	EndIf
	Paid = deposit
	DueAt = Now() + LeadDays
	String m = "0"
	If Mats
		m = "1"
	EndIf
	Send(smith, "via=accept|price=" + Price + "|paid=" + Paid + "|due=" + DueAt + "|days=" + LeadDays + "|mats=" + m, True)
	SetStage(20)
	Say("Adrianne takes " + deposit + " gold. The armour will be ready in " + (LeadDays as Int) + " days.")
	WaitForArmour()
	Return True
EndFunction

Function WaitForArmour()
	Float hours = (DueAt - Now()) * 24.0
	If hours < 0.05
		hours = 0.05
	EndIf
	RegisterForSingleUpdateGameTime(hours)
EndFunction

Event OnUpdateGameTime()
	Int s = GetStage()
	If s == 20
		If Now() + 0.01 >= DueAt
			Send(Smith(), "via=ready", False)
			SetStage(30)
			Say("Adrianne has sent word: the company's armour is ready at Warmaiden's.")
		Else
			WaitForArmour()
		EndIf
	ElseIf s == 70 && SessionAt > 0.0
		SessionStarts()
	EndIf
EndEvent

Function Collect(Actor smith)
	Int balance = Price - Paid
	Form gold = Vanilla(0x00000F)
	If PayMenu.Show(balance) != 0
		Return
	EndIf
	If PlayerRef.GetItemCount(gold) < balance
		Say("You need " + balance + " gold for the balance.")
		Return
	EndIf
	PlayerRef.RemoveItem(gold, balance, False, smith)
	Paid = Price
	Send(smith, "via=inspect", True)
	Debug.MessageBox("You inspect the order laid out on Adrianne's benches: ten cuirasses with the Whiterun crest, helmets, boots, shields and steel swords, five silver rings and five gold. The work is sound. She will cart it to wherever you muster the company.")
	Send(smith, "via=deliver|price=" + Price + "|paid=" + Paid, True)
	KitsLeft = SoldierCount
	SilverLeft = 5
	GoldLeft = 5
	SetStage(40)
EndFunction

; =====================================================================================================
; the muster
; =====================================================================================================

Function Muster()
	If GetStage() < 40
		Say("Collect the armour from Adrianne before you muster the company.")
		Return
	ElseIf GetStage() > 40
		Say("The company is already mustered.")
		Return
	ElseIf PlayerRef.IsInInterior() || !PlayerRef.IsInLocation(Vanilla(0x016772) as Location)
		Say("Muster the company outdoors, in Whiterun Hold.")
		Return
	ElseIf PlayerRef.IsInCombat()
		Return
	EndIf
	Busy = True
	If !Anchor
		Anchor = PlayerRef.PlaceAtMe(Vanilla(0x00003B), 1, True, False)
	Else
		Anchor.MoveTo(PlayerRef)
	EndIf
	(GetAlias(AnchorAliasId) as ReferenceAlias).ForceRefTo(Anchor)
	Float a = PlayerRef.GetAngleZ()
	Float fx = Math.Sin(a)
	Float fy = Math.Cos(a)
	Int i = 0
	While i < SoldierCount
		Actor s = Place(i)
		If s
			; two mixed ranks facing the player: L S L S L / S L S L S (Legion are 0-4, Stormcloaks 5-9)
			Int slot = Slot(i)
			Int rank = slot / 5
			Float side = ((slot % 5) - 2) * 110.0
			Float ahead = 360.0 + rank * 120.0
			s.MoveTo(PlayerRef, fx * ahead + fy * side, fy * ahead - fx * side, 0.0)
			s.SetAngle(0.0, 0.0, a + 180.0)
			s.SetDontMove(True)
			(GetAlias(i + 1) as ReferenceAlias).ForceRefTo(s)
		EndIf
		i += 1
	EndWhile
	Utility.Wait(1.0)
	Send(None, "via=muster", True)
	SetStage(50)
	Say("The First Ten stand to. Present each man his armour and his ring.")
	Busy = False
EndFunction

; Rank slot for soldier i: Legion 0-4 go to slots 0,2,4,6,8; Stormcloaks 5-9 to 1,3,5,7,9.
Int Function Slot(Int i)
	If i < 5
		Return i * 2
	EndIf
	Return (i - 5) * 2 + 1
EndFunction

; The soldier's one persistent reference: placed once, reused after (never a second copy).
Actor Function Place(Int i)
	Actor s = Soldiers[i]
	If s && !s.IsDeleted()
		If s.IsDisabled()
			s.Enable()
		EndIf
		Return s
	EndIf
	ActorBase base = Game.GetFormFromFile(FirstSoldierId + i, PluginName) as ActorBase
	If !base
		Debug.Trace("LWFT: soldier base " + (FirstSoldierId + i) + " is missing from " + PluginName)
		Return None
	EndIf
	s = PlayerRef.PlaceAtMe(base, 1, True, True) as Actor
	If !s
		Return None
	EndIf
	s.SetFactionRank(CompanyFaction, 0)
	GiveOldKit(s, i < 5)
	s.Enable()
	Soldiers[i] = s
	Return s
EndFunction

Function GiveOldKit(Actor s, Bool legion)
	If legion
		AddEquip(s, 0x013ED9)    ; Imperial light armour
		AddEquip(s, 0x013ED7)
		AddEquip(s, 0x013EDA)
		AddEquip(s, 0x013EDB)
		AddEquip(s, 0x013AB2)
		AddEquip(s, 0x013989)    ; steel sword
	Else
		AddEquip(s, 0x0A6D7B)    ; Stormcloak cuirass, boots, gauntlets, helmet
		AddEquip(s, 0x0A6D7F)
		AddEquip(s, 0x0A6D7D)
		AddEquip(s, 0x0A6D79)
		AddEquip(s, 0x012EB7)    ; iron sword
	EndIf
EndFunction

Function AddEquip(Actor s, Int id)
	Form f = Vanilla(id)
	If f
		s.AddItem(f, 1, True)
		s.EquipItem(f, False, True)
	EndIf
EndFunction

Function TakeAway(Actor s, Int id)
	Form f = Vanilla(id)
	If f && s.GetItemCount(f) > 0
		s.UnequipItem(f, False, True)
		s.RemoveItem(f, s.GetItemCount(f), True)
	EndIf
EndFunction

; =====================================================================================================
; presenting armour and rings (LWFT_SoldierAlias: activating a soldier)
; =====================================================================================================

Int Function IndexOf(Actor s)
	If !Soldiers
		Return -1
	EndIf
	Return Soldiers.Find(s)
EndFunction

Function SoldierMenuShow(Actor s)
	Int i = IndexOf(s)
	If i < 0 || Busy || GetStage() != 50      ; only during the presentation: otherwise activating him is left alone
		Return
	EndIf
	Busy = True
	Int b = SoldierMenu.Show()
	If b == 0
		Inspect(i)
	ElseIf b == 1
		PresentArmour(i)
	ElseIf b == 2
		PresentRing(i)
	EndIf
	Busy = False
EndFunction

Function Inspect(Int i)
	Actor s = Soldiers[i]
	String origin = "Legion"
	If i >= 5
		origin = "Stormcloak"
	EndIf
	String kit = "his old " + origin + " kit"
	If HasKit[i]
		kit = "Whiterun guard armour"
	EndIf
	String ring = "no ring yet"
	If RingGiven[i] != ""
		ring = "a " + RingGiven[i] + " ring"
	EndIf
	Debug.MessageBox(s.GetDisplayName() + ", once of the " + origin + ". He wears " + kit + " and " + ring + ".")
EndFunction

Function PresentArmour(Int i)
	Actor s = Soldiers[i]
	If GetStage() < 50
		Return
	ElseIf HasKit[i]
		Say(s.GetDisplayName() + " already wears the Whiterun plate.")
		Return
	ElseIf KitsLeft <= 0
		Say("There is no armour left to present.")
		Return
	EndIf
	If i < 5
		TakeAway(s, 0x013ED9)
		TakeAway(s, 0x013ED7)
		TakeAway(s, 0x013EDA)
		TakeAway(s, 0x013EDB)
		TakeAway(s, 0x013AB2)
	Else
		TakeAway(s, 0x0A6D7B)
		TakeAway(s, 0x0A6D7F)
		TakeAway(s, 0x0A6D7D)
		TakeAway(s, 0x0A6D79)
		TakeAway(s, 0x012EB7)
		AddEquip(s, 0x013989)    ; the commission's steel sword
	EndIf
	AddEquip(s, 0x02150D)        ; Whiterun guard cuirass, helmet, boots, shield
	AddEquip(s, 0x021615)
	AddEquip(s, 0x0A6D7F)
	AddEquip(s, 0x0214E0)
	HasKit[i] = True
	KitsLeft -= 1
	Send(s, "via=armour", True)
	Say(s.GetDisplayName() + " takes the Whiterun plate.")
	CheckPresented()
EndFunction

Function PresentRing(Int i)
	Actor s = Soldiers[i]
	If GetStage() < 50
		Return
	ElseIf RingGiven[i] != ""
		Say(s.GetDisplayName() + " already wears his ring.")
		Return
	EndIf
	Int b = RingMenu.Show(SilverLeft, GoldLeft)
	String ring = ""
	Int id = 0
	If b == 0 && SilverLeft > 0
		ring = "silver"
		id = 0x03B97C
		SilverLeft -= 1
	ElseIf b == 1 && GoldLeft > 0
		ring = "gold"
		id = 0x01CF2B
		GoldLeft -= 1
	ElseIf b == 0 || b == 1
		Say("There are no rings of that kind left.")
		Return
	Else
		Return
	EndIf
	AddEquip(s, id)
	RingGiven[i] = ring
	Send(s, "via=ring|ring=" + ring, True)
	Say(s.GetDisplayName() + " puts on the " + ring + " ring.")
	CheckPresented()
EndFunction

Function CheckPresented()
	If GetStage() == 50 && CountKits() >= SoldierCount && CountRings() >= SoldierCount
		SetStage(60)
		Say("Every man is armed and ringed. Address the company.")
	EndIf
EndFunction

Int Function CountSoldiers()
	Int n = 0
	Int i = 0
	While Soldiers && i < SoldierCount
		If Soldiers[i] && !Soldiers[i].IsDeleted()
			n += 1
		EndIf
		i += 1
	EndWhile
	Return n
EndFunction

Int Function CountKits()
	Int n = 0
	Int i = 0
	While HasKit && i < SoldierCount
		If HasKit[i]
			n += 1
		EndIf
		i += 1
	EndWhile
	Return n
EndFunction

Int Function CountRings()
	Int n = 0
	Int i = 0
	While RingGiven && i < SoldierCount
		If RingGiven[i] != ""
			n += 1
		EndIf
		i += 1
	EndWhile
	Return n
EndFunction

; =====================================================================================================
; the address
; =====================================================================================================

Function Address(Bool spoken)
	If GetStage() < 60
		Say("Present the armour and the rings first.")
		Return
	ElseIf GetStage() > 60
		Say("You have already addressed the company.")
		Return
	EndIf
	Int near = 0
	Int i = 0
	While i < SoldierCount
		If Near(Soldiers[i], 15.0 * 71.0)
			near += 1
		EndIf
		i += 1
	EndWhile
	If near < 3
		Say("Too few of the company are near enough to hear you.")
		Return
	EndIf
	If !spoken
		Debug.MessageBox("You speak to the First Ten: Legion and Stormcloak alike, they serve Whiterun now, under one banner and one another.")
	EndIf
	Send(None, "via=address", True)
	i = 0
	While i < SoldierCount
		If Soldiers[i]
			Soldiers[i].SetDontMove(False)
			Soldiers[i].EvaluatePackage()
		EndIf
		i += 1
	EndWhile
	SetStage(70)
	Say("The company is dismissed to camp. Find Idolaf Battle-Born to train them.")
EndFunction

; =====================================================================================================
; Idolaf's first lesson
; =====================================================================================================

Function Training()
	Int s = GetStage()
	If s < 70
		Say("Address the company before you look for an instructor.")
	ElseIf s == 70 && SessionAt <= 0.0
		If Near(Idolaf(), 600.0)
			AskForSession(False)
		Else
			Say("Find Idolaf Battle-Born and ask him to train the company.")
		EndIf
	ElseIf s == 70
		If Now() < SessionAt
			Say("Idolaf expects you at the muster ground at 8 in the morning.")
		Else
			SessionStarts()
		EndIf
	ElseIf s == 80
		Fight()
	Else
		Say("Idolaf has given his first lesson.")
	EndIf
EndFunction

; Idolaf agrees to come at 8 the next morning (spoken = he agreed in a Mantella conversation).
Function AskForSession(Bool spoken)
	Float today = Math.Floor(Utility.GetCurrentGameTime())
	SessionAt = today + 1.0 + 8.0 / 24.0 + 1.0        ; tomorrow 8:00, on the record clock (Now)
	If !spoken
		Debug.MessageBox("Idolaf Battle-Born: \"Ten men who were trying to kill each other last year? Ha! I'll knock them into shape. The muster ground, eight in the morning. Fists only.\"")
	EndIf
	Send(Idolaf(), "via=session|at=" + SessionAt, False)
	SetObjectiveCompleted(70)
	SetObjectiveDisplayed(75)
	Say("Idolaf will meet you at the muster ground tomorrow at 8.")
	WaitForSession()
EndFunction

Function WaitForSession()
	Float hours = (SessionAt - Now()) * 24.0
	If hours < 0.05
		hours = 0.05
	EndIf
	RegisterForSingleUpdateGameTime(hours)
EndFunction

; Idolaf goes to the muster ground: moved there only while nobody can see him go (not loaded), then he waits there.
Function SessionStarts()
	Actor idolaf = Idolaf()
	If !idolaf || idolaf.IsDead() || !Anchor
		Return
	EndIf
	If !idolaf.Is3DLoaded()
		idolaf.MoveTo(Anchor, 400.0, 0.0, 0.0)
	EndIf
	(GetAlias(InstructorAliasId) as ReferenceAlias).ForceRefTo(idolaf)
	idolaf.EvaluatePackage()
	SetStage(80)
	Say("Idolaf Battle-Born is waiting at the muster ground.")
EndFunction

; A fist bout through the game's own brawl (the favour-quest brawl Mantella's Brawl action uses too).
Function Fight()
	Actor idolaf = Idolaf()
	If BoutOn
		Return
	ElseIf !Near(idolaf, 600.0)
		Say("Idolaf is waiting at the muster ground.")
		Return
	EndIf
	FavorDialogueScript favor = Vanilla(0x05A6DC) as FavorDialogueScript
	If !favor
		Return
	EndIf
	Debug.MessageBox("Idolaf: \"Before I teach your men anything, I see what their commander is made of. Put your fists up!\"")
	BoutOn = True
	BoutSeenRunning = False
	BoutStart = Utility.GetCurrentRealTime()
	MinPlayer = 1.0
	MinIdolaf = 1.0
	favor.Brawl(idolaf)
	RegisterForSingleUpdate(1.0)
EndFunction

Event OnUpdate()
	If !BoutOn
		Return
	EndIf
	Actor idolaf = Idolaf()
	Quest brawl = Vanilla(0x047AE6) as Quest
	Float p = PlayerRef.GetActorValuePercentage("Health")
	Float o = idolaf.GetActorValuePercentage("Health")
	If p < MinPlayer
		MinPlayer = p
	EndIf
	If o < MinIdolaf
		MinIdolaf = o
	EndIf
	Bool running = brawl && brawl.IsRunning()
	If running
		BoutSeenRunning = True
	EndIf
	Float elapsed = Utility.GetCurrentRealTime() - BoutStart
	If (BoutSeenRunning && !running) || elapsed > BoutSeconds || (!BoutSeenRunning && elapsed > 10.0)
		BoutEnds()
	Else
		RegisterForSingleUpdate(1.0)
	EndIf
EndEvent

; Who won: the one who went lower is the one who yielded (the brawl ends when one side is beaten down).
Function BoutEnds()
	BoutOn = False
	Actor idolaf = Idolaf()
	If !BoutSeenRunning && MinPlayer > 0.95 && MinIdolaf > 0.95
		Say("The bout never started. Use Training again when you are ready.")
		Return
	EndIf
	String win = "0"
	If MinIdolaf < MinPlayer
		win = "1"
		Say("Idolaf: \"Ha! You'll do. Now your men.\"")
	Else
		Say("Idolaf: \"On your feet. Your men saw that, mind.\"")
	EndIf
	Send(idolaf, "via=bout|win=" + win + "|php=" + MinPlayer + "|ohp=" + MinIdolaf, True)
	(GetAlias(InstructorAliasId) as ReferenceAlias).Clear()
	idolaf.EvaluatePackage()
	SetStage(100)
EndFunction
