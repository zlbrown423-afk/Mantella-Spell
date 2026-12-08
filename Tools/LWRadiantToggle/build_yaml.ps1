# Generates the Spriggit YAML source for LWRadiantToggle.esp into .\Plugin (same layout as LWToneWheel\build_yaml.ps1).
# One lesser power, "Radiant Chatter": its magic effect runs LWRadiantToggle_Effect, which asks Mantella to flip its
# Radiant Dialogue switch. A power sits in the voice slot, so picking it on the Spell Wheel does not take a weapon or
# spell out of either hand.
$ErrorActionPreference = 'Stop'
$root = Join-Path $PSScriptRoot 'Plugin'
if (Test-Path $root) { Remove-Item $root -Recurse -Force }
$utf8 = New-Object Text.UTF8Encoding($false)
$M = 'LWRadiantToggle.esp'

function Put($rel, $text) {
    $path = Join-Path $root $rel
    New-Item -ItemType Directory -Force (Split-Path $path) | Out-Null
    [IO.File]::WriteAllText($path, $text.Replace("`r`n", "`n"), $utf8)
}

$Quest  = "000800:$M"
$Effect = "000801:$M"
$Power  = "000802:$M"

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
  Description: 'Radiant Chatter: a lesser power that switches Mantella radiant dialogue (nearby NPCs talking among themselves) on or off.'
  MasterReferences:
  - Master: Skyrim.esm
    FileSize: 0
  INTV: 1
"@

# Not hostile, no sound, no visuals: only the script runs.
Put "MagicEffects\LWRadiantToggle_Effect - 000801_$M.yaml" @"
FormKey: $Effect
EditorID: LWRadiantToggle_Effect
VirtualMachineAdapter:
  Scripts:
  - Name: LWRadiantToggle_Effect
Name:
  TargetLanguage: English
  Value: Radiant Chatter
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
  Value: 'Switches radiant chatter on or off: nearby NPCs talking among themselves (Mantella radiant dialogue).'
"@

Put "Spells\LWRadiantToggle_Power - 000802_$M.yaml" @"
FormKey: $Power
EditorID: LWRadiantToggle_Power
Name:
  TargetLanguage: English
  Value: Radiant Chatter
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

Put "Quests\LWRadiantToggle_Quest - 000800_$M.yaml" @"
FormKey: $Quest
EditorID: LWRadiantToggle_Quest
VirtualMachineAdapter:
  Scripts:
  - Name: LWRadiantToggle_Quest
    Properties:
    - MutagenObjectType: ScriptObjectProperty
      Name: RadiantChatter
      Object: $Power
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
