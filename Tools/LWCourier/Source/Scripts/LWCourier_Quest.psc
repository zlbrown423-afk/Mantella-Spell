Scriptname LWCourier_Quest extends Quest
{Living World courier network, the game side (MantellaExtension livingworld/courier).

People in the world decide on their own to write to the player; the Mantella server decides who writes, why and
when a letter could arrive. This plugin is the courier service:
* On each location change it asks the server which letters are ready (at most twice a minute).
* It puts one Sealed Letter in the vanilla courier's satchel (WICourier); every ready letter rides with it, and the
  vanilla courier finds the player at a later location change, outside dungeons, as for any vanilla letter.
* When the Sealed Letter reaches the player, the server marks the letters delivered; a critical one is shown at once.
* Reading the Sealed Letter shows each letter after the book is closed, and offers an answer for those that ask:
  come, ask for a later meeting, decline, write back (agree, urge caution, disagree, ask for more facts), set aside.
* Summons the player accepted are journal objectives (quest "Summons") with a marker on the sender.
* A letter stuck with the courier for RetryDays is sent again (the server counts the tries; lost after three).

The world id and the server port come from the Living World build of Mantella at each conversation start
(LivingWorld_CourierHello); until the first conversation nothing is asked. MANTELLA_LW_COURIER=1 on the server
switches the network on; without it every answer is empty and nothing happens.}

Book Property Letter Auto              ; LWCourier_Letter: the Sealed Letter
Message Property AnswerMenu Auto       ; Come / Later / Decline / Write back / Set aside
Message Property StanceMenu Auto       ; Agree / Urge caution / Disagree / Ask for more facts / Back
Quest Property Summons Auto            ; LWCourier_Summons: the journal objectives, aliases 0..2
Quest Property CourierQuest Auto       ; WICourier (Skyrim.esm), the vanilla courier; its form ID is checked at build
Float Property PollSeconds = 30.0 Auto Hidden    ; at most one poll per this much real time
Float Property RetryDays = 5.0 Auto Hidden       ; a Sealed Letter still with the courier after this is sent again
Float Property IdleSeconds = 60.0 Auto Hidden    ; slow check for a new game launch (real time restarts at 0)

String WorldId
Int Port = 4999
Bool InFlight = False          ; a Sealed Letter is in the courier's satchel
Float InFlightSince = 0.0      ; game days
Float _polledAt = -1000.0
Float _readAt = -1000.0
Float _lastRealTime

Event OnInit()
	If IsRunning()
		Listen()
	EndIf
EndEvent

Function Listen()
	RegisterForModEvent("LivingWorld_CourierHello", "OnCourierHello")
	RegisterForModEvent("LivingWorld_CourierRead", "OnCourierRead")
	RegisterForModEvent("SKSE_HTTP_OnHttpReplyReceived", "OnHttpReply")
	ReferenceAlias player = GetAlias(0) as ReferenceAlias
	If player && Letter
		player.RemoveAllInventoryEventFilters()
		player.AddInventoryEventFilter(Letter)
	EndIf
	_polledAt = -1000.0
	_readAt = -1000.0
	_lastRealTime = Utility.GetCurrentRealTime()
	RegisterForSingleUpdate(IdleSeconds)
EndFunction

; Each conversation start (sent only with the courier on at the server): the world and the port.
Event OnCourierHello(String world, Int httpPort)
	If world != ""
		WorldId = world
	EndIf
	If httpPort > 0
		Port = httpPort
	EndIf
	_polledAt = -1000.0
EndEvent

Event OnUpdate()
	Float now = Utility.GetCurrentRealTime()
	If now < _lastRealTime
		Listen()   ; a new game launch: register again
		Return
	EndIf
	_lastRealTime = now
	RegisterForSingleUpdate(IdleSeconds)
EndEvent

Int Function NewRequest(String op)
	Int handle = SKSE_HTTP.createDictionary()
	SKSE_HTTP.setString(handle, "mantella_request_type", "mantella_lw_courier")
	SKSE_HTTP.setString(handle, "mantella_lw_courier_op", op)
	SKSE_HTTP.setString(handle, "mantella_lw_courier_world_id", WorldId)
	SKSE_HTTP.setFloat(handle, "mantella_lw_courier_game_days", Utility.GetCurrentGameTime() + 1.0) ; as Mantella counts days
	Return handle
EndFunction

Function Send(Int handle)
	SKSE_HTTP.sendLocalhostHttpRequest(handle, Port, "Mantella")
EndFunction

; ---- the heartbeat ----

Function Poll(String where)
	If WorldId == ""
		Return
	EndIf
	Float now = Utility.GetCurrentRealTime()
	If now >= _polledAt && now - _polledAt < PollSeconds
		Return
	EndIf
	_polledAt = now
	Int handle = NewRequest("poll")
	SKSE_HTTP.setString(handle, "mantella_lw_courier_location", where)
	Send(handle)
EndFunction

; Ready letters: one Sealed Letter carries them all. With one already in the satchel they ride along, unless it has
; been stuck there for RetryDays, when it is sent again.
Function Dispatch(Int[] ids)
	Float today = Utility.GetCurrentGameTime()
	Bool retry = InFlight && today - InFlightSince >= RetryDays
	If (!ids || ids.Length == 0) && !retry
		Return
	EndIf
	Int handle = NewRequest("dispatched")
	If ids && ids.Length > 0
		SKSE_HTTP.setIntArray(handle, "mantella_lw_courier_ids", ids)
	EndIf
	SKSE_HTTP.setBool(handle, "mantella_lw_courier_retry", retry)
	Send(handle)
	If !InFlight || retry
		InFlight = True
		InFlightSince = today
		GiveToCourier()
	EndIf
EndFunction

Function GiveToCourier()
	WICourierScript courier = CourierQuest as WICourierScript
	If courier
		courier.addItemToContainer(Letter, 1)
	Else
		; no vanilla courier to be found (a mod replaced it): the letter is handed over at once
		Debug.Notification("A courier finds you.")
		Game.GetPlayer().AddItem(Letter, 1, False)
	EndIf
EndFunction

; The Sealed Letter reached the player (from the courier, or any other way).
Function Received()
	If !InFlight || WorldId == ""
		Return
	EndIf
	InFlight = False
	Send(NewRequest("received"))
EndFunction

; ---- reading and answering ----

Event OnCourierRead()
	If WorldId == ""
		Debug.Notification("The seal is unbroken. (Talk to someone first, so the Mantella server knows this save.)")
		Return
	EndIf
	Float now = Utility.GetCurrentRealTime()
	If now >= _readAt && now - _readAt < 2.0
		Return
	EndIf
	_readAt = now
	Send(NewRequest("read"))
EndEvent

Function ShowLetters(Int[] ids, String[] texts, Int[] needs)
	Utility.Wait(0.3)   ; does not count down while the book is open: the letters follow once it is closed
	If !texts || texts.Length == 0
		Debug.MessageBox("The letter holds nothing new.")
		Return
	EndIf
	Int k = 0
	While k < texts.Length
		Debug.MessageBox(texts[k])
		Utility.Wait(0.3)   ; each wait ends after its box is closed
		If needs && k < needs.Length && needs[k] == 1 && ids && k < ids.Length
			Answer(ids[k])
		EndIf
		k += 1
	EndWhile
EndFunction

Function Answer(Int msgId)
	Int choice = 4
	If AnswerMenu
		choice = AnswerMenu.Show()
	EndIf
	String response = "aside"
	String stance = ""
	If choice == 0
		response = "accept"
	ElseIf choice == 1
		response = "later"
	ElseIf choice == 2
		response = "decline"
	ElseIf choice == 3
		Int s = 4
		If StanceMenu
			s = StanceMenu.Show()
		EndIf
		If s == 0
			stance = "agree"
		ElseIf s == 1
			stance = "caution"
		ElseIf s == 2
			stance = "disagree"
		ElseIf s == 3
			stance = "facts"
		EndIf
		If stance != ""
			response = "reply"
		EndIf
	EndIf
	Int handle = NewRequest("answer")
	SKSE_HTTP.setInt(handle, "mantella_lw_courier_id", msgId)
	SKSE_HTTP.setString(handle, "mantella_lw_courier_response", response)
	SKSE_HTTP.setString(handle, "mantella_lw_courier_stance", stance)
	Send(handle)
EndFunction

; ---- the journal: summons the player accepted ----

Function ShowSummons(String[] names, Int[] forms, String[] plugins)
	If !Summons
		Return
	EndIf
	Int count = 0
	If names
		count = names.Length
	EndIf
	If count > 0 && !Summons.IsRunning()
		Summons.Start()
		Summons.SetStage(10)
	EndIf
	Int i = 0
	While i < 3
		ReferenceAlias slot = Summons.GetAlias(i) as ReferenceAlias
		Int objective = (i + 1) * 10
		Actor who = None
		If i < count && forms && i < forms.Length && forms[i] > 0 && plugins && i < plugins.Length
			who = Game.GetFormFromFile(forms[i], plugins[i]) as Actor
		EndIf
		If slot && who
			slot.ForceRefTo(who)
			If !Summons.IsObjectiveDisplayed(objective) || Summons.IsObjectiveCompleted(objective)
				Summons.SetObjectiveCompleted(objective, False)
				Summons.SetObjectiveDisplayed(objective, True, True)
			EndIf
		ElseIf Summons.IsRunning()
			If Summons.IsObjectiveDisplayed(objective) && !Summons.IsObjectiveCompleted(objective)
				Summons.SetObjectiveCompleted(objective, True)
			EndIf
			If slot
				slot.Clear()
			EndIf
		EndIf
		i += 1
	EndWhile
	If count == 0 && Summons.IsRunning()
		Summons.Stop()
	EndIf
EndFunction

; ---- replies ----

Event OnHttpReply(Int handle)
	If SKSE_HTTP.getString(handle, "mantella_reply_type", "") != "mantella_lw_courier_reply"
		Return
	EndIf
	String op = SKSE_HTTP.getString(handle, "mantella_lw_courier_op", "")
	ShowSummons(SKSE_HTTP.getStringArray(handle, "mantella_lw_courier_summons_names"), SKSE_HTTP.getIntArray(handle, "mantella_lw_courier_summons_forms"), SKSE_HTTP.getStringArray(handle, "mantella_lw_courier_summons_plugins"))
	String notice = SKSE_HTTP.getString(handle, "mantella_lw_courier_notice", "")
	If notice != ""
		Debug.Notification(notice)
	EndIf
	If op == "poll"
		Dispatch(SKSE_HTTP.getIntArray(handle, "mantella_lw_courier_ids"))
	ElseIf op == "received"
		String popup = SKSE_HTTP.getString(handle, "mantella_lw_courier_popup", "")
		If popup != ""
			Debug.MessageBox(popup)
		EndIf
	ElseIf op == "read"
		ShowLetters(SKSE_HTTP.getIntArray(handle, "mantella_lw_courier_ids"), SKSE_HTTP.getStringArray(handle, "mantella_lw_courier_texts"), SKSE_HTTP.getIntArray(handle, "mantella_lw_courier_needs"))
	EndIf
EndEvent
