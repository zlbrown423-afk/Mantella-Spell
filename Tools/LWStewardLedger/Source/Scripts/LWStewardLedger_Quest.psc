Scriptname LWStewardLedger_Quest extends Quest
{Living World governance, the game side of the Steward's Desk (MantellaExtension livingworld/governance).

The Mantella server runs the court of Dragonsreach: treasury, petitions, decisions, the clerk's standing. This
plugin only shows it, in the world:
* When the player accepts the post of Clerk of the Court, Proventus hands over the Court Ledger (a book) and the
  player learns the "Court Business" power.
* Opening the ledger, or using the power and picking a section, asks the server for the pages and shows them as
  message boxes (after the book is closed). Nothing here changes the court's records; the server decides it all.
* While petitions wait for the clerk, a journal objective says so; it is ticked off once none are waiting.

The Living World build of Mantella sends the mod events this listens for (LivingWorld_GovPost at each
conversation start, LivingWorld_GovLedgerGiven when the post is accepted); without it nothing happens.
MANTELLA_LW_GOVERNANCE=0 on the server (the default) leaves the ledger's pages blank.}

Book Property LedgerBook Auto      ; LWStewardLedger_Book: the Court Ledger
Spell Property CourtPower Auto     ; LWStewardLedger_Power: "Court Business"
Quest Property Desk Auto           ; LWStewardLedger_Desk: the journal entry for petitions waiting
Float Property PollSeconds = 4.0 Auto Hidden     ; while an answer is awaited
Float Property IdleSeconds = 30.0 Auto Hidden    ; otherwise: only notices a new game launch (to listen again)

String WorldId
Int Port = 4999
String Post = "none"     ; the player's post at court, as the server last said: none | active | suspended
Bool Given = False       ; the ledger was handed over once (not again if the player sells or drops it)
Bool _waiting = False    ; the ledger was opened and its pages have not been shown yet
Bool _fromBook = False
Int _waitTicks = 0
Float _askedAt = -100.0
Float _lastRealTime

Event OnInit()
	If IsRunning()
		Listen()
	EndIf
EndEvent

Function Listen()
	RegisterForModEvent("LivingWorld_GovPost", "OnGovPost")
	RegisterForModEvent("LivingWorld_GovLedgerGiven", "OnLedgerGiven")
	RegisterForModEvent("LivingWorld_GovLedgerOpen", "OnLedgerOpen")
	RegisterForModEvent("SKSE_HTTP_OnHttpReplyReceived", "OnHttpReply")
	_lastRealTime = Utility.GetCurrentRealTime()
	RegisterForSingleUpdate(IdleSeconds)
EndFunction

; Each conversation start (sent only with governance on at the server): the post, the petitions waiting, the world.
Event OnGovPost(String status, Int waiting, String world, Int httpPort)
	Remember(world, httpPort)
	Post = status
	If status == "active" || status == "suspended"
		If !Given
			HandOver(False)
		ElseIf CourtPower && !Game.GetPlayer().HasSpell(CourtPower)
			Game.GetPlayer().AddSpell(CourtPower, False)
		EndIf
	EndIf
	ShowWaiting(waiting)
EndEvent

; The player just accepted the post, mid-conversation.
Event OnLedgerGiven(String world, Int httpPort)
	Remember(world, httpPort)
	Post = "active"
	HandOver(True)
EndEvent

Function Remember(String world, Int httpPort)
	If world != ""
		WorldId = world
	EndIf
	If httpPort > 0
		Port = httpPort
	EndIf
EndFunction

Function HandOver(Bool spoken)
	Actor player = Game.GetPlayer()
	If LedgerBook && (!Given || player.GetItemCount(LedgerBook) == 0)
		player.AddItem(LedgerBook, 1, True)
	EndIf
	If CourtPower && !player.HasSpell(CourtPower)
		player.AddSpell(CourtPower, False)
	EndIf
	Given = True
	If spoken
		Debug.Notification("Proventus hands you the Court Ledger. (Power: Court Business)")
	EndIf
EndFunction

; The journal objective: petitions wait for the clerk.
Function ShowWaiting(Int waiting)
	If !Desk
		Return
	EndIf
	If waiting > 0 && Post == "active"
		If !Desk.IsRunning()
			Desk.Start()
		EndIf
		If !Desk.IsObjectiveDisplayed(10) || Desk.IsObjectiveCompleted(10)
			Desk.SetObjectiveCompleted(10, False)
			Desk.SetObjectiveDisplayed(10, True, True)
		EndIf
	ElseIf Desk.IsRunning() && Desk.IsObjectiveDisplayed(10) && !Desk.IsObjectiveCompleted(10)
		Desk.SetObjectiveCompleted(10, True)
	EndIf
EndFunction

; ---- reading ----

Event OnLedgerOpen(String section, Bool fromBook)
	If WorldId == ""
		Debug.Notification("The ledger's pages are blank. (Talk to someone first, so the Mantella server knows this save.)")
		Return
	EndIf
	Float now = Utility.GetCurrentRealTime()
	; real time starts again from 0 at each game launch, and _askedAt is kept in the save (LWDiary 0.3.0)
	If now >= _askedAt && now - _askedAt < 2.0
		Return
	EndIf
	_askedAt = now
	_waiting = True
	_fromBook = fromBook
	_waitTicks = 0
	Int handle = SKSE_HTTP.createDictionary()
	SKSE_HTTP.setString(handle, "mantella_request_type", "mantella_lw_gov_ledger")
	SKSE_HTTP.setString(handle, "mantella_lw_gov_world_id", WorldId)
	SKSE_HTTP.setString(handle, "mantella_lw_gov_section", section)
	SKSE_HTTP.setFloat(handle, "mantella_lw_gov_game_days", Utility.GetCurrentGameTime() + 1.0) ; as Mantella counts days
	SKSE_HTTP.sendLocalhostHttpRequest(handle, Port, "Mantella")
	RegisterForSingleUpdate(PollSeconds)
EndEvent

; While an answer is awaited: no answer in about 12 seconds of play says so. Otherwise a slow check for a new game
; launch (real time starts again from 0), after which the events are registered again.
Event OnUpdate()
	Float now = Utility.GetCurrentRealTime()
	If now < _lastRealTime
		_waiting = False   ; an answer asked for before the load will not come
		Listen()
		Return
	EndIf
	_lastRealTime = now
	If _waiting
		_waitTicks += 1
		If _waitTicks >= 3
			_waiting = False
			Debug.Notification("The ledger's ink is still wet. (No answer from the Mantella server: is it running?)")
		Else
			RegisterForSingleUpdate(PollSeconds)
			Return
		EndIf
	EndIf
	RegisterForSingleUpdate(IdleSeconds)
EndEvent

Event OnHttpReply(Int handle)
	If !_waiting || SKSE_HTTP.getString(handle, "mantella_reply_type", "") != "mantella_lw_gov_ledger_pages"
		Return
	EndIf
	_waiting = False
	String[] pages = SKSE_HTTP.getStringArray(handle, "mantella_lw_gov_pages")
	String title = SKSE_HTTP.getString(handle, "mantella_lw_gov_title", "Court Ledger")
	ShowWaiting(SKSE_HTTP.getInt(handle, "mantella_lw_gov_waiting", 0))
	If _fromBook
		Utility.Wait(0.3)   ; does not count down while the book is open: the pages follow once it is closed
	EndIf
	If !pages || pages.Length == 0
		Debug.MessageBox(title + "\n\nNothing has been entered yet.")
		Return
	EndIf
	Int k = 0
	While k < pages.Length
		String counter = ""
		If pages.Length > 1
			counter = "\n\n(" + (k + 1) + " of " + pages.Length + ")"
		EndIf
		Debug.MessageBox(title + "\n\n" + pages[k] + counter)
		Utility.Wait(0.3)   ; each wait ends after its box is closed
		k += 1
	EndWhile
EndEvent
