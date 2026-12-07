Scriptname LWTerritory_Quest extends Quest
{Living World territory: who holds the Whiterun camps, as the GAME sees it. This script owns the map, the timers and
every soldier; the Living World server only mirrors what it reports (mod event LivingWorld_Territory, carried by
MantellaRepository) and never moves a soldier or changes an owner.

Owners: 0 unoccupied, 1 bandit, 2 Thalmor, 3 Plains Wardens.
A camp the player (or anyone) has cleared (Location.IsCleared) is, after a delay, taken by the Thalmor. The
Thalmor warn first and fight only if the player stays or attacks. Clearing them again starts a reclamation
cooldown; the Thalmor come back after it. The player can raise the Wardens' standard on an unoccupied camp
(power "Raise the Standard") and station people there. Soldiers are only put into the world while the player is at
the site; between visits a garrison is just numbers saved here (no polling of far-off actors, no runaway
population: at most Garrison slots per site, one slot per person across all sites).}

Message Property MenuMain Auto            ; LWTerritory_Menu
Message Property MenuSites Auto           ; LWTerritory_SitePick
Message Property MenuDebug Auto           ; LWTerritory_DebugMenu
Spell Property RaiseStandard Auto         ; LWTerritory_Spell: the power, given to the player once

; ---- tunables (change with: cqf LWTerritory_Quest SetTunable "name" value, or edit here) ----
Bool Property Enabled = True Auto
Float Property PollSeconds = 20.0 Auto
Float Property PollInsideSeconds = 5.0 Auto
Float Property OccupyDelayMinDays = 3.0 Auto     ; a cleared camp is empty at least this long...
Float Property OccupyDelayMaxDays = 7.0 Auto     ; ...and at most this long (plus retries while the roll fails)
Float Property CooldownDays = 14.0 Auto          ; after the Thalmor are driven out, nobody reclaims before this
Float Property ReclaimExtraDays = 7.0 Auto       ; ...plus up to this many days more
Int Property ThalmorStrength = 4 Auto            ; soldiers in a fresh garrison
Float Property ReinforceEveryDays = 3.0 Auto
Float Property WithdrawAfterDays = 40.0 Auto     ; a thin, forgotten garrison goes home after this long
Float Property WarnSeconds = 60.0 Auto           ; the Thalmor watch a trespasser this long before they act
Float Property SpawnRing = 350.0 Auto
Float Property LeashRadius = 1400.0 Auto         ; posted people and soldiers further than this from the camp (and not fighting or following you) walk back
Float Property PatrolRadius = 450.0 Auto         ; how far from the camp marker a patrol walk goes
Int Property GarrisonCap = 6 Auto Hidden         ; slots per site (array size, do not change after a game started)

Int Property SITES = 8 AutoReadOnly
Int Property SLOTS = 6 AutoReadOnly
Int Property OWN_NONE = 0 AutoReadOnly
Int Property OWN_BANDIT = 1 AutoReadOnly
Int Property OWN_THALMOR = 2 AutoReadOnly
Int Property OWN_WARDENS = 3 AutoReadOnly

; ---- per-site state (saved with the game) ----
String[] Keys
String[] Names
Int[] LocIds
Float[] Weights
Int[] Owner
Int[] PrevOwner
Int[] Strength          ; living soldiers (Thalmor), including those not yet put into the world
Int[] Pending           ; of those, how many still need a body when the player next comes
Int[] Contested
Float[] Since           ; game days + 1, as the server counts them
Float[] ClearedAt
Float[] OccupyAt        ; 0 = none planned
Float[] CooldownUntil
Float[] NextReinforce
Float[] EnteredAt       ; real time the player came in (0 = not here)
Bool[] Hostile
Bool[] Warned
Bool[] Seeded           ; has the site been looked at once (its starting owner set from the world)
ObjectReference[] Anchor
ObjectReference[] Props      ; 3 per site: banner, rod, patrol point
Actor[] Slot                 ; SLOTS per site: Thalmor (slot 0 = officer) or assigned Wardens
Int[] SlotRank               ; 0 soldier, 1 commander
Float LastReal
Int Counter
Bool Ready
Bool HearsOrders        ; registered for LivingWorld_TerritoryDo (0.4.0: a save from 0.3.0 or older registers on its first poll)

Event OnInit()
	If IsRunning()
		Setup()
		Listen()
		RegisterForSingleUpdate(5.0)
	EndIf
EndEvent

Function Listen()
	RegisterForModEvent("LWTerritory_Patrol", "OnPatrol")
	RegisterForModEvent("LivingWorld_TerritoryDo", "OnTerritoryDo")   ; "debug territory ..." said in a Mantella conversation
	HearsOrders = True
	LastReal = Utility.GetCurrentRealTime()
EndFunction

Function Setup()
	If Ready
		Return
	EndIf
	Keys = new String[8]
	Names = new String[8]
	LocIds = new Int[8]
	Weights = new Float[8]
	Owner = new Int[8]
	PrevOwner = new Int[8]
	Strength = new Int[8]
	Pending = new Int[8]
	Contested = new Int[8]
	Since = new Float[8]
	ClearedAt = new Float[8]
	OccupyAt = new Float[8]
	CooldownUntil = new Float[8]
	NextReinforce = new Float[8]
	EnteredAt = new Float[8]
	Hostile = new Bool[8]
	Warned = new Bool[8]
	Seeded = new Bool[8]
	Anchor = new ObjectReference[8]
	Props = new ObjectReference[24]
	Slot = new Actor[48]
	SlotRank = new Int[48]
	; the registry (mirrors livingworld/territory/data/sites.json on the server: keep the two in step)
	Fill(0, "halted_stream_camp", "Halted Stream Camp", 0x00019193, 0.55)
	Fill(1, "silent_moons_camp", "Silent Moons Camp", 0x000192A9, 0.50)
	Fill(2, "white_river_watch", "White River Watch", 0x000192C5, 0.60)
	Fill(3, "redorans_retreat", "Redoran's Retreat", 0x00019295, 0.30)
	Fill(4, "valtheim_keep", "Valtheim Keep", 0x000192C1, 0.80)
	Fill(5, "swindlers_den", "Swindler's Den", 0x00018EE2, 0.35)
	Fill(6, "rannveigs_fast", "Rannveig's Fast", 0x00019290, 0.40)
	Fill(7, "graywinter_watch", "Graywinter Watch", 0x0001918B, 0.25)
	Ready = True
	Actor player = Game.GetPlayer()
	If RaiseStandard && !player.HasSpell(RaiseStandard)
		player.AddSpell(RaiseStandard, True)
	EndIf
EndFunction

Function Fill(Int i, String siteKey, String nm, Int locId, Float weight)
	Keys[i] = siteKey
	Names[i] = nm
	LocIds[i] = locId
	Weights[i] = weight
	Owner[i] = OWN_BANDIT
EndFunction

; ============================================================================
; The clock
; ============================================================================
Event OnUpdate()
	If !Ready
		Setup()
	EndIf
	If Utility.GetCurrentRealTime() < LastReal || !HearsOrders   ; a save was loaded: mod events are not kept in it
		Listen()
	EndIf
	LastReal = Utility.GetCurrentRealTime()
	Float wait = PollSeconds
	If Enabled
		If Tick()
			wait = PollInsideSeconds
		EndIf
	EndIf
	RegisterForSingleUpdate(wait)
EndEvent

; Returns True when the player is at a site (poll faster then).
Bool Function Tick()
	Float now = Utility.GetCurrentGameTime() + 1.0
	Actor player = Game.GetPlayer()
	Int here = SiteHere(player)
	Int i = 0
	While i < SITES
		Float real = Utility.GetCurrentRealTime()
		If i == here
			If EnteredAt[i] == 0.0
				EnteredAt[i] = real
				Warned[i] = False
				Hostile[i] = False
			EndIf
		ElseIf EnteredAt[i] != 0.0
			Left(i)
		EndIf
		Evaluate(i, now, i == here)
		i += 1
	EndWhile
	Return here >= 0
EndFunction

Int Function SiteHere(Actor player)
	Location here = player.GetCurrentLocation()
	If !here
		Return -1
	EndIf
	Int i = 0
	While i < SITES
		Location loc = SiteLocation(i)
		If loc && (here == loc || here.IsChild(loc))
			Return i
		EndIf
		i += 1
	EndWhile
	Return -1
EndFunction

Location Function SiteLocation(Int i)
	Return Game.GetFormFromFile(LocIds[i], "Skyrim.esm") as Location
EndFunction

Function Evaluate(Int i, Float now, Bool inside)
	Location loc = SiteLocation(i)
	Int o = Owner[i]
	If o == OWN_BANDIT
		If loc && loc.IsCleared()
			ClearedAt[i] = now
			OccupyAt[i] = now + Utility.RandomFloat(OccupyDelayMinDays, OccupyDelayMaxDays)
			SetOwner(i, OWN_NONE, "cleared", inside, now, 0.0)
		EndIf
	ElseIf o == OWN_NONE
		If OccupyAt[i] == 0.0 && loc && loc.IsCleared() && CooldownUntil[i] == 0.0
			OccupyAt[i] = now + Utility.RandomFloat(OccupyDelayMinDays, OccupyDelayMaxDays)
		EndIf
		If OccupyAt[i] > 0.0 && now >= OccupyAt[i] && now >= CooldownUntil[i] && !inside
			If Utility.RandomFloat(0.0, 1.0) <= Weights[i]
				Strength[i] = ThalmorStrength
				Pending[i] = ThalmorStrength
				Contested[i] = 0
				OccupyAt[i] = 0.0
				NextReinforce[i] = now + ReinforceEveryDays
				SetOwner(i, OWN_THALMOR, "occupied", False, now, 0.0)
			Else
				OccupyAt[i] = now + 3.0   ; not this time: look again in a few days
			EndIf
		EndIf
	ElseIf o == OWN_THALMOR
		If inside
			InsideThalmor(i, now)
		Else
			If Strength[i] < ThalmorStrength && now >= NextReinforce[i]
				Strength[i] = Strength[i] + 1
				Pending[i] = Pending[i] + 1
				NextReinforce[i] = now + ReinforceEveryDays
				Send(i, "reinforced", OWN_THALMOR, OWN_THALMOR, 0.0, False, None, "")
			ElseIf Strength[i] <= 2 && now - Since[i] >= WithdrawAfterDays
				Withdraw(i, now)
			EndIf
		EndIf
	ElseIf o == OWN_WARDENS
		If inside
			InsideWardens(i, now)
		EndIf
	EndIf
EndFunction

Function SetOwner(Int i, Int newOwner, String via, Bool witness, Float now, Float cooldown)
	Int prev = Owner[i]
	PrevOwner[i] = prev
	Owner[i] = newOwner
	Since[i] = now
	Send(i, via, newOwner, prev, cooldown, witness, None, "")
EndFunction

Function Left(Int i)
	EnteredAt[i] = 0.0
	If Hostile[i]
		Int s = i * 6
		Int k = 0
		While k < 6
			Actor a = Slot[s + k]
			If a && !a.IsDead() && Owner[i] == OWN_THALMOR
				a.StopCombat()
				a.SetActorValue("Aggression", 0.0)
			EndIf
			k += 1
		EndWhile
	EndIf
	Hostile[i] = False
	Warned[i] = False
EndFunction

; ============================================================================
; The Thalmor at a camp the player is standing in
; ============================================================================
Function InsideThalmor(Int i, Float now)
	Actor player = Game.GetPlayer()
	ObjectReference siteMark = FindAnchor(i)
	SuppressBandits(i)
	If !siteMark
		Return
	EndIf
	Int s = i * 6
	; deaths: a soldier that is gone costs the garrison one
	Int k = 0
	Bool anyDead = False
	While k < 6
		Actor a = Slot[s + k]
		If a && a.IsDead()
			If k == 0
				Send(i, "dead", OWN_THALMOR, OWN_THALMOR, 0.0, True, a, "|faction=thalmor|rank=officer")
			EndIf
			Slot[s + k] = None
			If Strength[i] > 0
				Strength[i] = Strength[i] - 1
			EndIf
			anyDead = True
		EndIf
		k += 1
	EndWhile
	; bodies for whoever is still owed one
	k = 0
	While k < 6 && Pending[i] > 0
		If !Slot[s + k]
			Actor fresh = SpawnThalmor(i, k, siteMark)
			If fresh
				Slot[s + k] = fresh
				Pending[i] = Pending[i] - 1
				If k == 0
					Send(i, "assign", OWN_THALMOR, OWN_THALMOR, 0.0, False, fresh, "|faction=thalmor|rank=officer|duty=commander")
				EndIf
			Else
				k = 6
			EndIf
		EndIf
		k += 1
	EndWhile
	PlaceBanner(i, siteMark)
	If Strength[i] <= 0 && Pending[i] <= 0
		Cleared(i, now)
		Return
	EndIf
	; warn first, fight if the player stays or attacks
	Float real = Utility.GetCurrentRealTime()
	If !Hostile[i]
		Bool attacked = anyDead
		k = 0
		While k < 6
			Actor b = Slot[s + k]
			If b && !b.IsDead() && b.IsInCombat() && b.GetCombatTarget() == player
				attacked = True
			EndIf
			k += 1
		EndWhile
		Float stayed = real - EnteredAt[i]
		If !Warned[i]
			Warned[i] = True
			Debug.Notification("Thalmor soldiers at " + Names[i] + " watch you. They will not suffer a trespasser for long.")
		ElseIf stayed >= WarnSeconds * 0.66 && stayed < WarnSeconds
			Debug.Notification("Thalmor soldier: Leave this place. Now.")
		EndIf
		If attacked || stayed >= WarnSeconds
			GoHostile(i)
		EndIf
	EndIf
	; wary but not fighting: keep to the camp
	If !Hostile[i]
		Leash(i, siteMark)
		PatrolOne(i, siteMark)
	EndIf
EndFunction

Function GoHostile(Int i)
	Actor player = Game.GetPlayer()
	Hostile[i] = True
	If Contested[i] == 0
		Contested[i] = 1
		Send(i, "contested", OWN_THALMOR, OWN_THALMOR, 0.0, True, None, "")
	EndIf
	Int s = i * 6
	Int k = 0
	While k < 6
		Actor a = Slot[s + k]
		If a && !a.IsDead()
			a.SetActorValue("Aggression", 2.0)
			a.StartCombat(player)
		EndIf
		k += 1
	EndWhile
EndFunction

Actor Function SpawnThalmor(Int i, Int k, ObjectReference siteMark)
	Int baseId = 0x0002B35E        ; LvlThalmorMelee1H
	If k == 0
		baseId = 0x0007DCAA        ; LvlThalmorBoss: the officer
	ElseIf k % 2 == 0
		baseId = 0x0002B361        ; LvlThalmorMissile
	EndIf
	Form base = Game.GetFormFromFile(baseId, "Skyrim.esm")
	If !base
		Return None
	EndIf
	ObjectReference r = siteMark.PlaceAtMe(base, 1, False, False)
	Actor a = r as Actor
	If !a
		Return None
	EndIf
	Float ang = (k as Float) * 60.0
	Float rad = SpawnRing
	If k == 0
		rad = 80.0
	EndIf
	a.MoveTo(siteMark, Math.Sin(ang) * rad, Math.Cos(ang) * rad, 0.0)
	a.SetActorValue("Aggression", 0.0)   ; wary, not hostile, until the warning runs out
	Return a
EndFunction

; The camp's own map marker, found while the player is near it (the location's records are shared between some
; locations, so the marker's name must match the site's).
ObjectReference Function FindAnchor(Int i)
	If Anchor[i]
		Return Anchor[i]
	EndIf
	Actor player = Game.GetPlayer()
	Form marker = Game.GetFormFromFile(0x00000010, "Skyrim.esm")   ; MapMarker
	ObjectReference r = Game.FindClosestReferenceOfType(marker, player.GetPositionX(), player.GetPositionY(), player.GetPositionZ(), 9000.0)
	If r && r.GetDisplayName() == Names[i]
		Anchor[i] = r
	EndIf
	Return Anchor[i]
EndFunction

; Vanilla bandits come back whenever a cleared camp's cell resets; an occupied or cooling camp must not refill.
Function SuppressBandits(Int i)
	Actor player = Game.GetPlayer()
	Cell c = player.GetParentCell()
	If !c
		Return
	EndIf
	Faction bandits = Game.GetFormFromFile(0x0001BCC0, "Skyrim.esm") as Faction
	If !bandits
		Return
	EndIf
	Int n = c.GetNumRefs(43)
	If n > 250
		n = 250
	EndIf
	Int j = 0
	While j < n
		Actor a = c.GetNthRef(j, 43) as Actor
		If a && a != player && !a.IsDead() && !a.IsDisabled() && a.IsInFaction(bandits)
			a.DisableNoWait()
		EndIf
		j += 1
	EndWhile
EndFunction

Function PlaceBanner(Int i, ObjectReference siteMark)
	Int p = i * 3
	If Props[p] || !siteMark
		Return
	EndIf
	Form rod = Game.GetFormFromFile(0x000FEDEE, "Skyrim.esm")
	Form banner = Game.GetFormFromFile(0x000FED43, "Skyrim.esm")
	If rod
		Props[p + 1] = siteMark.PlaceAtMe(rod, 1, False, False)
		Props[p + 1].MoveTo(siteMark, 120.0, 0.0, 0.0)
	EndIf
	If banner
		Props[p] = siteMark.PlaceAtMe(banner, 1, False, False)
		Props[p].MoveTo(siteMark, 120.0, 0.0, 0.0)
	EndIf
EndFunction

Function RemoveProps(Int i)
	Int p = i * 3
	Int k = 0
	While k < 3
		If Props[p + k]
			Props[p + k].DisableNoWait()
			Props[p + k].Delete()
			Props[p + k] = None
		EndIf
		k += 1
	EndWhile
EndFunction

; One idle soldier walks to a spot near the camp; latent, so it runs on its own event stack.
Function PatrolOne(Int i, ObjectReference siteMark)
	Int s = i * 6
	Int k = Utility.RandomInt(0, 5)
	Actor a = Slot[s + k]
	If a && !a.IsDead() && !a.IsInCombat() && !a.IsPlayerTeammate()
		Int h = ModEvent.Create("LWTerritory_Patrol")
		If h
			ModEvent.PushForm(h, a)
			ModEvent.PushForm(h, siteMark)
			ModEvent.PushFloat(h, Utility.RandomFloat(0.0 - PatrolRadius, PatrolRadius))
			ModEvent.Send(h)
		EndIf
	EndIf
EndFunction

; Anyone more than LeashRadius from the camp marker who is not fighting and not following the player walks back
; to the middle of the camp (their own AI would let them wander off).
Function Leash(Int i, ObjectReference siteMark)
	Int s = i * 6
	Int k = 0
	While k < 6
		Actor a = Slot[s + k]
		If a && !a.IsDead() && !a.IsInCombat() && !a.IsPlayerTeammate() && a.GetDistance(siteMark) > LeashRadius
			Int h = ModEvent.Create("LWTerritory_Patrol")
			If h
				ModEvent.PushForm(h, a)
				ModEvent.PushForm(h, siteMark)
				ModEvent.PushFloat(h, 0.0)
				ModEvent.Send(h)
			EndIf
		EndIf
		k += 1
	EndWhile
EndFunction

Event OnPatrol(Form who, Form where, Float offset)
	Actor a = who as Actor
	ObjectReference r = where as ObjectReference
	If a && r && !a.IsDead() && !a.IsInCombat()
		ObjectReference spot = r.PlaceAtMe(Game.GetFormFromFile(0x0000003B, "Skyrim.esm"), 1, False, False)
		spot.MoveTo(r, offset, -offset, 0.0)
		a.PathToReference(spot, 0.5)
		spot.Delete()
	EndIf
EndEvent

Function Cleared(Int i, Float now)
	Float until = now + CooldownDays
	CooldownUntil[i] = until
	OccupyAt[i] = until + Utility.RandomFloat(0.0, ReclaimExtraDays)
	Strength[i] = 0
	Pending[i] = 0
	Hostile[i] = False
	RemoveProps(i)
	ForgetSlots(i, False)
	SetOwner(i, OWN_NONE, "cleared", True, now, until)
EndFunction

Function Withdraw(Int i, Float now)
	Float until = now + CooldownDays
	CooldownUntil[i] = until
	OccupyAt[i] = until + Utility.RandomFloat(0.0, ReclaimExtraDays)
	Strength[i] = 0
	Pending[i] = 0
	RemoveProps(i)
	ForgetSlots(i, True)
	SetOwner(i, OWN_NONE, "withdrawn", False, now, until)
EndFunction

; Let go of a site's soldiers. Thalmor ones that are still alive are removed (they march off); assigned people
; are only released.
Function ForgetSlots(Int i, Bool removeThalmor)
	Int s = i * 6
	Int k = 0
	While k < 6
		Actor a = Slot[s + k]
		If a && Owner[i] != OWN_WARDENS && removeThalmor && !a.IsDead()
			a.DisableNoWait()
			a.Delete()
		EndIf
		Slot[s + k] = None
		SlotRank[s + k] = 0
		k += 1
	EndWhile
EndFunction

; ============================================================================
; The Plains Wardens' holdings
; ============================================================================
Function InsideWardens(Int i, Float now)
	Int s = i * 6
	Int k = 0
	While k < 6
		Actor a = Slot[s + k]
		If a && a.IsDead()
			Send(i, "dead", OWN_WARDENS, OWN_WARDENS, 0.0, True, a, "|faction=wardens")
			Slot[s + k] = None
			SlotRank[s + k] = 0
			If Strength[i] > 0
				Strength[i] = Strength[i] - 1
			EndIf
		EndIf
		k += 1
	EndWhile
	ObjectReference siteMark = FindAnchor(i)
	SuppressBandits(i)
	If siteMark
		PlaceWardenStandard(i, siteMark)
		Leash(i, siteMark)
		PatrolOne(i, siteMark)
	EndIf
EndFunction

; Until the Wardens' own banner art exists, no standard is placed (see the README).
Function PlaceWardenStandard(Int i, ObjectReference siteMark)
EndFunction

; The power's effect calls this. The menu works on the holding the player is standing in and, for the
; people options, on the person in front of them.
Function OpenMenu()
	If !Ready || !MenuMain
		Return
	EndIf
	Actor player = Game.GetPlayer()
	Int here = SiteHere(player)
	Int choice = MenuMain.Show()
	If choice == 0
		Establish(here)
	ElseIf choice == 1
		WithdrawHolding(here)
	ElseIf choice == 2
		Inspect(here)
	ElseIf choice == 3
		AssignNearest(here, False)
	ElseIf choice == 4
		AssignNearest(here, True)
	ElseIf choice == 5
		RecallNearest()
	ElseIf choice == 6
		TransferNearest()
	ElseIf choice == 7
		DebugMenuOpen(here)
	EndIf
EndFunction

; Test tools without the console: status, occupy or clear the camp you stand in, reset every camp.
Function DebugMenuOpen(Int here)
	If !MenuDebug
		Return
	EndIf
	Int pick = MenuDebug.Show()
	If pick == 0
		DebugStatus()
	ElseIf pick == 1
		If here < 0
			Debug.Notification("Stand at one of the camps first.")
		ElseIf Owner[here] == OWN_WARDENS
			Debug.Notification("The Plains Wardens hold " + Names[here] + ". Stand down first.")
		Else
			DebugSetOwner(here, OWN_THALMOR)
			Debug.Notification("The Thalmor take " + Names[here] + " (test).")
		EndIf
	ElseIf pick == 2
		If here < 0
			Debug.Notification("Stand at one of the camps first.")
		Else
			DebugSetOwner(here, OWN_NONE)
			Debug.Notification(Names[here] + " is cleared and cooling down (test).")
		EndIf
	ElseIf pick == 3
		DebugReset()
	EndIf
EndFunction

Actor Function Facing()
	Actor player = Game.GetPlayer()
	Actor a = Game.GetCurrentCrosshairRef() as Actor
	If !a || a == player
		a = Game.FindClosestActor(player.GetPositionX(), player.GetPositionY(), player.GetPositionZ(), 450.0)
	EndIf
	If !a || a == player || a.IsDead() || a.IsChild()
		Return None
	EndIf
	Return a
EndFunction

Function Establish(Int here)
	Float now = Utility.GetCurrentGameTime() + 1.0
	If here < 0
		Debug.Notification("There is no camp here to hold.")
	ElseIf Owner[here] == OWN_WARDENS
		Debug.Notification(Names[here] + " is already held by the Plains Wardens.")
	ElseIf Owner[here] != OWN_NONE
		Debug.Notification(Names[here] + " is not clear: its " + OwnerName(Owner[here]) + " must be driven out first.")
	Else
		Strength[here] = 0
		Pending[here] = 0
		OccupyAt[here] = 0.0
		CooldownUntil[here] = 0.0
		ClearedAt[here] = now
		SetOwner(here, OWN_WARDENS, "established", True, now, 0.0)
		FindAnchor(here)
		Debug.Notification("The Plains Wardens' standard is raised at " + Names[here] + ".")
	EndIf
EndFunction

Function WithdrawHolding(Int here)
	Float now = Utility.GetCurrentGameTime() + 1.0
	If here < 0 || Owner[here] != OWN_WARDENS
		Debug.Notification("The Plains Wardens do not hold this place.")
		Return
	EndIf
	Int s = here * 6
	Int k = 0
	While k < 6
		Actor a = Slot[s + k]
		If a
			Slot[s + k] = None
			SlotRank[s + k] = 0
		EndIf
		k += 1
	EndWhile
	Strength[here] = 0
	CooldownUntil[here] = now + CooldownDays
	OccupyAt[here] = now + CooldownDays + Utility.RandomFloat(OccupyDelayMinDays, OccupyDelayMaxDays)
	RemoveProps(here)
	SetOwner(here, OWN_NONE, "abandoned", True, now, 0.0)
	Debug.Notification("The Plains Wardens stand down at " + Names[here] + ".")
EndFunction

Int Function SlotOf(Actor a)
	Int k = 0
	While k < 48
		If Slot[k] == a
			Return k
		EndIf
		k += 1
	EndWhile
	Return -1
EndFunction

Function AssignNearest(Int here, Bool commander)
	Actor a = Facing()
	If !a
		Debug.Notification("Face the person you mean to post.")
		Return
	EndIf
	If here < 0 || Owner[here] != OWN_WARDENS
		Debug.Notification("Post people at a holding of the Plains Wardens.")
		Return
	EndIf
	Int existing = SlotOf(a)
	Int s = here * 6
	If existing >= 0 && existing / 6 != here
		Debug.Notification(a.GetDisplayName() + " is already posted at " + Names[existing / 6] + ". Use Transfer.")
		Return
	EndIf
	If existing < 0
		Int free = -1
		Int k = 0
		While k < 6 && free < 0
			If !Slot[s + k]
				free = s + k
			EndIf
			k += 1
		EndWhile
		If free < 0
			Debug.Notification(Names[here] + " has no room for more people.")
			Return
		EndIf
		Slot[free] = a
		existing = free
		Strength[here] = Strength[here] + 1
	EndIf
	If commander
		Int j = 0
		While j < 6
			SlotRank[s + j] = 0
			j += 1
		EndWhile
		SlotRank[existing] = 1
	ElseIf SlotRank[existing] == 1 && !commander
		Debug.Notification(a.GetDisplayName() + " is already posted here.")
		Return
	EndIf
	String rank = "soldier"
	If SlotRank[existing] == 1
		rank = "commander"
	EndIf
	Send(here, "assign", OWN_WARDENS, OWN_WARDENS, 0.0, True, a, "|faction=wardens|rank=" + rank + "|duty=garrison|hp=" + HealthFraction(a))
	WalkTo(a, FindAnchor(here))
	Debug.Notification(a.GetDisplayName() + " is posted at " + Names[here] + " (" + rank + ").")
EndFunction

Function RecallNearest()
	Actor a = Facing()
	Int at = -1
	If a
		at = SlotOf(a)
	EndIf
	If !a || at < 0
		Debug.Notification("That person holds no post.")
		Return
	EndIf
	Int i = at / 6
	Slot[at] = None
	SlotRank[at] = 0
	If Strength[i] > 0
		Strength[i] = Strength[i] - 1
	EndIf
	Send(i, "recall", Owner[i], Owner[i], 0.0, True, a, "|faction=wardens")
	Debug.Notification(a.GetDisplayName() + " is released from " + Names[i] + ".")
EndFunction

Function TransferNearest()
	Actor a = Facing()
	Int at = -1
	If a
		at = SlotOf(a)
	EndIf
	If !a || at < 0
		Debug.Notification("That person holds no post.")
		Return
	EndIf
	If !MenuSites
		Return
	EndIf
	Int to = MenuSites.Show()
	If to < 0 || to >= SITES
		Return
	EndIf
	Int from = at / 6
	If to == from
		Debug.Notification(a.GetDisplayName() + " is already posted at " + Names[to] + ".")
		Return
	EndIf
	If Owner[to] != OWN_WARDENS
		Debug.Notification(Names[to] + " is not held by the Plains Wardens.")
		Return
	EndIf
	Int s = to * 6
	Int free = -1
	Int k = 0
	While k < 6 && free < 0
		If !Slot[s + k]
			free = s + k
		EndIf
		k += 1
	EndWhile
	If free < 0
		Debug.Notification(Names[to] + " has no room for more people.")
		Return
	EndIf
	Slot[at] = None
	SlotRank[at] = 0
	Slot[free] = a
	If Strength[from] > 0
		Strength[from] = Strength[from] - 1
	EndIf
	Strength[to] = Strength[to] + 1
	Send(from, "transfer", OWN_WARDENS, OWN_WARDENS, 0.0, True, a, "|faction=wardens|rank=soldier|to=" + Keys[to])
	WalkTo(a, FindAnchor(to))
	Debug.Notification(a.GetDisplayName() + " goes to " + Names[to] + ".")
EndFunction

Function Inspect(Int here)
	If here < 0
		Debug.MessageBox("You are not at one of the camps. Camps: " + CampLines())
		Return
	EndIf
	String text = Names[here] + ": " + OwnerName(Owner[here])
	If Owner[here] == OWN_THALMOR
		text += ", " + Strength[here] + " soldiers"
		If Contested[here] == 1
			text += " (contested)"
		EndIf
	ElseIf Owner[here] == OWN_NONE
		If CooldownUntil[here] > 0.0
			text += ", cleared; nobody comes back before day " + (CooldownUntil[here] as Int)
		EndIf
	EndIf
	If Owner[here] == OWN_WARDENS
		Int s = here * 6
		Int k = 0
		Int n = 0
		While k < 6
			Actor a = Slot[s + k]
			If a
				String role = "soldier"
				If SlotRank[s + k] == 1
					role = "commander"
				EndIf
				text += "\n" + a.GetDisplayName() + ", " + role + ", health " + ((HealthFraction(a) * 100.0) as Int) + "%"
				n += 1
			EndIf
			k += 1
		EndWhile
		If n == 0
			text += "\nNobody is posted here yet."
		EndIf
	EndIf
	Debug.MessageBox(text)
EndFunction

String Function CampLines()
	String t = ""
	Int i = 0
	While i < SITES
		t += "\n" + Names[i] + ": " + OwnerName(Owner[i])
		i += 1
	EndWhile
	Return t
EndFunction

Float Function HealthFraction(Actor a)
	Float m = a.GetBaseActorValue("Health")
	If m <= 0.0
		Return 1.0
	EndIf
	Float f = a.GetActorValue("Health") / m
	If f > 1.0
		f = 1.0
	ElseIf f < 0.0
		f = 0.0
	EndIf
	Return f
EndFunction

Function WalkTo(Actor a, ObjectReference where)
	If where && a && !a.IsDead() && a.GetDistance(where) > 600.0
		Int h = ModEvent.Create("LWTerritory_Patrol")
		If h
			ModEvent.PushForm(h, a)
			ModEvent.PushForm(h, where)
			ModEvent.PushFloat(h, 0.0)
			ModEvent.Send(h)
		EndIf
	EndIf
EndFunction

String Function OwnerName(Int o)
	If o == OWN_BANDIT
		Return "bandit"
	ElseIf o == OWN_THALMOR
		Return "thalmor"
	ElseIf o == OWN_WARDENS
		Return "wardens"
	EndIf
	Return "unoccupied"
EndFunction

; ============================================================================
; The report to the server
; ============================================================================
Function Send(Int i, String via, Int newOwner, Int prev, Float cooldown, Bool witness, Actor who, String extra)
	Counter += 1
	String body = "site=" + Keys[i] + "|via=" + via + "|owner=" + OwnerName(newOwner) + "|prev=" + OwnerName(prev)
	body += "|strength=" + Strength[i] + "|contested=" + Contested[i] + "|since=" + Since[i]
	If cooldown > 0.0
		body += "|cooldown=" + cooldown
	EndIf
	body += extra
	Int h = ModEvent.Create("LivingWorld_Territory")
	If h
		ModEvent.PushString(h, body)
		If witness
			ModEvent.PushFloat(h, 1.0)
		Else
			ModEvent.PushFloat(h, 0.0)
		EndIf
		If who
			ModEvent.PushForm(h, who)
		Else
			ModEvent.PushForm(h, None)
		EndIf
		ModEvent.Send(h)
	EndIf
EndFunction

; ============================================================================
; Testing and cleanup. Skyrim VR's console has no cqf, so: the power's Debug tools menu, or say in any Mantella
; conversation "debug territory occupy halted stream" / "debug territory clear <camp>" / "debug territory status" /
; "debug territory reset". The server sends "verb|site index" (-1 = none named) as LivingWorld_TerritoryDo.
; ============================================================================
Event OnTerritoryDo(String eventName, String order, Float numArg, Form sender)
	DoOrder(order)
EndEvent

Function DoOrder(String order)
	If !Ready
		Setup()
	EndIf
	String verb = order
	Int i = -1
	Int bar = StringUtil.Find(order, "|")
	If bar >= 0
		verb = StringUtil.Substring(order, 0, bar)
		i = StringUtil.Substring(order, bar + 1) as Int
	EndIf
	If i < 0 || i >= SITES
		i = SiteHere(Game.GetPlayer())
	EndIf
	If verb == "status"
		DebugStatus()
	ElseIf verb == "reset"
		DebugReset()
	ElseIf verb == "occupy"
		If i < 0
			i = 0   ; nothing named and not at a camp: Halted Stream Camp
		EndIf
		If Owner[i] == OWN_WARDENS
			Debug.Notification("The Plains Wardens hold " + Names[i] + ". Stand down first.")
		ElseIf Owner[i] == OWN_THALMOR
			Debug.Notification("The Thalmor already hold " + Names[i] + ".")
		Else
			DebugSetOwner(i, OWN_THALMOR)
			NextReinforce[i] = Utility.GetCurrentGameTime() + 1.0 + ReinforceEveryDays
			Debug.Notification("The Thalmor take " + Names[i] + " (test).")
		EndIf
	ElseIf verb == "clear"
		If i < 0
			Debug.Notification("Name a camp, or stand at one.")
		ElseIf Owner[i] == OWN_NONE
			Debug.Notification(Names[i] + " is already empty.")
		Else
			DebugSetOwner(i, OWN_NONE)
			Debug.Notification(Names[i] + " is cleared and cooling down (test).")
		EndIf
	EndIf
EndFunction

Function DebugStatus()
	Debug.MessageBox("Territory" + CampLines())
EndFunction

Function DebugSetOwner(Int i, Int newOwner)
	Float now = Utility.GetCurrentGameTime() + 1.0
	If i < 0 || i >= SITES
		Return
	EndIf
	If newOwner == OWN_THALMOR
		Strength[i] = ThalmorStrength
		Pending[i] = ThalmorStrength
		SetOwner(i, OWN_THALMOR, "occupied", False, now, 0.0)
	ElseIf newOwner == OWN_NONE
		Owner[i] = OWN_THALMOR
		Cleared(i, now)
	Else
		SetOwner(i, newOwner, "established", False, now, 0.0)
	EndIf
EndFunction

Function DebugOccupyNow(Int i)
	; make a cleared camp take its turn on the next poll: no delay, no cooldown, certain
	OccupyAt[i] = Utility.GetCurrentGameTime() + 1.0
	CooldownUntil[i] = 0.0
	Weights[i] = 1.0
EndFunction

Function DebugReset()
	; every soldier and prop this script made is removed, every camp goes back to bandit
	Int i = 0
	While i < SITES
		Owner[i] = OWN_THALMOR
		RemoveProps(i)
		ForgetSlots(i, True)
		Owner[i] = OWN_BANDIT
		Strength[i] = 0
		Pending[i] = 0
		Contested[i] = 0
		OccupyAt[i] = 0.0
		CooldownUntil[i] = 0.0
		Anchor[i] = None
		i += 1
	EndWhile
	Debug.Notification("Territory reset.")
EndFunction
