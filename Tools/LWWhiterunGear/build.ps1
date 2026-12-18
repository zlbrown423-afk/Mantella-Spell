# Builds LWWhiterunGear on the play PC: YAML -> ESP (Spriggit), .psc -> .pex (Papyrus Compiler), then a
# Vortex-installable zip. Same tools and paths as D:\ModdingTools\LWAskLead\build.ps1.
$ErrorActionPreference = 'Stop'
$here     = $PSScriptRoot
$spriggit = 'D:\ModdingTools\Spriggit\Spriggit.CLI.exe'
$compiler = 'C:\Program Files (x86)\Steam\steamapps\common\Skyrim Special Edition\Papyrus Compiler\PapyrusCompiler.exe'
$vanilla  = 'D:\ModdingTools\VanillaScripts\Source\Scripts'
$version  = '0.1.0'
# Actor.GetWornForm (SKSE) is needed; put SKSE's sources ahead of vanilla when the vanilla Actor.psc lacks it
$skse     = 'D:\SteamLibrary\steamapps\common\SkyrimVR\Data\Scripts\Source'
$importList = @((Join-Path $here 'Source\Scripts'))
if (!(Select-String -Path "$vanilla\Actor.psc" -Pattern 'GetWornForm' -Quiet) -and (Test-Path "$skse\Actor.psc")) { $importList += $skse }
$importList += $vanilla
$imports  = $importList -join ';'

$env:DOTNET_ROOT = 'D:\ModdingTools\dotnet'
$env:PATH = "D:\ModdingTools\dotnet;$env:PATH"
$env:DOTNET_CLI_TELEMETRY_OPTOUT = '1'

# check every hard-coded Skyrim.esm form ID against the game's own Skyrim.esm first
$esm = 'D:\SteamLibrary\steamapps\common\SkyrimVR\Data\Skyrim.esm'
# the PATH "python" on the play PC is the Microsoft Store stub, so prefer a real interpreter
$py = @('D:\ModdingTools\MantellaForks\venv\Scripts\python.exe', 'D:\ModdingTools\Python311\pkg\tools\python.exe') |
    Where-Object { Test-Path $_ } | Select-Object -First 1
if (!$py) { $py = (Get-Command python -ErrorAction SilentlyContinue).Source }
if ($py -and (Test-Path $esm)) {
    & $py -I (Join-Path $here 'tests\verify_ids.py') $esm
    if ($LASTEXITCODE -ne 0) { throw 'Form ID check against Skyrim.esm failed' }
}

& (Join-Path $here 'build_yaml.ps1') | Out-Null

$build = Join-Path $here 'Build'
New-Item -ItemType Directory -Force $build | Out-Null
& $spriggit deserialize -i (Join-Path $here 'Plugin') -o (Join-Path $build 'LWWhiterunGear.esp')
if ($LASTEXITCODE -ne 0) { throw "Spriggit failed ($LASTEXITCODE)" }

$src = Join-Path $here 'Source\Scripts'
$pex = Join-Path $here 'Scripts'
New-Item -ItemType Directory -Force $pex | Out-Null
Push-Location $env:TEMP
try {
    foreach ($name in 'LWWhiterunGear_Quest.psc', 'LWWhiterunGear_Effect.psc') {
        & $compiler (Join-Path $src $name) "-f=$vanilla\TESV_Papyrus_Flags.flg" "-i=$imports" "-o=$pex"
        if ($LASTEXITCODE -ne 0) { throw "Papyrus compile failed for $name ($LASTEXITCODE)" }
    }
} finally { Pop-Location }

$stage = Join-Path $here "Dist\stage-$version"
New-Item -ItemType Directory -Force "$stage\Scripts\Source" | Out-Null
Copy-Item (Join-Path $build 'LWWhiterunGear.esp') $stage -Force
Copy-Item "$pex\LWWhiterunGear_*.pex" "$stage\Scripts" -Force
Copy-Item "$src\LWWhiterunGear_*.psc" "$stage\Scripts\Source" -Force
$zip = Join-Path $here "Dist\LWWhiterunGear-$version.zip"
if (Test-Path $zip) { Remove-Item $zip -Force }
Compress-Archive -Path "$stage\*" -DestinationPath $zip
Get-Item $zip | Select-Object FullName, Length
