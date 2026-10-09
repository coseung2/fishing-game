param([switch]$Fullscreen)
$ErrorActionPreference = 'Stop'
$projectPath = Join-Path $PSScriptRoot 'godot_fishing_aquarium'
$godotCommand = Get-Command 'Godot_v4.6.2-stable_win64.exe' -ErrorAction SilentlyContinue
if ($godotCommand) {
    $godotPath = $godotCommand.Source
} else {
    $packageRoot = Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Packages'
    $godotPath = Get-ChildItem -Path (Join-Path $packageRoot 'GodotEngine.GodotEngine_*\Godot_v4.*-stable_win64.exe') -File -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1 -ExpandProperty FullName
}
if (-not $godotPath) { throw 'Godot 4.6 or later is required to run this project.' }
$gameArguments = @('--path', ('"' + $projectPath + '"'))
if ($Fullscreen) { $gameArguments += @('--', '--fullscreen') }
Start-Process -FilePath $godotPath -ArgumentList $gameArguments -WorkingDirectory $PSScriptRoot -WindowStyle Normal
