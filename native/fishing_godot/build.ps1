# Build before importing the Godot project. No descriptor on unbuilt checkouts.
$ErrorActionPreference = 'Stop'
$manifest = Join-Path $PSScriptRoot 'Cargo.toml'
$dest = Join-Path $PSScriptRoot '../../fishing_3d/native'
$artifacts = cargo build --manifest-path $manifest --locked --release --message-format=json-render-diagnostics
if ($LASTEXITCODE -ne 0) { throw 'Cargo build failed' }
$dll = $artifacts | ConvertFrom-Json | Where-Object { $_.reason -eq 'compiler-artifact' -and $_.target.name -eq 'fishing_godot' } | ForEach-Object { $_.filenames } | Where-Object { $_ -like '*fishing_godot.dll' }
if (!$dll) { throw 'Windows x64 DLL not found' }
New-Item -Path $dest -ItemType Directory -Force | Out-Null
Copy-Item -LiteralPath $dll -Destination $dest
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'fishing.gdextension') -Destination $dest
