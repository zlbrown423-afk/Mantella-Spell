# Generates the Spriggit YAML source for LWTerritory.esp into .\Plugin (same layout as LWSitDown\build_yaml.ps1).
# Records: the start-game quest (script LWTerritory_Quest), the power "Raise the Standard" (magic effect running
# LWTerritory_Effect), and two message boxes (the holdings menu and the holding picker for Transfer).
# Master: Skyrim.esm only. Everything else (Thalmor, banners, bandit faction) is looked up in Skyrim.esm by form ID
# at run time; the Wardens' own armour is the separate PlainsWardensArmory plugin.
$ErrorActionPreference = 'Stop'
$root = Join-Path $PSScriptRoot 'Plugin'
if (Test-Path $root) { Remove-Item $root -Recurse -Force }
$utf8 = New-Object Text.UTF8Encoding($false)
$M = 'LWTerritory.esp'

function Put($rel, $text) {
    $path = Join-Path $root $rel
    New-Item -ItemType Directory -Force (Split-Path $path) | Out-Null
    [IO.File]::WriteAllText($path, $text.Replace("`r`n", "`n"), $utf8)
}

$Quest  = "000800:$M"
$Effect = "000801:$M"
$Spell  = "000802:$M"
$Menu   = "000810:$M"
$Sites  = "000811:$M"
$DebugM = "000812:$M"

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
  Description: 'Territory: Thalmor occupy cleared Whiterun camps, the Plains Wardens can hold them (Living World build of Mantella).'
  MasterReferences:
  - Master: Skyrim.esm
    FileSize: 0
  INTV: 1
"@

Put "MagicEffects\LWTerritory_Effect - 000801_$M.yaml" @"
FormKey: $Effect
EditorID: LWTerritory_Effect
VirtualMachineAdapter:
  Scripts:
  - Name: LWTerritory_Effect
    Properties:
    - MutagenObjectType: ScriptObjectProperty
      Name: TerritoryQuest
      Object: $Quest
Name:
  TargetLanguage: English
  Value: Raise the Standard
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
  Value: 'The Plains Wardens'' holdings: raise the standard on a camp you have cleared, see who holds it, post, recall or move people.'
"@

Put "Spells\LWTerritory_Spell - 000802_$M.yaml" @"
FormKey: $Spell
EditorID: LWTerritory_Spell
Name:
  TargetLanguage: English
  Value: Raise the Standard
EquipmentType: 025BEE:Skyrim.esm
Description:
  TargetLanguage: English
  Value: ''
BaseCost: 0
Flags:
- ManualCostCalc
Type: LesserPower
CastType: FireAndForget
TargetType: Self
Effects:
- BaseEffect: $Effect
  Data:
    Duration: 0
"@

Put "Messages\LWTerritory_Menu - 000810_$M.yaml" @"
FormKey: $Menu
EditorID: LWTerritory_Menu
Name:
  TargetLanguage: English
  Value: Plains Wardens holdings
Description:
  TargetLanguage: English
  Value: 'What do you want to do? (People options work on whoever you are facing.)'
Flags:
- MessageBox
DisplayTime: 0
MenuButtons:
- Text:
    TargetLanguage: English
    Value: Raise the standard here
- Text:
    TargetLanguage: English
    Value: Stand down here
- Text:
    TargetLanguage: English
    Value: Inspect this place
- Text:
    TargetLanguage: English
    Value: Post this person
- Text:
    TargetLanguage: English
    Value: Make this person commander
- Text:
    TargetLanguage: English
    Value: Release this person
- Text:
    TargetLanguage: English
    Value: Send this person elsewhere
- Text:
    TargetLanguage: English
    Value: Debug tools
- Text:
    TargetLanguage: English
    Value: Close
"@

$buttons = ''
foreach ($n in 'Halted Stream Camp','Silent Moons Camp','White River Watch','Redoran''s Retreat','Valtheim Keep','Swindler''s Den','Rannveig''s Fast','Graywinter Watch','Back') {
    $buttons += "- Text:`n    TargetLanguage: English`n    Value: '$($n.Replace("'", "''"))'`n"
}
Put "Messages\LWTerritory_SitePick - 000811_$M.yaml" @"
FormKey: $Sites
EditorID: LWTerritory_SitePick
Name:
  TargetLanguage: English
  Value: Send them where?
Description:
  TargetLanguage: English
  Value: 'Choose a holding of the Plains Wardens.'
Flags:
- MessageBox
DisplayTime: 0
MenuButtons:
$buttons
"@

Put "Messages\LWTerritory_DebugMenu - 000812_$M.yaml" @"
FormKey: $DebugM
EditorID: LWTerritory_DebugMenu
Name:
  TargetLanguage: English
  Value: Territory test tools
Description:
  TargetLanguage: English
  Value: 'For testing. Occupy and clear work on the camp you are standing at.'
Flags:
- MessageBox
DisplayTime: 0
MenuButtons:
- Text:
    TargetLanguage: English
    Value: Show every camp
- Text:
    TargetLanguage: English
    Value: Occupy this camp now
- Text:
    TargetLanguage: English
    Value: Drive the Thalmor out here
- Text:
    TargetLanguage: English
    Value: Reset all camps
- Text:
    TargetLanguage: English
    Value: Close
"@

Put "Quests\LWTerritory_Quest - 000800_$M.yaml" @"
FormKey: $Quest
EditorID: LWTerritory_Quest
VirtualMachineAdapter:
  Scripts:
  - Name: LWTerritory_Quest
    Properties:
    - MutagenObjectType: ScriptObjectProperty
      Name: MenuMain
      Object: $Menu
    - MutagenObjectType: ScriptObjectProperty
      Name: MenuSites
      Object: $Sites
    - MutagenObjectType: ScriptObjectProperty
      Name: MenuDebug
      Object: $DebugM
    - MutagenObjectType: ScriptObjectProperty
      Name: RaiseStandard
      Object: $Spell
  Versioning:
  - Break0
  ExtraBindDataVersion: 0
  FileName: ''
Flags:
- StartGameEnabled
Priority: 10
"@
