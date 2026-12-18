# Generates the Spriggit YAML source for LWWhiterunGear.esp into .\Plugin (same layout as LWSitDown\build_yaml.ps1).
$ErrorActionPreference = 'Stop'
$root = Join-Path $PSScriptRoot 'Plugin'
if (Test-Path $root) { Remove-Item $root -Recurse -Force }
$utf8 = New-Object Text.UTF8Encoding($false)
$M = 'LWWhiterunGear.esp'

function Put($rel, $text) {
    $path = Join-Path $root $rel
    New-Item -ItemType Directory -Force (Split-Path $path) | Out-Null
    [IO.File]::WriteAllText($path, $text.Replace("`r`n", "`n"), $utf8)
}

$Quest        = "000800:$M"
$EffectSelf   = "000801:$M"
$EffectTarget = "000802:$M"
$SpellSelf    = "000803:$M"
$SpellTarget  = "000804:$M"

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
  Description: 'Two spells: Whiterun Gear (Self) and Whiterun Gear (Target) equip the full Whiterun guard kit, the Whiterun Guard''s Shield and an Elven Mace.'
  MasterReferences:
  - Master: Skyrim.esm
    FileSize: 0
  INTV: 1
"@

# Not hostile and not detrimental: the target is not angered and nobody calls it an attack.
# Not hostile and not detrimental: an NPC you kit out is not angered and nobody calls it an attack.
Put "MagicEffects\LWWhiterunGear_EffectSelf - 000801_$M.yaml" @"
FormKey: $EffectSelf
EditorID: LWWhiterunGear_EffectSelf
VirtualMachineAdapter:
  Scripts:
  - Name: LWWhiterunGear_Effect
Name:
  TargetLanguage: English
  Value: Whiterun Gear
Flags:
- NoDuration
- NoMagnitude
- NoArea
- Painless
- NoHitEvent
MagicSkill: Conjuration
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
  Value: 'You put on the full Whiterun guard kit with the Whiterun Guard''s Shield and an Elven Mace.'
"@

Put "MagicEffects\LWWhiterunGear_EffectTarget - 000802_$M.yaml" @"
FormKey: $EffectTarget
EditorID: LWWhiterunGear_EffectTarget
VirtualMachineAdapter:
  Scripts:
  - Name: LWWhiterunGear_Effect
Name:
  TargetLanguage: English
  Value: Whiterun Gear
Flags:
- NoDuration
- NoMagnitude
- NoArea
- Painless
- NoHitEvent
MagicSkill: Conjuration
Archetype:
  MutagenObjectType: MagicEffectArchetype
  Type: Script
CastType: FireAndForget
TargetType: TargetActor
DualCastScale: 1
CastingSoundLevel: Silent
Sounds: []
Description:
  TargetLanguage: English
  Value: 'The person you cast this at puts on the full Whiterun guard kit with the Whiterun Guard''s Shield and an Elven Mace.'
"@

Put "Spells\LWWhiterunGear_SpellSelf - 000803_$M.yaml" @"
FormKey: $SpellSelf
EditorID: LWWhiterunGear_SpellSelf
Name:
  TargetLanguage: English
  Value: Whiterun Gear (Self)
EquipmentType: 013F44:Skyrim.esm
Description:
  TargetLanguage: English
  Value: ''
BaseCost: 0
Flags:
- ManualCostCalc
Type: Spell
CastType: FireAndForget
TargetType: Self
Effects:
- BaseEffect: $EffectSelf
  Data:
    Duration: 0
"@

Put "Spells\LWWhiterunGear_SpellTarget - 000804_$M.yaml" @"
FormKey: $SpellTarget
EditorID: LWWhiterunGear_SpellTarget
Name:
  TargetLanguage: English
  Value: Whiterun Gear (Target)
EquipmentType: 013F44:Skyrim.esm
Description:
  TargetLanguage: English
  Value: ''
BaseCost: 0
Flags:
- ManualCostCalc
Type: Spell
CastType: FireAndForget
TargetType: TargetActor
Range: 3000
Effects:
- BaseEffect: $EffectTarget
  Data:
    Duration: 0
"@

Put "Quests\LWWhiterunGear_Quest - 000800_$M.yaml" @"
FormKey: $Quest
EditorID: LWWhiterunGear_Quest
VirtualMachineAdapter:
  Scripts:
  - Name: LWWhiterunGear_Quest
    Properties:
    - MutagenObjectType: ScriptObjectProperty
      Name: GearSelf
      Object: $SpellSelf
    - MutagenObjectType: ScriptObjectProperty
      Name: GearTarget
      Object: $SpellTarget
  Versioning:
  - Break0
  ExtraBindDataVersion: 0
  FileName: ''
Flags:
- StartGameEnabled
- RunOnce
Priority: 10
"@
