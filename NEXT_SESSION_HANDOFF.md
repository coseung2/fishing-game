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

- Current overworld runtime map: `godot_fishing_aquarium/assets/maps/basemap_mid_lake_v01.json`
- Current base tileset atlas: `godot_fishing_aquarium/assets/tilesets/basemap_raw_atlas_v12_16px.png`
- Current base water overlay texture: `godot_fishing_aquarium/assets/tilesets/basemap_water_overlay_v03.png`
- Current base ground overlay texture: `godot_fishing_aquarium/assets/tilesets/basemap_ground_overlay_v01.png`
- Current base prop atlas: `godot_fishing_aquarium/assets/props/basemap_props_v02.png`
- Current prop count: `63` placed / `41` solid
- Current landmark prop pass adds `18` lower-field props from the same generated prop atlas.
- Current fishing landmark pass adds `9` sign/dock/reed props across the three authored fishing edges.
- Current generated shore source: `godot_fishing_aquarium/assets/tilesets/basemap_shoreline_transition_v01_16px.png`
- Current base fish pools: `godot_fishing_aquarium/assets/data/fish_pools_basemap_v01.json`
- Current base map canvas: `112x64` tiles / `1792x1024` px
- `WorldTileMapRenderer.gd` defaults to `basemap_mid_lake_v01`.
- `DataDB.gd` base entry defaults to `basemap_mid_lake_v01`.
- The new base map uses a `16x16` visual tile grid:
  - `ground`
  - `water_base`
  - `shore_detail_overlay`
  - `water_life_overlay`
  - `water_zones[]` with `fish_pool_id`
- `water_base` uses `repeated_water_overlay` with `overlay_scroll_speed`, so water-only texture overlays can be tuned without affecting grass/path tiles.
- `ground` uses `repeated_texture_overlay` with `basemap_ground_overlay_v01.png` to reduce broad 16px grass repetition without changing tile ids.
- `shore_detail_overlay` is visual-only foam/reed/cattail scatter on water cells touching land.
- Current shore detail density is intentionally moderate, about `90-145` water-edge cells; latest pass paints `93` cells to break up square shoreline repetition without changing collision.
- Field prop pass uses the generated prop atlas to reduce empty grass fields while keeping water cells, paths, and fishing edges clear.
- Landmark prop pass adds lower-field grove, rock, and marker clusters so the expanded 112x64 canvas has visual memory points outside the lake edge.
- Full replacement from `basemap_shoreline_transition_v01_16px.png` was rejected because its tile order did not match `grass_water_mask_00..15` semantics.
- `basemap_raw_atlas_v12_16px.png` is the current image-generated raster atlas cleanup pass; it keeps v09/v10/v11 mask semantics and flattens broad grass/water fill texture so large fields read less like repeated 16px cards.
- Keep runtime water fill stable with `water_base_00` and `water_base_07`; broad water variation should come from the repeated overlay texture, not many base water tile variants.
- `water_life_overlay` is visual-only and distributed per water zone; catch species are still controlled by each zone's `fish_pool_id` in `fish_pools_basemap_v01.json`.
- Fishing access is audited from spawn to every fishing edge; max current distance is `54` tiles to `east_pond_bank`.

## Prop Placement Contract

Do not hand-type guessed prop pixel coordinates.

Use:

```powershell
python tools\prop_placement.py godot_fishing_aquarium\assets\maps\basemap_mid_lake_v01.json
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
prop_x = tile_x * 16 + 8
prop_y = tile_y * 16 + 16
y_sort = prop_y
```

Details live in `docs/PROP_PLACEMENT_WORKFLOW.md`.

## Verification

Run after map, placement, or renderer changes:

```powershell
python tools\run_basemap_verification.py
```

This writes the basemap-only gate to:

- `reports/basemap_verification_summary.json`
- `reports/basemap_verification_summary.md`
- `reports/basemap_release_manifest.json`
- `reports/basemap_release_manifest.md`

The equivalent manual checks are:

```powershell
python -m pytest tests\test_basemap_mid_lake_v01.py -q
python tools\render_dual_grid_map_preview.py
python tools\measure_shoreline_quality.py
python tools\build_basemap_fishing_access_report.py
python tools\build_basemap_visual_review.py
python tools\build_basemap_completion_audit.py
python tools\build_basemap_review_packet.py
```

```powershell
$exe = Get-ChildItem -Path "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe" -Recurse -File -Filter "Godot_v4.6.2-stable_win64_console.exe" | Select-Object -First 1 -ExpandProperty FullName
& $exe --headless --path "C:\Users\심보승\Desktop\Projects\fishing game\godot_fishing_aquarium" -- --tilemap-smoke
& $exe --path "C:\Users\심보승\Desktop\Projects\fishing game\godot_fishing_aquarium" -- --tilemap-region-snapshot-smoke
& $exe --headless --path "C:\Users\심보승\Desktop\Projects\fishing game\godot_fishing_aquarium" --script res://scripts/tools/VerifyDualGridPrototype.gd
```

Latest generated preview:

`reports/basemap_mid_lake_preview_v01.png`

Latest shoreline quality report:

`reports/shoreline_quality_report.md`

Latest basemap review packet:

`reports/basemap_review_packet.md`

Latest basemap release manifest:

`reports/basemap_release_manifest.md`

Latest basemap visual approval checklist:

`reports/basemap_visual_approval_checklist.md`

Latest basemap visual approval board:

`reports/basemap_visual_approval_board.html`

Latest basemap visual approval board validation:

`reports/basemap_visual_approval_board_validation.md`

Latest fishing access report:

`reports/basemap_fishing_access_report.md`

Latest fishing access overlay:

`reports/basemap_fishing_access_overlay.png`

Latest completion audit:

`reports/basemap_completion_audit.md`

Latest visual review contact sheet:

`reports/basemap_visual_review_contact.png`

Record explicit final visual approval only after looking at the latest contact sheet/windowed snapshots:

```powershell
python tools\record_basemap_visual_approval.py --approve --reviewer "심보승" --note "기본맵 첫 버전으로 사용 OK"
```

Use `--reject` with a concrete note if the art still needs another pass. The completion audit keeps `visual_approval` as `REVIEW` until a fresh approval record exists.
The approval/rejection tool refreshes the completion audit, review packet, release manifest, checklist, and HTML board after recording the decision.
It also validates that the HTML board image references resolve to current snapshot files.

Latest windowed Godot basemap snapshots:

`reports/basemap_windowed_snapshots/`

## Active Quality Notes

- The first base map exists and loads with a split `ground / water_base / shore_detail_overlay / water_life_overlay` layer contract.
- Water overlay is wired and previewed, but visual approval still needs an in-editor/windowed Godot screenshot because headless Godot uses a dummy renderer.
- Full `python -m pytest tests -q` passes after reclassifying deleted pre-basemap legacy artifact checks as skips; use the basemap gate above for current basemap work.
- Shoreline quality gate currently passes for `basemap_mid_lake_v01`, but this is a structural metric, not final art approval.
- Use `reports/basemap_review_packet.md` as the compact current-state checklist before changing basemap art or fish-zone data; it lists the current windowed snapshot files.
- `reports/basemap_completion_audit.md` currently reports `REVIEW_READY`; hard gates pass, while final visual approval remains a human review item.
- Visual review now checks for off-map grey voids across all windowed snapshots; the map was padded to `112x64` after the contact sheet caught bottom/right grey space.
- Visual review also checks snapshot freshness, so stale windowed snapshots older than `basemap_mid_lake_v01.json` fail the review packet.
- Basic map runtime smoke currently passes for tilemap load, windowed region snapshot, walkability, and fishing-edge detector context.
- Full `tools/run_verification.py --strict-assets --assert-targets` still fails on out-of-scope RunPod approval, deleted regional 4x maps, and the deleted `WorldMapDebugEditor.tscn`; basemap-specific steps pass.
- Use `python tools\run_basemap_verification.py` when judging the generated raster tilemap/art pass by itself.
- Treat smoke tests as integration gates, not visual quality approval.
- Visual approval still requires opening the snapshot and checking the actual screen.

## Keep Clean

- Do not reintroduce raw JSON prop placement.
- Do not use legacy v25/v30 plan folders as current truth.
- Keep temporary run scripts, debug backups, and generated cache files out of the working handoff.
