# Generates the Spriggit YAML source for LWStewardLedger.esp into .\Plugin (same layout as LWDiary\build_yaml.ps1).
# The ledger copies a vanilla journal's look (vanilla.json, made by ..\LWDiary\find_vanilla.py).
$ErrorActionPreference = 'Stop'
$root = Join-Path $PSScriptRoot 'Plugin'
if (Test-Path $root) { Remove-Item $root -Recurse -Force }
$utf8 = New-Object Text.UTF8Encoding($false)
$M = 'LWStewardLedger.esp'

function Put($rel, $text) {
    $path = Join-Path $root $rel
    New-Item -ItemType Directory -Force (Split-Path $path) | Out-Null
    [IO.File]::WriteAllText($path, $text.Replace("`r`n", "`n"), $utf8)
}

$vanillaJson = Join-Path $PSScriptRoot 'vanilla.json'
if (!(Test-Path $vanillaJson)) { throw "vanilla.json is missing: run build.ps1 (it makes it with find_vanilla.py)" }
$vanilla = Get-Content $vanillaJson -Raw | ConvertFrom-Json
if (!$vanilla.book_model) { throw 'vanilla.json has no book model' }
$extra = ''
if ($vanilla.book) {
    if ($vanilla.book.inventory_art) { $extra += "InventoryArt: $($vanilla.book.inventory_art)`n" }
    if ($vanilla.book.pickup_sound)  { $extra += "PickUpSound: $($vanilla.book.pickup_sound)`n" }
    if ($vanilla.book.putdown_sound) { $extra += "PutDownSound: $($vanilla.book.putdown_sound)`n" }
    if ($vanilla.book.keywords.Count -gt 0) {
        $extra += "Keywords:`n" + (($vanilla.book.keywords | ForEach-Object { "- $_" }) -join "`n") + "`n"
    }
}

$Quest  = "000800:$M"
$Book   = "000801:$M"
$Effect = "000802:$M"
$Power  = "000803:$M"
$Menu   = "000804:$M"
$Desk   = "000805:$M"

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
  Description: 'The Court Ledger of Dragonsreach and the Court Business power (Living World build of Mantella, Steward''s Desk).'
  MasterReferences:
  - Master: Skyrim.esm
    FileSize: 0
  INTV: 1
"@

$model = $vanilla.book_model.Replace("'", "''")
Put "Books\LWStewardLedger_Book - 000801_$M.yaml" @"
FormKey: $Book
EditorID: LWStewardLedger_Book
VirtualMachineAdapter:
  Scripts:
  - Name: LWStewardLedger_Book
ObjectBounds:
  First: -7, -10, 0
  Second: 7, 10, 3
Name:
  TargetLanguage: English
  Value: Court Ledger
Model:
  File: '$model'
$($extra)BookText:
  TargetLanguage: English
  Value: '<p align="left">The Court Ledger of Dragonsreach, kept by the steward''s clerk.<br><br>Close the book to read the newest entries.</p>'
Type: BookOrTome
Value: 0
Weight: 1
"@

# Not hostile, no sound, no visuals: only the script runs (as LWToneWheel's powers).
Put "MagicEffects\LWStewardLedger_Effect - 000802_$M.yaml" @"
FormKey: $Effect
EditorID: LWStewardLedger_Effect
VirtualMachineAdapter:
  Scripts:
  - Name: LWStewardLedger_Effect
    Properties:
    - MutagenObjectType: ScriptObjectProperty
      Name: SectionMenu
      Object: $Menu
Name:
  TargetLanguage: English
  Value: Court Business
Flags:
- NoDuration
- NoMagnitude
- NoArea
- Painless
- NoHitEvent
MagicSkill: Alteration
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
  Value: 'Read a section of the Court Ledger: the treasury, petitions waiting, your standing, reports, news.'
"@

Put "Spells\LWStewardLedger_Power - 000803_$M.yaml" @"
FormKey: $Power
EditorID: LWStewardLedger_Power
Name:
  TargetLanguage: English
  Value: Court Business
MenuDisplayObject: 10A046:Skyrim.esm
EquipmentType: 025BEE:Skyrim.esm
Description:
  TargetLanguage: English
  Value: ''
Type: LesserPower
CastType: FireAndForget
TargetType: Self
Effects:
- BaseEffect: $Effect
  Data:
    Duration: 1
"@

$buttons = @('Treasury', 'Petitions', 'Standing', 'Reports', 'News', 'Close') | ForEach-Object {
    "- Text:`n    TargetLanguage: English`n    Value: $_"
}
Put "Messages\LWStewardLedger_Menu - 000804_$M.yaml" @"
FormKey: $Menu
EditorID: LWStewardLedger_Menu
Description:
  TargetLanguage: English
  Value: 'The Court Ledger. Which section?'
Flags:
- MessageBox
MenuButtons:
$($buttons -join "`n")
"@

Put "Quests\LWStewardLedger_Desk - 000805_$M.yaml" @"
FormKey: $Desk
EditorID: LWStewardLedger_Desk
Name:
  TargetLanguage: English
  Value: The Steward's Desk
Priority: 40
Type: SideQuest
Stages:
- Index: 10
  LogEntries:
  - Entry:
      TargetLanguage: English
      Value: 'As Clerk of the Court I hear the petitions that reach the steward''s desk in Dragonsreach. Those I leave too long lapse, and Proventus settles them his way.'
Objectives:
- Index: 10
  DisplayText:
    TargetLanguage: English
    Value: 'Petitions are waiting at the steward''s desk (Court Ledger)'
"@

Put "Quests\LWStewardLedger_Quest - 000800_$M.yaml" @"
FormKey: $Quest
EditorID: LWStewardLedger_Quest
VirtualMachineAdapter:
  Scripts:
  - Name: LWStewardLedger_Quest
    Properties:
    - MutagenObjectType: ScriptObjectProperty
      Name: LedgerBook
      Object: $Book
    - MutagenObjectType: ScriptObjectProperty
      Name: CourtPower
      Object: $Power
    - MutagenObjectType: ScriptObjectProperty
      Name: Desk
      Object: $Desk
  Versioning:
  - Break0
  ExtraBindDataVersion: 0
  FileName: ''
Flags:
- StartGameEnabled
- RunOnce
Priority: 10
"@

Get-ChildItem $root -Recurse -File | ForEach-Object { $_.FullName.Substring($root.Length + 1) }
