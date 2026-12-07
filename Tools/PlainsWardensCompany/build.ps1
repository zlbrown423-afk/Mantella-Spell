# Builds PlainsWardensCompany on the play PC: YAML -> ESP (Spriggit), .psc -> .pex (Papyrus Compiler), then a
# Vortex-installable zip. Same tools and paths as LWStewardLedger\build.ps1. Masters: Skyrim.esm only.
$ErrorActionPreference = 'Stop'
$here     = $PSScriptRoot
$spriggit = 'D:\ModdingTools\Spriggit\Spriggit.CLI.exe'
$compiler = 'C:\Program Files (x86)\Steam\steamapps\common\Skyrim Special Edition\Papyrus Compiler\PapyrusCompiler.exe'
$vanilla  = 'D:\ModdingTools\VanillaScripts\Source\Scripts'
$gameData = 'D:\SteamLibrary\steamapps\common\SkyrimVR\Data'
$version  = '0.1.0'
$name     = 'PlainsWardensCompany'
# SKSE sources (Form.SendModEvent, RegisterForModEvent, GetFormFromFile...) come from the game's Data folder when
# the vanilla set lacks them. FavorDialogueScript (the brawl) is vanilla.
$skse     = "$gameData\Scripts\Source"
$importList = @((Join-Path $here 'Source\Scripts'))
if (!(Test-Path "$vanilla\ModEvent.psc") -and (Test-Path "$skse\ModEvent.psc")) { $importList += $skse }
$importList += $vanilla
$imports  = $importList -join ';'

$env:DOTNET_ROOT = 'D:\ModdingTools\dotnet'
$env:PATH = "D:\ModdingTools\dotnet;$env:PATH"
$env:DOTNET_CLI_TELEMETRY_OPTOUT = '1'

& (Join-Path $here 'build_yaml.ps1') | Out-Null

$build = Join-Path $here 'Build'
New-Item -ItemType Directory -Force $build | Out-Null
& $spriggit deserialize -i (Join-Path $here 'Plugin') -o (Join-Path $build "$name.esp")
if ($LASTEXITCODE -ne 0) { throw "Spriggit failed ($LASTEXITCODE)" }
# Round trip: what Spriggit wrote must read back with the same records (catches YAML keys it silently ignored).
$round = Join-Path $build 'roundtrip'
if (Test-Path $round) { Remove-Item $round -Recurse -Force }
# Compare Plugin\ with Build\roundtrip\ by hand (or with tests\check_plugin.py --roundtrip); a warning only.
& $spriggit serialize --InputPath (Join-Path $build "$name.esp") --OutputPath $round --GameRelease SkyrimVR --PackageName Spriggit.Yaml.Skyrim --PackageVersion 0.41.0
if ($LASTEXITCODE -ne 0) { Write-Warning "Spriggit round trip did not run ($LASTEXITCODE); the ESP itself was built" }

$src = Join-Path $here 'Source\Scripts'
$pex = Join-Path $here 'Scripts'
New-Item -ItemType Directory -Force $pex | Out-Null
Push-Location $env:TEMP
try {
    foreach ($s in 'LWFT_Quest.psc', 'LWFT_PlayerAlias.psc', 'LWFT_SoldierAlias.psc', 'LWFT_BusinessEffect.psc') {
        & $compiler (Join-Path $src $s) "-f=$vanilla\TESV_Papyrus_Flags.flg" "-i=$imports" "-o=$pex"
        if ($LASTEXITCODE -ne 0) { throw "Papyrus compile failed for $s ($LASTEXITCODE)" }
    }
} finally { Pop-Location }

$stage = Join-Path $here "Dist\stage-$version"
New-Item -ItemType Directory -Force "$stage\Scripts\Source" | Out-Null
Copy-Item (Join-Path $build "$name.esp") $stage -Force
Copy-Item "$pex\LWFT_*.pex" "$stage\Scripts" -Force
Copy-Item "$src\LWFT_*.psc" "$stage\Scripts\Source" -Force
$zip = Join-Path $here "Dist\$name-$version.zip"
if (Test-Path $zip) { Remove-Item $zip -Force }
Compress-Archive -Path "$stage\*" -DestinationPath $zip
Get-Item $zip | Select-Object FullName, Length
