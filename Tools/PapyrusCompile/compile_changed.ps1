<#
.SYNOPSIS
  Compiles changed Mantella-Spell .psc files with the real Papyrus compiler, on the play PC, into a temp folder.

.DESCRIPTION
  Catches what the cloud lint cannot: functions that do not exist (ObjectReference.GetContainer), wrong
  argument types, missing script sources. Nothing in the game's Data folder or Vortex staging is touched: the
  .pex files go to %TEMP%\PapyrusCompileCheck\<time> and are thrown away unless you pass -KeepOutput.

  Import folders are found by themselves: the vanilla sources, SKSE's own sources (the Form.psc that declares
  SendModEvent), the repository's Scripts\Source and the script's own folder, then any other script the file
  names (HiggsVR, planck, SKI_ConfigBase, PO3_SKSEFunctions, MiscUtil, UIExtensions ...) is looked up in the
  search roots (Vortex staging, the game's Data, D:\ModdingTools). The index of those roots is cached in
  %TEMP%\PapyrusCompileCheck\index.json; pass -Reindex after installing a mod with new script sources.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File Tools\PapyrusCompile\compile_changed.ps1
    Every .psc changed against origin/main: committed on this branch, staged, unstaged or untracked.
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File Tools\PapyrusCompile\compile_changed.ps1 -All
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File Tools\PapyrusCompile\compile_changed.ps1 -Files Scripts\Source\MantellaConversation.psc
#>
[CmdletBinding()]
param(
    [string[]]$Files,
    [switch]$All,
    [string]$Base = 'origin/main',
    [string]$Compiler,
    [string]$Vanilla,
    [string[]]$SearchRoots,
    [switch]$Reindex,
    [switch]$KeepOutput,
    [switch]$Lint
)
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
if ($Files) { $Files = @($Files | ForEach-Object { (Resolve-Path $_).Path }) }   # relative to where you ran it

function First-Existing([string[]]$paths) {
    foreach ($p in $paths) { if ($p -and (Test-Path $p)) { return (Resolve-Path $p).Path } }
    return $null
}

# ---- the compiler, vanilla sources and flags file --------------------------------------------------------
if (-not $Compiler) {
    $Compiler = First-Existing @(
        'C:\Program Files (x86)\Steam\steamapps\common\Skyrim Special Edition\Papyrus Compiler\PapyrusCompiler.exe',
        'D:\SteamLibrary\steamapps\common\Skyrim Special Edition\Papyrus Compiler\PapyrusCompiler.exe',
        'D:\SteamLibrary\steamapps\common\SkyrimVR\Papyrus Compiler\PapyrusCompiler.exe',
        'C:\Program Files (x86)\Steam\steamapps\common\SkyrimVR\Papyrus Compiler\PapyrusCompiler.exe')
}
if (-not $Compiler -or -not (Test-Path $Compiler)) { throw "PapyrusCompiler.exe not found; pass -Compiler <path>" }

$gameDataVR = 'D:\SteamLibrary\steamapps\common\SkyrimVR\Data'
if (-not $Vanilla) {
    foreach ($cand in @('D:\ModdingTools\VanillaScripts\Source\Scripts', "$gameDataVR\Source\Scripts",
                        "$gameDataVR\Scripts\Source",
                        'C:\Program Files (x86)\Steam\steamapps\common\Skyrim Special Edition\Data\Source\Scripts')) {
        if (Test-Path (Join-Path $cand 'Actor.psc')) { $Vanilla = $cand; break }
    }
}
if (-not $Vanilla -or -not (Test-Path (Join-Path $Vanilla 'Actor.psc'))) { throw "vanilla script sources (Actor.psc) not found; pass -Vanilla <folder>" }
$flags = First-Existing @((Join-Path $Vanilla 'TESV_Papyrus_Flags.flg'), "$gameDataVR\Source\Scripts\TESV_Papyrus_Flags.flg",
                          "$gameDataVR\Scripts\Source\TESV_Papyrus_Flags.flg")
if (-not $flags) { throw "TESV_Papyrus_Flags.flg not found next to the vanilla sources" }

# ---- which files ------------------------------------------------------------------------------------------
Push-Location $repo
try {
    if ($Files) {
        $targets = @($Files)
    } elseif ($All) {
        $targets = @(Get-ChildItem -Path $repo -Recurse -Filter *.psc | Where-Object { $_.FullName -notmatch '\\\.git\\|\\stubs\\' } | ForEach-Object { $_.FullName })
    } else {
        $names = @()
        $ErrorActionPreference = 'Continue'   # git writes notes to stderr; Windows PowerShell 5.1 would throw on them
        $mb = (& git merge-base HEAD $Base 2>$null)
        if ($LASTEXITCODE -eq 0 -and $mb) { $names += & git diff --name-only --diff-filter=ACMR $mb HEAD -- '*.psc' }
        else { Write-Warning "no merge base with $Base (fetch it first?); only uncommitted changes are checked" }
        $names += & git diff --name-only --diff-filter=ACMR HEAD -- '*.psc'
        $names += & git ls-files --others --exclude-standard -- '*.psc'
        $ErrorActionPreference = 'Stop'
        $targets = @($names | Where-Object { $_ -and $_ -notmatch '(^|/)stubs/' } | Sort-Object -Unique | ForEach-Object { Join-Path $repo $_ } | Where-Object { Test-Path $_ })
    }
} finally { Pop-Location }
if ($targets.Count -eq 0) { Write-Host "No changed .psc files (against $Base). Use -All to compile everything."; exit 0 }

# ---- optional static lint first (needs python) -----------------------------------------------------------
if ($Lint) {
    $py = First-Existing @('D:\ModdingTools\MantellaForks\venv\Scripts\python.exe', 'D:\ModdingTools\Python311\python.exe')
    if (-not $py) { $py = 'python' }
    & $py -I (Join-Path $repo 'Scripts\tests\run_checks.py')
    if ($LASTEXITCODE -ne 0) { Write-Warning "static checks failed (compiling anyway)" }
}

# ---- index of every .psc in the search roots -------------------------------------------------------------
if (-not $SearchRoots) {
    # Earlier roots win when a script is in several. Vortex staging ships no source for SkyUI, UIExtensions or
    # po3. SE's Data has the real UIMenuBase. The repository's stubs come before the older copy in
    # D:\ModdingTools\MantellaTyping\stubs; build27\mcm-stubs has a SKI_ConfigBase with input options (AddInputOption),
    # which the dl-skyui download (skyui-master) lacks, so it comes before dl-skyui.
    $SearchRoots = @('D:\Vortex Mods\skyrimvr', "$gameDataVR\Scripts\Source", "$gameDataVR\Source\Scripts",
                     'C:\Program Files (x86)\Steam\steamapps\common\Skyrim Special Edition\Data\Scripts\Source',
                     'D:\ModdingTools\MantellaForks\dl-witness\po3', (Join-Path $repo 'Tools\MantellaTyping\stubs'),
                     'D:\ModdingTools\MantellaForks\build27\mcm-stubs', 'D:\ModdingTools\MantellaForks\dl-skyui',
                     'D:\ModdingTools\MantellaTyping\stubs', 'D:\ModdingTools\VanillaScripts')
}
$SearchRoots = @($SearchRoots | Where-Object { Test-Path $_ })
$work = Join-Path $env:TEMP 'PapyrusCompileCheck'
New-Item -ItemType Directory -Force $work | Out-Null
$indexPath = Join-Path $work 'index.json'
$index = @{}   # lower-case script name -> list of folders
$cached = $null
if (-not $Reindex -and (Test-Path $indexPath)) {
    $cached = Get-Content $indexPath -Raw | ConvertFrom-Json
    if (($cached.roots -join '|') -ne ($SearchRoots -join '|')) { $cached = $null }
}
if ($cached) {
    foreach ($p in $cached.entries.PSObject.Properties) { $index[$p.Name] = @($p.Value) }
} else {
    Write-Host "Indexing script sources in: $($SearchRoots -join ', ') (cached for next time)"
    foreach ($root in $SearchRoots) {
        Get-ChildItem -Path $root -Recurse -Filter *.psc -ErrorAction SilentlyContinue | ForEach-Object {
            $k = $_.BaseName.ToLowerInvariant()
            if (-not $index.ContainsKey($k)) { $index[$k] = @() }
            if ($index[$k] -notcontains $_.DirectoryName) { $index[$k] += $_.DirectoryName }
        }
    }
    @{ roots = $SearchRoots; entries = $index } | ConvertTo-Json -Depth 4 | Set-Content $indexPath -Encoding UTF8
}

# SKSE's Form.psc (with SendModEvent) must come before the vanilla one.
$skse = $null
foreach ($dir in @($index['form'])) {
    if ($dir -and (Test-Path (Join-Path $dir 'Form.psc')) -and (Select-String -Path (Join-Path $dir 'Form.psc') -Pattern 'SendModEvent' -Quiet)) { $skse = $dir; break }
}
if (-not $skse) { Write-Warning "SKSE script sources (Form.psc with SendModEvent) not found: SKSE calls will fail to compile" }

# Folders of repository scripts: every script compiles against all of them (Tools plugins call MantellaRepository etc.).
$repoDirs = @(Get-ChildItem -Path $repo -Recurse -Filter *.psc | Where-Object { $_.FullName -notmatch '\\\.git\\|\\stubs\\' } |
    ForEach-Object { $_.DirectoryName } | Sort-Object -Unique)
$known = @{}
foreach ($d in @($repoDirs + $skse + $Vanilla)) {
    if ($d) { Get-ChildItem -Path $d -Filter *.psc | ForEach-Object { $k = $_.BaseName.ToLowerInvariant(); if (-not $known.ContainsKey($k)) { $known[$k] = $d } } }
}
# Known sources whose own needs must be followed too: repository scripts (LivingWorldPlanck needs PLANCK,
# MantellaMCM needs SKI_ConfigBase) and SKSE-folder scripts that are not vanilla (UITextEntryMenu needs UIMenuBase).
function Follow-Known([string]$k) {
    $d = $known[$k]
    if ($repoDirs -contains $d) { return $true }
    return ($d -eq $skse -and -not (Test-Path (Join-Path $Vanilla "$k.psc")))
}

# Extra folders a file needs: any word in it (or in a source it pulls in) that names a script found only in the search roots.
function Root-Rank([string]$dir) {
    for ($i = 0; $i -lt $SearchRoots.Count; $i++) {
        if ($dir.StartsWith($SearchRoots[$i], [StringComparison]::OrdinalIgnoreCase)) { return $i }
    }
    return $SearchRoots.Count
}
$wordCache = @{}   # file -> distinct words, shared by every target
function Extra-Dirs([string]$path) {
    $extra = New-Object System.Collections.Generic.List[string]
    $seen = @{}
    $queue = New-Object System.Collections.Generic.Queue[string]
    $queue.Enqueue($path)
    $depth = 0
    while ($queue.Count -gt 0 -and $depth -lt 600) {
        $depth++
        $f = $queue.Dequeue()
        if (-not $wordCache.ContainsKey($f)) {
            $wordCache[$f] = @([regex]::Matches([IO.File]::ReadAllText($f), '\b[A-Za-z_]\w*\b') | ForEach-Object { $_.Value } | Sort-Object -Unique)
        }
        foreach ($word in $wordCache[$f]) {
            $k = $word.ToLowerInvariant()
            if ($seen.ContainsKey($k)) { continue }
            $seen[$k] = $true
            if ($known.ContainsKey($k)) {
                if (Follow-Known $k) {
                    $kp = Join-Path $known[$k] "$word.psc"
                    if (Test-Path $kp) { $queue.Enqueue($kp) }
                }
                continue
            }
            if (-not $index.ContainsKey($k)) { continue }
            $dirs = @($index[$k])
            if ($dirs.Count -gt 1) { Write-Verbose "$word.psc found in $($dirs.Count) folders, using $($dirs[0])" }
            $dir = $dirs[0]
            if (-not $extra.Contains($dir)) { $extra.Add($dir) }
            $queue.Enqueue((Join-Path $dir "$word.psc"))
        }
    }
    return $extra.ToArray()
}

# ---- compile ----------------------------------------------------------------------------------------------
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$out = Join-Path $work $stamp
New-Item -ItemType Directory -Force $out | Out-Null
Write-Host "Compiler: $Compiler"
Write-Host "Vanilla:  $Vanilla"
Write-Host "SKSE:     $skse"
Write-Host "Output:   $out (temporary)"
Write-Host ""

$results = @()
Push-Location $env:TEMP
try {
    foreach ($file in $targets) {
        $rel = $file
        if ($file.StartsWith($repo + '\', [StringComparison]::OrdinalIgnoreCase)) { $rel = $file.Substring($repo.Length + 1) }
        $own = Split-Path $file -Parent
        # A whole folder goes on the import path, and the compiler takes the first folder holding a name, so the
        # plugin folders must keep the search roots' ranking (SE's full UIMenuBase before build27's bare stub).
        $found = @(Extra-Dirs $file)
        $extra = @(for ($i = 0; $i -lt $found.Count; $i++) { [pscustomobject]@{ Dir = $found[$i]; Rank = (Root-Rank $found[$i]); Pos = $i } }) |
            Sort-Object Rank, Pos | ForEach-Object { $_.Dir }
        # Repository first (it wins over older deployed copies), SKSE before vanilla, plugin sources last so a
        # mod folder that ships its own copy of a vanilla script cannot shadow the real one.
        $imports = @($own) + @($repoDirs | Where-Object { $_ -ne $own }) + @($skse) + @($Vanilla) + @($extra) | Where-Object { $_ } | Select-Object -Unique
        $ErrorActionPreference = 'Continue'   # the compiler writes to stderr; 5.1 would turn that into a terminating error
        $log = & $Compiler $file "-f=$flags" "-i=$($imports -join ';')" "-o=$out" 2>&1 | ForEach-Object { "$_" }
        $ok = ($LASTEXITCODE -eq 0)
        $ErrorActionPreference = 'Stop'
        $errs = @($log | Where-Object { $_ -match '\): ' -or $_ -match '(?i)\berror\b' } | Where-Object { $_ -notmatch '(?i)0 error' })
        $results += [pscustomobject]@{ File = $rel; Ok = $ok; Errors = $errs; Imports = $imports }
        if ($ok) { Write-Host "ok    $rel" -ForegroundColor Green }
        else {
            Write-Host "FAIL  $rel" -ForegroundColor Red
            if ($errs.Count -eq 0) { $errs = $log }
            $errs | ForEach-Object { Write-Host "      $_" }
            Write-Verbose ("      imports: " + ($imports -join '; '))
        }
    }
} finally { Pop-Location }

if (-not $KeepOutput) { Remove-Item $out -Recurse -Force -ErrorAction SilentlyContinue }
$failed = @($results | Where-Object { -not $_.Ok })
Write-Host ""
$report = Join-Path $work 'last-result.txt'
$lines = @("Papyrus compile check $stamp (base $Base)") + ($results | ForEach-Object { if ($_.Ok) { "ok    $($_.File)" } else { "FAIL  $($_.File)"; $_.Errors | ForEach-Object { "      $_" } } })
$lines | Set-Content $report -Encoding UTF8
if ($failed.Count -gt 0) {
    Write-Host "$($failed.Count) of $($results.Count) scripts failed to compile. Report: $report" -ForegroundColor Red
    exit 1
}
Write-Host "All $($results.Count) scripts compiled. Report: $report" -ForegroundColor Green
exit 0
