Scriptname LWRW_PlayerAlias extends ReferenceAlias
{Re-registers the Riften Wardens quest for its mod event on every game load.}

Event OnPlayerLoadGame()
    (GetOwningQuest() as LWRW_Quest).Setup()
EndEvent
