Scriptname LWRW_Quest extends Quest
{Plains Wardens, Riften detachment (Living World): keeps the undercover Wardens at the posts and hours the server set.
The server sends the list at each conversation start (mod event LivingWorld_WardensShifts from MantellaConversation);
this script keeps it in the save and keeps time itself between conversations, one check per game hour.
Nothing here decides who stands where: that is livingworld/wardens on the server.}

Actor[] property Wardens auto                  ; the 12 Warden actors, in the order of wardens/data/detachments.json
ObjectReference[] property PostMarkers auto    ; one per post, in the order of the posts in detachments.json
ObjectReference property OffDutyMarker auto    ; where an off-duty Warden passes the time
ObjectReference property HoldingMarker auto    ; in LWRW_HoldingCell: where the Wardens wait until first posted
Faction property CovertFaction auto            ; LWRW_CovertFaction: no reactions, only "is this a Warden?"
bool property Debugging = false auto

; per Warden: post index (-1 = not posted), shift hours
int[] _post
int[] _start
int[] _end
bool[] _onDuty
bool _ready = false

Event OnInit()
    Setup()
EndEvent

; called by the player alias on every game load (mod events are not kept across loads)
function Setup()
    if (!_post || _post.Length != Wardens.Length)
        _post = Utility.CreateIntArray(Wardens.Length, -1)
        _start = Utility.CreateIntArray(Wardens.Length, 0)
        _end = Utility.CreateIntArray(Wardens.Length, 0)
        _onDuty = Utility.CreateBoolArray(Wardens.Length, false)
    endIf
    RegisterForModEvent("LivingWorld_WardensShifts", "OnWardensShifts")
    _ready = true
    RegisterForSingleUpdateGameTime(1.0)
endFunction

bool function IsWarden(Actor who)
    return who && who.IsInFaction(CovertFaction)
endFunction

int function PostIndex(string postKey, string[] postKeys)
    int i = 0
    while (i < postKeys.Length)
        if (postKeys[i] == postKey)
            return i
        endIf
        i += 1
    endWhile
    return -1
endFunction

bool function CoversHour(int startH, int endH, float hour)
    if (startH == endH)
        return false
    elseIf (startH < endH)
        return hour >= startH && hour < endH
    endIf
    return hour >= startH || hour < endH
endFunction

float function HourNow()
    float days = Utility.GetCurrentGameTime()
    return (days - Math.Floor(days)) * 24.0
endFunction

; rows: "<plugin>|<ref id>|<post>|<start>|<end>" joined with ";", one per Warden in property order
Event OnWardensShifts(string joined, string postList)
    if (!_ready)
        Setup()
    endIf
    string[] rows = SplitText(joined, ";")
    string[] postKeys = SplitText(postList, ";")
    int i = 0
    while (i < Wardens.Length && i < rows.Length)
        string[] parts = SplitText(rows[i], "|")
        if (parts.Length >= 5)
            int post = PostIndex(parts[2], postKeys)
            Apply(i, post, parts[3] as int, parts[4] as int)
        endIf
        i += 1
    endWhile
    if (Debugging)
        Debug.Trace("[LWRiftenWatch] shifts applied: " + rows.Length + " rows")
    endIf
EndEvent

function Apply(int i, int post, int startH, int endH)
    Actor w = Wardens[i]
    if (!w)
        return
    endIf
    _post[i] = post
    _start[i] = startH
    _end[i] = endH
    if (post < 0 || post >= PostMarkers.Length || !PostMarkers[post])
        if (!w.IsDisabled())
            w.Disable()
        endIf
        return
    endIf
    if (w.IsDisabled())
        w.Enable()
        if (HoldingMarker && w.GetDistance(HoldingMarker) < 2048.0)
            w.MoveTo(PostMarkers[post])     ; first posting: leave the holding cell for the post
        endIf
    endIf
    SetDuty(i, CoversHour(startH, endH, HourNow()), true)
endFunction

; Variable06 = post index + 1, Variable07 = 1 on duty / 0 off duty; the actor's packages read both
function SetDuty(int i, bool onDuty, bool force)
    Actor w = Wardens[i]
    if (!force && _onDuty[i] == onDuty)
        return
    endIf
    _onDuty[i] = onDuty
    w.SetActorValue("Variable06", (_post[i] + 1) as float)
    w.SetActorValue("Variable07", (onDuty as int) as float)
    w.EvaluatePackage()
endFunction

Event OnUpdateGameTime()
    float hour = HourNow()
    int i = 0
    while (i < Wardens.Length)
        if (Wardens[i] && _post[i] >= 0 && !Wardens[i].IsDead())
            SetDuty(i, CoversHour(_start[i], _end[i], hour), false)
        endIf
        i += 1
    endWhile
    RegisterForSingleUpdateGameTime(1.0)
EndEvent

; SKSE's StringUtil has no split; a small one here keeps the plugin free of PapyrusUtil
string[] function SplitText(string text, string sep)
    if (text == "")
        return Utility.CreateStringArray(0)
    endIf
    int count = 1
    int at = StringUtil.Find(text, sep, 0)
    while (at >= 0)
        count += 1
        at = StringUtil.Find(text, sep, at + 1)
    endWhile
    string[] out = Utility.CreateStringArray(count)
    int from = 0
    int n = 0
    at = StringUtil.Find(text, sep, 0)
    while (at >= 0)
        if (at > from)
            out[n] = StringUtil.Substring(text, from, at - from)   ; a length of 0 would mean "to the end"
        else
            out[n] = ""
        endIf
        n += 1
        from = at + 1
        at = StringUtil.Find(text, sep, from)
    endWhile
    if (from < StringUtil.GetLength(text))
        out[n] = StringUtil.Substring(text, from, 0)
    else
        out[n] = ""
    endIf
    return out
endFunction
