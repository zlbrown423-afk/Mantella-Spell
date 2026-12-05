# Generates the Spriggit YAML source for DiplomaticPassage.esp into .\Plugin.
# Standalone mod: master Skyrim.esm only, no SKSE, no Mantella dependency. Record layout follows LWSitDown and
# LWFreedPrisoner (built and run on the play PC); alias scripts, alias factions and alias fill conditions were
# checked by a Spriggit round trip (tests/check_plugin.py). No 'Versioning: Break0' on the quests: that marks a
# script block that ends before the fragment section, and Mutagen then drops the alias scripts.
$ErrorActionPreference = 'Stop'
$root = Join-Path $PSScriptRoot 'Plugin'
if (Test-Path $root) { Remove-Item $root -Recurse -Force }
$utf8 = New-Object Text.UTF8Encoding($false)
$M = 'DiplomaticPassage.esp'

function Put($rel, $text) {
    $rel = $rel.Replace('\', [IO.Path]::DirectorySeparatorChar)
    $path = Join-Path $root $rel
    New-Item -ItemType Directory -Force (Split-Path $path) | Out-Null
    [IO.File]::WriteAllText($path, $text.Replace("`r`n", "`n"), $utf8)
}

# ---- form ids -------------------------------------------------------------------------------------------
$Quest        = "000800:$M"
$SessionQuest = "000801:$M"
$ScanQuest    = "000802:$M"
$DelegateFac  = "000803:$M"
$HostFac      = "000804:$M"
$ZoneFac      = "000805:$M"
$ZoneQuest    = "000806:$M"
$Whitelist    = "000807:$M"
$Blacklist    = "000808:$M"
$EffRadius    = "000814:$M"
$SpRadius     = "000824:$M"
$GZoneFeet    = "000835:$M"
$GCalmZone    = "000836:$M"
$EffPassage   = "000810:$M"
$EffDesignate = "000811:$M"
$EffDelegation= "000812:$M"
$EffEnd       = "000813:$M"
$SpPassage    = "000820:$M"
$SpDesignate  = "000821:$M"
$SpDelegation = "000822:$M"
$SpEnd        = "000823:$M"
$GCalmDeleg   = "000830:$M"
$GCalmHosts   = "000831:$M"
$GRadius      = "000832:$M"
$GMaxHours    = "000833:$M"
$GDebug       = "000834:$M"

# vanilla (Skyrim.esm), verified against UESP faction tables; see README "How the hostility works"
$PlayerRef      = '000014:Skyrim.esm'
$CWImperial     = '02BF9A:Skyrim.esm'
$CWSons         = '02BF9B:Skyrim.esm'

$DelegateSlots = 20    # session aliases 0..19   = protected delegates
$HostSlots     = 40    # session aliases 20..59  = nearby Imperial / Stormcloak personnel (counterparts)
$ScanSlots     = 40    # scan aliases 0..39
$ZoneSlots     = 40    # zone aliases 0..39 = people inside the diplomatic radius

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
  Description: 'Diplomatic Passage: temporary, reversible safe conduct between registered Imperial and Stormcloak delegates. Nobody changes faction; no global peace.'
  MasterReferences:
  - Master: Skyrim.esm
    FileSize: 0
  INTV: 1
"@

# ---- globals (settings, change with "set DP_xxx to N" in the console) -----------------------------------
function GlobalYaml($fk, $edid, $type, $value) {
    "MutagenObjectType: $type`nFormKey: $fk`nEditorID: $edid`nData: $value`n"
}
Put "Globals\DP_CalmDelegates - 000830_$M.yaml"  (GlobalYaml $GCalmDeleg 'DP_CalmDelegates' 'GlobalShort' 1)
Put "Globals\DP_CalmHosts - 000831_$M.yaml"      (GlobalYaml $GCalmHosts 'DP_CalmHosts' 'GlobalShort' 0)
Put "Globals\DP_ScanRadius - 000832_$M.yaml"     (GlobalYaml $GRadius 'DP_ScanRadius' 'GlobalFloat' 6000)
Put "Globals\DP_MaxHours - 000833_$M.yaml"       (GlobalYaml $GMaxHours 'DP_MaxHours' 'GlobalFloat' 0)
Put "Globals\DP_Debug - 000834_$M.yaml"          (GlobalYaml $GDebug 'DP_Debug' 'GlobalShort' 0)
Put "Globals\DP_ZoneRadiusFeet - 000835_$M.yaml" (GlobalYaml $GZoneFeet 'DP_ZoneRadiusFeet' 'GlobalFloat' 150)
Put "Globals\DP_CalmZone - 000836_$M.yaml"       (GlobalYaml $GCalmZone 'DP_CalmZone' 'GlobalShort' 0)

# ---- whitelist / blacklist for the diplomatic radius (actors or their base records) -----------------------
Put "FormLists\DP_Whitelist - 000807_$M.yaml" @"
FormKey: $Whitelist
EditorID: DP_Whitelist
"@
Put "FormLists\DP_Blacklist - 000808_$M.yaml" @"
FormKey: $Blacklist
EditorID: DP_Blacklist
"@

# ---- factions -------------------------------------------------------------------------------------------
# Added ONLY through the session quest's aliases, so the engine takes them away again when an alias is cleared
# or the quest stops. They never replace a vanilla faction. Same pattern as vanilla CWScript.pacifyAliasForSurrender,
# which adds a surrendering soldier to CWSurrenderTemporaryAllies (Ally of both CW factions) and leaves them in
# CWSonsFactionNPC / CWImperialFactionNPC. Delegates are allies of each other, of hosts and of radius members.
# Hosts are deliberately NOT allied with each other: an Imperial guard and an unregistered Stormcloak stay enemies.
Put "Factions\DP_DelegateFaction - 000803_$M.yaml" @"
FormKey: $DelegateFac
EditorID: DP_DelegateFaction
Name:
  TargetLanguage: English
  Value: Diplomatic delegation
Relations:
- Target: $DelegateFac
  Reaction: Ally
- Target: $HostFac
  Reaction: Ally
- Target: $ZoneFac
  Reaction: Ally
Flags:
- HiddenFromPC
CrimeValues:
  StealMult: 1
"@

# Everyone inside the diplomatic radius: allies of each other and of delegates, nothing else. Members of the
# zone keep fighting creatures, bandits and anyone outside the zone exactly as before.
Put "Factions\DP_ZoneFaction - 000805_$M.yaml" @"
FormKey: $ZoneFac
EditorID: DP_ZoneFaction
Name:
  TargetLanguage: English
  Value: Diplomatic radius
Relations:
- Target: $DelegateFac
  Reaction: Ally
- Target: $ZoneFac
  Reaction: Ally
Flags:
- HiddenFromPC
CrimeValues:
  StealMult: 1
"@

Put "Factions\DP_HostFaction - 000804_$M.yaml" @"
FormKey: $HostFac
EditorID: DP_HostFaction
Name:
  TargetLanguage: English
  Value: Diplomatic hosts
Relations:
- Target: $DelegateFac
  Reaction: Ally
Flags:
- HiddenFromPC
CrimeValues:
  StealMult: 1
"@

# ---- magic effects + spells -----------------------------------------------------------------------------
# Script effects, not hostile, not detrimental, no hit event: the target is never angered and no crime is seen.
function EffectYaml($fk, $edid, $script, $name, $target, $desc) {
@"
FormKey: $fk
EditorID: $edid
VirtualMachineAdapter:
  Scripts:
  - Name: $script
    Properties:
    - MutagenObjectType: ScriptObjectProperty
      Name: Main
      Object: $Quest
Name:
  TargetLanguage: English
  Value: $name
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
TargetType: $target
DualCastScale: 1
CastingSoundLevel: Silent
Sounds: []
Description:
  TargetLanguage: English
  Value: '$desc'
"@
}
function SpellYaml($fk, $edid, $name, $effect, $target, $range) {
@"
FormKey: $fk
EditorID: $edid
Name:
  TargetLanguage: English
  Value: $name
EquipmentType: 013F44:Skyrim.esm
Description:
  TargetLanguage: English
  Value: ''
BaseCost: 0
Flags:
- ManualCostCalc
Type: Spell
CastType: FireAndForget
TargetType: $target
Range: $range
Effects:
- BaseEffect: $effect
  Data:
    Duration: 0
"@
}

Put "MagicEffects\DP_PassageEffect - 000810_$M.yaml" (EffectYaml $EffPassage 'DP_PassageEffect' 'DP_PassageEffect' 'Diplomatic Passage' 'TargetActor' 'Places the person you cast this at under safe conduct: the other side will not attack them and they will not start a fight with the other side until you end it.')
Put "MagicEffects\DP_DesignateEffect - 000811_$M.yaml" (EffectYaml $EffDesignate 'DP_DesignateEffect' 'DP_DesignateEffect' 'Designate Delegate' 'TargetActor' 'Adds the person you cast this at to your delegation, or removes them if they are already in it.')
Put "MagicEffects\DP_DelegationEffect - 000812_$M.yaml" (EffectYaml $EffDelegation 'DP_DelegationEffect' 'DP_DelegationEffect' 'Delegation Safe Conduct' 'Self' 'Places every registered delegate under safe conduct. Cast again while it runs to see who is protected.')
Put "MagicEffects\DP_RadiusEffect - 000814_$M.yaml" (EffectYaml $EffRadius 'DP_RadiusEffect' 'DP_RadiusEffect' 'Diplomatic Radius' 'Self' 'Turns the diplomatic radius on or off. While on, Imperial and Stormcloak people near you will not start fights with each other; they go back to normal when they leave it.')
Put "MagicEffects\DP_EndEffect - 000813_$M.yaml" (EffectYaml $EffEnd 'DP_EndEffect' 'DP_EndEffect' 'End Safe Conduct' 'Self' 'Ends safe conduct and restores everyone to normal.')

Put "Spells\DP_PassageSpell - 000820_$M.yaml" (SpellYaml $SpPassage 'DP_PassageSpell' 'Diplomatic Passage' $EffPassage 'TargetActor' 3000)
Put "Spells\DP_DesignateSpell - 000821_$M.yaml" (SpellYaml $SpDesignate 'DP_DesignateSpell' 'Designate Delegate' $EffDesignate 'TargetActor' 3000)
Put "Spells\DP_DelegationSpell - 000822_$M.yaml" (SpellYaml $SpDelegation 'DP_DelegationSpell' 'Delegation Safe Conduct' $EffDelegation 'Self' 0)
Put "Spells\DP_RadiusSpell - 000824_$M.yaml" (SpellYaml $SpRadius 'DP_RadiusSpell' 'Diplomatic Radius' $EffRadius 'Self' 0)
Put "Spells\DP_EndSpell - 000823_$M.yaml" (SpellYaml $SpEnd 'DP_EndSpell' 'End Safe Conduct' $EffEnd 'Self' 0)

# ---- main quest: spells, roster, restore journal, load-game check -----------------------------------------
$mainProps = @(
    @('PassageSpell', $SpPassage), @('DesignateSpell', $SpDesignate), @('DelegationSpell', $SpDelegation),
    @('EndSpell', $SpEnd), @('SessionQuest', $SessionQuest), @('ScanQuest', $ScanQuest),
    @('DelegateFaction', $DelegateFac), @('HostFaction', $HostFac),
    @('CWImperialFaction', $CWImperial), @('CWSonsFaction', $CWSons),
    @('DP_CalmDelegates', $GCalmDeleg), @('DP_CalmHosts', $GCalmHosts), @('DP_ScanRadius', $GRadius),
    @('DP_MaxHours', $GMaxHours), @('DP_Debug', $GDebug),
    @('RadiusSpell', $SpRadius), @('ZoneQuest', $ZoneQuest), @('ZoneFaction', $ZoneFac),
    @('DP_Whitelist', $Whitelist), @('DP_Blacklist', $Blacklist), @('DP_ZoneRadiusFeet', $GZoneFeet),
    @('DP_CalmZone', $GCalmZone)
) | ForEach-Object { "    - MutagenObjectType: ScriptObjectProperty`n      Name: $($_[0])`n      Object: $($_[1])" }

Put "Quests\DP_Quest - 000800_$M.yaml" @"
FormKey: $Quest
EditorID: DP_Quest
VirtualMachineAdapter:
  Scripts:
  - Name: DP_QuestScript
    Properties:
$([string]::Join("`n", $mainProps))
  FileName: ''
  Aliases:
  - Property:
      Name: ''
      Object: $Quest
      Alias: 0
    Scripts:
    - Name: DP_PlayerAlias
      Properties:
      - MutagenObjectType: ScriptObjectProperty
        Name: Main
        Object: $Quest
Name:
  TargetLanguage: English
  Value: Diplomatic Passage
Flags:
- StartGameEnabled
Priority: 10
NextAliasID: 1
Aliases:
- Name: Player
  Flags:
  - AllowReserved
  ForcedReference: $PlayerRef
  VoiceTypes: Null
"@

# ---- session quest: running == safe conduct in force --------------------------------------------------------
# Aliases are filled only by script (ForceRefTo). Stopping the quest clears every alias, which removes the two
# safe-conduct factions from everyone at once: that is the built-in failsafe.
$sessAliasVm = New-Object System.Collections.Generic.List[string]
$sessAliases = New-Object System.Collections.Generic.List[string]
for ($i = 0; $i -lt ($DelegateSlots + $HostSlots); $i++) {
    $isHost = $i -ge $DelegateSlots
    $fac = if ($isHost) { $HostFac } else { $DelegateFac }
    $nm  = if ($isHost) { 'Host{0:D2}' -f ($i - $DelegateSlots) } else { 'Delegate{0:D2}' -f $i }
    $sessAliasVm.Add(@"
  - Property:
      Name: ''
      Object: $SessionQuest
      Alias: $i
    Scripts:
    - Name: DP_ProtectedAlias
      Properties:
      - MutagenObjectType: ScriptObjectProperty
        Name: Main
        Object: $Quest
"@)
    $head = if ($i -eq 0) { "- Name: $nm" } else { "- ID: $i`n  Name: $nm" }
    $sessAliases.Add(@"
$head
  Flags:
  - Optional
  - AllowReserved
  Factions:
  - $fac
  VoiceTypes: Null
"@)
}

Put "Quests\DP_SessionQuest - 000801_$M.yaml" @"
FormKey: $SessionQuest
EditorID: DP_SessionQuest
VirtualMachineAdapter:
  FileName: ''
  Aliases:
$([string]::Join("`n", $sessAliasVm))
Name:
  TargetLanguage: English
  Value: Diplomatic Passage - safe conduct
Priority: 10
NextAliasID: $($DelegateSlots + $HostSlots)
Aliases:
$([string]::Join("`n", $sessAliases))
"@

# ---- zone quest: running == diplomatic radius on ----------------------------------------------------------
$zoneAliasVm = New-Object System.Collections.Generic.List[string]
$zoneAliases = New-Object System.Collections.Generic.List[string]
for ($i = 0; $i -lt $ZoneSlots; $i++) {
    $nm = 'Zone{0:D2}' -f $i
    $zoneAliasVm.Add(@"
  - Property:
      Name: ''
      Object: $ZoneQuest
      Alias: $i
    Scripts:
    - Name: DP_ProtectedAlias
      Properties:
      - MutagenObjectType: ScriptObjectProperty
        Name: Main
        Object: $Quest
"@)
    $head = if ($i -eq 0) { "- Name: $nm" } else { "- ID: $i`n  Name: $nm" }
    $zoneAliases.Add(@"
$head
  Flags:
  - Optional
  - AllowReserved
  Factions:
  - $ZoneFac
  VoiceTypes: Null
"@)
}

Put "Quests\DP_ZoneQuest - 000806_$M.yaml" @"
FormKey: $ZoneQuest
EditorID: DP_ZoneQuest
VirtualMachineAdapter:
  FileName: ''
  Aliases:
$([string]::Join("`n", $zoneAliasVm))
Name:
  TargetLanguage: English
  Value: Diplomatic Passage - diplomatic radius
Priority: 10
NextAliasID: $ZoneSlots
Aliases:
$([string]::Join("`n", $zoneAliases))
"@

# ---- scan quest: started and stopped by the main script to list Imperial / Stormcloak people nearby ---------
# Find Matching Reference, in loaded area, closest to the player first. Condition list reads
#   (in CWImperialFaction OR in CWSonsFaction) AND not dead AND within 8000 units of the player
#   AND not already a delegate.  (Skyrim evaluates OR before AND.)
$scanConditions = @"
  Conditions:
  - MutagenObjectType: ConditionFloat
    CompareOperator: EqualTo
    Flags:
    - OR
    Data:
      MutagenObjectType: GetInFactionConditionData
      Faction: $CWImperial
    ComparisonValue: 1
  - MutagenObjectType: ConditionFloat
    CompareOperator: EqualTo
    Data:
      MutagenObjectType: GetInFactionConditionData
      Faction: $CWSons
    ComparisonValue: 1
  - MutagenObjectType: ConditionFloat
    CompareOperator: EqualTo
    Data:
      MutagenObjectType: GetDeadConditionData
    ComparisonValue: 0
  - MutagenObjectType: ConditionFloat
    CompareOperator: LessThan
    Data:
      MutagenObjectType: GetDistanceConditionData
      Target: $PlayerRef
    ComparisonValue: 8000
  - MutagenObjectType: ConditionFloat
    CompareOperator: EqualTo
    Data:
      MutagenObjectType: GetInFactionConditionData
      Faction: $DelegateFac
    ComparisonValue: 0
"@
$scanAliases = New-Object System.Collections.Generic.List[string]
for ($i = 0; $i -lt $ScanSlots; $i++) {
    $head = if ($i -eq 0) { "- Name: Scan00" } else { "- ID: $i`n  Name: Scan{0:D2}" -f $i }
    $scanAliases.Add(@"
$head
  Flags:
  - Optional
  - MatchingRefInLoadedArea
  - AllowReserved
  - MatchingRefClosest
$scanConditions
  VoiceTypes: Null
"@)
}

Put "Quests\DP_ScanQuest - 000802_$M.yaml" @"
FormKey: $ScanQuest
EditorID: DP_ScanQuest
Name:
  TargetLanguage: English
  Value: Diplomatic Passage - nearby personnel
Priority: 10
NextAliasID: $ScanSlots
Aliases:
$([string]::Join("`n", $scanAliases))
"@

Get-ChildItem $root -Recurse -File | ForEach-Object { $_.FullName.Substring($root.Length + 1) }
