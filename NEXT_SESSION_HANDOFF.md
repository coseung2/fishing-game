# Next Session Handoff

Generated: 2026-06-04

## Project Path

Use this folder as the real project root:

`C:\Users\심보승\Desktop\Projects\fishing game`

Godot project:

`godot_fishing_aquarium`

## Read Order

1. `README.md`
2. `docs/PROP_PLACEMENT_WORKFLOW.md`
3. `docs/HERMES_ASSET_PIPELINE_HANDOFF.md`
4. `TODO.md`

## Current Runtime Truth

- Current overworld runtime map: `godot_fishing_aquarium/assets/maps/fishery_overworld_tilemap_v31.json`
- Current raised-bank tileset: `godot_fishing_aquarium/assets/tilesets/map_tiles_fishery_raised_bank_v10.png`
- Current prop atlas: `godot_fishing_aquarium/assets/props/map_props_fishery_cozy_v02.png`
- `WorldTileMapRenderer.gd` defaults to v31.
- `DataDB.gd` defaults to v31.
- v31 uses a height-aware terrain model:
  - `water_base`
  - `underwater_detail`
  - `ground`
  - `raised_bank_wall`
  - `water_fill_overlay`
  - `detail_tiles`

## Prop Placement Contract

Do not hand-type guessed prop pixel coordinates.

Use:

```powershell
python tools\prop_placement.py godot_fishing_aquarium\assets\maps\fishery_overworld_tilemap_v31.json
```

Or use the in-game placement cursor:

```text
Ctrl+P   Toggle placement cursor
G        32px grid snap while held
Shift    16px half-grid snap while held
Enter    Copy current prop JSON item
```

Coordinate formula:

```text
prop_x = tile_x * 32 + 16
prop_y = tile_y * 32 + 32
y_sort = prop_y
```

Details live in `docs/PROP_PLACEMENT_WORKFLOW.md`.

## Verification

Run after map, placement, or renderer changes:

```powershell
pytest tests\test_tilemap_assets.py -q
```

```powershell
$exe = Get-ChildItem -Path "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe" -Recurse -File -Filter "Godot_v4.6.2-stable_win64_console.exe" | Select-Object -First 1 -ExpandProperty FullName
& $exe --headless --path "C:\Users\심보승\Desktop\Projects\fishing game\godot_fishing_aquarium" -- --tilemap-smoke
& $exe --path "C:\Users\심보승\Desktop\Projects\fishing game\godot_fishing_aquarium" -- --tilemap-region-snapshot-smoke
```

Latest snapshot folder:

`C:\Users\심보승\AppData\Roaming\Godot\app_userdata\Fishing Aquarium Tycoon\tilemap_region_snapshots`

## Active Quality Notes

- The map now has real water/land height separation, but the raised-bank art still needs better directional tile variants to reduce stair-step repetition.
- Treat smoke tests as integration gates, not visual quality approval.
- Visual approval still requires opening the snapshot and checking the actual screen.

## Keep Clean

- Do not reintroduce raw JSON prop placement.
- Do not use legacy v25/v30 plan folders as current truth.
- Keep temporary run scripts, debug backups, and generated cache files out of the working handoff.
