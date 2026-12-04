Scriptname DP_QuestScript extends Quest
{Diplomatic Passage: temporary, reversible safe conduct between registered Imperial and Stormcloak delegates.

How it works (README "How the hostility works" has the evidence):
- Nobody leaves or changes a faction. Protection is ADDED through the aliases of DP_SessionQuest:
  delegates (aliases 0-19) get DP_DelegateFaction, Imperial / Stormcloak people near the player (aliases 20-59,
  found by DP_ScanQuest) get DP_HostFaction. Delegates are allies of each other and friends of hosts; hosts
  are not friends of each other, so unregistered soldiers keep their normal hostility.
  The engine removes alias factions by itself when an alias is cleared or the quest stops.
- Delegates are set Unaggressive while protected (DP_CalmDelegates, default on), so they never START a fight.
  Hosts can be calmed too (DP_CalmHosts, default off) if the in-game check shows a hostile pairing left.
- A negative personal relationship between a delegate and someone on the other side is lifted to neutral.
- Watchdog: a protected actor that targets a protected counterpart is told to stop.
- Every value changed (aggression, relationship rank) is written to a journal first and restored from it, so
  End Safe Conduct, a delegate dying, the session quest stopping unexpectedly, or a load in the middle of a
  restore all end in the original values.
Vanilla Papyrus only: no SKSE.}

Spell Property PassageSpell Auto
Spell Property DesignateSpell Auto
Spell Property DelegationSpell Auto
Spell Property EndSpell Auto
Quest Property SessionQuest Auto
Quest Property ScanQuest Auto
Faction Property DelegateFaction Auto
Faction Property HostFaction Auto
Faction Property CWImperialFaction Auto
Faction Property CWSonsFaction Auto
GlobalVariable Property DP_CalmDelegates Auto
GlobalVariable Property DP_CalmHosts Auto
GlobalVariable Property DP_ScanRadius Auto
GlobalVariable Property DP_MaxHours Auto
GlobalVariable Property DP_Debug Auto

Int Property DelegateSlots = 20 AutoReadOnly
Int Property HostSlots = 40 AutoReadOnly
Int Property ScanSlots = 40 AutoReadOnly
Int Property JournalSize = 128 AutoReadOnly
Float Property TickSeconds = 2.0 AutoReadOnly

; ---- saved state ------------------------------------------------------------------------------------------
Actor[] Roster              ; the registered delegation (Designate Delegate)
Actor[] Delegates           ; mirror of session aliases 0-19 (fast lookup; the aliases are the truth)
Actor[] Hosts               ; mirror of session aliases 20-59
Int[] DelegateSide          ; side of each delegate / host, worked out once when they are added
Int[] HostSide
Actor[] AggActor            ; journal: aggression changed by us
Float[] AggValue            ;          original base aggression
Actor[] RelA                ; journal: relationship rank changed by us
Actor[] RelB
Int[] RelRank               ;          original rank
Bool SessionActive
Bool Restoring
Bool Busy
Float SessionStartTime      ; game days
Int StopCombatCount         ; watchdog interventions this session (shown by status)

; =========================================================================================================
; Start-up / load
; =========================================================================================================
Event OnInit()
	EnsureInit()
	GiveSpells()
EndEvent

Function EnsureInit()
	If Roster.Length != 20
		Roster = new Actor[20]
	EndIf
	If Delegates.Length != 20
		Delegates = new Actor[20]
	EndIf
	If Hosts.Length != 40
		Hosts = new Actor[40]
	EndIf
	If DelegateSide.Length != 20
		DelegateSide = new Int[20]
	EndIf
	If HostSide.Length != 40
		HostSide = new Int[40]
	EndIf
	If AggActor.Length != 128
		AggActor = new Actor[128]
		AggValue = new Float[128]
	EndIf
	If RelA.Length != 128
		RelA = new Actor[128]
		RelB = new Actor[128]
		RelRank = new Int[128]
	EndIf
EndFunction

Function GiveSpells()
	Actor player = Game.GetPlayer()
	If PassageSpell && !player.HasSpell(PassageSpell)
		player.AddSpell(PassageSpell, False)
	EndIf
	If DesignateSpell && !player.HasSpell(DesignateSpell)
		player.AddSpell(DesignateSpell, False)
	EndIf
	If DelegationSpell && !player.HasSpell(DelegationSpell)
		player.AddSpell(DelegationSpell, False)
	EndIf
	If EndSpell && !player.HasSpell(EndSpell)
		player.AddSpell(EndSpell, False)
	EndIf
EndFunction

; Called by DP_PlayerAlias on every save load. Repairs anything a crash, an old save or a stopped quest left.
Function OnGameLoaded()
	Lock()
	EnsureInit()
	GiveSpells()
	If Restoring
		Log("load: a restore was interrupted, finishing it")
		EndInternal("finished an interrupted restore")
	ElseIf SessionActive && !SessionQuest.IsRunning()
		EndInternal("the safe-conduct session had stopped; everyone restored")
	ElseIf !SessionActive && SessionQuest.IsRunning()
		EndInternal("cleared a leftover session")
	ElseIf SessionActive
		SyncMirrors()
		RegisterForSingleUpdate(1.0)
	ElseIf JournalCount() > 0
		RestoreAllJournal()
		Log("load: restored leftover journal entries")
	EndIf
	Unlock()
EndFunction

; =========================================================================================================
; Spell entry points (kept short: heavy work happens in OnUpdate)
; =========================================================================================================
Function CastPassage(Actor akTarget)
	Lock()
	Int r = ProtectInternal(akTarget)
	If r == 0
		Notify("Diplomatic Passage: safe conduct granted. Neither side will start a fight with them.")
	ElseIf r == 1
		Notify("Diplomatic Passage: already under safe conduct.")
	ElseIf r == -2
		Notify("Diplomatic Passage: no room for more delegates (20).")
	Else
		Notify("Diplomatic Passage: that cannot be placed under safe conduct.")
	EndIf
	Unlock()
	RegisterForSingleUpdate(0.2)
EndFunction

Function CastDesignate(Actor akTarget)
	Lock()
	EnsureInit()
	If !akTarget || akTarget == Game.GetPlayer() || akTarget.IsDead()
		Notify("Designate Delegate: cast this at a living person.")
		Unlock()
		Return
	EndIf
	Int r = Roster.Find(akTarget)
	If r >= 0
		Roster[r] = None
		Int d = Delegates.Find(akTarget)
		If d >= 0
			ReleaseSlot(d)
		EndIf
		Notify("Removed from the delegation (" + RosterCount() + " left).")
		If SessionActive && DelegateCount() == 0
			EndInternal("no delegates left")
		EndIf
	Else
		Int free = Roster.Find(None)
		If free < 0
			Notify("The delegation is full (20). Remove someone first.")
		Else
			Roster[free] = akTarget
			If SessionActive
				ProtectInternal(akTarget)
				Notify("Joined the delegation and is under safe conduct now (" + RosterCount() + " delegates).")
			Else
				Notify("Joined the delegation (" + RosterCount() + " delegates). Cast Delegation Safe Conduct to protect them.")
			EndIf
		EndIf
	EndIf
	Unlock()
	RegisterForSingleUpdate(0.2)
EndFunction

Function CastDelegation()
	Lock()
	EnsureInit()
	If RosterCount() == 0 && DelegateCount() == 0
		Notify("No delegates registered. Cast Designate Delegate at each member first.")
		Unlock()
		Return
	EndIf
	Bool wasActive = SessionActive && SessionQuest.IsRunning()
	Int added = 0
	Int full = 0
	Int i = 0
	While i < 20
		Actor a = Roster[i]
		If a
			If a.IsDead()
				Roster[i] = None
			Else
				Int r = ProtectInternal(a)
				If r == 0
					added += 1
				ElseIf r == -2
					full += 1
				EndIf
			EndIf
		EndIf
		i += 1
	EndWhile
	If wasActive && added == 0
		Notify("Safe conduct already in force: " + DelegateCount() + " delegates, " + HostCount() + " nearby personnel covered.")
	ElseIf wasActive
		Notify("Safe conduct extended to " + added + " more (" + DelegateCount() + " delegates).")
	Else
		Notify("Delegation Safe Conduct in force for " + DelegateCount() + " delegates.")
	EndIf
	If full > 0
		Notify(full + " could not be added: 20 delegates at most.")
	EndIf
	Unlock()
	RegisterForSingleUpdate(0.2)
EndFunction

Function CastEnd()
	Lock()
	If SessionActive || SessionQuest.IsRunning() || Restoring
		EndInternal("Safe conduct ended. Everyone is back to normal.")
	ElseIf JournalCount() > 0
		RestoreAllJournal()
		Notify("No safe conduct was in force; leftover changes were restored.")
	Else
		Notify("No safe conduct is in force.")
	EndIf
	Unlock()
EndFunction

; ---- console helpers: cqf DP_Quest <Function> [args] --------------------------------------------------------
Function StartDelegation()
	CastDelegation()
EndFunction

Function EndSafeConduct()
	CastEnd()
EndFunction

Function AddDelegate(Actor akActor)
	If Roster.Find(akActor) < 0
		CastDesignate(akActor)
	EndIf
EndFunction

Function RemoveDelegate(Actor akActor)
	If Roster.Find(akActor) >= 0
		CastDesignate(akActor)
	EndIf
EndFunction

Function ClearRoster()
	Lock()
	EnsureInit()
	Int i = 0
	While i < 20
		Roster[i] = None
		i += 1
	EndWhile
	Unlock()
	Notify("Delegation list cleared.")
EndFunction

; Restores every journaled value and stops the session, whatever state the mod thinks it is in.
Function EmergencyRestore()
	Busy = False
	Lock()
	EnsureInit()
	EndInternal("Emergency restore done.")
	Unlock()
EndFunction

Function Status()
	Notify("Safe conduct " + OnOff(SessionActive) + ": " + DelegateCount() + " delegates, " + HostCount() + " nearby personnel, roster " + RosterCount() + ", stops " + StopCombatCount + ", journal " + JournalCount() + ".")
EndFunction

; In-game check of the actual engine reaction between every protected delegate and every counterpart.
; GetFactionReaction: 0 neutral, 1 enemy, 2 ally, 3 friend.
Function Diagnose()
	Int pairs = 0
	Int hostile = 0
	Int friendly = 0
	Int i = 0
	While i < 20
		Actor d = Delegates[i]
		If d
			Int j = 0
			While j < 60
				Actor o = None
				Int sideO = 0
				If j < 20
					o = Delegates[j]
					sideO = DelegateSide[j]
				Else
					o = Hosts[j - 20]
					sideO = HostSide[j - 20]
				EndIf
				If o && o != d && SidesOppose(DelegateSide[i], sideO)
					Int toD = o.GetFactionReaction(d)
					Int fromD = d.GetFactionReaction(o)
					pairs += 1
					If toD == 1 || fromD == 1
						hostile += 1
					ElseIf toD >= 2 && fromD >= 2
						friendly += 1
					EndIf
					Debug.Trace("[DiplomaticPassage] diagnose " + d + " (side " + DelegateSide[i] + ", aggression " + d.GetActorValue("Aggression") + ") <-> " + o + " (side " + sideO + ", aggression " + o.GetActorValue("Aggression") + "): them->delegate " + toD + ", delegate->them " + fromD + ", rank " + d.GetRelationshipRank(o))
				EndIf
				j += 1
			EndWhile
		EndIf
		i += 1
	EndWhile
	If pairs == 0
		Notify("Diagnose: no delegate has anyone from the other side nearby to check.")
	ElseIf hostile == 0
		Notify("Diagnose: " + pairs + " cross-side pairings checked, " + friendly + " friendly, none hostile.")
	Else
		Notify("Diagnose: " + hostile + " of " + pairs + " pairings still read as enemies. The watchdog stops their fights; set DP_CalmHosts to 1 to stop them starting.")
	EndIf
EndFunction

; =========================================================================================================
; Alias callbacks (DP_ProtectedAlias, DP_PlayerAlias)
; =========================================================================================================
Function OnProtectedCombat(Actor akWho, Actor akTarget)
	If !SessionActive || !akWho || !akTarget
		Return
	EndIf
	If IsProtectedPair(akWho, akTarget)
		akWho.StopCombat()
		StopCombatCount += 1
		Log("watchdog: stopped " + akWho + " attacking " + akTarget)
	EndIf
EndFunction

Function OnProtectedDeath(Actor akWho)
	Lock()
	Int d = Delegates.Find(akWho)
	If d >= 0
		ReleaseSlot(d)
		If SessionActive && DelegateCount() == 0
			EndInternal("Safe conduct ended: no living delegates left.")
		EndIf
	Else
		Int h = Hosts.Find(akWho)
		If h >= 0
			ReleaseSlot(20 + h)
		EndIf
	EndIf
	Unlock()
EndFunction

; =========================================================================================================
; Tick: failsafes, scan for counterparts, watchdog
; =========================================================================================================
Event OnUpdate()
	Lock()
	If Restoring
		EndInternal("finished an interrupted restore")
		Unlock()
		Return
	EndIf
	If !SessionActive
		Unlock()
		Return
	EndIf
	If !SessionQuest.IsRunning()
		EndInternal("Safe conduct ended unexpectedly; everyone restored.")
		Unlock()
		Return
	EndIf
	Float maxHours = DP_MaxHours.GetValue()
	If maxHours > 0.0 && (Utility.GetCurrentGameTime() - SessionStartTime) * 24.0 >= maxHours
		EndInternal("Safe conduct expired (" + (maxHours as Int) + " h). Everyone is back to normal.")
		Unlock()
		Return
	EndIf
	DropDeadDelegates()
	If DelegateCount() == 0
		EndInternal("Safe conduct ended: no delegates left.")
		Unlock()
		Return
	EndIf
	ScanHosts()
	Watchdog()
	Unlock()
	If SessionActive
		RegisterForSingleUpdate(TickSeconds)
	EndIf
EndEvent

Function DropDeadDelegates()
	Int i = 0
	While i < 20
		Actor a = Delegates[i]
		If a && a.IsDead()
			ReleaseSlot(i)
		EndIf
		i += 1
	EndWhile
EndFunction

Function ScanHosts()
	Actor player = Game.GetPlayer()
	Float radius = DP_ScanRadius.GetValue()
	; release hosts that died, unloaded or walked away
	Int i = 0
	While i < 40
		Actor h = Hosts[i]
		If h && (h.IsDead() || !h.Is3DLoaded() || player.GetDistance(h) > radius + 2000.0)
			ReleaseSlot(20 + i)
		EndIf
		i += 1
	EndWhile
	; refill from the scan quest (closest first)
	If ScanQuest.IsRunning()
		ScanQuest.Stop()
	EndIf
	Int w = 0
	While !ScanQuest.IsStopped() && w < 20
		Utility.Wait(0.05)
		w += 1
	EndWhile
	If !ScanQuest.Start()
		Return
	EndIf
	i = 0
	While i < 40
		ReferenceAlias al = ScanQuest.GetAlias(i) as ReferenceAlias
		Actor c = None
		If al
			c = al.GetActorRef()
		EndIf
		If c && c != player && !c.IsDead() && Delegates.Find(c) < 0 && Hosts.Find(c) < 0 && player.GetDistance(c) <= radius
			If AddHost(c) < 0
				i = 40 ; host slots full
			EndIf
		EndIf
		i += 1
	EndWhile
	ScanQuest.Stop()
EndFunction

Function Watchdog()
	Int i = 0
	While i < 60
		Actor x = None
		If i < 20
			x = Delegates[i]
		Else
			x = Hosts[i - 20]
		EndIf
		If x && x.IsInCombat()
			Actor t = x.GetCombatTarget()
			If t && IsProtectedPair(x, t)
				x.StopCombat()
				StopCombatCount += 1
				Log("watchdog tick: stopped " + x + " attacking " + t)
			EndIf
		EndIf
		i += 1
	EndWhile
EndFunction

; =========================================================================================================
; Protect / release
; =========================================================================================================
; 0 = now protected, 1 = was already, -1 = invalid, -2 = no free delegate slot
Int Function ProtectInternal(Actor a)
	EnsureInit()
	If !a || a == Game.GetPlayer() || a.IsDead()
		Return -1
	EndIf
	If Delegates.Find(a) >= 0
		Return 1
	EndIf
	Int slot = Delegates.Find(None)
	If slot < 0
		Return -2
	EndIf
	If !EnsureSession()
		Return -1
	EndIf
	Int h = Hosts.Find(a)
	If h >= 0
		ReleaseSlot(20 + h)
	EndIf
	ReferenceAlias al = SessionQuest.GetAlias(slot) as ReferenceAlias
	If !al
		Return -1
	EndIf
	al.ForceRefTo(a)
	Delegates[slot] = a
	DelegateSide[slot] = SideOf(a)
	If DP_CalmDelegates.GetValue() != 0.0
		CalmActor(a)
	EndIf
	SoftenRelationships(a)
	Log("protected " + a + " in slot " + slot + " (side " + DelegateSide[slot] + ")")
	Return 0
EndFunction

; -1 = no free host slot
Int Function AddHost(Actor c)
	Int slot = Hosts.Find(None)
	If slot < 0
		Return -1
	EndIf
	ReferenceAlias al = SessionQuest.GetAlias(20 + slot) as ReferenceAlias
	If !al
		Return -1
	EndIf
	al.ForceRefTo(c)
	Hosts[slot] = c
	HostSide[slot] = SideOf(c)
	If DP_CalmHosts.GetValue() != 0.0
		CalmActor(c)
	EndIf
	SoftenRelationships(c)
	Return slot
EndFunction

; aliasId 0-19 = delegate, 20-59 = host. Restores that actor's journal entries, then clears the alias.
Function ReleaseSlot(Int aliasId)
	Actor a = None
	If aliasId < 20
		a = Delegates[aliasId]
		Delegates[aliasId] = None
	Else
		a = Hosts[aliasId - 20]
		Hosts[aliasId - 20] = None
	EndIf
	If a
		RestoreActor(a)
	EndIf
	ReferenceAlias al = SessionQuest.GetAlias(aliasId) as ReferenceAlias
	If al
		al.Clear()
	EndIf
EndFunction

Bool Function EnsureSession()
	If SessionQuest.IsRunning()
		If !SessionActive
			SessionActive = True
			SessionStartTime = Utility.GetCurrentGameTime()
		EndIf
		Return True
	EndIf
	If !SessionQuest.Start()
		Log("could not start DP_SessionQuest")
		Return False
	EndIf
	SessionActive = True
	SessionStartTime = Utility.GetCurrentGameTime()
	StopCombatCount = 0
	Return True
EndFunction

; Restores everything we changed and stops the session. Safe to call twice; resumes after a load.
Function EndInternal(String msg)
	EnsureInit()
	Restoring = True
	SessionActive = False
	UnregisterForUpdate()
	Int i = 0
	While i < 60
		ReleaseSlot(i)
		i += 1
	EndWhile
	RestoreAllJournal()
	If SessionQuest.IsRunning()
		SessionQuest.Stop()
	EndIf
	If ScanQuest.IsRunning()
		ScanQuest.Stop()
	EndIf
	Restoring = False
	Notify(msg)
	Log("session ended: " + msg)
EndFunction

; Rebuild the lookup mirrors from the aliases (used after a load).
Function SyncMirrors()
	Int i = 0
	While i < 60
		Actor a = None
		ReferenceAlias al = SessionQuest.GetAlias(i) as ReferenceAlias
		If al
			a = al.GetActorRef()
		EndIf
		If i < 20
			Delegates[i] = a
			DelegateSide[i] = SideOf(a)
		Else
			Hosts[i - 20] = a
			HostSide[i - 20] = SideOf(a)
		EndIf
		i += 1
	EndWhile
EndFunction

; =========================================================================================================
; Journal: every change is recorded before it is made
; =========================================================================================================
Function CalmActor(Actor a)
	If AggActor.Find(a) >= 0
		Return
	EndIf
	Float orig = a.GetBaseActorValue("Aggression")
	If orig <= 0.0
		Return
	EndIf
	Int slot = AggActor.Find(None)
	If slot < 0
		Log("aggression journal full; " + a + " left as is")
		Return
	EndIf
	AggActor[slot] = a
	AggValue[slot] = orig
	a.SetActorValue("Aggression", 0.0)
EndFunction

; A negative personal relationship (rival .. archnemesis) between two people on opposite sides is lifted to
; acquaintance (0) for the session. Positive ones are never touched. Only pairs involving a delegate, and only
; between unique NPCs: generic guards and soldiers share one base record and have no personal relationships, and
; skipping them keeps a 40-guard scan from costing hundreds of engine calls.
Function SoftenRelationships(Actor a)
	If !a.GetActorBase().IsUnique()
		Return
	EndIf
	Bool aIsDelegate = Delegates.Find(a) >= 0
	Int sideA = SideOf(a)
	Int j = 0
	While j < 60
		Actor o = None
		Int sideO = 0
		If j < 20
			o = Delegates[j]
			sideO = DelegateSide[j]
		Else
			o = Hosts[j - 20]
			sideO = HostSide[j - 20]
		EndIf
		If o && o != a && (aIsDelegate || j < 20) && SidesOppose(sideA, sideO) && o.GetActorBase().IsUnique()
			Int rank = a.GetRelationshipRank(o)
			If rank < 0 && !RelJournaled(a, o)
				Int slot = RelA.Find(None)
				If slot >= 0
					RelA[slot] = a
					RelB[slot] = o
					RelRank[slot] = rank
					a.SetRelationshipRank(o, 0)
					Log("relationship " + a + " <-> " + o + " lifted from " + rank + " to 0")
				EndIf
			EndIf
		EndIf
		j += 1
	EndWhile
EndFunction

Bool Function RelJournaled(Actor a, Actor b)
	Int i = 0
	While i < 128
		If (RelA[i] == a && RelB[i] == b) || (RelA[i] == b && RelB[i] == a)
			Return True
		EndIf
		i += 1
	EndWhile
	Return False
EndFunction

Function RestoreActor(Actor a)
	Int i = AggActor.Find(a)
	While i >= 0
		a.SetActorValue("Aggression", AggValue[i])
		AggActor[i] = None
		AggValue[i] = 0.0
		i = AggActor.Find(a)
	EndWhile
	i = 0
	While i < 128
		If RelA[i] && (RelA[i] == a || RelB[i] == a)
			RestoreRel(i)
		EndIf
		i += 1
	EndWhile
EndFunction

Function RestoreRel(Int i)
	Actor x = RelA[i]
	Actor y = RelB[i]
	If x && y
		x.SetRelationshipRank(y, RelRank[i])
	EndIf
	RelA[i] = None
	RelB[i] = None
	RelRank[i] = 0
EndFunction

Function RestoreAllJournal()
	Int i = 0
	While i < 128
		Actor a = AggActor[i]
		If a
			a.SetActorValue("Aggression", AggValue[i])
		EndIf
		AggActor[i] = None
		AggValue[i] = 0.0
		If RelA[i]
			RestoreRel(i)
		EndIf
		i += 1
	EndWhile
EndFunction

Int Function JournalCount()
	Int n = 0
	Int i = 0
	While i < AggActor.Length
		If AggActor[i]
			n += 1
		EndIf
		If RelA[i]
			n += 1
		EndIf
		i += 1
	EndWhile
	Return n
EndFunction

; =========================================================================================================
; Helpers
; =========================================================================================================
; 0 = neither side (companion), 1 = Imperial, 2 = Stormcloak
Int Function SideOf(Actor a)
	If !a
		Return 0
	EndIf
	Bool imp = a.IsInFaction(CWImperialFaction)
	Bool sons = a.IsInFaction(CWSonsFaction)
	If imp && !sons
		Return 1
	ElseIf sons && !imp
		Return 2
	EndIf
	Return 0
EndFunction

; A companion (side 0) counts as opposite to both sides; two people of the same side never need protecting.
Bool Function SidesOppose(Int a, Int b)
	Return a != b || a == 0
EndFunction

; Delegate <-> delegate (any sides) and delegate <-> host. Never host <-> host: unregistered soldiers keep their
; normal hostility toward each other.
Bool Function IsProtectedPair(Actor x, Actor t)
	Bool xd = Delegates.Find(x) >= 0
	Bool td = Delegates.Find(t) >= 0
	If xd && td
		Return True
	EndIf
	If xd && Hosts.Find(t) >= 0
		Return True
	EndIf
	If td && Hosts.Find(x) >= 0
		Return True
	EndIf
	Return False
EndFunction

Int Function RosterCount()
	Return CountActors(Roster)
EndFunction

Int Function DelegateCount()
	Return CountActors(Delegates)
EndFunction

Int Function HostCount()
	Return CountActors(Hosts)
EndFunction

Int Function CountActors(Actor[] arr)
	Int n = 0
	Int i = 0
	While i < arr.Length
		If arr[i]
			n += 1
		EndIf
		i += 1
	EndWhile
	Return n
EndFunction

String Function OnOff(Bool b)
	If b
		Return "on"
	EndIf
	Return "off"
EndFunction

Function Notify(String msg)
	Debug.Notification(msg)
	Log(msg)
EndFunction

Function Log(String msg)
	Debug.Trace("[DiplomaticPassage] " + msg)
EndFunction

; Spells and the tick can run at the same time; one at a time changes state. Gives up waiting after 10 s so a
; lost flag can never lock the mod.
Function Lock()
	Int n = 0
	While Busy && n < 100
		Utility.Wait(0.1)
		n += 1
	EndWhile
	Busy = True
EndFunction

Function Unlock()
	Busy = False
EndFunction
