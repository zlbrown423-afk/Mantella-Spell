Scriptname MantellaConversation extends Quest hidden

Import SKSE_HTTP
Import Utility

Topic property MantellaDialogueLine1 auto
Topic property MantellaDialogueLine2 auto
MantellaRepository property repository auto
MantellaConstants property mConsts auto
Faction Property MantellaConversationParticipantsFaction Auto
FormList Property Participants auto
Quest Property MantellaConversationParticipantsQuest auto
SPELL Property MantellaIsTalkingSpell Auto
MantellaEquipmentDescriber Property EquipmentDescriber auto
Actor Property PlayerRef Auto
VoiceType Property MantellaVoice00  Auto  
MantellaInterface property EventInterface Auto
ReferenceAlias Property Narrator Auto
MantellaListenerScript Property Listener Auto
GlobalVariable Property GameDaysPassed Auto

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;           Globals           ;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

String[] _ingameEvents
String[] _extraRequestActions
int[] _actorHandles = None
bool _actorsUpdated = false
int _contextHandle = 0
bool _does_accept_player_input = false
bool _isTalking = false
bool _hasBeenStopped = true
Actor _lastNpcToSpeak = None
string _lastSpeakerName = ""
string _repeatingMessage = ""
string _location = ""
int _initialTime = 0
bool _useNarrator = False
int _lastTopicInfo = 0
float httpReceivedTime = 0.0
string lineToSpeakError = "Error: No line transmitted for actor to speak"
bool microphoneEnabledLastKnownStatus = false
Actor[] _cachedNearbyActors = None
bool _waitingForActionResponse = true
int _actionResponseTimeout = 0
bool _playerInputPending = false
bool _repeatingTimed = false ; LIVINGWORLD PATCH: the repeating message is on the 10-second timer (see OnUpdate)
float _repeatingDue = 0.0 ; LIVINGWORLD PATCH: real time it is next shown
string[] _lwHeardLines ; LIVINGWORLD PATCH: raw speech recognition HUD, what the mic recognition heard (MANTELLA_LW_ASR_HUD)
int _lwHeardLeft = 0 ; LIVINGWORLD PATCH: showings still to come
Form[] _lwFollowKept ; LIVINGWORLD PATCH: followers this conversation exempted from "stop to talk" (see LwKeepFollowing)
float _lwHeardGap = 4.0 ; LIVINGWORLD PATCH: seconds between showings
float _lwHeardDue = 0.0 ; LIVINGWORLD PATCH: real time of the next showing

event OnInit()
    RegisterForConversationEvents()
EndEvent

event OnPlayerLoadGame()
    RegisterForConversationEvents()
endEvent

Function RegisterForConversationEvents()
    RegisterForModEvent("SKSE_HTTP_OnHttpReplyReceived","OnHttpReplyReceived")
    RegisterForModEvent("SKSE_HTTP_OnHttpErrorReceived","OnHttpErrorReceived")
    RegisterForModEvent(EventInterface.EVENT_ACTIONS_PREFIX + mConsts.ACTION_RELOADCONVERSATION,"OnReloadConversationActionReceived")
    RegisterForModEvent(EventInterface.EVENT_ACTIONS_PREFIX + mConsts.ACTION_ENDCONVERSATION,"OnEndConversationActionReceived")
    RegisterForModEvent(EventInterface.EVENT_ACTIONS_PREFIX + mConsts.ACTION_REMOVECHARACTER,"OnRemoveCharacterActionReceived")
    RegisterForModEvent(EventInterface.EVENT_ADD_EVENT,"OnAddEventReceived")
    RegisterForModEvent(EventInterface.EVENT_ACTION_RESPONSE_COMPLETED,"OnActionResponseCompleted")
EndFunction

event OnUpdate()
    ; LIVINGWORLD PATCH: one update timer serves the repeating message (every 10 s, as before) and the
    ; heard line (every _lwHeardGap s), each shown only when its own time has come
    float now = Utility.GetCurrentRealTime()
    If (_repeatingDue > now + 10.0) ; real time restarts with each game launch: a time saved before the load
        _repeatingDue = now
    EndIf
    If (_lwHeardDue > now + _lwHeardGap) ; a heard line from before the load is not shown again
        _lwHeardLeft = 0
    EndIf
    If (_repeatingMessage != "" && _repeatingTimed && now >= _repeatingDue - 0.05)
        Debug.Notification(_repeatingMessage)
        _repeatingDue = now + 10.0
    EndIf
    If (_lwHeardLeft > 0 && now >= _lwHeardDue - 0.05)
        LivingWorldShowHeard(now)
    EndIf
    LivingWorldScheduleUpdate(now)
endEvent

; LIVINGWORLD PATCH: raw speech recognition HUD. The server adds mantella_lw_asr_* to the reply to a
; player turn whose words came from the microphone: exactly what the recognition returned, before any
; NPC hears it. Shown in the notification corner as "[Mic] ...", not as a subtitle; nothing else changes.
function LivingWorldHeard(int handle)
    if !SKSE_HTTP.hasKey(handle, "mantella_lw_asr_heard")
        return
    endif
    _lwHeardLines = SKSE_HTTP.getStringArray(handle, "mantella_lw_asr_heard")
    _lwHeardLeft = SKSE_HTTP.getInt(handle, "mantella_lw_asr_shows", 1)
    _lwHeardGap = SKSE_HTTP.getFloat(handle, "mantella_lw_asr_gap", 4.0)
    if _lwHeardGap < 1.0
        _lwHeardGap = 1.0
    endif
    if !_lwHeardLines || _lwHeardLines.Length == 0
        _lwHeardLeft = 0
        return
    endif
    float now = Utility.GetCurrentRealTime()
    LivingWorldShowHeard(now)
    LivingWorldScheduleUpdate(now)
endFunction

function LivingWorldShowHeard(float now)
    int i = 0
    while i < _lwHeardLines.Length
        Debug.Notification(_lwHeardLines[i])
        i += 1
    endWhile
    _lwHeardLeft -= 1
    _lwHeardDue = now + _lwHeardGap
endFunction

; Next update for whichever of the two is due first; none when neither is waiting.
function LivingWorldScheduleUpdate(float now)
    float wait = -1.0
    float heardWait = 0.0
    If (_repeatingMessage != "" && _repeatingTimed)
        wait = _repeatingDue - now
    EndIf
    If (_lwHeardLeft > 0)
        heardWait = _lwHeardDue - now
        If (wait < 0.0 || heardWait < wait)
            wait = heardWait
        EndIf
    EndIf
    If (_lwHeardLeft > 0 || (_repeatingMessage != "" && _repeatingTimed))
        If (wait < 0.1)
            wait = 0.1
        EndIf
        RegisterForSingleUpdate(wait)
    EndIf
endFunction

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;    Start new conversation   ;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

function StartConversation(Actor[] actorsToStartConversationWith)
    if (repository.LivingWorldResumeWait && !repository.LivingWorldResumeStarting) ; LIVINGWORLD PATCH: another conversation
        repository.LivingWorldResumeWait = false ; started first, so the one from the loaded save is not restarted
        repository.LivingWorldResumeConv = 0
    endif
    int handle = SKSE_HTTP.createDictionary()
    SKSE_HTTP.setString(handle, mConsts.KEY_REQUESTTYPE, mConsts.KEY_REQUESTTYPE_INIT)
    ; send request to initialize Mantella settings (set LLM connection, start up TTS service, load character_df etc) 
    ; while waiting for actor info and context to be prepared below
    SKSE_HTTP.sendLocalhostHttpRequest(handle, repository.HttpPort, mConsts.HTTP_ROUTE_MAIN)
    
    AddActors(actorsToStartConversationWith)

    if(actorsToStartConversationWith.Length < 2)
        Debug.Notification("Not enough characters to start a conversation.")
        return
    endIf
    
    SKSE_HTTP.setString(handle, mConsts.KEY_REQUESTTYPE, mConsts.KEY_REQUESTTYPE_STARTCONVERSATION)
    SKSE_HTTP.setString(handle, mConsts.KEY_STARTCONVERSATION_WORLDID, PlayerRef.GetDisplayName() + repository.worldID)
    AddLivingWorldLoadInfo(handle) ; LIVINGWORLD PATCH
    BuildContext(true)
    AddCurrentActorsAndContext(handle, true)

    if repository.microphoneEnabled
        if repository.useHotkeyToStartMic
            SKSE_HTTP.setString(handle, mConsts.KEY_INPUTTYPE, mConsts.KEY_INPUTTYPE_PTT)
        else
            SKSE_HTTP.setString(handle, mConsts.KEY_INPUTTYPE, mConsts.KEY_INPUTTYPE_MIC)
        endIf
    Else
        SKSE_HTTP.setString(handle, mConsts.KEY_INPUTTYPE, mConsts.KEY_INPUTTYPE_TEXT)
    endIf
    microphoneEnabledLastKnownStatus = repository.microphoneEnabled

    SKSE_HTTP.sendLocalhostHttpRequest(handle, repository.HttpPort, mConsts.HTTP_ROUTE_MAIN)
    ; string address = "http://localhost:" + mConsts.HTTP_PORT + "/" + mConsts.HTTP_ROUTE_MAIN
    ; Debug.Notification("Sent StartConversation http request to " + address)
    int eventHandle = ModEvent.Create(EventInterface.EVENT_CONVERSATION_STARTED)
    if (eventHandle)        
        ModEvent.Send(eventHandle)
    endIf 
    MantellaVanillaDialogue.notifyConversationStart()
endFunction

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;    Continue conversation    ;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

Function AddActorsToConversation(Actor[] actorsToAdd)
    AddActors(actorsToAdd)    
EndFunction

Function RemoveActorsFromConversation(Actor[] actorsToRemove)
    RemoveActors(actorsToRemove)  
EndFunction

; LIVINGWORLD PATCH: social scenes (MANTELLA_LW_SOCIAL). The player said "I'll leave you two to talk" and the
; NPCs have answered: take the player out so the NPCs carry on among themselves (Mantella's radiant mode, each
; speaker's line made by the server). Casting Mantella on one of them again brings the player back in.
bool Function LivingWorldSceneStepBack()
    if (!IsPlayerInConversation() || Participants.GetSize() < 3)
        return false
    endIf
    Actor[] leaving = new Actor[1]
    leaving[0] = PlayerRef
    RemoveActors(leaving)
    if (!IsRunning() || IsPlayerInConversation())
        return false
    endIf
    ClearRepeatingMessage()
    repository.LwConvSet(repository.LW_CONV_SPEAKING)
    RequestContinueConversation()
    return true
EndFunction

Function SetIsTalking(bool isTalking)
    _isTalking = isTalking
EndFunction

bool Function GetIsTalking()
    return _isTalking
EndFunction

int Function GetNextTopicID()
    If (_lastTopicInfo == 0 || _lastTopicInfo == 2)
        return 1
    Else
        return 2
    EndIf
EndFunction

Topic Function GetTopicToUse(int transmittedID)
    If (transmittedID == 2)
        return MantellaDialogueLine2
    Else
        return MantellaDialogueLine1
    EndIf
EndFunction

event OnHttpReplyReceived(int typedDictionaryHandle)
    ; httpReceivedTime = Utility.GetCurrentRealTime()
    ; NOTE: When testing run times, remember to factor in the time it takes to trace a message (noted below) and subtract this number to get the "true" operation run time
    ; Debug.Trace((Utility.GetCurrentRealTime() - httpReceivedTime) + " seconds to trace a message", 2)
    string replyType = SKSE_HTTP.getString(typedDictionaryHandle, mConsts.KEY_REPLYTYPE ,"error")
    ; Debug.Trace((Utility.GetCurrentRealTime() - httpReceivedTime) + " seconds to determine reply type", 2)
    IF replyType == mConsts.KEY_REPLYTTYPE_INITCOMPLETED
        None
    ElseIf replyType == "mantella_lw_diary" ; LIVINGWORLD PATCH: diary pages (LWDiary.esp); not part of any conversation
        LivingWorldDiaryPages(typedDictionaryHandle)
    ElseIf replyType == "mantella_lw_gov_ledger_pages" ; LIVINGWORLD PATCH: Court Ledger pages; LWStewardLedger.esp reads them itself
        None
    ElseIf replyType == "mantella_lw_initiative_reply" ; LIVINGWORLD PATCH: companion initiative, not part of any conversation
        LivingWorldInitiativeReply(typedDictionaryHandle)
    ElseIf (replyType != "error")
        ContinueConversation(replyType, typedDictionaryHandle)        
    Else
        string errorMessage = SKSE_HTTP.getString(typedDictionaryHandle, "mantella_message","Error: Received an error reply from MantellaSoftware but there was no error message attached.")
        Debug.Notification(errorMessage)
        CleanupConversation()
    EndIf
endEvent

function ContinueConversation(string nextAction, int handle)
    ; Debug.Notification(nextAction)
    LivingWorldHeard(handle) ; LIVINGWORLD PATCH: show what the mic recognition heard, before the NPC answers
    if(nextAction == mConsts.KEY_REPLYTTYPE_STARTCONVERSATIONCOMPLETED)
        _hasBeenStopped = false
        if(SKSE_HTTP.hasKey(handle,mConsts.KEY_STARTCONVERSATION_USENARRATOR))
            _useNarrator = SKSE_HTTP.getBool(handle, mConsts.KEY_STARTCONVERSATION_USENARRATOR, false)
        endif
        if(SKSE_HTTP.hasKey(handle, "mantella_lw_world_key")) ; LIVINGWORLD PATCH: remember the world in the save, so a rename keeps the memories
            repository.LivingWorldWorldKey = SKSE_HTTP.getString(handle, "mantella_lw_world_key", repository.LivingWorldWorldKey)
        endif
        if(SKSE_HTTP.hasKey(handle, "mantella_lw_conv_id")) ; LIVINGWORLD PATCH: remember the conversation in the save, to pick it back up after a load
            repository.LivingWorldConvId = SKSE_HTTP.getInt(handle, "mantella_lw_conv_id", 0)
        endif
        if(SKSE_HTTP.hasKey(handle, "mantella_lw_resume_off")) ; LIVINGWORLD PATCH: MANTELLA_LW_RESUME=0 on the server
            repository.LivingWorldResumeOff = SKSE_HTTP.getBool(handle, "mantella_lw_resume_off", false)
        endif
        if(SKSE_HTTP.hasKey(handle, "mantella_lw_timeline_id")) ; LIVINGWORLD PATCH: remember the timeline in the save
            repository.LivingWorldTimelineId = SKSE_HTTP.getInt(handle, "mantella_lw_timeline_id", repository.LivingWorldTimelineId)
        endif
        if(SKSE_HTTP.hasKey(handle, "mantella_lw_quiet_chatter") && SKSE_HTTP.getBool(handle, "mantella_lw_quiet_chatter", false)) ; LIVINGWORLD PATCH
            repository.LivingWorldMuteChatter() ; no vanilla hellos or idle chatter until the conversation ends
        endif
        repository.LivingWorldInitiativeOn = SKSE_HTTP.getBool(handle, "mantella_lw_initiative_on", false) ; LIVINGWORLD PATCH: companion initiative (MANTELLA_LW_INITIATIVE)
        if(SKSE_HTTP.hasKey(handle, "mantella_lw_body_on")) ; LIVINGWORLD PATCH: body language (BL1) on or off
            repository.LivingWorldSetBodyLanguage(SKSE_HTTP.getBool(handle, "mantella_lw_body_on", true))
        endif
        if(SKSE_HTTP.hasKey(handle, "mantella_lw_passive_body_on")) ; LIVINGWORLD PATCH: passive body perception (crowding, step back, stare) on or off
            repository.LivingWorldSetPassiveBody(SKSE_HTTP.getBool(handle, "mantella_lw_passive_body_on", false))
        else
            repository.LivingWorldSetPassiveBody(false) ; a server that does not know the switch: keep it off
        endif
        if(SKSE_HTTP.hasKey(handle, "mantella_lw_conv_anim_on")) ; LIVINGWORLD PATCH: conversation states (listening / thinking) on or off
            repository.LivingWorldSetConvAnim(SKSE_HTTP.getBool(handle, "mantella_lw_conv_anim_on", true))
        endif
        if(SKSE_HTTP.hasKey(handle, "mantella_lw_gestures_on")) ; LIVINGWORLD PATCH: VR gestures (BL2) on or off
            repository.LivingWorldSetGestures(SKSE_HTTP.getBool(handle, "mantella_lw_gestures_on", true), SKSE_HTTP.getBool(handle, "mantella_lw_gesture_notices", true))
        endif
        if(SKSE_HTTP.hasKey(handle, "mantella_lw_handshake_on")) ; LIVINGWORLD PATCH: handshake, salute and adult gestures, each its own switch
            repository.LivingWorldSetGestureGroups(SKSE_HTTP.getBool(handle, "mantella_lw_handshake_on", true), SKSE_HTTP.getBool(handle, "mantella_lw_salute_on", true), SKSE_HTTP.getBool(handle, "mantella_lw_adult_gestures_on", false))
        endif
        if(SKSE_HTTP.hasKey(handle, "mantella_lw_intimacy_on")) ; LIVINGWORLD PATCH: intimate scenes (OStim) on or off
            repository.LivingWorldIntimacyOn = SKSE_HTTP.getBool(handle, "mantella_lw_intimacy_on", true)
        endif
        if(SKSE_HTTP.hasKey(handle, "mantella_lw_confront_on")) ; LIVINGWORLD PATCH: partners walking in on a scene (MANTELLA_LW_CONFRONT)
            repository.LwConfrontOn = SKSE_HTTP.getBool(handle, "mantella_lw_confront_on", true)
        endIf
        if(SKSE_HTTP.hasKey(handle, "mantella_lw_couples")) ; LIVINGWORLD PATCH: who is with whom, "A|B"
            repository.LwCouples = SKSE_HTTP.getStringArray(handle, "mantella_lw_couples")
        endIf
        if(SKSE_HTTP.hasKey(handle, "mantella_lw_decency_on")) ; LIVINGWORLD PATCH: guards and a naked player (MANTELLA_LW_DECENCY)
            repository.LwDecencyOn = SKSE_HTTP.getBool(handle, "mantella_lw_decency_on", true)
        endIf
        if(SKSE_HTTP.hasKey(handle, "mantella_lw_outfit_on")) ; LIVINGWORLD PATCH: outfit manager, followers dressed again after a door (MANTELLA_LW_OUTFIT_MANAGER)
            repository.LivingWorldOutfitSet(SKSE_HTTP.getBool(handle, "mantella_lw_outfit_on", true), SKSE_HTTP.getBool(handle, "mantella_lw_outfit_notices", true))
        endIf
        if(SKSE_HTTP.hasKey(handle, "mantella_lw_surrender_on")) ; LIVINGWORLD PATCH: a survivor begs to be spared (MANTELLA_LW_SURRENDER)
            repository.LwSurrenderOn = SKSE_HTTP.getBool(handle, "mantella_lw_surrender_on", true)
        endIf
        if(SKSE_HTTP.hasKey(handle, "mantella_lw_side_jobs_on")) ; LIVINGWORLD PATCH: side jobs in Whiterun (MANTELLA_LW_SALONIA_JOBS)
            repository.LwSideJobsOn = SKSE_HTTP.getBool(handle, "mantella_lw_side_jobs_on", true)
        endIf
        if(SKSE_HTTP.hasKey(handle, "mantella_lw_peek_on")) ; LIVINGWORLD PATCH: women's glances at a naked player (MANTELLA_LW_PEEK)
            repository.LwPeekOn = SKSE_HTTP.getBool(handle, "mantella_lw_peek_on", true)
        endIf
        if(SKSE_HTTP.hasKey(handle, "mantella_lw_touch_on")) ; LIVINGWORLD PATCH: touch consent (MANTELLA_LW_TOUCH_CONSENT)
            repository.LivingWorldTouchSet(SKSE_HTTP.getBool(handle, "mantella_lw_touch_on", true))
        endIf
        if(SKSE_HTTP.hasKey(handle, "mantella_lw_arousal_key")) ; LIVINGWORLD PATCH: the arousal key (MANTELLA_LW_AROUSAL_KEY)
            repository.LwSetArousalKey(SKSE_HTTP.getInt(handle, "mantella_lw_arousal_key", 76))
        endif
        if(SKSE_HTTP.hasKey(handle, "mantella_lw_fog_on")) ; LIVINGWORLD PATCH: fog, the people the player knows by name
            repository.LivingWorldFogSet(SKSE_HTTP.getBool(handle, "mantella_lw_fog_on", false), SKSE_HTTP.getStringArray(handle, "mantella_lw_fog_known"), self)
        endif
        if(SKSE_HTTP.hasKey(handle, "mantella_lw_guard_names_on")) ; LIVINGWORLD PATCH: guard names, generic guards shown by their own name
            repository.LivingWorldGuardNamesOn(SKSE_HTTP.getBool(handle, "mantella_lw_guard_names_on", true), self)
        endif
        if(SKSE_HTTP.hasKey(handle, "mantella_lw_guard_name_ids")) ; LIVINGWORLD PATCH: guard names
            repository.LivingWorldGuardNamesAdd(SKSE_HTTP.getIntArray(handle, "mantella_lw_guard_name_ids"), SKSE_HTTP.getStringArray(handle, "mantella_lw_guard_names"), self)
        endif
        LivingWorldDiaryKeepers(handle) ; LIVINGWORLD PATCH: participants who keep a diary (LWDiary.esp)
        LivingWorldGovPost(handle) ; LIVINGWORLD PATCH: the player's post at court (LWStewardLedger.esp)
        LivingWorldCourierHello(handle) ; LIVINGWORLD PATCH: the courier network learns the world and port (LWCourier.esp)
        repository.LivingWorldWatchWalkAway() ; LIVINGWORLD PATCH: walking away ends the conversation
        ;Debug.Notification("Conversation started.")
        RequestContinueConversation()
    elseIf(nextAction == mConsts.KEY_REPLYTYPE_NPCTALK)
        ; Debug.Trace((Utility.GetCurrentRealTime() - httpReceivedTime) + " seconds to realise NPC needs to respond", 2)
        If (_playerInputPending)
            ; A new response is starting after player input: make sure nothing from the previous response is still playing
            _playerInputPending = false
            StopCurrentVoiceline()
        EndIf
        repository.LwConvSet(repository.LW_CONV_SPEAKING) ; LIVINGWORLD PATCH: conversation states
        int npcTalkHandle = SKSE_HTTP.getNestedDictionary(handle, mConsts.KEY_REPLYTYPE_NPCTALK)
        ; Debug.Trace((Utility.GetCurrentRealTime() - httpReceivedTime) + " seconds to get NPC talk handle", 2)
        ProcessNpcSpeak(npcTalkHandle)
        RequestContinueConversation()
    elseIf(nextAction == mConsts.KEY_REPLYTYPE_PLAYERTALK)
        if (SKSE_HTTP.getBool(handle, "mantella_lw_scene_step_back", false) && LivingWorldSceneStepBack()) ; LIVINGWORLD PATCH: social scenes
            return
        endIf
        _does_accept_player_input = True
        repository.LwConvSet(repository.LW_CONV_LISTENING) ; LIVINGWORLD PATCH: conversation states
        If (repository.microphoneEnabled && !repository.useHotkeyToStartMic)
            sendRequestForVoiceTranscribe()
        Else
            ShowRepeatingMessage("Awaiting player input...")
        EndIf
    elseIf (nextAction == mConsts.KEY_REQUESTTYPE_TTS)
        ClearRepeatingMessage()
        string transcribe = SKSE_HTTP.getString(handle, mConsts.KEY_TRANSCRIBE, "*Complete gibberish*")
        sendRequestForPlayerInput(transcribe, updateContext=True)
    elseIf (nextAction == mConsts.KEY_REPLYTYPE_INTERRUPTED)
        ; The player talked over the current line: follow up with a player input request.
        ; The current voiceline is not stopped here. Instead, it is cut just before the new response 
        ; starts to minimise the silence gap (and latency perception) between the old and new voiceline.
        ClearRepeatingMessage()
        sendRequestForPlayerInput("", updateContext=False)
    elseIf(nextAction == mConsts.KEY_REPLYTYPE_NPCACTION)
        int npcActionHandle = SKSE_HTTP.getNestedDictionary(handle, mConsts.KEY_REPLYTYPE_NPCACTION)
        ProcessNpcAction(npcActionHandle)
        bool updateInGameEvents = SKSE_HTTP.getBool(npcActionHandle, mConsts.ACTION_REQUIRES_RESPONSE, false)
        RequestContinueConversation(updateInGameEvents=updateInGameEvents)
    elseIf(nextAction == mConsts.KEY_REPLYTYPE_ENDCONVERSATION)
        CleanupConversation()
    elseIf(nextAction == "mantella_lw_remark_unanswered") ; LIVINGWORLD PATCH: companion initiative, the player let the remark pass
        ClearRepeatingMessage()
        EndConversation()
    endIf
endFunction

function RequestContinueConversation(bool updateInGameEvents = false)
    if(!_hasBeenStopped)    
        int handle = SKSE_HTTP.createDictionary()
        SKSE_HTTP.setString(handle, mConsts.KEY_REQUESTTYPE, mConsts.KEY_REQUESTTYPE_CONTINUECONVERSATION)

        ; _lastTopicInfo is only updated once a voiceline actually plays (see ProcessNpcSpeak)
        ; If this request does not result in a voiceline (eg the reply is "playertalk"),
        ; the same topic ID is re-sent on the next request instead of being skipped,
        ; keeping the alternation in sync with what was last heard in-game
        SKSE_HTTP.setInt(handle, mConsts.KEY_CONTINUECONVERSATION_TOPICINFOFILE, GetNextTopicID())

        if(_extraRequestActions && _extraRequestActions.Length > 0)
            ;Debug.Notification("_extraRequestActions contains items. Sending them along with continue!")
            SKSE_HTTP.setStringArray(handle, mConsts.KEY_REQUEST_EXTRA_ACTIONS, _extraRequestActions)
            ClearExtraRequestAction()
            ;Debug.Notification("_extraRequestActions got cleared. Remaining items: " + _extraRequestActions.Length)
        endif

        if updateInGameEvents
            _contextHandle = SKSE_HTTP.createDictionary()
            
            ; Wait for action to complete with timeout
            _actionResponseTimeout = 0
            while _waitingForActionResponse && _actionResponseTimeout < 50
                Utility.Wait(0.1)
                _actionResponseTimeout += 1
            endWhile

            _waitingForActionResponse = true ; Reset for next action
            
            string[] past_events = deepcopy(_ingameEvents)
            SKSE_HTTP.setStringArray(_contextHandle, mConsts.KEY_CONTEXT_INGAMEEVENTS, past_events)
            ClearIngameEvent()
            SKSE_HTTP.setNestedDictionary(handle, mConsts.KEY_CONTEXT, _contextHandle)
        endIf

        if _actorsUpdated
            SKSE_HTTP.setNestedDictionariesArray(handle, mConsts.KEY_ACTORS, _actorHandles)
            _actorsUpdated = false
        endIf

        if repository.microphoneEnabled != microphoneEnabledLastKnownStatus
            if repository.microphoneEnabled
                if repository.useHotkeyToStartMic
                    SKSE_HTTP.setString(handle, mConsts.KEY_INPUTTYPE, mConsts.KEY_INPUTTYPE_PTT)
                else
                    SKSE_HTTP.setString(handle, mConsts.KEY_INPUTTYPE, mConsts.KEY_INPUTTYPE_MIC)
                endIf
            Else
                SKSE_HTTP.setString(handle, mConsts.KEY_INPUTTYPE, mConsts.KEY_INPUTTYPE_TEXT)
            endIf
            microphoneEnabledLastKnownStatus = repository.microphoneEnabled
        endIf

        SKSE_HTTP.sendLocalhostHttpRequest(handle, repository.HttpPort, mConsts.HTTP_ROUTE_MAIN)
    EndIf
endFunction

function ProcessNpcSpeak(int handle)
    string speakerName = SKSE_HTTP.getString(handle, mConsts.KEY_ACTOR_SPEAKER, "Error: No speaker transmitted for action 'NPC talk'")
    ; Debug.Trace((Utility.GetCurrentRealTime() - httpReceivedTime) + " seconds to get speaker name", 2)
    ;Debug.Notification("Transmitted speaker name: "+ speakerName)
    Actor speaker = None
    bool isNarration = False
    float lineDuration = 0
    if _useNarrator
        isNarration = SKSE_HTTP.getBool(handle, mConsts.KEY_ACTOR_ISNARRATION, false)
    endIf
    if isNarration
        speaker = Narrator.GetReference() as Actor
        speakerName = "MantellaNarrator"
        lineDuration = SKSE_HTTP.getFloat(handle, mConsts.KEY_ACTOR_DURATION, 0)
        ;Debug.Notification("Using Narrator.")
    ; If actor is already loaded, do not load again from actors list
    elseif speakerName == _lastSpeakerName
        speaker = _lastNpcToSpeak
    else
        speaker = GetActorInConversation(speakerName)
    endIf
    
    ; Debug.Trace((Utility.GetCurrentRealTime() - httpReceivedTime) + " to get actor based on speaker name", 2)
    ;Debug.Notification("Chosen Actor: "+ speaker.GetDisplayName())

    if speaker != none
        WaitForNpcToFinishSpeaking(speaker, _lastNpcToSpeak)
        ; Debug.Trace((Utility.GetCurrentRealTime() - httpReceivedTime) + " seconds to wait for last NPC to finish speaking", 2)
        string lineToSpeak = SKSE_HTTP.getString(handle, mConsts.KEY_ACTOR_LINETOSPEAK, lineToSpeakError)
        ; Debug.Trace((Utility.GetCurrentRealTime() - httpReceivedTime) + " seconds to prepare response data", 2)
        int topicID = SKSE_HTTP.getInt(handle, mConsts.KEY_CONTINUECONVERSATION_TOPICINFOFILE, 1)

        if lineToSpeak != lineToSpeakError
            Topic topicToUse = GetTopicToUse(topicID)
            bool isPlayer = speaker == PlayerRef
            if isPlayer
                VoiceType orgRaceDefaultVoice = SKSE_HTTP.GetRaceDefaultVoiceType(speaker)
                SKSE_HTTP.SetRaceDefaultVoiceType(speaker,MantellaVoice00)

                NpcSpeak(speaker, lineToSpeak, topicToUse, false, lineDuration)
                SKSE_HTTP.SetRaceDefaultVoiceType(speaker,orgRaceDefaultVoice)
            else
                VoiceType orgVoice = SKSE_HTTP.GetVoiceType(speaker)
                ; Debug.Trace((Utility.GetCurrentRealTime() - httpReceivedTime) + " seconds to get orinal voice type", 2)
                SKSE_HTTP.SetVoiceType(speaker, MantellaVoice00)
                ; Debug.Trace((Utility.GetCurrentRealTime() - httpReceivedTime) + " seconds to set voice type", 2)

                NpcSpeak(speaker, lineToSpeak, topicToUse, isNarration, lineDuration)
                SKSE_HTTP.SetVoiceType(speaker, orgVoice)
            endif
            _lastNpcToSpeak = speaker
            _lastSpeakerName = speakerName
            ; Track the topic of the last voiceline actually played so that GetNextTopicID()
            ; always alternates relative to the last audible line
            ; Playing the same topic twice in a row can cause the engine to replay the
            ; previous (cached) voiceline instead of the newly written audio file
            _lastTopicInfo = topicID
        endIf
    endIf
    if(SKSE_HTTP.hasKey(handle, "mantella_lw_face")) ; LIVINGWORLD PATCH: face test command ("debug face happy")
        repository.LivingWorldFaceTest(SKSE_HTTP.getString(handle, "mantella_lw_face", ""), speaker, self)
    endif
    if(SKSE_HTTP.hasKey(handle, "mantella_lw_body")) ; LIVINGWORLD PATCH: body language (BL1), expression profiles that changed
        repository.LivingWorldBodyProfiles(SKSE_HTTP.getStringArray(handle, "mantella_lw_body"), self)
    endif
    if(SKSE_HTTP.hasKey(handle, "mantella_lw_fog_reveal")) ; LIVINGWORLD PATCH: fog, names the player just learned
        repository.LivingWorldFogReveal(SKSE_HTTP.getStringArray(handle, "mantella_lw_fog_reveal"), self)
    endif
    if(SKSE_HTTP.hasKey(handle, "mantella_lw_guard_name_ids")) ; LIVINGWORLD PATCH: guard names, guards whose name the player just learned
        repository.LivingWorldGuardNamesAdd(SKSE_HTTP.getIntArray(handle, "mantella_lw_guard_name_ids"), SKSE_HTTP.getStringArray(handle, "mantella_lw_guard_names"), self)
    endif
    if(SKSE_HTTP.hasKey(handle, "mantella_lw_fog_marker_ids")) ; LIVINGWORLD PATCH: fog, places the NPC just told the player about
        repository.LivingWorldFogMarkers(SKSE_HTTP.getIntArray(handle, "mantella_lw_fog_marker_ids"), SKSE_HTTP.getStringArray(handle, "mantella_lw_fog_marker_plugins"), SKSE_HTTP.getStringArray(handle, "mantella_lw_fog_marker_names"))
    endif
    if(SKSE_HTTP.hasKey(handle, "mantella_lw_mood")) ; LIVINGWORLD PATCH: mood meter, sent when the NPC's mood changes
        Debug.Notification(SKSE_HTTP.getString(handle, "mantella_lw_mood", ""))
    endif
    if(SKSE_HTTP.hasKey(handle, "mantella_lw_hints")) ; LIVINGWORLD PATCH: reputation, what the player overhears (MANTELLA_LW_INFO_LEVEL)
        string[] lwHints = SKSE_HTTP.getStringArray(handle, "mantella_lw_hints")
        int h = 0
        while (lwHints && h < lwHints.Length)
            Debug.Notification(lwHints[h])
            h += 1
        endWhile
    endif
    if(SKSE_HTTP.hasKey(handle, "mantella_lw_guard_watch_task")) ; LIVINGWORLD PATCH: guard careers G2e, the shift's watch windows
        repository.LivingWorldGuardWatch(SKSE_HTTP.getInt(handle, "mantella_lw_guard_watch_task"), SKSE_HTTP.getFloat(handle, "mantella_lw_guard_watch_end"), SKSE_HTTP.getFloatArray(handle, "mantella_lw_guard_watch_at"), SKSE_HTTP.getIntArray(handle, "mantella_lw_guard_watch_win"), SKSE_HTTP.getIntArray(handle, "mantella_lw_guard_watch_kind"), SKSE_HTTP.getStringArray(handle, "mantella_lw_guard_watch_obs"), SKSE_HTTP.getFloat(handle, "mantella_lw_guard_watch_cooldown", 3.0))
    endif
    if(SKSE_HTTP.hasKey(handle, "mantella_lw_duty_hud_task")) ; LIVINGWORLD PATCH: guard careers, the duty in hand as a journal objective (LWGuardDuty.esp)
        LivingWorldGuardDuty(handle)
    endif
    if(SKSE_HTTP.hasKey(handle, "mantella_lw_gov_give_ledger")) ; LIVINGWORLD PATCH: the player accepted the post of Clerk of the Court (LWStewardLedger.esp)
        LivingWorldGovEvent("LivingWorld_GovLedgerGiven", "", 0)
    endif
    if(SKSE_HTTP.hasKey(handle, "mantella_lw_guard_bed_id")) ; LIVINGWORLD PATCH: guard careers, the barracks bunk
        repository.LivingWorldGuardBed(SKSE_HTTP.getInt(handle, "mantella_lw_guard_bed_id"), SKSE_HTTP.getString(handle, "mantella_lw_guard_bed_plugin", "Skyrim.esm"), SKSE_HTTP.getBool(handle, "mantella_lw_guard_bed_own"))
    endif
    if(SKSE_HTTP.hasKey(handle, "mantella_lw_guard_chest_id")) ; LIVINGWORLD PATCH: guard careers, a footlocker by the bunk
        repository.LivingWorldGuardChest(SKSE_HTTP.getInt(handle, "mantella_lw_guard_chest_id"), SKSE_HTTP.getString(handle, "mantella_lw_guard_chest_plugin", "Skyrim.esm"))
    endif
    if(SKSE_HTTP.hasKey(handle, "mantella_lw_guard_arrest_name")) ; LIVINGWORLD PATCH: guard careers G2f, someone the player arrested
        Actor lwArrested = GetActorByName(SKSE_HTTP.getString(handle, "mantella_lw_guard_arrest_name", ""))
        if (lwArrested)
            repository.LivingWorldArrest(lwArrested, SKSE_HTTP.getString(handle, "mantella_lw_guard_arrest_mode", "submit"), SKSE_HTTP.getInt(handle, "mantella_lw_guard_arrest_id"), SKSE_HTTP.getFloat(handle, "mantella_lw_guard_arrest_days", 1.0), SKSE_HTTP.getInt(handle, "mantella_lw_guard_jail_id", 0), SKSE_HTTP.getString(handle, "mantella_lw_guard_jail_plugin", "Skyrim.esm"))
        endIf
    endif
    if(SKSE_HTTP.hasKey(handle, "mantella_lw_side_job_do")) ; LIVINGWORLD PATCH: side jobs, goods and coin into her pack (no crime gold)
        repository.LwSideJobs(SKSE_HTTP.getStringArray(handle, "mantella_lw_side_job_do"))
    endif
    if(SKSE_HTTP.hasKey(handle, "mantella_lw_company_do")) ; LIVINGWORLD PATCH: the First Ten, steps asked for in words (PlainsWardensCompany.esp listens)
        string[] lwCompanyDo = SKSE_HTTP.getStringArray(handle, "mantella_lw_company_do")
        int lwCd = 0
        while (lwCd < lwCompanyDo.Length)
            SendModEvent("LivingWorld_CompanyDo", lwCompanyDo[lwCd], 0.0)
            lwCd += 1
        endWhile
    endif
    if(SKSE_HTTP.hasKey(handle, "mantella_lw_territory_do")) ; LIVINGWORLD PATCH: "debug territory occupy <camp>" etc. (LWTerritory.esp 0.4.0+ listens)
        string[] lwTerritoryDo = SKSE_HTTP.getStringArray(handle, "mantella_lw_territory_do")
        int lwTd = 0
        while (lwTd < lwTerritoryDo.Length)
            SendModEvent("LivingWorld_TerritoryDo", lwTerritoryDo[lwTd], 0.0)
            lwTd += 1
        endWhile
    endif
    if(SKSE_HTTP.hasKey(handle, "mantella_lw_cavalry_order")) ; LIVINGWORLD PATCH: cavalry orders by voice (WhiterunCavalryTraining.esp 0.7.0+)
        repository.LwCavalryOrder(SKSE_HTTP.getInt(handle, "mantella_lw_cavalry_order", 0))
    endif
    if(SKSE_HTTP.hasKey(handle, "mantella_lw_guard_release")) ; LIVINGWORLD PATCH: guard careers G2f, prisoners let out
        repository.LivingWorldRelease(SKSE_HTTP.getIntArray(handle, "mantella_lw_guard_release"))
    endif
    if(SKSE_HTTP.hasKey(handle, "mantella_lw_touch_allow")) ; LIVINGWORLD PATCH: touch consent, what an NPC just agreed to
        repository.LivingWorldTouchAllow(SKSE_HTTP.getStringArray(handle, "mantella_lw_touch_allow"), self)
    endif
    if(SKSE_HTTP.hasKey(handle, "mantella_lw_touch_withdraw")) ; LIVINGWORLD PATCH: touch consent, taken back
        repository.LivingWorldTouchWithdraw(SKSE_HTTP.getStringArray(handle, "mantella_lw_touch_withdraw"), self)
    endif
    if(SKSE_HTTP.hasKey(handle, "mantella_lw_fine_gold")) ; LIVINGWORLD PATCH: a guard's fine for public nakedness, paid on the spot
        repository.LwPayFine(GetActorByName(SKSE_HTTP.getString(handle, "mantella_lw_fine_guard", "")), SKSE_HTTP.getInt(handle, "mantella_lw_fine_gold", 0))
    endif
    if(SKSE_HTTP.hasKey(handle, "mantella_lw_guard_issue_ids")) ; LIVINGWORLD PATCH: guard careers, the uniform a guard leader hands over
        int[] lwIssueCounts ; LIVINGWORLD PATCH: G2 wages, how many of each (gold)
        if(SKSE_HTTP.hasKey(handle, "mantella_lw_guard_issue_counts"))
            lwIssueCounts = SKSE_HTTP.getIntArray(handle, "mantella_lw_guard_issue_counts")
        endIf
        repository.LivingWorldGuardIssue(SKSE_HTTP.getIntArray(handle, "mantella_lw_guard_issue_ids"), SKSE_HTTP.getStringArray(handle, "mantella_lw_guard_issue_plugins"), lwIssueCounts)
    endif
    ; Get actions only after the NPC starts speaking to improve response times
    int[] actionsHandles = SKSE_HTTP.getNestedDictionariesArray(handle, mConsts.KEY_ACTOR_ACTIONS)
    if actionsHandles && actionsHandles.Length > 0
        RaiseActionEvent(speaker, actionsHandles)
    endIf
endFunction


function ProcessNpcAction(int handle)
    int[] actionsHandles = SKSE_HTTP.getNestedDictionariesArray(handle, mConsts.KEY_ACTOR_ACTIONS)
    if actionsHandles && actionsHandles.Length > 0
        RaiseActionEvent(None, actionsHandles)
    endIf
endFunction


function WaitForVoiceAssignment(Actor speaker, bool isPlayer)
    bool hasVoiceChanged = false
    float totalWaitTime = 0
    VoiceType currentVoice
    while hasVoiceChanged == false
        if isPlayer
            currentVoice = SKSE_HTTP.GetRaceDefaultVoiceType(speaker)
        else
            currentVoice = SKSE_HTTP.GetVoiceType(speaker)
        endIf

        if currentVoice == MantellaVoice00
            hasVoiceChanged = true
        elseIf totalWaitTime > 5
            Debug.Notification("Could not assign voiceline to NPC")
            hasVoiceChanged = true
        else
            Utility.Wait(0.01)
            totalWaitTime += 0.01
        endIf
    endWhile
endFunction

function NpcSpeak(Actor actorSpeaking, string lineToSay, Topic topicToUse, bool isSpokenByNarrator, float lineDuration)
    MantellaSubtitles.SetInjectTopicAndSubtitleForSpeaker(actorSpeaking, topicToUse, lineToSay)
    actorSpeaking.Say(topicToUse, abSpeakInPlayersHead=isSpokenByNarrator)
    ; Debug.Trace((Utility.GetCurrentRealTime() - httpReceivedTime) + " seconds to start speaking", 2)
    If (!isSpokenByNarrator)
        Actor NpcToLookAt = GetNpcToLookAt(actorSpeaking, _lastNpcToSpeak)
        if NpcToLookAt
            actorSpeaking.SetLookAt(NpcToLookAt)
            NpcToLookAt.SetLookAt(actorSpeaking)
        endIf
    Else
        ; Narrations do not have an actor to apply the IsTalking spell to, so a wait time needs to be forced here
        Utility.Wait(lineDuration)
    EndIf
    actorSpeaking.AddSpell(MantellaIsTalkingSpell, False)
endfunction

string function GetActorName(actor actorToGetName)
    string actorName = LivingWorldFog.RealName(actorToGetName) ; LIVINGWORLD PATCH: fog, the real name even while shown as a stranger
    int actorID = actorToGetName.GetFactionRank(MantellaConversationParticipantsFaction)
    if actorID > 0
        actorName = actorName + " " + actorID
    endIf
    return actorName
endFunction

Actor function GetActorInConversation(string actorName)
    int i = 0
    While i < Participants.GetSize()
        Actor currentActor = Participants.GetAt(i) as Actor
        if GetActorName(currentActor) == actorName
            return currentActor
        endIf
        i += 1
    EndWhile
    return none
endFunction

Actor function GetActorByName(string actorName)
    ; First, search conversation participants
    Actor currentActor = GetActorInConversation(actorName)
    if currentActor != None
        return currentActor
    endIf
    
    ; If not in conversation, search the most recent nearby actors cache
    if _cachedNearbyActors
        int i = 0
        While i < _cachedNearbyActors.Length
            Actor nearbyActor = _cachedNearbyActors[i]
            if nearbyActor != None
                ; Match by display name (nearby actors don't have numbered suffixes)
                if LivingWorldFog.RealName(nearbyActor) == actorName ; LIVINGWORLD PATCH: fog
                    return nearbyActor
                endIf
            endIf
            i += 1
        EndWhile
    endIf
    
    ; Not found in conversation or nearby - return None
    return None
endFunction

Actor function GetFirstGuardActor()
    ; Check each NPC in the conversation to see if they are a guard, returning the first result
    int i = 0
    While i < Participants.GetSize()
        Actor currentActor = Participants.GetAt(i) as Actor
        if currentActor != None && currentActor.IsGuard()
            return currentActor
        endIf
        i += 1
    EndWhile
    return None
endFunction

Actor[] function GetCachedNearbyActors()
    ; Returns the most recent cached nearby actors (populated by BuildContext)
    return _cachedNearbyActors
endFunction

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;       End conversation      ;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

event OnEndConversationActionReceived(Form speaker, string sentence)
    EndConversation()
endEvent

Function EndConversation()
    _hasBeenStopped = true
    int handle = SKSE_HTTP.createDictionary()
    SKSE_HTTP.setString(handle, mConsts.KEY_REQUESTTYPE,mConsts.KEY_REQUESTTYPE_ENDCONVERSATION)
    SKSE_HTTP.setFloat(handle, mConsts.KEY_ENDCONVERSATION_TIMESTAMP, GameDaysPassed.GetValue() + 1) ; +1 because days start at 0
    SKSE_HTTP.sendLocalhostHttpRequest(handle, repository.HttpPort, mConsts.HTTP_ROUTE_MAIN)
EndFunction

; LIVINGWORLD PATCH: the end request sent when a save loads with this conversation still running. The flag tells the
; server the game time it carries is the loaded save's, so what was said after the save is not stamped before it.
Function EndConversationAfterLoad()
    _hasBeenStopped = true
    int handle = SKSE_HTTP.createDictionary()
    SKSE_HTTP.setString(handle, mConsts.KEY_REQUESTTYPE,mConsts.KEY_REQUESTTYPE_ENDCONVERSATION)
    SKSE_HTTP.setFloat(handle, mConsts.KEY_ENDCONVERSATION_TIMESTAMP, GameDaysPassed.GetValue() + 1) ; +1 because days start at 0
    SKSE_HTTP.setBool(handle, "mantella_lw_load_end", true)
    SKSE_HTTP.sendLocalhostHttpRequest(handle, repository.HttpPort, mConsts.HTTP_ROUTE_MAIN)
EndFunction

; LIVINGWORLD PATCH: the NPCs in this conversation (up to 5, the rest None), for picking it back up after a load.
; Empty when the player is not in it (NPC-to-NPC talk is not restarted).
Actor[] Function LivingWorldResumeCast()
    Actor[] cast = new Actor[5]
    bool playerIn = false
    int n = 0
    int i = 0
    While i < Participants.GetSize()
        Actor a = Participants.GetAt(i) as Actor
        if a == PlayerRef
            playerIn = true
        elseif a != None && n < 5
            cast[n] = a
            n += 1
        endIf
        i += 1
    EndWhile
    if !playerIn
        return new Actor[1]
    endIf
    return cast
EndFunction

Function CleanupConversation()
    int i = 0
    Form[] lwLeaving = LwParticipantsSnapshot() ; LIVINGWORLD PATCH: re-evaluated below, once the stop packages are gone
    ClearParticipants()
    ClearRepeatingMessage()
    _ingameEvents = None
    _does_accept_player_input = false
    _isTalking = false
    _lastNpcToSpeak = None
    _lastTopicInfo = 0
    _cachedNearbyActors = None
    _playerInputPending = false
    ;SKSE_HTTP.clearAllDictionaries()
    If (MantellaConversationParticipantsQuest.IsRunning())
        MantellaConversationParticipantsQuest.Stop()
    EndIf
    LwReleaseAllFollowing() ; LIVINGWORLD PATCH: followers exempted for this talk go back to normal
    LwEvaluateAll(lwLeaving) ; LIVINGWORLD PATCH: their own follow package (NFF, vanilla) takes over now, not at the next AI tick
    int handle = ModEvent.Create(EventInterface.EVENT_CONVERSATION_ENDED)
    if (handle)        
        ModEvent.Send(handle)
    endIf 
    MantellaVanillaDialogue.notifyConversationEnd()
    repository.LivingWorldRestoreChatter() ; LIVINGWORLD PATCH: vanilla hellos and idle chatter back on
    repository.LwConvSet(repository.LW_CONV_IDLE) ; LIVINGWORLD PATCH: conversation states, let go
    repository.LwTouchConversationEnded() ; LIVINGWORLD PATCH: touch consent, agreements run out a few minutes from now
    repository.LivingWorldConvId = 0 ; LIVINGWORLD PATCH: a save made from now on holds no conversation to pick back up
    Debug.Notification("Conversation ended.")  
    Stop()
EndFunction

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;      Remove character       ;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

event OnRemoveCharacterActionReceived(Form speaker, string sentence)
    Actor[] actors = new Actor[2]
    actors[0] = speaker as Actor
    RemoveActors(actors)
endEvent

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;   Handle player speaking    ;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

function sendRequestForPlayerInput(string playerInput, bool updateContext)
    if(!_hasBeenStopped)
        _playerInputPending = true
        if (playerInput != "") ; LIVINGWORLD PATCH: conversation states, the player's words are on their way
            repository.LwConvSet(repository.LW_CONV_THINKING)
        else
            repository.LwConvSet(repository.LW_CONV_LISTENING)
        endIf
        int handle = SKSE_HTTP.createDictionary()
        SKSE_HTTP.setString(handle, mConsts.KEY_REQUESTTYPE, mConsts.KEY_REQUESTTYPE_PLAYERINPUT)
        SKSE_HTTP.setString(handle, mConsts.KEY_REQUESTTYPE_PLAYERINPUT, playerinput)
        ; Send the topic to use in case the player's input is voiced
        ; (without this the server falls back to topic 1, which can break the topic alternation)
        SKSE_HTTP.setInt(handle, mConsts.KEY_CONTINUECONVERSATION_TOPICINFOFILE, GetNextTopicID())

        if repository.targetTrackingAngerState ; only the anger state of the NPCs is updated by UpdateNpcsInConversationArray()
            UpdateNpcsInConversationArray()
        endIf
        SKSE_HTTP.setNestedDictionariesArray(handle, mConsts.KEY_ACTORS, _actorHandles)

        if updateContext ; if context has not been refreshed recently
            BuildContext()
        endIf
        SKSE_HTTP.setNestedDictionary(handle, mConsts.KEY_CONTEXT, _contextHandle)

        SKSE_HTTP.sendLocalhostHttpRequest(handle, repository.HttpPort, mConsts.HTTP_ROUTE_MAIN)
    EndIf
endFunction

function sendRequestForVoiceTranscribe()
    if(!_does_accept_player_input)
        return
    Else
        _does_accept_player_input = False
    endif

    sendRequestForPlayerInput("", updateContext=True)
    ShowRepeatingMessage("Listening...")
endFunction

function GetPlayerTextInput()
    if(!_does_accept_player_input)
        return
    endif

    ; Sneak in context refresh before textbox opens
    ; As of writing, BuildContext() takes ~0.3 seconds to run,
    ; but if this runtime increases in the future the delay may become noticeable
    BuildContext()

    ; VR TYPING PATCH: UITextEntryMenu takes no keyboard input in VR, so read text saved by the desktop typing window
    ; (Tools/MantellaTyping). To restore upstream behaviour, revert this hunk.
    string typingFile = "Data/MantellaTyping/input.txt"
    string result = MiscUtil.ReadFromFile(typingFile)
    if (result && result != "")
        MiscUtil.WriteToFile(typingFile, "", false, false)
        sendRequestForPlayerInput(result, updateContext=False)
        _does_accept_player_input = False
        ClearRepeatingMessage()
    else
        Debug.Notification("Mantella: nothing typed in the desktop window")
    endIf
endFunction

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;     Handle NPC speaking     ;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

Actor function GetNpcToLookAt(Actor speaker, Actor lastNpcToSpeak)
    Actor NpcToLookAt = None
    if (lastNpcToSpeak != speaker)
        if (lastNpcToSpeak != None)
            NpcToLookAt = lastNpcToSpeak
        else
            lastNpcToSpeak = speaker
            int i = 0
            while i < CountActorsInConversation()
                Actor tmpActor = GetActorInConversationByIndex(i)
                if GetActorName(tmpActor) != GetActorName(speaker)
                    NpcToLookAt = tmpActor
                endIf
                i += 1
            endWhile
            if IsPlayerInConversation()
                NpcToLookAt = PlayerRef
            endIf
        endIf
    elseIf IsPlayerInConversation()
        NpcToLookAt = PlayerRef
    endIf
    return NpcToLookAt
endFunction

function WaitForNpcToFinishSpeaking(Actor speaker, Actor lastNpcToSpeak)
    ; if this is the start of the conversation there is no need to wait, so skip this function entirely
    if lastNpcToSpeak != None
        ; if the current NPC did not speak last in a multi-NPC conversation, 
        ; wait for the last NPC to finish speaking to avoid interrupting
        ; and then cast the IsTalking spell on the current NPC (mainly to check that they are not speaking non-Mantella voicelines)
        if speaker != lastNpcToSpeak 
            WaitForSpecificNpcToFinishSpeaking(lastNpcToSpeak)
            speaker.AddSpell(MantellaIsTalkingSpell, False)
            Utility.Wait(0.01) ; allow time for _isTalking to be set
        endIf
        ; wait for the current NPC to finish speaking before starting the next voiceline
        WaitForSpecificNpcToFinishSpeaking(speaker)
    endIf
endFunction

Function StopCurrentVoiceline()
    If (_lastNpcToSpeak != None)
        SKSE_HTTP.StopVoiceLine(_lastNpcToSpeak)
        ; RemoveSpell fires OnEffectFinish -> SetIsTalking(false), 
        ; but is set here too so the clear is immediate
        _lastNpcToSpeak.RemoveSpell(MantellaIsTalkingSpell)
        _isTalking = false
    EndIf
EndFunction

function WaitForSpecificNpcToFinishSpeaking(Actor selectedNpc)
    float waitTime = 0.01
    float totalWaitTime = 0
    while _isTalking == true ; wait until the NPC has finished speaking
        Utility.Wait(waitTime)
        totalWaitTime += waitTime
        if totalWaitTime > 10 ; note that this isn't really in seconds due to the overhead of the loop running
            Debug.Notification("NPC speaking too long, ending wait...")
            _isTalking = false
        endIf
    endWhile
    selectedNpc.RemoveSpell(MantellaIsTalkingSpell)
endFunction

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;       Action handler        ;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

Function RaiseActionEvent(Actor speaker, int[] actionsHandles)
    ; Processes actions array, automatically detecting legacy vs advanced actions.
    ;
    ; Args:
    ;     speaker: The NPC who spoke (for context)
    ;     actionsHandles: Array of SKSE_HTTP dictionary handles, one per action
    ;
    ; Each action handle contains:
    ;     - "identifier": Action name (e.g., "mantella_npc_follow")
    ;     - "arguments" (optional): Dictionary with parameters
    ;       - If present = advanced action (sends to MantellaConversation_Advanced_Action_ prefix)
    ;       - If absent = legacy action (sends to MantellaConversation_Action_ prefix)
    ;
    ; Fallback Behavior:
    ;     If LLM forgets to include arguments for a built-in action, it will be routed
    ;     to the legacy handler, which will execute the action on the speaker only.
    
    if !actionsHandles || actionsHandles.Length == 0
        return ; dont send out an action event if there are no actions to act upon
    endIf
    
    int i = 0
    While i < actionsHandles.Length
        int actionHandle = actionsHandles[i]
        
        ; Extract action identifier
        string actionIdentifier = SKSE_HTTP.getString(actionHandle, mConsts.ACTION_IDENTIFIER, "")
        
        if actionIdentifier != ""
            ; Check for special handling (eg inventory action timing)
            if (actionIdentifier == mConsts.ACTION_NPC_INVENTORY) || (actionIdentifier == mConsts.ACTION_NPC_BARTER)
                Utility.Wait(0.5)
                ; LIVINGWORLD PATCH: an action-only reply (the action comes before the NPC's line) has no
                ; speaker. Waiting then only timed out (~25 s, "NPC speaking too long") before the window opened.
                if speaker
                    WaitForNpcToFinishSpeaking(speaker, _lastNpcToSpeak)
                endIf
            endIf
            
            if actionIdentifier == mConsts.KEY_REQUESTTYPE_ENDCONVERSATION
                EndConversation()
            else
                int argumentsHandle = SKSE_HTTP.getNestedDictionary(actionHandle, mConsts.ACTION_ARGUMENTS, 0)
                ; Detect if this is an advanced action (has arguments) or legacy action (no arguments)
                if argumentsHandle != 0
                    string eventName = EventInterface.EVENT_ADVANCED_ACTIONS_PREFIX + actionIdentifier
                    int eventHandle = ModEvent.Create(eventName)
                    if eventHandle
                        ModEvent.PushForm(eventHandle, _lastNpcToSpeak)
                        ModEvent.PushForm(eventHandle, Self as Quest)  ; For name resolution
                        ModEvent.PushInt(eventHandle, argumentsHandle)
                        ModEvent.Send(eventHandle)
                    else
                        Debug.Notification("Mantella: ERROR - Failed to create advanced action event handle")
                    endIf
                else
                    ; LEGACY ACTION PATH
                    if !(speaker)
                        if _lastNpcToSpeak
                            speaker = _lastNpcToSpeak
                        else
                            speaker = GetActorInConversationByIndex(1)
                        endIf
                    endIf
                    string eventName = EventInterface.EVENT_ACTIONS_PREFIX + actionIdentifier
                    ; Legacy action: no arguments, send with simple signature
                    ; This handles both:
                    ;   1. Player-created custom actions built when the old system was in place
                    ;   2. Built-in actions when LLM forgets arguments (fallback to speaker-only)
                    int eventHandle = ModEvent.Create(eventName)
                    if eventHandle
                        ModEvent.PushForm(eventHandle, speaker)
                        ModEvent.Send(eventHandle)
                    endIf
                endIf
            endIf
        else
            Debug.Trace("Mantella: Warning - Action missing identifier", 1)
        endIf
        
        i += 1
    EndWhile
EndFunction

Function AddExtraRequestAction(string extraAction)
    if(!_extraRequestActions)
        _extraRequestActions = Utility.CreateStringArray(1)
    Else
        _extraRequestActions = Utility.ResizeStringArray(_extraRequestActions, _extraRequestActions.Length + 1)
    endif
    _extraRequestActions[_extraRequestActions.Length - 1] = extraAction
EndFunction

Function ClearExtraRequestAction()
    _extraRequestActions = Utility.CreateStringArray(0)
EndFunction

Function SendActorAddedEvents(Form[] actorsAdded)
    int index = 0
    While (index < actorsAdded.Length)
        Actor speaker = actorsAdded[index] as Actor
        If (speaker)
            int handle = ModEvent.Create(EventInterface.EVENT_CONVERSATION_NPC_ADDED)
            if (handle)
                ModEvent.PushForm(handle, speaker)
                ModEvent.Send(handle)
            endIf 
        EndIf
        index += 1
    EndWhile
    MantellaVanillaDialogue.notifyNpcAdded(actorsAdded)
EndFunction

Function SendActorRemovedEvents(Form[] actorsRemoved)
    int index = 0
    While (index < actorsRemoved.Length)
        Actor speaker = actorsRemoved[index] as Actor
        int handle = ModEvent.Create(EventInterface.EVENT_CONVERSATION_NPC_REMOVED)
        if (handle)
            ModEvent.PushForm(handle, speaker)
            ModEvent.Send(handle)
        endIf 
        index += 1
    EndWhile
    MantellaVanillaDialogue.notifyNpcRemoved(actorsRemoved)
EndFunction

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;        Ingame events        ;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

Function AddIngameEvent(string eventText)
    if (eventText != "")
        if(!_ingameEvents)
            _ingameEvents = Utility.CreateStringArray(1)
        Else
            _ingameEvents = Utility.ResizeStringArray(_ingameEvents, _ingameEvents.Length + 1)
        endif
        _ingameEvents[_ingameEvents.Length - 1] = eventText
    endIf
EndFunction

Function ClearIngameEvent()
    _ingameEvents = Utility.CreateStringArray(0)
EndFunction

event OnAddEventReceived(string text)
    AddIngameEvent(text)
endEvent

event OnActionResponseCompleted(string actionIdentifier)
    _waitingForActionResponse = false
endEvent

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
; Action: Reload conversation ;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

event OnReloadConversationActionReceived(Form speaker, string sentence)
    ; Debug.Notification("OnReloadConversationActionReceived triggered")
    AddExtraRequestAction(mConsts.ACTION_RELOADCONVERSATION)
endEvent

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;       Error handling        ;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

event OnHttpErrorReceived(int typedDictionaryHandle)
    string errorMessage = SKSE_HTTP.getString(typedDictionaryHandle, mConsts.HTTP_ERROR ,"error")
    If (errorMessage != "error")
        Debug.Notification("Received SKSE_HTTP error: " + errorMessage)        
        CleanupConversation()
    Else
        Debug.Notification("Error: Received an error event from SKSE_HTTP but did not receive an error message.")
        CleanupConversation()
    EndIf
endEvent

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;   LIVINGWORLD PATCH: diaries  ;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
; People the player talks with a lot keep a diary (MantellaExtension livingworld/diary). The book, where it
; lies and reading it are LWDiary.esp's (Mantella-Spell Tools/LWDiary); this only passes the server's word on.
; Without LWDiary.esp nobody listens to these events and nothing happens.

function LivingWorldDiaryKeepers(int handle)
    if (!SKSE_HTTP.hasKey(handle, "mantella_lw_diary_ref_ids"))
        return
    endIf
    int[] refIds = SKSE_HTTP.getIntArray(handle, "mantella_lw_diary_ref_ids")
    int[] npcIds = SKSE_HTTP.getIntArray(handle, "mantella_lw_diary_npc_ids")
    string[] titles = SKSE_HTTP.getStringArray(handle, "mantella_lw_diary_titles")
    string worldId = PlayerRef.GetDisplayName() + repository.worldID
    if (repository.LivingWorldWorldKey != "") ; the world the server named for this save (survives a rename)
        worldId = repository.LivingWorldWorldKey
    endif
    int i = 0
    while (i < refIds.Length && i < npcIds.Length && i < titles.Length)
        Actor keeper = Game.GetForm(refIds[i]) as Actor
        if (keeper && !keeper.IsChild())
            int eventHandle = ModEvent.Create("LivingWorld_DiaryKeeper")
            if (eventHandle)
                ModEvent.PushForm(eventHandle, keeper)
                ModEvent.PushInt(eventHandle, npcIds[i])
                ModEvent.PushString(eventHandle, titles[i])
                ModEvent.PushString(eventHandle, worldId)
                ModEvent.PushInt(eventHandle, repository.HttpPort)
                ModEvent.Send(eventHandle)
            endIf
        endIf
        i += 1
    endWhile
endFunction

; The Steward's Desk (MantellaExtension livingworld/governance). The Court Ledger, the "Court Business" power and
; the journal objective are LWStewardLedger.esp's (Mantella-Spell Tools/LWStewardLedger); this only passes the
; server's word on. Without LWStewardLedger.esp nobody listens to these events and nothing happens.

function LivingWorldGovPost(int handle)
    if (!SKSE_HTTP.hasKey(handle, "mantella_lw_gov_post"))
        return
    endIf
    LivingWorldGovEvent("LivingWorld_GovPost", SKSE_HTTP.getString(handle, "mantella_lw_gov_post", "none"), SKSE_HTTP.getInt(handle, "mantella_lw_gov_waiting", 0))
endFunction

function LivingWorldGovEvent(string eventName, string status, int waiting)
    string worldId = PlayerRef.GetDisplayName() + repository.worldID
    if (repository.LivingWorldWorldKey != "") ; the world the server named for this save (survives a rename)
        worldId = repository.LivingWorldWorldKey
    endif
    int eventHandle = ModEvent.Create(eventName)
    if (eventHandle)
        if (eventName == "LivingWorld_GovPost")
            ModEvent.PushString(eventHandle, status)
            ModEvent.PushInt(eventHandle, waiting)
        endIf
        ModEvent.PushString(eventHandle, worldId)
        ModEvent.PushInt(eventHandle, repository.HttpPort)
        ModEvent.Send(eventHandle)
    endIf
endFunction

; The courier network (MantellaExtension livingworld/courier). The Sealed Letter, the courier and the journal
; objectives are LWCourier.esp's (Mantella-Spell Tools/LWCourier); this only tells it the world and the port, so it
; can poll the server on its own. Without LWCourier.esp nobody listens and nothing happens.
; LIVINGWORLD PATCH: companion initiative (MantellaExtension livingworld/initiative). What the game can measure for the
; server to decide whether a companion speaks up: the place, the weather, the player's state, the game's own counters
; (looting, theft, kills, quests), the followers near the player with their distance and line of sight, and the
; people near them (who of the followers can see each one). Kept small: at most 3 followers and 8 people.
string[] _lwInitStats
function LivingWorldInitiativePoll(string loc, string prev, float locAgo, float loadedAgo)
    if (!_lwInitStats || _lwInitStats.Length != 16)
        _lwInitStats = new string[16]
        _lwInitStats[0] = "Chests Looted"
        _lwInitStats[1] = "Items Stolen"
        _lwInitStats[2] = "Pockets Picked"
        _lwInitStats[3] = "Locks Picked"
        _lwInitStats[4] = "People Killed"
        _lwInitStats[5] = "Animals Killed"
        _lwInitStats[6] = "Creatures Killed"
        _lwInitStats[7] = "Undead Killed"
        _lwInitStats[8] = "Daedra Killed"
        _lwInitStats[9] = "Quests Completed"
        _lwInitStats[10] = "Misc Objectives Completed"
        _lwInitStats[11] = "Dungeons Cleared"
        _lwInitStats[12] = "Locations Discovered"
        _lwInitStats[13] = "Murders"
        _lwInitStats[14] = "Assaults"
        _lwInitStats[15] = "Trespasses"
    endIf
    float toMeters = 1.0 / 71.0210
    Actor[] near = repository.LwInitPeopleNear(30.0)
    Actor[] followers = new Actor[3]
    int nf = 0
    int i = 0
    while (i < near.Length && nf < 3)
        Actor a = near[i]
        if (a && a != PlayerRef && !a.IsChild() && !a.IsDead() && repository.LwOutfitFollows(a))
            followers[nf] = a
            nf += 1
        endIf
        i += 1
    endWhile
    int handle = SKSE_HTTP.createDictionary()
    SKSE_HTTP.setString(handle, mConsts.KEY_REQUESTTYPE, "mantella_lw_initiative")
    string worldId = PlayerRef.GetDisplayName() + repository.worldID
    if (repository.LivingWorldWorldKey != "")
        worldId = repository.LivingWorldWorldKey
    endif
    SKSE_HTTP.setString(handle, "mantella_lw_init_world_id", worldId)
    SKSE_HTTP.setFloat(handle, "mantella_lw_init_game_days", GameDaysPassed.GetValue() + 1)
    SKSE_HTTP.setFloat(handle, "mantella_lw_init_real_time", Utility.GetCurrentRealTime())
    SKSE_HTTP.setString(handle, "mantella_lw_init_location", loc)
    SKSE_HTTP.setString(handle, "mantella_lw_init_location_prev", prev)
    SKSE_HTTP.setFloat(handle, "mantella_lw_init_location_ago", locAgo)
    SKSE_HTTP.setFloat(handle, "mantella_lw_init_loaded_ago", loadedAgo)
    bool inside = PlayerRef.IsInInterior()
    SKSE_HTTP.setBool(handle, "mantella_lw_init_interior", inside)
    int weatherClass = -1
    if (!inside)
        Weather sky = Weather.GetCurrentWeather()
        if (sky)
            weatherClass = sky.GetClassification()
        endIf
    endIf
    SKSE_HTTP.setInt(handle, "mantella_lw_init_weather", weatherClass)
    string[] flags = new string[7]
    int ns = 0
    if (PlayerRef.IsInCombat())
        flags[ns] = "in_combat"
        ns += 1
    endIf
    if (PlayerRef.IsSneaking())
        flags[ns] = "sneaking"
        ns += 1
    endIf
    if (PlayerRef.IsWeaponDrawn())
        flags[ns] = "weapon_drawn"
        ns += 1
    endIf
    if (PlayerRef.IsSwimming())
        flags[ns] = "swimming"
        ns += 1
    endIf
    if (PlayerRef.IsOnMount())
        flags[ns] = "mounted"
        ns += 1
    endIf
    if (Utility.IsInMenuMode())
        flags[ns] = "menu"
        ns += 1
    endIf
    if (repository.LwInitQuiet())
        flags[ns] = "quiet"
        ns += 1
    endIf
    if (ns > 0)
        SKSE_HTTP.setStringArray(handle, "mantella_lw_init_state", Utility.ResizeStringArray(flags, ns))
    endIf
    int[] stats = new int[16]
    i = 0
    while (i < 16)
        stats[i] = Game.QueryStat(_lwInitStats[i])
        i += 1
    endWhile
    SKSE_HTTP.setIntArray(handle, "mantella_lw_init_stats", stats)
    int[] companionHandles = new int[3]
    int[] followerForms = new int[3]
    i = 0
    while (i < nf)
        Actor f = followers[i]
        int hc = SKSE_HTTP.createDictionary()
        LivingWorldInitiativeIdentity(hc, f)
        SKSE_HTTP.setFloat(hc, "mantella_lw_init_dist", PlayerRef.GetDistance(f) * toMeters)
        SKSE_HTTP.setBool(hc, "mantella_lw_init_los", f.HasLOS(PlayerRef))
        SKSE_HTTP.setBool(hc, "mantella_lw_init_busy", f.IsInCombat() || f.IsInDialogueWithPlayer() || f.IsBleedingOut() || f.IsUnconscious() || !f.Is3DLoaded())
        companionHandles[i] = hc
        followerForms[i] = f.GetFormID()
        i += 1
    endWhile
    if (nf > 0)
        SKSE_HTTP.setNestedDictionariesArray(handle, "mantella_lw_init_companions", Utility.ResizeIntArray(companionHandles, nf))
    endIf
    int[] peopleHandles = new int[8]
    int np = 0
    int watchers = 0
    if (nf > 0)
        i = 0
        while (i < near.Length && np < 8)
            Actor p = near[i]
            if (p && p != PlayerRef && !p.IsChild() && followers.Find(p) < 0)
                float d = PlayerRef.GetDistance(p) * toMeters
                if (d <= 20.0)
                    int hp = SKSE_HTTP.createDictionary()
                    LivingWorldInitiativeIdentity(hp, p)
                    SKSE_HTTP.setFloat(hp, "mantella_lw_init_dist", d)
                    bool dead = p.IsDead()
                    SKSE_HTTP.setBool(hp, "mantella_lw_init_dead", dead)
                    if (!dead)
                        SKSE_HTTP.setBool(hp, "mantella_lw_init_hostile", p.IsHostileToActor(PlayerRef))
                        if (d <= 15.0)
                            int[] seenBy = new int[3]
                            int ns2 = 0
                            int j = 0
                            while (j < nf)
                                if (followers[j].HasLOS(p))
                                    seenBy[ns2] = followerForms[j]
                                    ns2 += 1
                                endIf
                                j += 1
                            endWhile
                            if (ns2 > 0)
                                SKSE_HTTP.setIntArray(hp, "mantella_lw_init_seen_by", Utility.ResizeIntArray(seenBy, ns2))
                            endIf
                            if (p.HasLOS(PlayerRef))
                                watchers += 1
                            endIf
                        endIf
                    endIf
                    peopleHandles[np] = hp
                    np += 1
                endIf
            endIf
            i += 1
        endWhile
    endIf
    if (np > 0)
        SKSE_HTTP.setNestedDictionariesArray(handle, "mantella_lw_init_people", Utility.ResizeIntArray(peopleHandles, np))
    endIf
    SKSE_HTTP.setInt(handle, "mantella_lw_init_watchers", watchers)
    SKSE_HTTP.sendLocalhostHttpRequest(handle, repository.HttpPort, mConsts.HTTP_ROUTE_MAIN)
endFunction

function LivingWorldInitiativeIdentity(int h, Actor a)
    SKSE_HTTP.setInt(h, mConsts.KEY_ACTOR_REFID, a.GetFormID())
    SKSE_HTTP.setInt(h, mConsts.KEY_ACTOR_BASEID, (a.GetActorBase() as Form).GetFormID())
    SKSE_HTTP.setString(h, mConsts.KEY_ACTOR_NAME, LivingWorldFog.RealName(a))
    AddLivingWorldPluginNames(h, a)
endFunction

; The server's answer to the poll: when it picked a companion, start the one-on-one talk (the server's brief makes
; them speak first) and, when they are a few metres off, walk them over. A moment that turned wrong meanwhile (a
; conversation started, a fight, a menu) just lets it go; the server drops it after a while.
function LivingWorldInitiativeReply(int handle)
    float wait = SKSE_HTTP.getFloat(handle, "mantella_lw_init_poll_after", 6.0)
    if (wait < 3.0)
        wait = 3.0
    endIf
    repository.LwInitNextPoll = Utility.GetCurrentRealTime() + wait
    string notice = SKSE_HTTP.getString(handle, "mantella_lw_init_notice", "")
    if (notice != "")
        Debug.Notification(notice)
    endIf
    if (!SKSE_HTTP.getBool(handle, "mantella_lw_init_speak", false))
        return
    endIf
    if (IsRunning() || PlayerRef.IsInCombat() || Utility.IsInMenuMode())
        return
    endIf
    Actor who = Game.GetForm(SKSE_HTTP.getInt(handle, "mantella_lw_init_speaker", 0)) as Actor
    if (!who || who.IsDead() || who.IsInCombat() || !who.Is3DLoaded() || who.IsChild())
        return
    endIf
    Actor[] actors = new Actor[2]
    actors[0] = PlayerRef
    actors[1] = who
    Start()
    StartConversation(actors)
    if (SKSE_HTTP.getBool(handle, "mantella_lw_init_approach", false))
        TriggerApproachMoveAction(who)
    endIf
endFunction

function LivingWorldCourierHello(int handle)
    if (!SKSE_HTTP.hasKey(handle, "mantella_lw_courier_on"))
        return
    endIf
    string worldId = PlayerRef.GetDisplayName() + repository.worldID
    if (repository.LivingWorldWorldKey != "")
        worldId = repository.LivingWorldWorldKey
    endif
    int eventHandle = ModEvent.Create("LivingWorld_CourierHello")
    if (eventHandle)
        ModEvent.PushString(eventHandle, worldId)
        ModEvent.PushInt(eventHandle, repository.HttpPort)
        ModEvent.Send(eventHandle)
    endIf
endFunction

; The server's answer to LWDiary asking for a diary's pages. Mod events carry no arrays, so the pages go
; joined with "<pg>" between them.
function LivingWorldDiaryPages(int handle)
    string[] pages = SKSE_HTTP.getStringArray(handle, "mantella_lw_diary_pages")
    string joined = ""
    int i = 0
    while (pages && i < pages.Length)
        if (i > 0)
            joined += "<pg>"
        endIf
        joined += pages[i]
        i += 1
    endWhile
    int eventHandle = ModEvent.Create("LivingWorld_DiaryPages")
    if (eventHandle)
        ModEvent.PushString(eventHandle, SKSE_HTTP.getString(handle, "mantella_lw_diary_title", "Diary"))
        ModEvent.PushString(eventHandle, joined)
        ModEvent.Send(eventHandle)
    endIf
endFunction

; LIVINGWORLD PATCH: guard careers. The duty in hand (task 0 = none: close it), passed to LWGuardDuty.esp, which
; shows it as the journal quest "Guard Duty" until the shift is over. Without that plugin nobody listens.
function LivingWorldGuardDuty(int handle)
    Form boss = None
    int bossId = SKSE_HTTP.getInt(handle, "mantella_lw_duty_hud_boss_id", 0)
    string bossPlugin = SKSE_HTTP.getString(handle, "mantella_lw_duty_hud_boss_plugin", "")
    if (bossId > 0 && bossPlugin != "")
        boss = Game.GetFormFromFile(bossId, bossPlugin)
    endIf
    int eventHandle = ModEvent.Create("LivingWorld_GuardDuty")
    if (eventHandle)
        ModEvent.PushInt(eventHandle, SKSE_HTTP.getInt(handle, "mantella_lw_duty_hud_task", 0))
        ModEvent.PushString(eventHandle, SKSE_HTTP.getString(handle, "mantella_lw_duty_hud_text", ""))
        ModEvent.PushFloat(eventHandle, SKSE_HTTP.getFloat(handle, "mantella_lw_duty_hud_end", 0.0))
        ModEvent.PushFloat(eventHandle, SKSE_HTTP.getFloat(handle, "mantella_lw_duty_hud_ready", -1.0))
        ModEvent.PushFloat(eventHandle, SKSE_HTTP.getFloat(handle, "mantella_lw_duty_hud_report_by", 0.0))
        ModEvent.PushBool(eventHandle, SKSE_HTTP.getBool(handle, "mantella_lw_duty_hud_seen", false))
        ModEvent.PushString(eventHandle, SKSE_HTTP.getString(handle, "mantella_lw_duty_hud_boss", ""))
        ModEvent.PushForm(eventHandle, boss)
        ModEvent.PushString(eventHandle, SKSE_HTTP.getString(handle, "mantella_lw_duty_hud_outcome", ""))
        ModEvent.PushInt(eventHandle, SKSE_HTTP.getInt(handle, "mantella_lw_duty_hud_last", 0))
        ModEvent.PushFloat(eventHandle, SKSE_HTTP.getFloat(handle, "mantella_lw_duty_hud_every", 180.0))
        ModEvent.Send(eventHandle)
    endIf
    ; the place of the duty (a bandit camp's map marker) for a compass marker; None takes it away
    Form target = None
    int targetId = SKSE_HTTP.getInt(handle, "mantella_lw_duty_hud_target_id", 0)
    string targetPlugin = SKSE_HTTP.getString(handle, "mantella_lw_duty_hud_target_plugin", "")
    if (targetId > 0 && targetPlugin != "")
        target = Game.GetFormFromFile(targetId, targetPlugin)
    endIf
    int targetHandle = ModEvent.Create("LivingWorld_GuardDutyTarget")
    if (targetHandle)
        ModEvent.PushInt(targetHandle, SKSE_HTTP.getInt(handle, "mantella_lw_duty_hud_task", 0))
        ModEvent.PushForm(targetHandle, target)
        ModEvent.Send(targetHandle)
    endIf
endFunction

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;            Access           ;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;



;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;            Utils            ;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

bool Function IsPlayerInConversation()
    int i = 0
    While i < Participants.GetSize()
        if (Participants.GetAt(i) == PlayerRef)
            return true
        endif
        i += 1
    EndWhile
    return false    
EndFunction

Function CauseReassignmentOfParticipantAlias()
    If (MantellaConversationParticipantsQuest.IsRunning())
        ;Debug.Notification("Stopping MantellaConversationParticipantsQuest")
        MantellaConversationParticipantsQuest.Stop()
    EndIf
    ;Debug.Notification("Starting MantellaConversationParticipantsQuest to asign QuestAlias")
    MantellaConversationParticipantsQuest.Start()
EndFunction

Function AddActors(Actor[] actorsToAdd)
    int i = 0
    Form[] actorsAdded = Utility.CreateFormArray(0)
    bool lwRiderJoined = false ; LIVINGWORLD PATCH: a mounted follower (cavalry rider) joined the conversation
    While i < actorsToAdd.Length
        Actor possibleNewActor = actorsToAdd[i]
        int pos = Participants.Find(possibleNewActor)
        if(pos < 0)
            Participants.AddForm(possibleNewActor)
            possibleNewActor.AddToFaction(MantellaConversationParticipantsFaction)
            if (possibleNewActor != PlayerRef && possibleNewActor.IsOnMount() && repository.LwOutfitFollows(possibleNewActor)) ; LIVINGWORLD PATCH: vanilla or Mantella follower
                lwRiderJoined = true
            endIf
            actorsAdded = Utility.ResizeFormArray(actorsAdded, actorsAdded.Length + 1)
            actorsAdded[actorsAdded.Length - 1] = possibleNewActor

            ; check if there are multiple actors with the same name
            int nameCount = 0
            int j = 0
            bool break = false
            if (possibleNewActor != PlayerRef) ; ignore the player having the same name as an actor
                While (j < Participants.GetSize()) && (break==false)
                    Actor currentActor = Participants.GetAt(j) as Actor
                    if (LivingWorldFog.RealName(currentActor) == LivingWorldFog.RealName(possibleNewActor)) ; LIVINGWORLD PATCH: fog
                        nameCount += 1
                        if (currentActor == possibleNewActor) ; stop counting when the exact actor is found (not just the same name)
                            break = true
                        endIf
                    endIf
                    j += 1
                EndWhile

                if (nameCount > 1)
                    ; set an ID to this non-uniquely-named actor in the form of a faction rank
                    ; these uniquely ID'd names can be called via the GetActorName() function
                    possibleNewActor.SetFactionRank(MantellaConversationParticipantsFaction, nameCount)
                endIf
            endIf
        endIf
        i += 1
    EndWhile
    If (actorsAdded.Length > 0)
        LwKeepFollowing(actorsAdded) ; LIVINGWORLD PATCH: before the aliases fill, so a follower never gets the stop package
        CauseReassignmentOfParticipantAlias()
        BuildNpcsInConversationArray()
        SendActorAddedEvents(actorsAdded)
    EndIf
    if (lwRiderJoined) ; LIVINGWORLD PATCH: nobody can talk from horseback (vanilla), and Mantella's follower package skips mounted actors,
        repository.LwCavalryOrder(2) ; so the cavalry riders dismount (WhiterunCavalryTraining.esp order 2); no-op without that plugin
    endIf
    
    ;PrintActorsInConversation()
EndFunction

Function RemoveActors(Actor[] actorsToRemove)
    PrintActorsArray("Actors to remove: ",actorsToRemove)
    Form[] actorsRemoved = Utility.CreateFormArray(0)
    int i = 0
    While (i < actorsToRemove.Length)
        Actor actorInQuestion = actorsToRemove[i]
        If (Participants.HasForm(actorInQuestion))
            actorsRemoved = Utility.ResizeFormArray(actorsRemoved, actorsRemoved.Length + 1)
            actorsRemoved[actorsRemoved.Length - 1] = actorInQuestion
            Participants.RemoveAddedForm(actorInQuestion)
            actorInQuestion.RemoveFromFaction(MantellaConversationParticipantsFaction)
            LwReleaseFollowing(actorInQuestion) ; LIVINGWORLD PATCH
            Debug.Notification(actorInQuestion.GetDisplayName()+" left the conversation.")
        EndIf
        i += 1
    EndWhile
    if (Participants.GetSize() < 2)
        EndConversation()
    ElseIf (actorsRemoved.Length > 0)
        CauseReassignmentOfParticipantAlias()
        BuildNpcsInConversationArray()
        SendActorRemovedEvents(actorsRemoved)
    endIf
    ;PrintActorsInConversation()
EndFunction

Function ClearParticipants()
    int i = 0
    While i < Participants.GetSize()
        (Participants.GetAt(i) as Actor).RemoveFromFaction(MantellaConversationParticipantsFaction)
        i += 1
    EndWhile
    Participants.Revert()
EndFunction

; LIVINGWORLD PATCH: followers keep following while they talk (2026-12-08, Adrianne with NFF).
; The participant aliases of MantellaConversationParticipantsQuest (priority 90) carry two packages:
; MantellaFollowerConversationParticipantPackage (follow the player) for actors in giafac_Following,
; CurrentFollowerFaction or with MantellaSuperFollower, and MantellaNonFollowerConversationParticipantPackage
; ("stop to talk") for everyone else not in giafac_AllowFollower. A framework follower (NFF and the like) that
; is a player teammate but in none of those got the stop package, which outranks the framework's own follow
; package: she stood still the moment the conversation started. The stop package is listed first on every alias,
; and it does not exclude giafac_Following, so a follower made by Mantella's own Follow action stopped too. giafac_AllowFollower is used by nothing else
; in Mantella, so a teammate is put in it for the length of the conversation (and only one who was not in it
; already is taken out again), and neither Mantella package applies to her: her own follow package keeps running.
Function LwKeepFollowing(Form[] added)
    Faction allow = repository.giafac_AllowFollower
    if (!allow)
        return
    endIf
    if (!_lwFollowKept)
        _lwFollowKept = Utility.CreateFormArray(0)
    endIf
    int i = 0
    While (i < added.Length)
        Actor a = added[i] as Actor
        if (a && a != PlayerRef && repository.LwOutfitFollows(a) && !a.IsInFaction(allow) && _lwFollowKept.Find(a) < 0) ; teammate, or Mantella's own Follow action
            a.AddToFaction(allow)
            _lwFollowKept = Utility.ResizeFormArray(_lwFollowKept, _lwFollowKept.Length + 1)
            _lwFollowKept[_lwFollowKept.Length - 1] = a
        endIf
        i += 1
    EndWhile
EndFunction

Function LwReleaseFollowing(Actor a)
    if (!_lwFollowKept || !a)
        return
    endIf
    int pos = _lwFollowKept.Find(a)
    if (pos >= 0)
        a.RemoveFromFaction(repository.giafac_AllowFollower)
        _lwFollowKept[pos] = None
        a.EvaluatePackage()
    endIf
EndFunction

Function LwReleaseAllFollowing()
    if (!_lwFollowKept)
        return
    endIf
    int i = 0
    While (i < _lwFollowKept.Length)
        Actor a = _lwFollowKept[i] as Actor
        if (a)
            a.RemoveFromFaction(repository.giafac_AllowFollower)
        endIf
        i += 1
    EndWhile
    _lwFollowKept = None
EndFunction

Form[] Function LwParticipantsSnapshot()
    int n = Participants.GetSize()
    Form[] out = Utility.CreateFormArray(n)
    int i = 0
    While (i < n)
        out[i] = Participants.GetAt(i)
        i += 1
    EndWhile
    return out
EndFunction

Function LwEvaluateAll(Form[] actors)
    int i = 0
    While (i < actors.Length)
        Actor a = actors[i] as Actor
        if (a && a != PlayerRef && !a.IsDead())
            a.EvaluatePackage()
        endIf
        i += 1
    EndWhile
EndFunction

bool Function ContainsActor(Actor[] arrayToCheck, Actor actorCheckFor)
    int i = 0
    While i < arrayToCheck.Length
        If (arrayToCheck[i] == actorCheckFor)
            return True
        EndIf
        i += 1
    EndWhile
    return False
EndFunction

Function PrintActorsArray(string prefix, Actor[] actors)
    int i = 0
    string actor_message = ""
    While i < actors.Length
        actor_message += GetActorName(actors[i]) + ", "
        i += 1
    EndWhile
    ;Debug.Notification(prefix + actor_message)
EndFunction

Function PrintActorsInConversation()
    int i = 0
    string actor_message = ""
    While i < Participants.GetSize()
        actor_message += GetActorName(Participants.GetAt(i) as Actor) + ", "
        i += 1
    EndWhile
    Debug.Notification(actor_message)
EndFunction

int Function CountActorsInConversation()
    return Participants.GetSize()
EndFunction

Actor Function GetActorInConversationByIndex(int indexOfActor) 
    If (indexOfActor >= 0 && indexOfActor < Participants.getSize())
        return Participants.GetAt(indexOfActor) as Actor
    EndIf
    return none
EndFunction

Function AddCurrentActorsAndContext(int handleToAddTo, bool isConversationStart = false)
    ;Add Actors
    SKSE_HTTP.setNestedDictionariesArray(handleToAddTo, mConsts.KEY_ACTORS, _actorHandles)
    ;add context
    SKSE_HTTP.setNestedDictionary(handleToAddTo, mConsts.KEY_CONTEXT, _contextHandle)
EndFunction

int[] function BuildNpcsInConversationArray()
    _actorHandles =  Utility.CreateIntArray(Participants.GetSize())
    int i = 0
    While i < Participants.GetSize()
        _actorHandles[i] = buildActorSetting(Participants.GetAt(i) as Actor)
        i += 1
    EndWhile
    _actorsUpdated = true
endFunction

int[] function UpdateNpcsInConversationArray()
    ; Update NPC details where variables are dynamic
    int i = 0
    While i < Participants.GetSize()
        Actor actorToBuild = Participants.GetAt(i) as Actor
        SKSE_HTTP.setBool(_actorHandles[i], mConsts.KEY_ACTOR_ISINCOMBAT, actorToBuild.IsInCombat())
        i += 1
    EndWhile
endFunction

; LIVINGWORLD PATCH: the plugin file each form ID comes from, so the server can tell NPCs apart
; without depending on load order. Light plugins (FE) and runtime forms (FF) are left to the server.
string function LivingWorldPluginName(int formId)
    int modIndex = Math.RightShift(formId, 24)
    if (modIndex < 0 || modIndex >= 254)
        return ""
    endif
    return Game.GetModName(modIndex)
endFunction

function AddLivingWorldPluginNames(int handle, Actor actorToBuild)
    string basePlugin = LivingWorldPluginName((actorToBuild.getactorbase() as form).getformid())
    if (basePlugin != "")
        SKSE_HTTP.setString(handle, "mantella_actor_base_plugin", basePlugin)
    endif
    string refPlugin = LivingWorldPluginName((actorToBuild as form).getformid())
    if (refPlugin != "")
        SKSE_HTTP.setString(handle, "mantella_actor_ref_plugin", refPlugin)
    endif
endFunction

; LIVINGWORLD PATCH: guard careers. Whether this NPC is a guard, which hold's crime faction they keep, and
; the player's bounty there: three cheap native calls, once per participant when the conversation builds
; its actor list. The server decides from these who belongs to which hold's guard (livingworld/guard).
function AddLivingWorldGuardInfo(int handle, Actor actorToBuild)
    if (actorToBuild == PlayerRef)
        return
    endif
    SKSE_HTTP.setBool(handle, "mantella_lw_is_guard", actorToBuild.IsGuard())
    SKSE_HTTP.setBool(handle, "mantella_lw_follower", repository.LwOutfitFollows(actorToBuild)) ; LIVINGWORLD PATCH: memory integrity (companions hear from the start, follow orders are state)
    Faction crime = actorToBuild.GetCrimeFaction()
    if (crime)
        int fid = crime.GetFormID()
        SKSE_HTTP.setInt(handle, "mantella_lw_crime_faction", fid)
        string plugin = LivingWorldPluginName(fid)
        if (plugin != "")
            SKSE_HTTP.setString(handle, "mantella_lw_crime_plugin", plugin)
        endif
        SKSE_HTTP.setInt(handle, "mantella_lw_player_bounty", crime.GetCrimeGold())
    endif
endFunction

; LIVINGWORLD PATCH: the save-load info the server needs to roll memories back to this save
function AddLivingWorldLoadInfo(int handle)
    SKSE_HTTP.setString(handle, "mantella_lw_world_key", repository.LivingWorldWorldKey) ; always sent, "" until the server names the world
    if (repository.LivingWorldLoadNonce != 0)
        SKSE_HTTP.setInt(handle, "mantella_lw_timeline_id", repository.LivingWorldTimelineId)
        SKSE_HTTP.setInt(handle, "mantella_lw_load_nonce", repository.LivingWorldLoadNonce)
        SKSE_HTTP.setFloat(handle, "mantella_lw_loaded_game_days", repository.LivingWorldLoadedGameDays)
    endif
    if (repository.LivingWorldResumeStarting) ; the restart of the conversation the loaded save was in
        if (repository.LivingWorldResumeConv > 0)
            SKSE_HTTP.setInt(handle, "mantella_lw_resume_conv", repository.LivingWorldResumeConv)
        endif
        repository.LivingWorldResumeStarting = false
        repository.LivingWorldResumeConv = 0
    endif
endFunction

int function buildActorSetting(Actor actorToBuild)  
    int handle = SKSE_HTTP.createDictionary()
    SKSE_HTTP.setInt(handle, mConsts.KEY_ACTOR_BASEID, (actorToBuild.getactorbase() as form).getformid())
    SKSE_HTTP.setInt(handle, mConsts.KEY_ACTOR_REFID, (actorToBuild as form).getformid())
    AddLivingWorldPluginNames(handle, actorToBuild) ; LIVINGWORLD PATCH
    AddLivingWorldGuardInfo(handle, actorToBuild) ; LIVINGWORLD PATCH: guard careers
    if (actorToBuild == PlayerRef) ; LIVINGWORLD PATCH: fog, what a stranger sees (the player) or what the player sees while unknown
        SKSE_HTTP.setString(handle, "mantella_lw_fog_label", LivingWorldFog.Describe(actorToBuild))
    else
        SKSE_HTTP.setString(handle, "mantella_lw_fog_label", LivingWorldFog.StrangerLabel(actorToBuild))
    endif
    SKSE_HTTP.setString(handle, mConsts.KEY_ACTOR_NAME, GetActorName(actorToBuild))
    bool isPlayerCharacter = actorToBuild == PlayerRef
    SKSE_HTTP.setBool(handle, mConsts.KEY_ACTOR_ISPLAYER, isPlayerCharacter)
    SKSE_HTTP.setInt(handle, mConsts.KEY_ACTOR_GENDER, actorToBuild.getleveledactorbase().getsex())
    SKSE_HTTP.setString(handle, mConsts.KEY_ACTOR_RACE, actorToBuild.getrace())
    SKSE_HTTP.setInt(handle, mConsts.KEY_ACTOR_RELATIONSHIPRANK, actorToBuild.getrelationshiprank(PlayerRef))
    SKSE_HTTP.setString(handle, mConsts.KEY_ACTOR_VOICETYPE, actorToBuild.GetVoiceType())
    SKSE_HTTP.setBool(handle, mConsts.KEY_ACTOR_ISINCOMBAT, actorToBuild.IsInCombat())
    SKSE_HTTP.setBool(handle, mConsts.KEY_ACTOR_ISENEMY, actorToBuild.getcombattarget() == PlayerRef)
    EquipmentDescriber.AddEquipmentDescription(handle, actorToBuild, isPlayerCharacter, repository)
    int customActorValuesHandle = SKSE_HTTP.createDictionary()
    If (isPlayerCharacter)
        AddCustomPCValues(customActorValuesHandle, actorToBuild)
    Else ; LIVINGWORLD PATCH: party command, who may speak for the player (a follower, never a child)
        SKSE_HTTP.setBool(customActorValuesHandle, "mantella_lw_follower", repository.LwOutfitFollows(actorToBuild) && !actorToBuild.IsChild())
    EndIf
    SKSE_HTTP.setNestedDictionary(handle, mConsts.KEY_ACTOR_CUSTOMVALUES, customActorValuesHandle)
    return handle
endFunction

Function AddCustomPCValues(int customActorValuesHandle, Actor actorToBuildCustomValuesFor)
    if(!repository.IsVR())
        string description = repository.playerCharacterDescription1
        If (repository.playerCharacterUsePlayerDescription2)
            description = repository.playerCharacterDescription2
        EndIf
        SKSE_HTTP.setString(customActorValuesHandle, mConsts.KEY_ACTOR_PC_DESCRIPTION, description)
        SKSE_HTTP.setBool(customActorValuesHandle, mConsts.KEY_ACTOR_PC_VOICEPLAYERINPUT, repository.playerCharacterVoicePlayerInput)
        If (repository.playerCharacterVoicePlayerInput)
            SKSE_HTTP.setString(customActorValuesHandle, mConsts.KEY_ACTOR_PC_VOICEMODEL, repository.playerCharacterVoiceModel)
        EndIf
    endIf
EndFunction

int function BuildContext(bool isConversationStart = false)
    _contextHandle = SKSE_HTTP.createDictionary()
    if (isConversationStart)
        _location = (PlayerRef.GetCurrentLocation() as Form).getName()
        if _location == ""
            _location = "Skyrim"
        endIf
        SKSE_HTTP.setString(_contextHandle, mConsts.KEY_CONTEXT_LOCATION, _location)
    endIf

    if (isConversationStart || repository.playerTrackingOnWeatherChange)
        AddCurrentWeather(_contextHandle)
    endIf

    if (isConversationStart || repository.playerTrackingOnTimeChange)
        _initialTime = GetCurrentHourOfDay()
    endIf
    SKSE_HTTP.setInt(_contextHandle, mConsts.KEY_CONTEXT_TIME, _initialTime)
    SKSE_HTTP.setFloat(_contextHandle, mConsts.KEY_CONTEXT_GAMEDAYS, GameDaysPassed.GetValue() + 1) ; +1 because days start at 0

    string[] past_events = deepcopy(_ingameEvents)
    SKSE_HTTP.setStringArray(_contextHandle, mConsts.KEY_CONTEXT_INGAMEEVENTS, past_events)
    ClearIngameEvent()
    ; LIVINGWORLD PATCH: perception records (grabs, eating, drinking) queued since the last request
    SKSE_HTTP.setStringArray(_contextHandle, "mantella_lw_events", repository.LivingWorldTakeEvents())
    ; LIVINGWORLD PATCH: the game's real-time clock, so the server can line up the timing records with its own
    SKSE_HTTP.setFloat(_contextHandle, "mantella_lw_rt", Utility.GetCurrentRealTime())
    ; LIVINGWORLD PATCH: what each nearby person wears in the body slot (clothing awareness)
    SKSE_HTTP.setStringArray(_contextHandle, "mantella_lw_attire", repository.LivingWorldAttireSnapshot())
    ; LIVINGWORLD PATCH: intimate scenes (OStim) running near the player, so the NPCs know what is going on
    SKSE_HTTP.setStringArray(_contextHandle, "mantella_lw_scene", repository.LwSceneSnapshot())
    if (isConversationStart) ; LIVINGWORLD PATCH: guard careers, the holds the player is thane of (once per conversation)
        SKSE_HTTP.setStringArray(_contextHandle, "mantella_lw_thane_of", repository.LivingWorldThaneOf())
    endIf

    ; Add nearby actors context for action targeting
    int[] nearbyActorHandles = BuildNearbyActorsContext()
    if nearbyActorHandles && nearbyActorHandles.Length > 0
        SKSE_HTTP.setNestedDictionariesArray(_contextHandle, mConsts.KEY_CONTEXT_NEARBYACTORS, nearbyActorHandles)
    endIf
endFunction

int[] function BuildNearbyActorsContext()
    ; Scan for nearby actors (excludes Mantella conversation participants)
    Actor[] nearbyActors = Listener.ScanNearbyActors()
    _cachedNearbyActors = nearbyActors

    if !nearbyActors || nearbyActors.Length == 0
        return Utility.CreateIntArray(0)
    endIf

    int totalEntries = nearbyActors.Length
    int[] nearbyActorHandles = Utility.CreateIntArray(totalEntries)
    int handleIndex = 0
    float toMeters = 1.0 / 71.0210
    int i = 0
    While i < totalEntries
        Actor nearbyActor = nearbyActors[i]
        if nearbyActor != None
            int actorHandle = SKSE_HTTP.createDictionary()
            SKSE_HTTP.setString(actorHandle, "name", LivingWorldFog.RealName(nearbyActor)) ; LIVINGWORLD PATCH: fog
            float distanceInMeters = PlayerRef.GetDistance(nearbyActor) * toMeters
            SKSE_HTTP.setFloat(actorHandle, "distance", distanceInMeters)
            ; LIVINGWORLD PATCH: senses. Can they see the player (walls, doors, floors block it), which way they face,
            ; are they asleep: who can see or overhear the conversation (MantellaExtension perception/senses.py)
            SKSE_HTTP.setBool(actorHandle, "los", nearbyActor.HasLOS(PlayerRef))
            SKSE_HTTP.setFloat(actorHandle, "angle", Math.abs(nearbyActor.GetHeadingAngle(PlayerRef)))
            SKSE_HTTP.setBool(actorHandle, "asleep", nearbyActor.GetSleepState() == 3)
            SKSE_HTTP.setBool(actorHandle, "follower", repository.LwOutfitFollows(nearbyActor) && !nearbyActor.IsChild()) ; LIVINGWORLD PATCH: party command, followers nearby
            nearbyActorHandles[handleIndex] = actorHandle
            handleIndex += 1
        endIf
        i += 1
    EndWhile

    if handleIndex == 0
        return Utility.CreateIntArray(0)
    endIf

    if handleIndex != totalEntries
        nearbyActorHandles = Utility.ResizeIntArray(nearbyActorHandles, handleIndex)
    endIf

    return nearbyActorHandles
endFunction

int function AddCurrentWeather(int contextHandle)
    If (!PlayerRef.IsInInterior())
        int handle = SKSE_HTTP.createDictionary()
        Weather currentWeather = Weather.GetCurrentWeather()
        SKSE_HTTP.setString(handle, mConsts.KEY_CONTEXT_WEATHER_ID, currentWeather.GetFormID())
        SKSE_HTTP.setInt(handle, mConsts.KEY_CONTEXT_WEATHER_CLASSIFICATION, currentWeather.GetClassification())
        SKSE_HTTP.setNestedDictionary(contextHandle, mConsts.KEY_CONTEXT_WEATHER, handle)
    EndIf
endFunction

int function GetCurrentHourOfDay()
	float Time = GameDaysPassed.GetValue()
	Time -= Math.Floor(Time) ; Remove "previous in-game days passed" bit
	Time *= 24 ; Convert from fraction of a day to number of hours
	int Hour = Math.Floor(Time) ; Get whole hour
	return Hour
endFunction

string[] function deepcopy(string[] array_to_copy)
    string[] result = Utility.CreateStringArray(array_to_copy.Length)
    int i = 0
    While i < array_to_copy.Length
        result[i] = array_to_copy[i]
        i += 1
    EndWhile
    return result
endFunction

Function ShowRepeatingMessage(string messageToShow)
    _repeatingMessage = messageToShow
    if repository.showReminderMessages
        _repeatingTimed = false ; LIVINGWORLD PATCH: shown once, as before
        Debug.Notification(_repeatingMessage)
    else
        _repeatingTimed = true ; LIVINGWORLD PATCH: shown now and every 10 s, as before
        _repeatingDue = 0.0 ; LIVINGWORLD PATCH
        RegisterForSingleUpdate(0)
    endIf
EndFunction

Function ClearRepeatingMessage()
    _repeatingMessage = ""
EndFunction

function TriggerApproachMoveAction(Actor approachingActor)
    if !approachingActor
        return
    endIf

    int argumentsHandle = SKSE_HTTP.createDictionary()
    string[] sources = Utility.CreateStringArray(1)
    sources[0] = LivingWorldFog.RealName(approachingActor) ; LIVINGWORLD PATCH: fog
    SKSE_HTTP.setStringArray(argumentsHandle, mConsts.ACTION_ARG_SOURCE, sources)
    SKSE_HTTP.setString(argumentsHandle, mConsts.ACTION_ARG_TARGET, PlayerRef.GetDisplayName())

    string eventName = EventInterface.EVENT_ADVANCED_ACTIONS_PREFIX + mConsts.ACTION_NPC_MOVETO
    int eventHandle = ModEvent.Create(eventName)
    if eventHandle
        ModEvent.PushForm(eventHandle, approachingActor)
        ModEvent.PushForm(eventHandle, Self as Quest)
        ModEvent.PushInt(eventHandle, argumentsHandle)
        ModEvent.Send(eventHandle)
    endIf
endFunction