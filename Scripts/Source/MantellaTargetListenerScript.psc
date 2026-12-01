Scriptname MantellaTargetListenerScript extends ReferenceAlias
;new property added after Mantella 0.9.2

Actor Property PlayerRef Auto
MantellaRepository property repository auto
MantellaConversation Property conversation auto
Form[] Property NPCTargets Auto

event OnInit()
    conversation = Quest.GetQuest("MantellaConversation") as MantellaConversation
    NPCTargets = Utility.CreateFormArray(0)
endEvent

Function AddIngameEventToConversation(string eventText)
    If (conversation.IsRunning())
        conversation.AddIngameEvent(eventText)
    EndIf
EndFunction

string Function getPlayerName(bool isStartOfSentence = True)
    if (repository.playerTrackingUsePCName)
        return PlayerRef.GetDisplayName()
    Elseif (isStartOfSentence)
        return "The player"
    Else
        return "the player"
    endif
EndFunction

;All the event listeners below have 'if' clauses added after Mantella 0.9.2 (except ondying)
Event OnItemAdded(Form akBaseItem, int aiItemCount, ObjectReference akItemReference, ObjectReference akSourceContainer)
    if repository.targetTrackingItemAdded 
        String selfName = self.GetActorReference().getdisplayname()
        string itemName = akBaseItem.GetName()
        string itemCount = ""
        if itemName == "gold" ; only count the number of items if it is gold
            itemCount = aiItemCount+" "
        endIf
        string sourceName = ""
        if akSourceContainer != None
            sourceName = " from " + akSourceContainer.GetDisplayName()
        endif
        string itemPickedUpMessage = selfName + " picked up/took " + itemCount + itemName + sourceName         
        if (itemName != "Iron Arrow") && (itemName != "") && sourceName != PlayerRef.GetDisplayName() ;Papyrus hallucinates iron arrows
            ;Debug.Notification(itemPickedUpMessage)
            AddIngameEventToConversation(itemPickedUpMessage)
        endIf
    endif
EndEvent


Event OnItemRemoved(Form akBaseItem, int aiItemCount, ObjectReference akItemReference, ObjectReference akDestContainer)
    if repository.targetTrackingItemRemoved  
        String selfName = self.GetActorReference().getdisplayname()
        string itemName = akBaseItem.GetName()
        string itemCount = ""
        if itemName == "gold" ; only count the number of items if it is gold
            itemCount = aiItemCount+" "
        endIf
        string destName = ""
        if akDestContainer != None
            destName = " in/on/to " + akDestContainer.GetDisplayName()
        endif
        string itemDroppedMessage = selfName + " dropped/gave " + itemCount + itemName + destName 
        if  (itemName != "Iron Arrow") && (itemName != "") && destName != PlayerRef.GetDisplayName() ; Papyrus hallucinates iron arrows
            ;Debug.Notification(itemDroppedMessage)
            AddIngameEventToConversation(itemDroppedMessage)
        endIf
    endif
endEvent


Event OnSpellCast(Form akSpell)
    if repository.targetTrackingOnSpellCast 
        String selfName = self.GetActorReference().getdisplayname()
        string spellCast = (akSpell as form).getname()
        if spellCast && spellCast != "Mantella Placeholder Spell"
            ;Debug.Notification(selfName+" cast the spell "+ spellCast)
            AddIngameEventToConversation(selfName+" cast the spell " + spellCast )
        endIf
    endif
endEvent


String lastHitSource = ""
String lastAggressor = ""
Int timesHitSameAggressorSource = 0
Event OnHit(ObjectReference akAggressor, Form akSource, Projectile akProjectile, bool abPowerAttack, bool abSneakAttack, bool abBashAttack, bool abHitBlocked)
    if (akAggressor == PlayerRef && repository.LwSceneWithPlayer(self.GetActorReference())) ; LIVINGWORLD PATCH: intimate scene
        repository.LwRecordHit(self.GetActorReference(), akSource, "conversation") ; counted into the scene as a slap
        string sceneLine = repository.LwSceneHitLine(self.GetActorReference())
        if (sceneLine != "")
            AddIngameEventToConversation(sceneLine)
        endIf
        return
    endIf
    bool lwQuiet = false
    if (akAggressor == PlayerRef && !abHitBlocked) ; LIVINGWORLD PATCH: reputation, the player hit this NPC
        string sourceName = ""
        if (akSource)
            sourceName = akSource.GetName()
        endIf
        if (sourceName != "Mantella" && sourceName != "Mantella Remove NPC" && sourceName != "Mantella End Conversation")
            lwQuiet = LwHitIntent(akSource, akProjectile, abPowerAttack, abSneakAttack, abBashAttack)
        endIf
    endIf
    if repository.targetTrackingOnHit && !lwQuiet ; LIVINGWORLD PATCH: a follower bumped without harm is not news
        String aggressor
        if akAggressor == PlayerRef
            aggressor = getPlayerName()
        else
            aggressor = akAggressor.getdisplayname()
        endif
        string hitSource = akSource.getname()
        String selfName = self.GetActorReference().getdisplayname()

        ; avoid writing events too often (continuous spells record very frequently)
        ; if the actor and weapon hasn't changed, only record the event every 5 hits
        if (((hitSource != lastHitSource) && (aggressor != lastAggressor)) || (timesHitSameAggressorSource > 5)) && ((hitSource != "Mantella") && (hitSource != "Mantella Remove NPC") && (hitSource != "Mantella End Conversation"))
            lastHitSource = hitSource
            lastAggressor = aggressor
            timesHitSameAggressorSource = 0

            if (hitSource == "None") || (hitSource == "")
                ;Debug.MessageBox(aggressor + " punched "+selfName+".")
                AddIngameEventToConversation(aggressor + " punched "+selfName)
            elseif hitSource == "Mantella"
                ; Do not save event if Mantella itself is cast
            else
                ;Debug.MessageBox(aggressor + " hit "+selfName+" with a(n) " + hitSource)
                Spell castSpell = akSource as Spell ; LIVINGWORLD PATCH: a harmless spell is not a hit
                if (castSpell && !castSpell.IsHostile())
                    AddIngameEventToConversation(aggressor + " cast " + hitSource + " on " + selfName)
                else
                    AddIngameEventToConversation(aggressor + " hit "+selfName+" with " + hitSource)
                endIf
            endIf
        else
            timesHitSameAggressorSource += 1
        endIf
    endif
EndEvent


Event OnCombatStateChanged(Actor akTarget, int aeCombatState)
    if repository.targetTrackingOnCombatStateChanged
        Actor actorRef = self.GetActorReference()
        String selfName = actorRef.getdisplayname()
        String targetName

        if akTarget != None
            if akTarget == PlayerRef
                targetName = getPlayerName(False)
            else
                targetName = akTarget.getdisplayname()
            endif
        endif

        if (aeCombatState == 0)
            ; the NPC has exited combat - check if any of its targets were killed by the group
            int i = 0
            while i < NPCTargets.Length
                Actor target = NPCTargets[i] as Actor
                bool targetKilled = target.IsDead()
                Actor targetKiller = target.GetKiller()

                if targetKilled && targetKiller != None && (targetKiller == PlayerRef || targetKiller == actorRef)
                    AddIngameEventToConversation(target.getdisplayname() + " was killed by the group")
                endif
                i += 1
            endWhile

            ; remove all remaining NPC targets
            NPCTargets = Utility.CreateFormArray(0)
            AddIngameEventToConversation(selfName+" is no longer in combat")
        else
            ; the NPC has entered combat

            ; track the target, so that we can check if it was killed by the group when the NPC exits combat
            if NPCTargets.Find(akTarget) < 0
                NPCTargets = Utility.ResizeFormArray(NPCTargets, NPCTargets.Length + 1)
                NPCTargets[NPCTargets.Length - 1] = akTarget
            endif

            if (aeCombatState == 1)
                AddIngameEventToConversation(selfName+" has entered combat with "+targetName)
            elseif (aeCombatState == 2)
                AddIngameEventToConversation(selfName+" is searching for "+targetName)
            endIf
        endif
    endif
endEvent


Event OnObjectEquipped(Form akBaseObject, ObjectReference akReference)
    if repository.targetTrackingOnObjectEquipped
        String selfName = self.GetActorReference().getdisplayname()
        string itemEquipped = akBaseObject.getname()
        ;Debug.MessageBox(selfName+" equipped " + itemEquipped)
        if itemEquipped != "Mantella Placeholder Spell"
            AddIngameEventToConversation(selfName+" equipped " + itemEquipped )
        endif
    endif
endEvent


Event OnObjectUnequipped(Form akBaseObject, ObjectReference akReference)
    if repository.targetTrackingOnObjectUnequipped
        String selfName = self.GetActorReference().getdisplayname()
        string itemUnequipped = akBaseObject.getname()
        ;Debug.MessageBox(selfName+" unequipped " + itemUnequipped)
        if itemUnequipped != "Mantella Placeholder Spell"
            AddIngameEventToConversation(selfName+" unequipped " + itemUnequipped )
        endif
    endif
endEvent


Event OnSit(ObjectReference akFurniture)
    if repository.targetTrackingOnSit
        String selfName = self.GetActorReference().getdisplayname()
        ;Debug.MessageBox(selfName+" sat down.")
        String furnitureName = akFurniture.getbaseobject().getname()
        ; only save event if actor is sitting / resting on furniture (and not just, for example, leaning on a bar table)
        if furnitureName != ""
            AddIngameEventToConversation(selfName+" rested on / used a(n) "+furnitureName)
        endIf
    endif
endEvent


Event OnGetUp(ObjectReference akFurniture)
    if  repository.targetTrackingOnGetUp
        String selfName = self.GetActorReference().getdisplayname()
        ;Debug.MessageBox(selfName+" stood up.")
        String furnitureName = akFurniture.getbaseobject().getname()
        ; only save event if actor is sitting / resting on furniture (and not just, for example, leaning on a bar table)
        if furnitureName != ""
            AddIngameEventToConversation(selfName+" stood up from a(n) "+furnitureName)
        endIf
    endif
EndEvent


Event OnDying(Actor akKiller)
    Debug.Notification(self.GetActorReference().getdisplayname() + " has died")
    String selfName = self.GetActorReference().getdisplayname()
    String killerName = ""

    if akKiller == None
        AddIngameEventToConversation(selfName + " died")
    else
        killerName = akKiller.getdisplayname()
        AddIngameEventToConversation(selfName + " was killed by " + killerName)
    EndIf

    If (conversation.IsRunning())
        Actor[] actors = new Actor[1]
        actors[0] = self.GetActorReference()
        conversation.RemoveActorsFromConversation(actors)
    EndIf
EndEvent


;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
; LIVINGWORLD PATCH: contact intent (livingworld/perception/contact.py in MantellaExtension).          ;
; A hit from the player is only a game event: in VR a follower walking into the player's hand fires   ;
; one too. This copies what the game can tell about intent (health before and after, weapon out,      ;
; source, power/sneak/bash, follower, whether they turn on the player) and the server decides.        ;
; One hit at a time per person: hits that land while one is being looked at only add to the streak,   ;
; so a scuffle never stacks up waiting scripts. Returns true when it was a harmless follower bump.     ;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
float _lwHp = -1.0
float _lwHpAt = -100.0
bool _lwHitBusy = false
bool _lwLastQuiet = false
int _lwStreak = 0
float _lwStreakAt = -100.0

bool function LwHitIntent(Form akSource, Projectile akProjectile, bool power, bool sneak, bool bash)
    Actor victim = self.GetActorReference()
    if (!victim)
        return false
    endIf
    float now = Utility.GetCurrentRealTime()
    if (now - _lwStreakAt > 10.0)
        _lwStreak = 0
    endIf
    _lwStreak += 1
    _lwStreakAt = now
    if (_lwHitBusy)
        return _lwLastQuiet
    endIf
    float hpNow = victim.GetActorValuePercentage("Health")
    float hp0 = -1.0
    if (_lwHp >= 0.0 && (now - _lwHpAt < 30.0 || _lwHp >= 0.999))
        hp0 = _lwHp
    elseIf (hpNow >= 0.999)
        hp0 = 1.0   ; still at full health after the hit: it did no damage
    endIf
    bool pre = victim.IsInCombat() && victim.GetCombatTarget() == PlayerRef
    if (pre)
        return false   ; fighting someone already fighting the player is not news (as before)
    endIf
    _lwHitBusy = true
    bool team = repository.LwOutfitFollows(victim)
    string src = "weapon"
    if (akProjectile)
        src = "projectile"
    elseIf (akSource as Spell)
        src = "spell"
    elseIf (!akSource || akSource.GetName() == "" || akSource.GetName() == "Unarmed")
        src = "unarmed"
    endIf
    bool drawn = PlayerRef.IsWeaponDrawn()
    Utility.Wait(1.0)   ; long enough to see whether they turn on the player
    float hp1 = victim.GetActorValuePercentage("Health")
    string vc = "none"
    if (victim.IsInCombat())
        vc = "other"
        if (victim.GetCombatTarget() == PlayerRef)
            vc = "player"
        endIf
    endIf
    _lwHp = hp1
    _lwHpAt = Utility.GetCurrentRealTime()
    bool hurt = hp0 >= 0.0 && hp0 - hpNow >= 0.05
    bool strong = hurt || vc == "player" || power || sneak || bash
    string extra = "|hp1=" + hpNow + "|drawn=" + (drawn as int) + "|src=" + src + "|pa=" + (power as int) + "|sn=" + (sneak as int) + "|ba=" + (bash as int) + "|team=" + (team as int) + "|vc=" + vc + "|pre=" + (pre as int) + "|streak=" + _lwStreak
    if (hp0 >= 0.0)
        extra = "|hp0=" + hp0 + extra
    endIf
    repository.LwRecordHitWith(victim, akSource, "conversation", extra, strong)
    _lwLastQuiet = team && !strong && !pre
    _lwHitBusy = false
    return _lwLastQuiet
endFunction

