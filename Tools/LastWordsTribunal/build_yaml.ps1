# Generates the Spriggit YAML source for LastWords_Tribunal.esp into .\Plugin and the silent voice files into
# .\Sound (same record formats as DiplomaticPassage, LWSaloniaSurrender and LWSummit). Milestone 1 of
# "The Last Words of the Empire": Whiterun tribunal, Tullius + Olfrid positioned, declaration dialogue.
# Standalone: Skyrim.esm is the only master; no vanilla record is overridden.
$ErrorActionPreference = 'Stop'
$root = Join-Path $PSScriptRoot 'Plugin'
if (Test-Path $root) { Remove-Item $root -Recurse -Force }
$utf8 = New-Object Text.UTF8Encoding($false)
$M = 'LastWords_Tribunal.esp'

function Put($rel, $text) {
    $path = Join-Path $root $rel
    New-Item -ItemType Directory -Force (Split-Path $path) | Out-Null
    [IO.File]::WriteAllText($path, $text.Replace("`r`n", "`n"), $utf8)
}
function FileKey($fk) { $fk.Replace(':', '_') }

# ---- form ids --------------------------------------------------------------------------------------------
$Tribunal = "000800:$M"; $Words = "000801:$M"; $Custody = "000802:$M"; $Setup = "000803:$M"
$G = [ordered]@{
    LWT_TulliusCaptured   = "000810:$M"
    LWT_TribunalStarted   = "000811:$M"
    LWT_TulliusDeclared   = "000812:$M"
    LWT_TulliusReleased   = "000813:$M"
    LWT_TulliusImprisoned = "000814:$M"
    LWT_TulliusExecuted   = "000815:$M"
    LWT_OlfridWitnessed   = "000816:$M"
    LWT_Verdict           = "000817:$M"
}
$PkgHold = "000820:$M"; $PkgStand = "000821:$M"; $PkgLeave = "000822:$M"; $PkgOlfrid = "000823:$M"; $PkgCustody = "000824:$M"
$Effect = "000830:$M"; $Power = "000831:$M"
$BDecl = "000840:$M"; $BJudge = "000841:$M"
$TConfront = "000850:$M"; $TOffer = "000851:$M"; $TDemand = "000852:$M"; $TJudge = "000853:$M"
$TRelease = "000854:$M"; $TImprison = "000855:$M"; $TExecute = "000856:$M"

# ---- vanilla forms (Skyrim.esm), see README for where each was verified ----------------------------------
$PlayerRef      = '000014:Skyrim.esm'
$XMarkerHeading = '000034:Skyrim.esm'
$TulliusRef     = '0198BA:Skyrim.esm'
$TulliusBase    = '01327E:Skyrim.esm'
$OlfridRef      = '01A687:Skyrim.esm'
$PrisonMarker   = '0267E4:Skyrim.esm'   # WhiterunPrisonMarker, Dragonsreach dungeon
$JailExterior   = '0267E5:Skyrim.esm'   # jail exterior marker beside Dragonsreach (WhiterunWorld)
$Truce          = '020F73:Skyrim.esm'   # CWSurrenderTemporaryAllies, what vanilla surrender uses
$CWSiege        = '0954E1:Skyrim.esm'
$CWFinale       = '0D1444:Skyrim.esm'
$WhiterunLoc    = '018A56:Skyrim.esm'
$BoundIdle      = '0B600A:Skyrim.esm'   # OffsetBoundStandingStart
$DefaultIdle    = '086840:Skyrim.esm'   # IdleForceDefaultState
$VoiceEquip     = '025BEE:Skyrim.esm'
$SandboxTpl     = '01C254:Skyrim.esm'

# Alias ids on LWT_TribunalQuest
$ATullius = 0; $AOlfrid = 1; $AHolding = 2; $AExit = 3; $ATulliusMark = 4; $AOlfridMark = 5

# ---- header ---------------------------------------------------------------------------------------------
Put 'spriggit-meta.json' @"
{
  "PackageName": "Spriggit.Yaml.Skyrim",
  "Version": "0.41.0",
  "Release": "SkyrimVR",
  "ModKey": "$M"
}
"@

Put 'RecordData.yaml' @"
SpriggitSource:
  PackageName: Spriggit.Yaml.Skyrim
  Version: 0.41
ModKey: $M
GameRelease: SkyrimVR
ModHeader:
  Stats:
    Version: 1.7
  Author: Living World
  Description: The Last Words of the Empire, milestone 1. Whiterun tribunal of General Tullius with Olfrid Battle-Born as witness.
  MasterReferences:
  - Master: Skyrim.esm
    FileSize: 0
  INTV: 1
"@

# ---- globals: the persistent political record -----------------------------------------------------------
foreach ($k in $G.Keys) {
    Put "Globals\$k - $(FileKey $G[$k]).yaml" @"
MutagenObjectType: GlobalShort
FormKey: $($G[$k])
EditorID: $k
Data: 0
"@
}

# ---- packages ---------------------------------------------------------------------------------------------
# Vanilla Sandbox template: walk to the location, then stay inside the radius. Same inputs as LWSummit's
# "Standing" packages (eating, sleeping, sitting and furniture use off), so the actor walks there and stands.
function PhaseCond($quest, $op, $value) {
@"
- MutagenObjectType: ConditionFloat
  CompareOperator: $op
  Data:
    MutagenObjectType: GetVMQuestVariableConditionData
    Quest: $quest
    VariableName: ::Phase_var
  ComparisonValue: $value
"@
}
function PackageYaml($fk, $edid, $owner, $conds, $locYaml, $radius) {
    $condBlock = if ($conds) { "Conditions:`n$conds`n" } else { '' }
@"
FormKey: $fk
EditorID: $edid
Flags:
- PreferredSpeed
Type: Package
PreferredSpeed: Walk
InterruptFlags:
- ObserveCombatBehavior
- GreetCorpseBehavior
- ReactionToPlayerActions
- FriendlyFireComments
- AggroRadiusBehavior
- WorldInteractions
- 0x400
- 0x800
- 0x1000
- 0x2000
- 0x4000
- 0x8000
ScheduleMonth: -1
ScheduleDayOfWeek: Any
ScheduleHour: -1
ScheduleMinute: -1
Unknown3: 0x000000
${condBlock}OwnerQuest: $owner
PackageTemplate: $SandboxTpl
DataInputVersion: 10
Data:
- Key: 0
  Value:
    MutagenObjectType: PackageDataLocation
    Location:
      Target:
$locYaml
      Radius: $radius
- Key: 14
  Value:
    MutagenObjectType: PackageDataBool
- Key: 1
  Value:
    MutagenObjectType: PackageDataBool
- Key: 3
  Value:
    MutagenObjectType: PackageDataBool
- Key: 4
  Value:
    MutagenObjectType: PackageDataBool
    Data: True
- Key: 5
  Value:
    MutagenObjectType: PackageDataBool
    Data: True
- Key: 6
  Value:
    MutagenObjectType: PackageDataBool
- Key: 31
  Value:
    MutagenObjectType: PackageDataBool
- Key: 7
  Value:
    MutagenObjectType: PackageDataBool
    Data: True
- Key: 25
  Value:
    MutagenObjectType: PackageDataBool
- Key: 27
  Value:
    MutagenObjectType: PackageDataBool
- Key: 29
  Value:
    MutagenObjectType: PackageDataFloat
    Data: 30
XnamMarker: 0x20
OnBegin:
  Topics:
  - MutagenObjectType: TopicReference
OnEnd:
  Topics:
  - MutagenObjectType: TopicReference
OnChange:
  Topics:
  - MutagenObjectType: TopicReference
"@
}
function AliasLoc($id) {
@"
        MutagenObjectType: LocationFallback
        Type: AliasForReference
        Data: $id
"@
}
$editorLoc = @"
        MutagenObjectType: LocationFallback
        Type: NearEditorLocation
"@

Put "Packages\LWT_PkgTulliusHold - $(FileKey $PkgHold).yaml" (PackageYaml $PkgHold 'LWT_PkgTulliusHold' $Tribunal (PhaseCond $Tribunal 'EqualTo' 1) (AliasLoc $AHolding) 200)
Put "Packages\LWT_PkgTulliusStand - $(FileKey $PkgStand).yaml" (PackageYaml $PkgStand 'LWT_PkgTulliusStand' $Tribunal ((PhaseCond $Tribunal 'GreaterThanOrEqualTo' 2) + "`n" + (PhaseCond $Tribunal 'LessThanOrEqualTo' 4)) (AliasLoc $ATulliusMark) 40)
Put "Packages\LWT_PkgTulliusLeave - $(FileKey $PkgLeave).yaml" (PackageYaml $PkgLeave 'LWT_PkgTulliusLeave' $Tribunal (PhaseCond $Tribunal 'EqualTo' 5) $editorLoc 500)
Put "Packages\LWT_PkgOlfridAttend - $(FileKey $PkgOlfrid).yaml" (PackageYaml $PkgOlfrid 'LWT_PkgOlfridAttend' $Tribunal ((PhaseCond $Tribunal 'GreaterThanOrEqualTo' 2) + "`n" + (PhaseCond $Tribunal 'LessThanOrEqualTo' 4)) (AliasLoc $AOlfridMark) 60)
Put "Packages\LWT_PkgCustodyHold - $(FileKey $PkgCustody).yaml" (PackageYaml $PkgCustody 'LWT_PkgCustodyHold' $Custody $null (AliasLoc 1) 200)

# ---- Convene Tribunal lesser power ----------------------------------------------------------------------
Put "MagicEffects\LWT_ConveneEffect - $(FileKey $Effect).yaml" @"
FormKey: $Effect
EditorID: LWT_ConveneEffect
VirtualMachineAdapter:
  Scripts:
  - Name: LWT_ConveneEffectScript
    Properties:
    - MutagenObjectType: ScriptObjectProperty
      Name: Tribunal
      Object: $Tribunal
Name:
  TargetLanguage: English
  Value: Convene Tribunal
Flags:
- NoDuration
- NoMagnitude
- NoArea
- Painless
- NoHitEvent
MagicSkill: Illusion
Archetype:
  MutagenObjectType: MagicEffectArchetype
  Type: Script
CastType: FireAndForget
TargetType: Self
DualCastScale: 1
CastingSoundLevel: Silent
Sounds: []
Description:
  TargetLanguage: English
  Value: 'Cast in the streets of Whiterun: General Tullius is brought from the Dragonsreach dungeon to stand trial in front of you, with Olfrid Battle-Born as witness. Cast again to see where the tribunal stands.'
"@

Put "Spells\LWT_ConvenePower - $(FileKey $Power).yaml" @"
FormKey: $Power
EditorID: LWT_ConvenePower
Name:
  TargetLanguage: English
  Value: Convene Tribunal
EquipmentType: $VoiceEquip
Description:
  TargetLanguage: English
  Value: ''
BaseCost: 0
Flags:
- ManualCostCalc
Type: LesserPower
CastType: FireAndForget
TargetType: Self
Range: 0
Effects:
- BaseEffect: $Effect
  Data:
    Duration: 0
"@

# ---- LWT_TribunalQuest -----------------------------------------------------------------------------------
$props = @(
    @('LWT_TulliusCaptured', $G.LWT_TulliusCaptured), @('LWT_TribunalStarted', $G.LWT_TribunalStarted),
    @('LWT_TulliusDeclared', $G.LWT_TulliusDeclared), @('LWT_TulliusReleased', $G.LWT_TulliusReleased),
    @('LWT_TulliusImprisoned', $G.LWT_TulliusImprisoned), @('LWT_TulliusExecuted', $G.LWT_TulliusExecuted),
    @('LWT_OlfridWitnessed', $G.LWT_OlfridWitnessed), @('LWT_Verdict', $G.LWT_Verdict),
    @('Tullius', $Tribunal, $ATullius), @('Olfrid', $Tribunal, $AOlfrid),
    @('HoldingMark', $Tribunal, $AHolding), @('ExitMark', $Tribunal, $AExit),
    @('TulliusMark', $Tribunal, $ATulliusMark), @('OlfridMark', $Tribunal, $AOlfridMark),
    @('GeneralTulliusRef', $TulliusRef), @('CWSiege', $CWSiege), @('CWFinale', $CWFinale),
    @('WhiterunLocation', $WhiterunLoc), @('XMarkerHeading', $XMarkerHeading),
    @('OffsetBoundStandingStart', $BoundIdle), @('IdleForceDefaultState', $DefaultIdle),
    @('LWT_CustodyQuest', $Custody)
) | ForEach-Object {
    $s = "    - MutagenObjectType: ScriptObjectProperty`n      Name: $($_[0])`n      Object: $($_[1])"
    if ($_.Count -gt 2) { $s += "`n      Alias: $($_[2])" }
    $s
}

$stages = @(
    @(10, 'I convened a tribunal in Whiterun to judge General Tullius.'),
    @(20, 'General Tullius has been taken to the Dragonsreach dungeon.'),
    @(30, 'General Tullius is being brought up from the dungeon to stand before the people of Whiterun.'),
    @(40, 'General Tullius stands before Whiterun, with Olfrid Battle-Born watching. I should speak with him.'),
    @(50, 'I offered Tullius his life if he declares, before everyone, that the Empire is dead.'),
    @(60, 'Before all of Whiterun, General Tullius said it: "The Empire is dead."'),
    @(70, 'I kept my word and let General Tullius go free.'),
    @(80, 'General Tullius will live out his days in the Dragonsreach dungeon.'),
    @(90, 'General Tullius has been sentenced to death. He is held in Dragonsreach until the sentence can be carried out.'),
    @(95, 'The tribunal collapsed into violence.'),
    @(200, '')
) | ForEach-Object {
    if ($_[1]) {
        "- Index: $($_[0])`n  LogEntries:`n  - Entry:`n      TargetLanguage: English`n      Value: '$($_[1].Replace("'", "''"))'"
    } else {
        "- Index: $($_[0])`n  LogEntries:`n  - Flags:`n    - CompleteQuest"
    }
}
$objectives = @(
    @(10, 'Wait for General Tullius to be brought from Dragonsreach'),
    @(30, 'Wait for General Tullius to be brought before Whiterun'),
    @(40, 'Speak with General Tullius'),
    @(60, 'Decide the fate of General Tullius')
) | ForEach-Object { "- Index: $($_[0])`n  DisplayText:`n    TargetLanguage: English`n    Value: $($_[1])" }

Put "Quests\LWT_TribunalQuest - $(FileKey $Tribunal).yaml" @"
FormKey: $Tribunal
EditorID: LWT_TribunalQuest
VirtualMachineAdapter:
  Scripts:
  - Name: LWT_TribunalQuestScript
    Properties:
$([string]::Join("`n", $props))
  FileName: ''
  Aliases:
  - Property:
      Name: ''
      Object: $Tribunal
      Alias: $ATullius
    Scripts:
    - Name: LWT_TulliusAliasScript
      Properties:
      - MutagenObjectType: ScriptObjectProperty
        Name: Tribunal
        Object: $Tribunal
Name:
  TargetLanguage: English
  Value: The Last Words of the Empire
Priority: 40
Stages:
$([string]::Join("`n", $stages))
Objectives:
$([string]::Join("`n", $objectives))
NextAliasID: 6
Aliases:
- Name: Tullius
  Flags:
  - AllowReserved
  ForcedReference: $TulliusRef
  Factions:
  - $Truce
  PackageData:
  - $PkgHold
  - $PkgStand
  - $PkgLeave
  VoiceTypes: Null
- ID: $AOlfrid
  Name: Olfrid
  Flags:
  - Optional
  - AllowReserved
  ForcedReference: $OlfridRef
  PackageData:
  - $PkgOlfrid
  VoiceTypes: Null
- ID: $AHolding
  Name: HoldingMark
  Flags:
  - AllowReserved
  ForcedReference: $PrisonMarker
  VoiceTypes: Null
- ID: $AExit
  Name: ExitMark
  Flags:
  - AllowReserved
  ForcedReference: $JailExterior
  VoiceTypes: Null
- ID: $ATulliusMark
  Name: TulliusMark
  Flags:
  - Optional
  - AllowReserved
  VoiceTypes: Null
- ID: $AOlfridMark
  Name: OlfridMark
  Flags:
  - Optional
  - AllowReserved
  VoiceTypes: Null
"@

# ---- LWT_CustodyQuest: holds an imprisoned / condemned Tullius ------------------------------------------
Put "Quests\LWT_CustodyQuest - $(FileKey $Custody).yaml" @"
FormKey: $Custody
EditorID: LWT_CustodyQuest
VirtualMachineAdapter:
  Scripts:
  - Name: LWT_CustodyQuestScript
    Properties:
    - MutagenObjectType: ScriptObjectProperty
      Name: Prisoner
      Object: $Custody
      Alias: 0
  FileName: ''
Name:
  TargetLanguage: English
  Value: The Last Words of the Empire - custody
Priority: 40
NextAliasID: 2
Aliases:
- Name: Prisoner
  Flags:
  - AllowReserved
  ForcedReference: $TulliusRef
  Factions:
  - $Truce
  PackageData:
  - $PkgCustody
  VoiceTypes: Null
- ID: 1
  Name: Cell
  Flags:
  - AllowReserved
  ForcedReference: $PrisonMarker
  VoiceTypes: Null
"@

# ---- LWT_Setup: gives the power ------------------------------------------------------------------------
Put "Quests\LWT_Setup - $(FileKey $Setup).yaml" @"
FormKey: $Setup
EditorID: LWT_Setup
VirtualMachineAdapter:
  Scripts:
  - Name: LWT_SetupScript
    Properties:
    - MutagenObjectType: ScriptObjectProperty
      Name: LWT_ConvenePower
      Object: $Power
  FileName: ''
Name:
  TargetLanguage: English
  Value: The Last Words of the Empire - setup
Flags:
- StartGameEnabled
Priority: 10
"@

# ---- LWT_Words: the declaration dialogue -----------------------------------------------------------------
# Kept in its own always-running quest with a short editor id so the voice file names never get truncated
# (quest 9 + topic <= 15 characters). Every line needs the speaker to be General Tullius and reads the tribunal's
# Phase: 3 = assembled, 4 = declared.
Put "Quests\LWT_Words - $(FileKey $Words).yaml" @"
FormKey: $Words
EditorID: LWT_Words
Name:
  TargetLanguage: English
  Value: The Last Words of the Empire - dialogue
Flags:
- StartGameEnabled
Priority: 40
"@

function Branch($edid, $fk, $start) {
    Put "DialogBranches\$edid - $(FileKey $fk).yaml" @"
FormKey: $fk
EditorID: $edid
Quest: $Words
Category: Player
Flags:
- TopLevel
StartingTopic: $start
"@
}
function Topic($edid, $fk, $name, $branch) {
    Put "DialogTopics\$edid - $(FileKey $fk)\RecordData.yaml" @"
FormKey: $fk
EditorID: $edid
Name:
  TargetLanguage: English
  Value: '$($name.Replace("'", "''"))'
Priority: 50
Branch: $branch
Quest: $Words
SubtypeName: CUST
"@
}
$script:lines = New-Object System.Collections.Generic.List[object]
function Info($topicEdid, $topicFk, $infoFk, $prompt, $reply, $emotion, $phase, $action, $links, $goodbye) {
    $vm = ''
    if ($action -gt 0) {
        $vm = @"
VirtualMachineAdapter:
  Scripts:
  - Name: LWT_DeclarationInfo
    Properties:
    - MutagenObjectType: ScriptObjectProperty
      Name: Tribunal
      Object: $Tribunal
    - MutagenObjectType: ScriptIntProperty
      Name: Step
      Data: $action
  ScriptFragments:
    MutagenObjectType: ScriptFragments
    FileName: LWT_DeclarationInfo
    OnEnd:
      ExtraBindDataVersion: 1
      ScriptName: LWT_DeclarationInfo
      FragmentName: Fragment_0

"@
    }
    $flags = if ($goodbye) { "Flags:`n  Flags:`n  - Goodbye" } else { "Flags: {}" }
    $linkYaml = ''
    if ($links) { $linkYaml = "LinkTo:`n" + (($links | ForEach-Object { "- $_" }) -join "`n") + "`n" }
    $cond = @"
- MutagenObjectType: ConditionFloat
  Data:
    MutagenObjectType: GetIsIDConditionData
    Object: $TulliusBase
  ComparisonValue: 1
$(PhaseCond $Tribunal 'EqualTo' $phase)
"@
    Put "DialogTopics\$topicEdid - $(FileKey $topicFk)\Responses\$(FileKey $infoFk).yaml" @"
FormKey: $infoFk
$vm$flags
FavorLevel: None
${linkYaml}Responses:
- Emotion: $emotion
  EmotionValue: 50
  ResponseNumber: 1
  Text:
    TargetLanguage: English
    Value: '$($reply.Replace("'", "''"))'
Conditions:
$cond
Prompt:
  TargetLanguage: English
  Value: '$($prompt.Replace("'", "''"))'
"@
    $script:lines.Add(@($topicEdid, $infoFk, $reply))
}

Branch 'LWT_DeclBranch' $BDecl $TConfront
Branch 'LWT_JudgeBranch' $BJudge $TJudge

$pConfront = 'General Tullius. Whiterun has gathered to hear you.'
$pOffer    = 'Say "The Empire is dead," here, before them all, and you keep your life.'
$pDemand   = 'Then Whiterun watches you die for an Empire that abandoned you.'
$pJudge    = 'I have decided your fate.'
$pRelease  = 'You kept your end. Go, and never raise a sword in Skyrim again.'
$pImprison = 'You will live. In a cell beneath Dragonsreach.'
$pExecute  = 'Words do not wash away Helgen. You will face the block.'

Topic 'LWT_Confront' $TConfront $pConfront $BDecl
Topic 'LWT_Offer' $TOffer $pOffer $BDecl
Topic 'LWT_Demand' $TDemand $pDemand $BDecl
Topic 'LWT_Judge' $TJudge $pJudge $BJudge
Topic 'LWT_Release' $TRelease $pRelease $BJudge
Topic 'LWT_Imprison' $TImprison $pImprison $BJudge
Topic 'LWT_Execute' $TExecute $pExecute $BJudge

Info 'LWT_Confront' $TConfront "000860:$M" $pConfront 'Then let them look. A general in chains is still a general. Say what you came to say.' 'Anger' 3 0 @($TOffer) $false
Info 'LWT_Offer' $TOffer "000861:$M" $pOffer 'Four words. You want the Legion''s surrender in four words, and my name on it forever. And if I refuse?' 'Anger' 3 1 @($TDemand) $false
Info 'LWT_Demand' $TDemand "000862:$M" $pDemand 'Hear me, Whiterun. I am General Tullius, and I say it plainly: the Empire is dead.' 'Sad' 3 2 $null $true
Info 'LWT_Judge' $TJudge "000863:$M" $pJudge 'Then say it, and be done.' 'Neutral' 4 0 @($TRelease, $TImprison, $TExecute) $false
Info 'LWT_Release' $TRelease "000864:$M" $pRelease 'You kept your word. I did not expect that from a rebel. I will not forget it.' 'Surprise' 4 3 $null $true
Info 'LWT_Imprison' $TImprison "000865:$M" $pImprison 'So that is what your honour is worth. Lead on, then.' 'Anger' 4 4 $null $true
Info 'LWT_Execute' $TExecute "000866:$M" $pExecute 'I said your words, and you take my head anyway. Remember that, Whiterun.' 'Anger' 4 5 $null $true

# ---- silent voice files ------------------------------------------------------------------------------------
# A line with no voice file flashes past; a silent .wav of the right length keeps the subtitle up.
# Name: <quest edid>_<topic edid>_<info form id, load order 00>_<response number>.wav, in the speaker's voice
# type folder (General Tullius: MaleUniqueTullius).
$soundRoot = Join-Path $PSScriptRoot 'Sound'
if (Test-Path $soundRoot) { Remove-Item $soundRoot -Recurse -Force }
$voiceDir = Join-Path $soundRoot "Voice\$M\MaleUniqueTullius"
New-Item -ItemType Directory -Force $voiceDir | Out-Null
function SilentWav($path, $seconds) {
    $rate = 22050
    $n = [int]($rate * $seconds)
    $dataBytes = $n * 2
    $ms = New-Object IO.MemoryStream
    $w = New-Object IO.BinaryWriter($ms)
    $w.Write([Text.Encoding]::ASCII.GetBytes('RIFF')); $w.Write([int](36 + $dataBytes))
    $w.Write([Text.Encoding]::ASCII.GetBytes('WAVE')); $w.Write([Text.Encoding]::ASCII.GetBytes('fmt '))
    $w.Write([int]16); $w.Write([int16]1); $w.Write([int16]1); $w.Write([int]$rate); $w.Write([int]($rate * 2))
    $w.Write([int16]2); $w.Write([int16]16)
    $w.Write([Text.Encoding]::ASCII.GetBytes('data')); $w.Write([int]$dataBytes)
    $w.Write((New-Object byte[] $dataBytes))
    $w.Flush()
    [IO.File]::WriteAllBytes($path, $ms.ToArray())
}
foreach ($l in $script:lines) {
    $id = ('00' + $l[1].Split(':')[0]).ToLower()
    $words = ($l[2] -split '\s+').Count
    $seconds = [Math]::Max(2.5, [Math]::Round(1.5 + $words * 0.38, 1))
    SilentWav (Join-Path $voiceDir "LWT_Words_$($l[0])_$($id)_1.wav") $seconds
}

Get-ChildItem $root -Recurse -File | ForEach-Object { $_.FullName.Substring($root.Length + 1) }
Get-ChildItem $soundRoot -Recurse -File | ForEach-Object { $_.FullName.Substring($soundRoot.Length + 1) }
