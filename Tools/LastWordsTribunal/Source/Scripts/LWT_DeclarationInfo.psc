;BEGIN FRAGMENT CODE - Do not edit anything between this and the end comment
;NEXT FRAGMENT INDEX 1
Scriptname LWT_DeclarationInfo Extends TopicInfo Hidden
{End fragment of the player's lines to General Tullius (quest LWT_Words). Step: 1 offer, 2 declaration,
3 release, 4 imprison, 5 death sentence.}

;BEGIN FRAGMENT Fragment_0
Function Fragment_0(ObjectReference akSpeakerRef)
Actor akSpeaker = akSpeakerRef as Actor
;BEGIN CODE
	Report()
;END CODE
EndFunction
;END FRAGMENT

;END FRAGMENT CODE - Do not edit anything between this and the begin comment

LWT_TribunalQuestScript Property Tribunal Auto
Int Property Step Auto

Function Report()
	If Tribunal && Tribunal.IsRunning()
		Tribunal.OnDialogue(Step)
	EndIf
EndFunction
