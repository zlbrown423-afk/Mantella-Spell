Scriptname LWFT_PlayerAlias extends ReferenceAlias
{The First Ten: on each game load, listen again and pick the commission and session timers back up.}

LWFT_Quest Property Main Auto

Event OnPlayerLoadGame()
	Main.Setup()
EndEvent
