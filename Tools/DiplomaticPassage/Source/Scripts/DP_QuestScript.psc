Scriptname DP_QuestScript extends Quest
{Diplomatic Passage: temporary, reversible protection between Imperial and Stormcloak people.

Three groups, each held in quest aliases so the engine adds and removes the extra faction by itself:
- Delegates (DP_SessionQuest aliases 0-19, DP_DelegateFaction): people the player placed under safe conduct
  (Diplomatic Passage, Designate Delegate + Delegation Safe Conduct).
- Hosts (DP_SessionQuest aliases 20-59, DP_HostFaction): Imperial / Stormcloak people near the player while a
  safe conduct runs. Friends of delegates only; hosts stay enemies of each other.
- Zone (DP_ZoneQuest aliases 0-39, DP_ZoneFaction): Imperial / Stormcloak (and whitelisted) people inside the
  diplomatic radius around the player (Diplomatic Radius). Friends of each other and of delegates; released
  the moment they leave the radius.
Nobody leaves or changes a vanilla faction. Extra, all journaled and restored:
- Delegates set Unaggressive while protected (DP_CalmDelegates, default on); hosts / zone members only if
  DP_CalmHosts / DP_CalmZone is 1 (fallback if Diagnose still sees enemies).
- A negative personal relationship between unique NPCs on opposite sides is lifted to 0.
- Watchdog: a protected person targeting a protected counterpart is told to stop combat. Fights with anyone
  else (creatures, bandits, same-side brawls, people outside the groups) are never touched.
Every change is written to the journal before it is made and restored from it; restores are verified and a
failure is logged. Vanilla Papyrus only: no SKSE.}

Spell Property PassageSpell Auto
Spell Property DesignateSpell Auto
Spell Property DelegationSpell Auto
Spell Property EndSpell Auto
Spell Property RadiusSpell Auto
Quest Property SessionQuest Auto
Quest Property ScanQuest Auto
Quest Property ZoneQuest Auto
Faction Property DelegateFaction Auto
Faction Property HostFaction Auto
Faction Property ZoneFaction Auto
Faction Property CWImperialFaction Auto
Faction Property CWSonsFaction Auto
FormList Property DP_Whitelist Auto
FormList Property DP_Blacklist Auto
GlobalVariable Property DP_CalmDelegates Auto
GlobalVariable Property DP_CalmHosts Auto
GlobalVariable Property DP_CalmZone Auto
GlobalVariable Property DP_ScanRadius Auto
GlobalVariable Property DP_ZoneRadiusFeet Auto
GlobalVariable Property DP_MaxHours Auto
GlobalVariable Property DP_Debug Auto

Float Property TickSeconds = 2.0 AutoReadOnly
Float Property UnitsPerFoot = 21.333 AutoReadOnly   ; 64 units = 1 yard
Float Property ScanCapUnits = 8000.0 AutoReadOnly   ; DP_ScanQuest only finds people within 8000 units

; ---- saved state ------------------------------------------------------------------------------------------
Actor[] Roster              ; the registered delegation (Designate Delegate)
Actor[] Delegates           ; mirror of DP_SessionQuest aliases 0-19 (fast lookup; the aliases are the truth)
Actor[] Hosts               ; mirror of DP_SessionQuest aliases 20-59
Actor[] Zone                ; mirror of DP_ZoneQuest aliases 0-39
Int[] DelegateSide          ; 0 none / 1 Imperial / 2 Stormcloak, worked out once on entry
Int[] HostSide
Int[] ZoneSide
Int[] ZoneImpRank           ; registry: CW faction ranks when they entered the radius (-2 = not a member)
Int[] ZoneSonsRank
Actor[] AggActor            ; journal: aggression changed by us
Float[] AggValue            ;          original base aggression
Actor[] RelA                ; journal: relationship rank changed by us
Actor[] RelB
Int[] RelRank               ;          original rank
Bool SessionActive
Bool ZoneActive
Bool Restoring
Bool Busy
Float SessionStartTime      ; game days
Int StopCombatCount         ; watchdog interventions (shown by Status)
Int RestoreFailures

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
		DelegateSide = new Int[20]
	EndIf
	If Hosts.Length != 40
		Hosts = new Actor[40]
		HostSide = new Int[40]
	EndIf
	If Zone.Length != 40
		Zone = new Actor[40]
		ZoneSide = new Int[40]
		ZoneImpRank = new Int[40]
		ZoneSonsRank = new Int[40]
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
	GiveSpell(PassageSpell)
	GiveSpell(DesignateSpell)
	GiveSpell(DelegationSpell)
	GiveSpell(RadiusSpell)
	GiveSpell(EndSpell)
EndFunction

Function GiveSpell(Spell s)
	Actor player = Game.GetPlayer()
	If s && !player.HasSpell(s)
		player.AddSpell(s, False)
	EndIf
EndFunction

; DP_PlayerAlias: every save load. Repairs anything a crash, an old save or a stopped quest left.
Function OnGameLoaded()
	Lock()
	EnsureInit()
	GiveSpells()
	If Restoring
		Log("load: a restore was interrupted, finishing it")
		EndInternal("Diplomatic Passage: finished an interrupted restore.")
		EndZoneInternal("")
	EndIf
	If SessionActive && !SessionQuest.IsRunning()
		EndInternal("Safe conduct had stopped unexpectedly; everyone restored.")
	ElseIf !SessionActive && SessionQuest.IsRunning()
		EndInternal("")
	EndIf
	If ZoneActive && !ZoneQuest.IsRunning()
		EndZoneInternal("Diplomatic radius had stopped unexpectedly; everyone restored.")
	ElseIf !ZoneActive && ZoneQuest.IsRunning()
		EndZoneInternal("")
	EndIf
	SyncMirrors()
	If SessionActive || ZoneActive
		RegisterForSingleUpdate(1.0)
	Else
		RestoreLeftovers()
	EndIf
	Unlock()
EndFunction

; DP_PlayerAlias: cell / location change. Re-check at once instead of waiting for the next tick.
Function OnPlayerMoved()
	If SessionActive || ZoneActive
		RegisterForSingleUpdate(0.5)
	EndIf
EndFunction

; DP_PlayerAlias: the player died. Restore everyone now; loading a save brings back that save's own state.
Function OnPlayerDied()
	Lock()
	If SessionActive || SessionQuest.IsRunning()
		EndInternal("")
	EndIf
	If ZoneActive || ZoneQuest.IsRunning()
		EndZoneInternal("")
	EndIf
	Log("player died: everything restored")
	Unlock()
EndFunction

; =========================================================================================================
; Spell entry points (short: the heavy work runs in OnUpdate)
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
			EndInternal("Safe conduct ended: no delegates left.")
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

; Diplomatic Radius: on / off.
Function CastRadius()
	Lock()
	EnsureInit()
	If ZoneActive || ZoneQuest.IsRunning()
		EndZoneInternal("Diplomatic radius off. Everyone in it is back to normal.")
	ElseIf ZoneQuest.Start()
		ZoneActive = True
		Notify("Diplomatic radius on (" + (ZoneFeet() as Int) + " ft). Imperials and Stormcloaks near you will not start fights with each other.")
		Log("zone: activated, radius " + ZoneFeet() + " ft = " + ZoneUnits() + " units")
	Else
		Notify("Diplomatic radius could not start.")
	EndIf
	Unlock()
	RegisterForSingleUpdate(0.2)
EndFunction

; End Safe Conduct: ends the delegation session AND the diplomatic radius.
Function CastEnd()
	Lock()
	Bool any = False
	If SessionActive || SessionQuest.IsRunning() || Restoring
		EndInternal("")
		any = True
	EndIf
	If ZoneActive || ZoneQuest.IsRunning()
		EndZoneInternal("")
		any = True
	EndIf
	If any
		Notify("Safe conduct ended. Everyone is back to normal.")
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

Function ToggleRadius()
	CastRadius()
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

; Whitelist: always eligible for the radius, even outside the civil-war factions (companions, envoys).
; Blacklist: never protected by the radius. Takes effect on the next check.
Function WhitelistAdd(Actor akActor)
	If akActor && !DP_Whitelist.HasForm(akActor)
		DP_Whitelist.AddForm(akActor)
		DP_Blacklist.RemoveAddedForm(akActor)
		Notify("Added to the radius whitelist.")
	EndIf
EndFunction

Function WhitelistRemove(Actor akActor)
	DP_Whitelist.RemoveAddedForm(akActor)
	Notify("Removed from the radius whitelist.")
EndFunction

Function BlacklistAdd(Actor akActor)
	If akActor && !DP_Blacklist.HasForm(akActor)
		DP_Blacklist.AddForm(akActor)
		DP_Whitelist.RemoveAddedForm(akActor)
		Notify("Added to the radius blacklist.")
	EndIf
EndFunction

Function BlacklistRemove(Actor akActor)
	DP_Blacklist.RemoveAddedForm(akActor)
	Notify("Removed from the radius blacklist.")
EndFunction

; Restores every journaled value and stops everything, whatever state the mod thinks it is in.
Function EmergencyRestore()
	Busy = False
	Lock()
	EnsureInit()
	EndInternal("")
	EndZoneInternal("")
	RestoreAllJournal()
	Unlock()
	Notify("Emergency restore done (" + RestoreFailures + " restore failures logged so far).")
EndFunction

Function Status()
	Notify("Safe conduct " + OnOff(SessionActive) + ": " + DelegateCount() + " delegates, " + HostCount() + " nearby. Radius " + OnOff(ZoneActive) + " (" + (ZoneFeet() as Int) + " ft): " + ZoneCount() + " inside. Stops " + StopCombatCount + ", journal " + JournalCount() + ", restore failures " + RestoreFailures + ".")
EndFunction

; In-game check of the actual engine reaction for every protected cross-side pairing.
; GetFactionReaction: 0 neutral, 1 enemy, 2 ally, 3 friend.
Function Diagnose()
	Int pairs = 0
	Int hostile = 0
	Int friendly = 0
	Int i = 0
	While i < 100
		Actor x = GroupActor(i)
		If x
			Int j = i + 1
			While j < 100
				Actor y = GroupActor(j)
				If y && y != x && IsProtectedPair(x, y) && SidesOppose(GroupSide(i), GroupSide(j))
					Int xy = x.GetFactionReaction(y)
					Int yx = y.GetFactionReaction(x)
					pairs += 1
					If xy == 1 || yx == 1
						hostile += 1
					ElseIf xy >= 2 && yx >= 2
						friendly += 1
					EndIf
					Debug.Trace("[DiplomaticPassage] diagnose " + x + " (" + GroupName(i) + ", side " + GroupSide(i) + ", aggression " + x.GetActorValue("Aggression") + ") <-> " + y + " (" + GroupName(j) + ", side " + GroupSide(j) + ", aggression " + y.GetActorValue("Aggression") + "): reaction " + xy + "/" + yx + ", relationship " + x.GetRelationshipRank(y))
				EndIf
				j += 1
			EndWhile
		EndIf
		i += 1
	EndWhile
	If pairs == 0
		Notify("Diagnose: nobody from opposite sides is protected near each other right now.")
	ElseIf hostile == 0
		Notify("Diagnose: " + pairs + " cross-side pairings checked, " + friendly + " friendly, none hostile.")
	Else
		Notify("Diagnose: " + hostile + " of " + pairs + " pairings still read as enemies. The watchdog stops their fights; set DP_CalmHosts / DP_CalmZone to 1 to stop them starting.")
	EndIf
EndFunction

; =========================================================================================================
; Alias callbacks (DP_ProtectedAlias)
; =========================================================================================================
Function OnProtectedCombat(Actor akWho, Actor akTarget)
	If !akWho || !akTarget || !(SessionActive || ZoneActive)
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
	EndIf
	Int h = Hosts.Find(akWho)
	If h >= 0
		ReleaseSlot(20 + h)
	EndIf
	Int z = Zone.Find(akWho)
	If z >= 0
		ReleaseZone(z, "died")
	EndIf
	Unlock()
EndFunction

; =========================================================================================================
; Tick: failsafes, scan, watchdog
; =========================================================================================================
Event OnUpdate()
	Lock()
	If Restoring
		EndInternal("Diplomatic Passage: finished an interrupted restore.")
		EndZoneInternal("")
	EndIf
	If SessionActive && !SessionQuest.IsRunning()
		EndInternal("Safe conduct ended unexpectedly; everyone restored.")
	EndIf
	If ZoneActive && !ZoneQuest.IsRunning()
		EndZoneInternal("Diplomatic radius stopped unexpectedly; everyone restored.")
	EndIf
	If SessionActive
		Float maxHours = DP_MaxHours.GetValue()
		If maxHours > 0.0 && (Utility.GetCurrentGameTime() - SessionStartTime) * 24.0 >= maxHours
			EndInternal("Safe conduct expired (" + (maxHours as Int) + " h). Everyone is back to normal.")
		EndIf
	EndIf
	If SessionActive
		DropDeadDelegates()
		If DelegateCount() == 0
			EndInternal("Safe conduct ended: no delegates left.")
		EndIf
	EndIf
	If SessionActive || ZoneActive
		ReleaseLeavers()
		Scan()
		Watchdog()
	EndIf
	Bool again = SessionActive || ZoneActive
	Unlock()
	If again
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

; Hosts and zone members that died, unloaded (cell change) or moved out of range go back to normal.
Function ReleaseLeavers()
	Actor player = Game.GetPlayer()
	Float hostRange = DP_ScanRadius.GetValue() + 2000.0
	Int i = 0
	While i < 40
		Actor h = Hosts[i]
		If h && (h.IsDead() || !h.Is3DLoaded() || player.GetDistance(h) > hostRange)
			ReleaseSlot(20 + i)
		EndIf
		i += 1
	EndWhile
	If ZoneActive
		Float zoneRange = ZoneUnits()
		i = 0
		While i < 40
			Actor z = Zone[i]
			If z
				If z.IsDead()
					ReleaseZone(i, "died")
				ElseIf !z.Is3DLoaded()
					ReleaseZone(i, "unloaded (cell change)")
				ElseIf player.GetDistance(z) > zoneRange
					ReleaseZone(i, "left the radius")
				ElseIf IsBlacklisted(z)
					ReleaseZone(i, "blacklisted")
				EndIf
			EndIf
			i += 1
		EndWhile
	EndIf
EndFunction

; One pass of DP_ScanQuest (closest Imperial / Stormcloak people first) feeds both the zone and the hosts.
Function Scan()
	Actor player = Game.GetPlayer()
	Float hostRange = DP_ScanRadius.GetValue()
	Float zoneRange = ZoneUnits()
	If ScanQuest.IsRunning()
		ScanQuest.Stop()
	EndIf
	Int w = 0
	While !ScanQuest.IsStopped() && w < 20
		Utility.Wait(0.05)
		w += 1
	EndWhile
	If ScanQuest.Start()
		Int i = 0
		While i < 40
			ReferenceAlias al = ScanQuest.GetAlias(i) as ReferenceAlias
			Actor c = None
			If al
				c = al.GetActorRef()
			EndIf
			If c && c != player && !c.IsDead() && Delegates.Find(c) < 0
				Float dist = player.GetDistance(c)
				If ZoneActive && dist <= zoneRange && Zone.Find(c) < 0
					Log("zone: detected " + c + " at " + (dist as Int) + " units")
					If ZoneEligible(c)
						AddZone(c)
					EndIf
				ElseIf SessionActive && dist <= hostRange && Hosts.Find(c) < 0 && Zone.Find(c) < 0
					AddHost(c)
				EndIf
			EndIf
			i += 1
		EndWhile
		ScanQuest.Stop()
	EndIf
	; whitelisted people are found directly: they may be outside the civil-war factions the scan looks for
	If ZoneActive
		Int n = DP_Whitelist.GetSize()
		Int k = 0
		While k < n
			Actor wa = DP_Whitelist.GetAt(k) as Actor
			If wa && wa != player && !wa.IsDead() && wa.Is3DLoaded() && Zone.Find(wa) < 0 && Delegates.Find(wa) < 0 && player.GetDistance(wa) <= zoneRange
				Log("zone: detected whitelisted " + wa)
				AddZone(wa)
			EndIf
			k += 1
		EndWhile
	EndIf
EndFunction

Function Watchdog()
	Int i = 0
	While i < 100
		Actor x = GroupActor(i)
		If x && x.IsInCombat()
			Actor t = x.GetCombatTarget()
			If t && IsProtectedPair(x, t)
				x.StopCombat()
				StopCombatCount += 1
				Log("watchdog tick: stopped " + x + " (" + GroupName(i) + ") attacking " + t)
			EndIf
		EndIf
		i += 1
	EndWhile
EndFunction

; =========================================================================================================
; Delegates and hosts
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
	Int z = Zone.Find(a)
	If z >= 0
		ReleaseZone(z, "became a delegate")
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
	SoftenRelationships(a, 0)
	Log("delegate: protected " + a + " in slot " + slot + " (side " + DelegateSide[slot] + ")")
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
	SoftenRelationships(c, 1)
	Return slot
EndFunction

; aliasId 0-19 = delegate, 20-59 = host. Clears the alias; restores the actor if no other group holds them.
Function ReleaseSlot(Int aliasId)
	Actor a = None
	If aliasId < 20
		a = Delegates[aliasId]
		Delegates[aliasId] = None
	Else
		a = Hosts[aliasId - 20]
		Hosts[aliasId - 20] = None
	EndIf
	ReferenceAlias al = SessionQuest.GetAlias(aliasId) as ReferenceAlias
	If al
		al.Clear()
	EndIf
	If a && !StillProtected(a)
		RestoreActor(a)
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
	Return True
EndFunction

; Ends the delegation session (delegates + hosts). Safe to call twice; resumes after a load.
Function EndInternal(String msg)
	EnsureInit()
	Restoring = True
	SessionActive = False
	Int i = 0
	While i < 60
		ReleaseSlot(i)
		i += 1
	EndWhile
	If SessionQuest.IsRunning()
		SessionQuest.Stop()
	EndIf
	If !ZoneActive && ScanQuest.IsRunning()
		ScanQuest.Stop()
	EndIf
	RestoreLeftovers()
	Restoring = False
	If msg != ""
		Notify(msg)
	EndIf
	Log("session ended")
EndFunction

; =========================================================================================================
; Diplomatic radius (zone)
; =========================================================================================================
Bool Function ZoneEligible(Actor c)
	If IsBlacklisted(c)
		Log("zone: " + c + " not registered (blacklisted)")
		Return False
	EndIf
	If DP_Whitelist.HasForm(c) || DP_Whitelist.HasForm(c.GetActorBase())
		Return True
	EndIf
	If SideOf(c) == 0
		Log("zone: " + c + " not registered (not Imperial or Stormcloak)")
		Return False
	EndIf
	Return True
EndFunction

Bool Function IsBlacklisted(Actor c)
	Return DP_Blacklist.HasForm(c) || DP_Blacklist.HasForm(c.GetActorBase())
EndFunction

Int Function AddZone(Actor c)
	Int slot = Zone.Find(None)
	If slot < 0
		Log("zone: " + c + " not registered (radius holds 40 at most)")
		Return -1
	EndIf
	ReferenceAlias al = ZoneQuest.GetAlias(slot) as ReferenceAlias
	If !al
		Return -1
	EndIf
	Int h = Hosts.Find(c)
	If h >= 0
		ReleaseSlot(20 + h)
	EndIf
	Zone[slot] = c
	ZoneSide[slot] = SideOf(c)
	ZoneImpRank[slot] = RankIn(c, CWImperialFaction)
	ZoneSonsRank[slot] = RankIn(c, CWSonsFaction)
	Log("zone: registered " + c + " slot " + slot + ": side " + ZoneSide[slot] + ", CWImperialFaction rank " + ZoneImpRank[slot] + ", CWSonsFaction rank " + ZoneSonsRank[slot] + ", aggression " + c.GetBaseActorValue("Aggression"))
	al.ForceRefTo(c)
	If DP_CalmZone.GetValue() != 0.0
		CalmActor(c)
	EndIf
	SoftenRelationships(c, 2)
	Log("zone: protection activated for " + c)
	DebugNote("Radius: protecting " + ZoneCount() + " people")
	Return slot
EndFunction

Function ReleaseZone(Int slot, String why)
	Actor a = Zone[slot]
	Zone[slot] = None
	ReferenceAlias al = ZoneQuest.GetAlias(slot) as ReferenceAlias
	If al
		al.Clear()
	EndIf
	If !a
		Return
	EndIf
	Log("zone: " + a + " " + why)
	; registry check: we never touch faction membership, so a changed rank means something else did
	If ZoneImpRank[slot] != RankIn(a, CWImperialFaction) || ZoneSonsRank[slot] != RankIn(a, CWSonsFaction)
		RestoreFailures += 1
		Log("zone: RESTORATION FAILURE " + a + ": civil-war faction ranks changed while protected (" + ZoneImpRank[slot] + "/" + ZoneSonsRank[slot] + " -> " + RankIn(a, CWImperialFaction) + "/" + RankIn(a, CWSonsFaction) + "); not ours to undo")
	EndIf
	If !StillProtected(a)
		RestoreActor(a)
	EndIf
	Log("zone: original behaviour restored for " + a)
EndFunction

Function EndZoneInternal(String msg)
	EnsureInit()
	Restoring = True
	ZoneActive = False
	Int i = 0
	While i < 40
		ReleaseZone(i, "released (radius off)")
		i += 1
	EndWhile
	If ZoneQuest.IsRunning()
		ZoneQuest.Stop()
	EndIf
	If !SessionActive && ScanQuest.IsRunning()
		ScanQuest.Stop()
	EndIf
	RestoreLeftovers()
	Restoring = False
	If msg != ""
		Notify(msg)
	EndIf
	Log("zone: deactivated")
EndFunction

Float Function ZoneFeet()
	Return DP_ZoneRadiusFeet.GetValue()
EndFunction

Float Function ZoneUnits()
	Float u = ZoneFeet() * UnitsPerFoot
	If u > ScanCapUnits
		u = ScanCapUnits
	EndIf
	Return u
EndFunction

; Rebuild the lookup mirrors from the aliases (after a load).
Function SyncMirrors()
	Int i = 0
	While i < 60
		Actor a = None
		If SessionQuest.IsRunning()
			ReferenceAlias al = SessionQuest.GetAlias(i) as ReferenceAlias
			If al
				a = al.GetActorRef()
			EndIf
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
	i = 0
	While i < 40
		Actor z = None
		If ZoneQuest.IsRunning()
			ReferenceAlias zl = ZoneQuest.GetAlias(i) as ReferenceAlias
			If zl
				z = zl.GetActorRef()
			EndIf
		EndIf
		If Zone[i] != z
			Zone[i] = z
			ZoneSide[i] = SideOf(z)
			ZoneImpRank[i] = RankIn(z, CWImperialFaction)
			ZoneSonsRank[i] = RankIn(z, CWSonsFaction)
		EndIf
		i += 1
	EndWhile
EndFunction

; =========================================================================================================
; Journal: every change is recorded before it is made, restored and verified afterwards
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

; A negative personal relationship (rival .. archnemesis) between two unique NPCs on opposite sides is lifted to
; acquaintance (0) while both are protected. Positive ones are never touched. Generic guards and soldiers share
; one base record and have no personal relationships, so they are skipped (keeps scans cheap).
; group: 0 delegate (pairs with everyone), 1 host (pairs with delegates), 2 zone (delegates + zone)
Function SoftenRelationships(Actor a, Int group)
	If !a.GetActorBase().IsUnique()
		Return
	EndIf
	Int sideA = SideOf(a)
	Int j = 0
	While j < 100
		Actor o = GroupActor(j)
		Bool pairs = o && o != a && SidesOppose(sideA, GroupSide(j))
		If pairs && group == 1 && j >= 20
			pairs = False
		ElseIf pairs && group == 2 && j >= 20 && j < 60
			pairs = False
		EndIf
		If pairs && o.GetActorBase().IsUnique()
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
		Float want = AggValue[i]
		a.SetActorValue("Aggression", want)
		If a.GetBaseActorValue("Aggression") != want
			RestoreFailures += 1
			Log("RESTORATION FAILURE " + a + ": aggression " + a.GetBaseActorValue("Aggression") + ", expected " + want)
		Else
			Log("restored " + a + " aggression " + want)
		EndIf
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
		If x.GetRelationshipRank(y) != RelRank[i]
			RestoreFailures += 1
			Log("RESTORATION FAILURE " + x + " <-> " + y + ": relationship " + x.GetRelationshipRank(y) + ", expected " + RelRank[i])
		EndIf
	EndIf
	RelA[i] = None
	RelB[i] = None
	RelRank[i] = 0
EndFunction

; Whatever is still journaled for someone no group holds any more.
Function RestoreLeftovers()
	Int i = 0
	While i < 128
		Actor a = AggActor[i]
		If a && !StillProtected(a)
			RestoreActor(a)
		EndIf
		If RelA[i] && !(StillProtected(RelA[i]) && StillProtected(RelB[i]))
			RestoreRel(i)
		EndIf
		i += 1
	EndWhile
EndFunction

Function RestoreAllJournal()
	Int i = 0
	While i < 128
		Actor a = AggActor[i]
		If a
			RestoreActor(a)
		EndIf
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
; The three groups as one index space: 0-19 delegates, 20-59 hosts, 60-99 zone.
Actor Function GroupActor(Int i)
	If i < 20
		Return Delegates[i]
	ElseIf i < 60
		Return Hosts[i - 20]
	EndIf
	Return Zone[i - 60]
EndFunction

Int Function GroupSide(Int i)
	If i < 20
		Return DelegateSide[i]
	ElseIf i < 60
		Return HostSide[i - 20]
	EndIf
	Return ZoneSide[i - 60]
EndFunction

String Function GroupName(Int i)
	If i < 20
		Return "delegate"
	ElseIf i < 60
		Return "host"
	EndIf
	Return "radius"
EndFunction

Bool Function StillProtected(Actor a)
	Return Delegates.Find(a) >= 0 || Hosts.Find(a) >= 0 || Zone.Find(a) >= 0
EndFunction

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

Int Function RankIn(Actor a, Faction f)
	If !a
		Return -2
	ElseIf !a.IsInFaction(f)
		Return -2
	EndIf
	Return a.GetFactionRank(f)
EndFunction

; A companion (side 0) counts as opposite to both sides; two people of the same side never need protecting.
Bool Function SidesOppose(Int a, Int b)
	Return a != b || a == 0
EndFunction

; Delegate <-> delegate, delegate <-> host, delegate <-> radius member, and radius <-> radius across sides.
; Never host <-> host or host <-> radius: unregistered soldiers outside the radius keep their normal hostility,
; and same-side fights inside the radius are left alone.
Bool Function IsProtectedPair(Actor x, Actor t)
	Bool xd = Delegates.Find(x) >= 0
	Bool td = Delegates.Find(t) >= 0
	If xd || td
		If xd && td
			Return True
		EndIf
		Actor other = t
		If td
			other = x
		EndIf
		Return Hosts.Find(other) >= 0 || Zone.Find(other) >= 0
	EndIf
	Int zx = Zone.Find(x)
	Int zt = Zone.Find(t)
	If zx >= 0 && zt >= 0
		Return SidesOppose(ZoneSide[zx], ZoneSide[zt])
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

Int Function ZoneCount()
	Return CountActors(Zone)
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

; On-screen only when DP_Debug is 1; always in the Papyrus log.
Function DebugNote(String msg)
	If DP_Debug.GetValue() != 0.0
		Debug.Notification(msg)
	EndIf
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
