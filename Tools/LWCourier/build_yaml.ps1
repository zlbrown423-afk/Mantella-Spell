# Generates the Spriggit YAML source for LWCourier.esp into .\Plugin (same layout as LWStewardLedger\build_yaml.ps1).
# courier.json (made by find_courier.py from Skyrim.esm) gives the vanilla courier quest's form ID and a vanilla
# letter's look, so neither is guessed.
$ErrorActionPreference = 'Stop'
$root = Join-Path $PSScriptRoot 'Plugin'
if (Test-Path $root) { Remove-Item $root -Recurse -Force }
$utf8 = New-Object Text.UTF8Encoding($false)
$M = 'LWCourier.esp'

function Put($rel, $text) {
    $path = Join-Path $root $rel
    New-Item -ItemType Directory -Force (Split-Path $path) | Out-Null
    [IO.File]::WriteAllText($path, $text.Replace("`r`n", "`n"), $utf8)
}
function Q($s) { return "'" + $s.Replace("'", "''") + "'" }

$courierJson = Join-Path $PSScriptRoot 'courier.json'
if (!(Test-Path $courierJson)) { throw "courier.json is missing: run build.ps1 (it makes it with find_courier.py)" }
$vanilla = Get-Content $courierJson -Raw | ConvertFrom-Json
if (!$vanilla.courier_quest) { throw 'courier.json has no courier quest' }
$model = 'Clutter\Common\Note01.nif'
$extra = ''
if ($vanilla.letter) {
    $model = $vanilla.letter.model
    if ($vanilla.letter.inventory_art) { $extra += "InventoryArt: $($vanilla.letter.inventory_art)`n" }
    if ($vanilla.letter.pickup_sound)  { $extra += "PickUpSound: $($vanilla.letter.pickup_sound)`n" }
    if ($vanilla.letter.putdown_sound) { $extra += "PutDownSound: $($vanilla.letter.putdown_sound)`n" }
    if ($vanilla.letter.keywords.Count -gt 0) {
        $extra += "Keywords:`n" + (($vanilla.letter.keywords | ForEach-Object { "- $_" }) -join "`n") + "`n"
    }
}

$Quest   = "000800:$M"
$Letter  = "000801:$M"
$Answer  = "000802:$M"
$Stance  = "000803:$M"
$Summons = "000804:$M"
$Player  = '000014:Skyrim.esm'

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
  Description: 'The courier network of the Living World build of Mantella: people write to you, the vanilla courier brings it.'
  MasterReferences:
  - Master: Skyrim.esm
    FileSize: 0
  INTV: 1
"@

Put "Books\LWCourier_Letter - 000801_$M.yaml" @"
FormKey: $Letter
EditorID: LWCourier_Letter
VirtualMachineAdapter:
  Scripts:
  - Name: LWCourier_Book
ObjectBounds:
  First: -6, -8, 0
  Second: 6, 8, 1
Name:
  TargetLanguage: English
  Value: Sealed Letter
Model:
  File: $(Q $model)
$($extra)BookText:
  TargetLanguage: English
  Value: '<p align="center">A letter, sealed with wax.<br><br>Close it to read what was written to you.</p>'
Type: NoteOrScroll
Value: 0
Weight: 0
"@

$answerButtons = @('I will come', 'Ask for a later meeting', 'Decline', 'Write back', 'Set it aside') | ForEach-Object {
    "- Text:`n    TargetLanguage: English`n    Value: $(Q $_)"
}
Put "Messages\LWCourier_Answer - 000802_$M.yaml" @"
FormKey: $Answer
EditorID: LWCourier_Answer
Description:
  TargetLanguage: English
  Value: 'How do you answer?'
Flags:
- MessageBox
MenuButtons:
$($answerButtons -join "`n")
"@

$stanceButtons = @('I agree', 'Urge caution', 'I disagree', 'Ask for more facts', 'Back') | ForEach-Object {
    "- Text:`n    TargetLanguage: English`n    Value: $(Q $_)"
}
Put "Messages\LWCourier_Stance - 000803_$M.yaml" @"
FormKey: $Stance
EditorID: LWCourier_Stance
Description:
  TargetLanguage: English
  Value: 'What do you write back?'
Flags:
- MessageBox
MenuButtons:
$($stanceButtons -join "`n")
"@

Put "Quests\LWCourier_Summons - 000804_$M.yaml" @"
FormKey: $Summons
EditorID: LWCourier_Summons
Name:
  TargetLanguage: English
  Value: Summons
Priority: 40
Type: Misc
Stages:
- Index: 10
  LogEntries:
  - Entry:
      TargetLanguage: English
      Value: 'Letters reach me by courier. Some ask me to come; I said I would.'
Objectives:
- Index: 10
  DisplayText:
    TargetLanguage: English
    Value: 'Answer the summons of <Alias=Summoner1>'
  Targets:
  - AliasID: 0
- Index: 20
  DisplayText:
    TargetLanguage: English
    Value: 'Answer the summons of <Alias=Summoner2>'
  Targets:
  - AliasID: 1
- Index: 30
  DisplayText:
    TargetLanguage: English
    Value: 'Answer the summons of <Alias=Summoner3>'
  Targets:
  - AliasID: 2
NextAliasID: 3
Aliases:
- Name: Summoner1
  Flags:
  - Optional
  - AllowReserved
  VoiceTypes: Null
- ID: 1
  Name: Summoner2
  Flags:
  - Optional
  - AllowReserved
  VoiceTypes: Null
- ID: 2
  Name: Summoner3
  Flags:
  - Optional
  - AllowReserved
  VoiceTypes: Null
"@

Put "Quests\LWCourier_Quest - 000800_$M.yaml" @"
FormKey: $Quest
EditorID: LWCourier_Quest
VirtualMachineAdapter:
  Scripts:
  - Name: LWCourier_Quest
    Properties:
    - MutagenObjectType: ScriptObjectProperty
      Name: Letter
      Object: $Letter
    - MutagenObjectType: ScriptObjectProperty
      Name: AnswerMenu
      Object: $Answer
    - MutagenObjectType: ScriptObjectProperty
      Name: StanceMenu
      Object: $Stance
    - MutagenObjectType: ScriptObjectProperty
      Name: Summons
      Object: $Summons
    - MutagenObjectType: ScriptObjectProperty
      Name: CourierQuest
      Object: $($vanilla.courier_quest)
  Versioning:
  - Break0
  ExtraBindDataVersion: 0
  FileName: ''
  Aliases:
  - Property:
      Name: ''
      Object: $Quest
      Alias: 0
    Scripts:
    - Name: LWCourier_PlayerAlias
      Properties:
      - MutagenObjectType: ScriptObjectProperty
        Name: Main
        Object: $Quest
Name:
  TargetLanguage: English
  Value: Living World Courier
Flags:
- StartGameEnabled
Priority: 10
NextAliasID: 1
Aliases:
- Name: Player
  Flags:
  - AllowReserved
  ForcedReference: $Player
  VoiceTypes: Null
"@

Get-ChildItem $root -Recurse -File | ForEach-Object { $_.FullName.Substring($root.Length + 1) }
