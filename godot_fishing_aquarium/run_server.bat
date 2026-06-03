@echo off
title Fishing Aquarium — Dedicated Server
echo Fishing Aquarium Dedicated Server
echo Port: 24515
echo ===============================
"%~dp0..\..\..\AppData\Local\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.6.2-stable_win64_console.exe" --path "%~dp0." --headless --server --port 24515
pause
