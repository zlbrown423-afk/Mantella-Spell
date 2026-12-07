# Generates the Spriggit YAML source for PlainsWardensCompany.esp into .\Plugin (same layout as LWStewardLedger).
# Masters: Skyrim.esm only. Every vanilla form below was checked on the play PC (firstten-scan, 2026-12-07).
$ErrorActionPreference = 'Stop'
$root = Join-Path $PSScriptRoot 'Plugin'
if (Test-Path $root) { Remove-Item $root -Recurse -Force }
$utf8 = New-Object Text.UTF8Encoding($false)
$M = 'PlainsWardensCompany.esp'

function Put($rel, $text) {
    $path = Join-Path $root $rel
    New-Item -ItemType Directory -Force (Split-Path $path) | Out-Null
    [IO.File]::WriteAllText($path, $text.Replace("`r`n", "`n"), $utf8)
}
function Q($s) { return "'" + $s.Replace("'", "''") + "'" }

$Quest    = "000800:$M"
$Faction  = "000801:$M"
$Globals  = [ordered]@{
    'LWFT_PricePerSet'  = @('000802', 'GlobalShort', '0')      # 0 = from the items' values x LabourMult
    'LWFT_LabourMult'   = @('000803', 'GlobalFloat', '1.25')
    'LWFT_LeadDays'     = @('000804', 'GlobalFloat', '7')
    'LWFT_MatsDiscount' = @('000805', 'GlobalFloat', '0.25')
    'LWFT_HaggleMax'    = @('000806', 'GlobalFloat', '0.15')
    'LWFT_Notify'       = @('000807', 'GlobalShort', '1')
    'LWFT_Camp'         = @('000808', 'GlobalShort', '1')       # 0 = the company leaves the muster ground's camp
}
$QuoteMenu = "000809:$M"
$BizMenu   = "00080A:$M"
$SoldMenu  = "00080B:$M"
$PayMenu   = "00080C:$M"
$RingMenu  = "00080D:$M"
$Effect    = "00080E:$M"
$Power     = "00080F:$M"
$CampPkg   = "000820:$M"

$Skyrim = @{
    Player = '000014:Skyrim.esm'; PlayerFaction = '000DB1:Skyrim.esm'; GuardWhiterun = '02BE39:Skyrim.esm'
    Imperial = '013744:Skyrim.esm'; Breton = '013741:Skyrim.esm'; Nord = '013746:Skyrim.esm'
    ClassLegion = '01327F:Skyrim.esm'; ClassSons = '013280:Skyrim.esm'; Sandbox = '0BFB6B:Skyrim.esm'
}

# The ten (MantellaExtension livingworld/company/data/company.json, same order and form IDs). Each takes his
# face, voice and build from a vanilla NPC that has FaceGen (Template + Use Traits), so no new FaceGen is needed.
$Soldiers = @(
    @('000810', 'LWFT_MariusAvitus',     'Marius Avitus',     'Marius',   'Imperial', 'legion', '01FC5D'),  # EncSoldierImperialTemplate
    @('000811', 'LWFT_TavianCorvo',      'Tavian Corvo',      'Tavian',   'Imperial', 'legion', '1065F0'),  # WERoadCourierImperial
    @('000812', 'LWFT_AldricFenwyn',     'Aldric Fenwyn',     'Aldric',   'Breton',   'legion', '0457F6'),  # TreasCorpseCommonerBretonMale
    @('000813', 'LWFT_SeverusJunianus',  'Severus Junianus',  'Severus',  'Imperial', 'legion', '045BE0'),  # EncSiegeImperialArcherTemplate
    @('000814', 'LWFT_OskarHrafnsson',   'Oskar Hrafnsson',   'Oskar',    'Nord',     'legion', '10A1AA'),  # MQ101ImperialSoldierUnaggressive02
    @('000815', 'LWFT_HrolfgarIceBrow',  'Hrolfgar Ice-Brow', 'Hrolfgar', 'Nord',     'sons',   '0467BB'),  # MQ101StormcloakPrisonerMale
    @('000816', 'LWFT_EskilRimeHand',    'Eskil Rime-Hand',   'Eskil',    'Nord',     'sons',   '0C4409'),  # MS09Geirlund
    @('000817', 'LWFT_ArnvidUlfarsson',  'Arnvid Ulfarsson',  'Arnvid',   'Nord',     'sons',   '073FBE'),  # EncHunter00Template
    @('000818', 'LWFT_SigvaldElkRunner', 'Sigvald Elk-Runner','Sigvald',  'Nord',     'sons',   '045BE4'),  # EncSiegeSonsArcherTemplate
    @('000819', 'LWFT_BjarkeColdwater',  'Bjarke Coldwater',  'Bjarke',   'Nord',     'sons',   '039CF4')   # EncBandit00Template
)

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
  Description: 'The First Ten: the Whiterun Company of the Plains Wardens, five Legion and five Stormcloak soldiers (Phase B: commission, muster, rings, first lesson).'
  MasterReferences:
  - Master: Skyrim.esm
    FileSize: 0
  INTV: 1
"@

# ---- faction: friends with the player and Whiterun's guard; in no crime faction and no civil-war faction ----
Put "Factions\LWFT_CompanyFaction - 000801_$M.yaml" @"
FormKey: $Faction
EditorID: LWFT_CompanyFaction
Name:
  TargetLanguage: English
  Value: Whiterun Company
Relations:
- Target: $($Skyrim.PlayerFaction)
  Reaction: Friend
- Target: $($Skyrim.GuardWhiterun)
  Reaction: Friend
Flags:
- HiddenFromPC
CrimeValues:
  Arrest: True
  AttackOnSight: True
VendorValues: {}
"@

foreach ($g in $Globals.GetEnumerator()) {
    $id, $type, $value = $g.Value
    Put "Globals\$($g.Key) - $($id)_$M.yaml" @"
MutagenObjectType: $type
FormKey: $($id):$M
EditorID: $($g.Key)
Data: $value
"@
}

function Menu($form, $edid, $text, $buttons) {
    $b = ($buttons | ForEach-Object { "- Text:`n    TargetLanguage: English`n    Value: $(Q $_)" }) -join "`n"
    $id = $form.Split(':')[0]
    Put "Messages\$edid - $($id)_$M.yaml" @"
FormKey: $form
EditorID: $edid
Description:
  TargetLanguage: English
  Value: $(Q $text)
Flags:
- MessageBox
MenuButtons:
$b
"@
}
Menu $QuoteMenu 'LWFT_QuoteMenu' 'Adrianne Avenicci: "Ten sets of Whiterun plate, shields and steel swords, five silver rings and five gold. %.0f gold, ready in %.0f days. Half now, half when you collect."' @('Accept', 'Accept, with my own steel', 'Haggle', 'Decline')
Menu $BizMenu 'LWFT_BusinessMenu' 'The Whiterun Company. What needs doing?' @('Status', 'Commission', 'Muster', 'Address', 'Training', 'Close')
Menu $SoldMenu 'LWFT_SoldierMenu' 'One of the First Ten.' @('Inspect', 'Present armour', 'Present a ring', 'Close')
Menu $PayMenu 'LWFT_PayMenu' 'Adrianne Avenicci: "All ten sets are done. The balance is %.0f gold."' @('Pay and inspect', 'Not now')
Menu $RingMenu 'LWFT_RingMenu' 'Which ring? (%.0f silver and %.0f gold left)' @('Silver ring', 'Gold ring', 'Cancel')

Put "MagicEffects\LWFT_BusinessEffect - 00080E_$M.yaml" @"
FormKey: $Effect
EditorID: LWFT_BusinessEffect
VirtualMachineAdapter:
  Scripts:
  - Name: LWFT_BusinessEffect
    Properties:
    - MutagenObjectType: ScriptObjectProperty
      Name: Main
      Object: $Quest
Name:
  TargetLanguage: English
  Value: Company Business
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
  Value: 'The business of the Whiterun Company: the armour commission, the muster, the address and the training.'
"@

Put "Spells\LWFT_BusinessPower - 00080F_$M.yaml" @"
FormKey: $Power
EditorID: LWFT_BusinessPower
Name:
  TargetLanguage: English
  Value: Company Business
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

# ---- the camp: sandbox around the muster ground (alias 11), while LWFT_Camp is 1. Same template as LWFreedPrisoner.
$sandboxBools = @(@(14, $false), @(1, $true), @(3, $true), @(4, $true), @(5, $true), @(6, $true), @(31, $true), @(7, $true), @(25, $false), @(27, $false))
$boolYaml = ($sandboxBools | ForEach-Object {
    $line = "- Key: $($_[0])`n  Value:`n    MutagenObjectType: PackageDataBool"
    if ($_[1]) { $line += "`n    Data: True" }
    $line
}) -join "`n"
Put "Packages\LWFT_CampPkg - 000820_$M.yaml" @"
FormKey: $CampPkg
EditorID: LWFT_CampPkg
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
Conditions:
- MutagenObjectType: ConditionFloat
  Data:
    MutagenObjectType: GetGlobalValueConditionData
    Global: 000808:$M
  ComparisonValue: 1
OwnerQuest: $Quest
PackageTemplate: 01C254:Skyrim.esm
DataInputVersion: 32
Data:
- Key: 0
  Value:
    MutagenObjectType: PackageDataLocation
    Location:
      Target:
        MutagenObjectType: LocationFallback
        Type: AliasForReference
        Data: 11
      Radius: 1500
$boolYaml
- Key: 29
  Value:
    MutagenObjectType: PackageDataFloat
    Data: 50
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

# ---- the ten soldiers -------------------------------------------------------------------------------------
$skills = 'OneHanded','TwoHanded','Archery','Block','Smithing','HeavyArmor','LightArmor','Pickpocket','Lockpicking','Sneak','Alchemy','Speech','Alteration','Conjuration','Destruction','Illusion','Restoration','Enchanting'
$skillValues  = ($skills | ForEach-Object { "  - Key: $_`n    Value: 15" }) -join "`n"
$skillOffsets = ($skills | ForEach-Object { "  - Key: $_`n    Value: 0" }) -join "`n"
foreach ($s in $Soldiers) {
    $id, $edid, $name, $short, $race, $side, $tmpl = $s
    $raceForm = $Skyrim[$race]
    $class = if ($side -eq 'legion') { $Skyrim.ClassLegion } else { $Skyrim.ClassSons }
    Put "Npcs\$edid - $($id)_$M.yaml" @"
FormKey: $($id):$M
EditorID: $edid
ObjectBounds:
  First: -22, -14, 0
  Second: 22, 14, 128
Configuration:
  Flags:
  - AutoCalcStats
  - Unique
  - Protected
  Level:
    MutagenObjectType: NpcLevel
    Level: 12
  SpeedMultiplier: 100
  DispositionBase: 35
  TemplateFlags:
  - Traits
Factions:
- Faction: $Faction
  Rank: 0
Race: $raceForm
AttackRace: $raceForm
Template: $($tmpl):Skyrim.esm
AIData:
  Aggression: Unaggressive
  Confidence: Brave
  EnergyLevel: 50
  Responsibility: NoCrime
  Assistance: HelpsFriendsAndAllies
Packages:
- $($Skyrim.Sandbox)
Class: $class
Name:
  TargetLanguage: English
  Value: $(Q $name)
ShortName:
  TargetLanguage: English
  Value: $short
PlayerSkills:
  SkillValues:
$skillValues
  SkillOffsets:
$skillOffsets
  Health: 0
  Magicka: 0
  Stamina: 0
Height: 1
Weight: 50
"@
}

# ---- the quest ------------------------------------------------------------------------------------------
$props = @(
    @('PlayerRef', $Skyrim.Player), @('CompanyFaction', $Faction), @('BusinessPower', $Power),
    @('QuoteMenu', $QuoteMenu), @('BusinessMenu', $BizMenu), @('SoldierMenu', $SoldMenu),
    @('PayMenu', $PayMenu), @('RingMenu', $RingMenu)
)
foreach ($g in $Globals.GetEnumerator()) { $props += , @($g.Key, "$($g.Value[0]):$M") }
$propYaml = ($props | ForEach-Object { "    - MutagenObjectType: ScriptObjectProperty`n      Name: $($_[0])`n      Object: $($_[1])" }) -join "`n"

$aliasVm = New-Object System.Collections.Generic.List[string]
$aliasVm.Add(@"
  - Property:
      Name: ''
      Object: $Quest
      Alias: 0
    Scripts:
    - Name: LWFT_PlayerAlias
      Properties:
      - MutagenObjectType: ScriptObjectProperty
        Name: Main
        Object: $Quest
"@)
$aliases = New-Object System.Collections.Generic.List[string]
$aliases.Add(@"
- Name: Player
  Flags:
  - AllowReserved
  ForcedReference: $($Skyrim.Player)
  VoiceTypes: Null
"@)
for ($i = 1; $i -le 10; $i++) {
    $aliasVm.Add(@"
  - Property:
      Name: ''
      Object: $Quest
      Alias: $i
    Scripts:
    - Name: LWFT_SoldierAlias
      Properties:
      - MutagenObjectType: ScriptObjectProperty
        Name: Main
        Object: $Quest
"@)
    $aliases.Add(@"
- ID: $i
  Name: Soldier$('{0:D2}' -f $i)
  Flags:
  - Optional
  - AllowReserved
  PackageData:
  - $CampPkg
  VoiceTypes: Null
"@)
}
$aliases.Add(@"
- ID: 11
  Name: MusterGround
  Flags:
  - Optional
  - AllowReserved
  VoiceTypes: Null
- ID: 12
  Name: Instructor
  Flags:
  - Optional
  - AllowReserved
  PackageData:
  - $CampPkg
  VoiceTypes: Null
"@)

$log = [ordered]@{
    10  = @('Jarl Balgruuf has given me leave to raise a company of ten for Whiterun: five men of the Legion and five Stormcloaks, under one banner. First they need armour. Adrianne Avenicci at Warmaiden''s can make it.', 'Commission ten sets of armour and the rings from Adrianne Avenicci')
    20  = @('Adrianne took the commission and half the price. The armour is on her anvil.', 'Wait for Adrianne to finish the armour')
    30  = @('Adrianne sent word: the company''s armour is ready.', 'Pay the balance and inspect the armour at Warmaiden''s')
    40  = @('The armour passed inspection. Adrianne will cart it to the muster.', 'Muster the company outdoors in Whiterun Hold (Company Business)')
    50  = @('The First Ten stood to for the first time: five in Legion kit, five in Stormcloak blue, eyeing each other.', 'Present each man his armour and his ring')
    60  = @('Every man wears Whiterun''s plate, and a silver or a gold ring that says where he came from.', 'Address the company')
    70  = @('I spoke to the company. Now they need an instructor, and Idolaf Battle-Born has opinions about soldiers.', 'Ask Idolaf Battle-Born to train the company')
    80  = @('Idolaf came to the muster ground. Before he teaches my men anything, he wants to see what their commander is made of.', 'Face Idolaf at the muster ground (Company Business: Training)')
    100 = @('Idolaf has given his first lesson, with his fists. The company saw it. What comes next is training.', $null)
}
$stages = New-Object System.Collections.Generic.List[string]
$objectives = New-Object System.Collections.Generic.List[string]
foreach ($e in $log.GetEnumerator()) {
    $k = $e.Key
    $stages.Add(@"
- Index: $k
  LogEntries:
  - Entry:
      TargetLanguage: English
      Value: $(Q $e.Value[0])
"@)
    if ($e.Value[1]) {
        $objectives.Add(@"
- Index: $k
  DisplayText:
    TargetLanguage: English
    Value: $(Q $e.Value[1])
"@)
    }
}
$objectives.Add(@"
- Index: 75
  DisplayText:
    TargetLanguage: English
    Value: 'Meet Idolaf at the muster ground at 8 in the morning'
"@)

Put "Quests\LWFT_Quest - 000800_$M.yaml" @"
FormKey: $Quest
EditorID: LWFT_Quest
VirtualMachineAdapter:
  Scripts:
  - Name: LWFT_Quest
    Properties:
$propYaml
  FileName: ''
  Aliases:
$([string]::Join("`n", $aliasVm))
Name:
  TargetLanguage: English
  Value: The First Ten
Flags:
- StartGameEnabled
Priority: 40
Type: SideQuest
Stages:
$([string]::Join("`n", $stages))
Objectives:
$([string]::Join("`n", $objectives))
NextAliasID: 13
Aliases:
$([string]::Join("`n", $aliases))
"@

Get-ChildItem $root -Recurse -File | ForEach-Object { $_.FullName.Substring($root.Length + 1) }
