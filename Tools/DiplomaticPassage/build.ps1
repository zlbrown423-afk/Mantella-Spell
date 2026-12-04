# Builds Diplomatic Passage on the play PC: YAML -> ESP (Spriggit), .psc -> .pex (Papyrus Compiler), then a
# Vortex-installable zip in Dist\. Same tools and paths as LWTerritory\build.ps1. Vanilla scripts only: no SKSE
# sources are imported, so a compile error naming an SKSE function means something slipped in.
$ErrorActionPreference = 'Stop'
$here     = $PSScriptRoot
$name     = 'DiplomaticPassage'
$version  = '0.1.0'
$spriggit = 'D:\ModdingTools\Spriggit\Spriggit.CLI.exe'
$compiler = 'C:\Program Files (x86)\Steam\steamapps\common\Skyrim Special Edition\Papyrus Compiler\PapyrusCompiler.exe'
$vanilla  = 'D:\ModdingTools\VanillaScripts\Source\Scripts'

$env:DOTNET_ROOT = 'D:\ModdingTools\dotnet'
$env:PATH = "D:\ModdingTools\dotnet;$env:PATH"
$env:DOTNET_CLI_TELEMETRY_OPTOUT = '1'

& (Join-Path $here 'build_yaml.ps1') | Out-Null

$build = Join-Path $here 'Build'
New-Item -ItemType Directory -Force $build | Out-Null
& $spriggit deserialize -i (Join-Path $here 'Plugin') -o (Join-Path $build "$name.esp")
if ($LASTEXITCODE -ne 0) { throw "Spriggit failed ($LASTEXITCODE)" }

$src = Join-Path $here 'Source\Scripts'
$pex = Join-Path $here 'Scripts'
New-Item -ItemType Directory -Force $pex | Out-Null
Push-Location $env:TEMP
try {
    # the quest script first: every other script uses its type
    $order = @('DP_QuestScript.psc') + (Get-ChildItem $src -Filter 'DP_*.psc' | Where-Object Name -ne 'DP_QuestScript.psc' | ForEach-Object Name)
    foreach ($f in $order) {
        & $compiler (Join-Path $src $f) "-f=$vanilla\TESV_Papyrus_Flags.flg" "-i=$src;$vanilla" "-o=$pex"
        if ($LASTEXITCODE -ne 0) { throw "Papyrus compile failed for $f ($LASTEXITCODE)" }
    }
} finally { Pop-Location }

$stage = Join-Path $here "Dist\stage-$version"
if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
New-Item -ItemType Directory -Force "$stage\Scripts\Source" | Out-Null
Copy-Item (Join-Path $build "$name.esp") $stage -Force
Copy-Item "$pex\DP_*.pex" "$stage\Scripts" -Force
Copy-Item "$src\DP_*.psc" "$stage\Scripts\Source" -Force
$zip = Join-Path $here "Dist\$name-$version.zip"
if (Test-Path $zip) { Remove-Item $zip -Force }
Compress-Archive -Path "$stage\*" -DestinationPath $zip
Get-Item $zip | Select-Object FullName, Length
