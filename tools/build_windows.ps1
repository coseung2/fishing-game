# Builds the Windows game with the native fight in it, or stops with exit code 1.
#   pwsh -NoProfile -File tools/build_windows.ps1 [-Godot <Godot 4.8 console exe>]
# DLL build -> import -> the extension loads -> export -> the DLL is beside the exe.
# Close the Godot editor first. Nothing is downloaded here (Cargo builds with --locked).
# Result: builds/exports/<commit>/. build-info.txt is written only when every step passed.
param([string]$Godot = $(if ($env:GODOT) { $env:GODOT } else { 'godot' }))
$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
$project = Join-Path $root 'fishing_3d'
$preset = 'Windows Photoreal'
$step = 'checking the tools'
$outputs = @()

function Invoke-Godot([string[]]$Arguments) {
    $ErrorActionPreference = 'Continue'
    # Piping also makes PowerShell wait for the windowed (non-console) editor.
    $lines = @(& $godotPath @Arguments 2>&1 | ForEach-Object { Write-Host "$_"; "$_" })
    if ($LASTEXITCODE -ne 0) { throw "Godot exited with ${LASTEXITCODE}: $($Arguments -join ' ')" }
    return $lines
}

try {
    $found = Get-Command $Godot -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (!$found) { throw "Godot not found: '$Godot'. Pass -Godot <path> or set the GODOT variable." }
    $godotPath = $found.Source

    $commit = git -C $root rev-parse HEAD
    if ($LASTEXITCODE -ne 0) { throw 'git rev-parse failed' }
    # Read before the import, which may rewrite tracked .import files.
    $changes = @(git -C $root status --porcelain)
    if ($LASTEXITCODE -ne 0) { throw 'git status failed' }

    $version = Invoke-Godot '--version' | Where-Object { $_ -match '^\d+\.\d+' } | Select-Object -Last 1
    if ($version -notmatch '^4\.8\.') { throw "Godot 4.8 is needed, found '$version'" }
    if ($version -notmatch '^(\d+\.\d+(\.\d+)?\.[a-z]+\d*(\.mono)?)') { throw "Unknown Godot version '$version'" }
    $stamp = $Matches[1]

    # Checked before anything is built. A missing template is reported, never downloaded.
    $godotDir = Split-Path -Parent $godotPath
    $selfContained = (Test-Path (Join-Path $godotDir '._sc_')) -or (Test-Path (Join-Path $godotDir '_sc_'))
    $data = if ($selfContained) { Join-Path $godotDir 'editor_data' } else { Join-Path $env:APPDATA 'Godot' }
    $template = Join-Path $data "export_templates/$stamp/windows_release_x86_64.exe"
    if (!(Test-Path -LiteralPath $template -PathType Leaf)) {
        throw "Export template missing: $template (Godot: Editor > Manage Export Templates, version $stamp)"
    }

    $step = '1/5 building the DLL'
    Write-Host "== $step"
    & (Join-Path $root 'native/fishing_godot/build.ps1')
    $built = Join-Path $project 'native/fishing_godot.dll'
    if (!(Test-Path -LiteralPath $built -PathType Leaf)) { throw "No DLL at $built" }

    $step = '2/5 importing the project'
    Write-Host "== $step"
    $null = Invoke-Godot '--headless', '--audio-driver', 'Dummy', '--path', $project, '--import'
    $list = Join-Path $project '.godot/extension_list.cfg'
    if (!(Test-Path -LiteralPath $list) -or (Get-Content -LiteralPath $list) -notcontains 'res://native/fishing.gdextension') {
        throw "The import did not register res://native/fishing.gdextension in $list"
    }

    $step = '3/5 loading the extension'
    Write-Host "== $step"
    $check = Invoke-Godot '--headless', '--audio-driver', 'Dummy', '--path', $project, '--script', 'res://tools/CheckNative.gd'
    $ok = $check | Where-Object { $_ -match '^CHECK_NATIVE ok abi=\d+' } | Select-Object -First 1
    if (!$ok) { throw 'Godot did not load RustFishingFight (see the log above)' }
    $abi = ($ok -split '=')[-1].Trim()

    $step = '4/5 exporting'
    Write-Host "== $step"
    $outDir = Join-Path $root "builds/exports/$($commit.Substring(0, 8))"
    $null = New-Item -ItemType Directory -Path $outDir -Force
    $exe = Join-Path $outDir 'EveningAngler.exe'
    $pck = Join-Path $outDir 'EveningAngler.pck'
    $dll = Join-Path $outDir 'fishing_godot.dll'
    $info = Join-Path $outDir 'build-info.txt'
    # An earlier run's files must not pass the checks below.
    foreach ($file in $exe, $pck, $dll, $info) {
        if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file -Force }
    }
    $outputs = @($exe, $pck, $dll, $info)
    $null = Invoke-Godot '--headless', '--audio-driver', 'Dummy', '--path', $project, '--export-release', $preset, $exe

    $step = '5/5 checking the result'
    Write-Host "== $step"
    foreach ($file in $exe, $pck, $dll) {
        if (!(Test-Path -LiteralPath $file -PathType Leaf) -or (Get-Item -LiteralPath $file).Length -eq 0) {
            throw "Missing from the export: $file"
        }
    }
    if ((Get-FileHash -LiteralPath $dll).Hash -ne (Get-FileHash -LiteralPath $built).Hash) {
        throw 'The exported DLL is not the one built in this run'
    }
    $crate = Get-Content -LiteralPath (Join-Path $root 'native/fishing_godot/Cargo.toml') -Raw
    if ($crate -notmatch '(?m)^version = "([^"]+)"') { throw 'No version in Cargo.toml' }
    $crate = $Matches[1]
    $rustc = rustc -V
    $lines = @(
        "commit: $commit"
        "uncommitted changes before the build: $(if ($changes.Count) { $changes.Count } else { 'none' })"
        "built (UTC): $([DateTime]::UtcNow.ToString('yyyy-MM-dd HH:mm:ss'))"
        "godot: $version"
        "rustc: $rustc"
        "fishing_godot crate: $crate, native ABI: $abi"
        "preset: $preset"
    )
    foreach ($file in $exe, $pck, $dll) {
        $item = Get-Item -LiteralPath $file
        $lines += "$($item.Name): $($item.Length) bytes, sha256 $((Get-FileHash -LiteralPath $file).Hash)"
    }
    Set-Content -LiteralPath $info -Value $lines -Encoding utf8
    $lines | ForEach-Object { Write-Host $_ }
    Write-Host "BUILD OK: $outDir"
    exit 0
}
catch {
    [Console]::Error.WriteLine("BUILD FAILED while ${step}: $($_.Exception.Message)")
    # Never leave a half-checked game that could be shipped.
    foreach ($file in $outputs) {
        if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file -Force -ErrorAction Continue }
    }
    exit 1
}
