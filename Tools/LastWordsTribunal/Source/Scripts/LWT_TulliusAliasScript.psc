Scriptname LWT_TulliusAliasScript extends ReferenceAlias
{On the Tullius alias of LWT_TribunalQuest. Keeps the bound pose after loads and package changes,
and turns the player's violence against him, or his death, into the interrupted stage.}

LWT_TribunalQuestScript Property Tribunal Auto

Event OnLoad()
	Tribunal.PlayBound()
EndEvent

Event OnPackageEnd(Package akOldPackage)
	Tribunal.PlayBound()
EndEvent

Event OnHit(ObjectReference akAggressor, Form akSource, Projectile akProjectile, Bool abPowerAttack, Bool abSneakAttack, Bool abBashAttack, Bool abHitBlocked)
	If akAggressor == Game.GetPlayer()
		Tribunal.OnInterrupted()
	EndIf
EndEvent

Event OnDeath(Actor akKiller)
	If Tribunal.IsRunning()
		Tribunal.SetStage(95)
		Tribunal.Close()
	EndIf
EndEvent
