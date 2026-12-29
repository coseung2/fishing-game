# Solbaram arrival bake (estuary_breakwater)

Use an official Godot 4.8 Windows console executable, Forward+ / Vulkan and
an isolated profile. Run in the `fishing_3d` directory in a clean worktree.
Do not use real save files. Example PowerShell (adjust the two D: paths):

```powershell
$g = 'D:\Godot\Godot_v4.8-stable_win64_console.exe'
$p = 'D:\qa\solbaram-new-empty-profile'
if (Test-Path $p) { throw 'Use a new empty profile directory' }
foreach ($k in 'APPDATA','LOCALAPPDATA','TEMP','TMP') {
  $d = Join-Path $p $k; New-Item -ItemType Directory -Force $d | Out-Null
  Set-Item "env:$k" $d
}
pwsh -NoProfile -File .\tools\hidden.ps1 1200 "$p\import.log" $g --path . --rendering-method forward_plus --rendering-driver vulkan --editor --import
if ($LASTEXITCODE -ne 0) { throw 'Import failed' }
pwsh -NoProfile -File .\tools\hidden.ps1 300 "$p\bake.log" $g --path . --rendering-method forward_plus --rendering-driver vulkan --script res://tools/BakePlaces.gd ++ estuary_breakwater
if ($LASTEXITCODE -ne 0) { throw 'Do not use this bake' }
& $g --path . --headless --audio-driver Dummy --script res://tests/BakedPlacesTrial.gd
if ($LASTEXITCODE -ne 0) { throw 'Stale or broken bake' }
pwsh -NoProfile -File .\tools\hidden.ps1 240 "$p\travel.log" $g --path . --rendering-method forward_plus --rendering-driver vulkan --script res://tests/HarbourArrivalBakeTrial.gd ++ travel
```

Acceptance: record the exact SHA/tree, Godot and GPU/driver. The bake must
print `BAKE estuary_breakwater ... same` and `BAKE done, 0 different`. Inspect
the part list: existing `ground`, `harbour_letters`, `harbour_forest_floor`,
`waves`, `surf` plus the new `harbour_cast`, `harbour_main_rail`,
`harbour_rail_weld`, `harbour_net_body`, `harbour_net_twine`, `harbour_fishery_*`,
`harbour_facade_lod`, `harbour_path_turns`. Follow-up #4331 also adds
`harbour_boat_shell`, `harbour_boat_deck_rails`, `harbour_boat_wheelhouse`,
`harbour_boat_cabin_fittings`, `harbour_boat_hardware`, `harbour_quay_crates`,
`harbour_quay_ice`, `harbour_kerb` and `harbour_parapet_cap`. Check the candidate working tree
for exactly one modified .bin and one changed key in maps/baked/keys.json;
record their byte sizes and SHA-256. No hand-edited keys or dummy-renderer
substitutes. Wait for the full BakedPlacesTrial to pass before export.

Diagnose two different misses separately. If Baked.keys()[id] differs from
Baked.key_of(id, map_script), the source guard rejects the **whole file**.
After a matching-file read, HarbourHinterland._floor_valid can independently
reject the existing forest-floor part if its placement stamp or ordered scan
AABBs differ. Presence of a part in the list alone is not proof of a hit.
Compare the same floor state (fresh read against fresh read) on both branches;
on Linux a pre-existing Windows-authored floor did not match the forced
scanned/dummy fixture. The floor's placement and ScanDress.cover are unchanged.

Finally measure actual menu travel in matched A/B/A sessions (cold and second
entry separately): reservoir → Solbaram → reservoir → Solbaram. Keep save,
resolution, graphics settings, map spawn, input, GPU driver, and engine
constant. Record selection → first visible interactive frame and verify
independent play input, walking/collision, actual casting/return, day & night
materials, trees/understory, net heaps, quayside buildings, rail and deck.
The trial's usec_to_physics is neither input-to-present nor an RTX acceptance
metric; matching mesh buffers alone cannot establish visual equality or 3s.
