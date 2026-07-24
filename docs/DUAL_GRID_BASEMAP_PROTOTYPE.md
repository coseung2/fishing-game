# Dual-Grid Basemap Prototype

## Decision Being Tested

Because the previous runtime map assets were removed, the basemap can be re-founded around a `16x16` visual tile grid instead of preserving the old `32x32` map contract.

This pass tests:

- `16x16` visual terrain tiles
- dual-grid-style water/grass transition masks
- visible fish as a separate water-life overlay
- `water_zones[]` with region-specific `fish_pool_id`
- gameplay/collision/prop placement kept separate from the visual tile size

## Generated Assets

- `godot_fishing_aquarium/assets/tilesets/dual_grid_base_v01.png`
- `godot_fishing_aquarium/assets/tilesets/dual_grid_base_v01.json`
- `art_sources/tileset_samples/basemap_tileset_art_sheet_v01.png`
- `godot_fishing_aquarium/assets/tilesets/basemap_tileset_art_v01_16px.png`
- `godot_fishing_aquarium/assets/tilesets/basemap_tileset_art_v01_16px.json`
- `art_sources/tileset_samples/basemap_raw_atlas_art_v01.png`
- `godot_fishing_aquarium/assets/tilesets/basemap_raw_atlas_v01_16px.png`
- `godot_fishing_aquarium/assets/tilesets/basemap_raw_atlas_v01_16px.json`
- `godot_fishing_aquarium/assets/tilesets/basemap_raw_atlas_v02_16px.png`
- `godot_fishing_aquarium/assets/tilesets/basemap_raw_atlas_v02_16px.json`
- `art_sources/tileset_samples/basemap_raw_atlas_art_v03.png`
- `godot_fishing_aquarium/assets/tilesets/basemap_raw_atlas_v06_16px.png`
- `godot_fishing_aquarium/assets/tilesets/basemap_raw_atlas_v06_16px.json`
- `godot_fishing_aquarium/assets/tilesets/basemap_raw_atlas_v07_16px.png`
- `godot_fishing_aquarium/assets/tilesets/basemap_raw_atlas_v07_16px.json`
- `godot_fishing_aquarium/assets/tilesets/basemap_raw_atlas_v08_16px.png`
- `godot_fishing_aquarium/assets/tilesets/basemap_raw_atlas_v08_16px.json`
- `godot_fishing_aquarium/assets/tilesets/basemap_water_overlay_v01.png`
- `godot_fishing_aquarium/assets/shaders/repeated_water_overlay.gdshader`
- `godot_fishing_aquarium/assets/props/basemap_props_v01.png`
- `godot_fishing_aquarium/assets/props/basemap_props_v01.json`
- `art_sources/props_samples/basemap_props_art_v02.png`
- `godot_fishing_aquarium/assets/props/basemap_props_v02.png`
- `godot_fishing_aquarium/assets/props/basemap_props_v02.json`
- `godot_fishing_aquarium/assets/maps/debug_dual_grid_mid_lake_v01.json`
- `godot_fishing_aquarium/assets/maps/basemap_mid_lake_v01.json`
- `godot_fishing_aquarium/assets/data/fish_pools_basemap_v01.json`
- `reports/dual_grid_mid_lake_preview_v01.png`
- `reports/basemap_mid_lake_preview_v01.png`

## Art References

- `art_sources/map_samples/base_map_art_lake_v01.png`
- `art_sources/map_samples/base_map_art_coast_v01.png`
- `art_sources/map_samples/base_map_art_river_pond_v01.png`

## Promotion Gate

Promote this direction only if a Godot snapshot proves:

- water edges look more natural than the old 32px shoreline approach
- the 16px grid does not make the world visually noisy
- player, props, and fish silhouettes still read at gameplay zoom
- water-zone data remains easy to author and inspect
- repeated texture overlay can be layered on grass/water without harming shore edges

## 2026-06-07 Art Atlas Pass

The first generated tileset art sheet was normalized into a 16px atlas and applied to the prototype map. Godot headless loading passed, but the rendered preview still shows strong tile-card edge lines. The next pass should remove generated card borders and crop from seamless tile interiors before judging the style itself.

## 2026-06-07 Basemap v01 Promotion

`debug_dual_grid_mid_lake_v01.json` was promoted to `basemap_mid_lake_v01.json`, and the runtime default now points at the promoted base map. The map uses `basemap_raw_atlas_v02_16px.png`, `tile_size: 16`, and two base water zones:

- `base_lake_mixed`
- `base_river_shallow`

Verification:

```powershell
python -m pytest tests\test_basemap_mid_lake_v01.py -q
python tools\render_dual_grid_map_preview.py
& $godot --headless --path godot_fishing_aquarium --script res://scripts/tools/VerifyDualGridPrototype.gd
```

## 2026-06-07 Layout Pass

The base map was regenerated as a `72x40` 16px layout with a left-to-right river, central lake, southeast pond run, south entry path, visible fish overlays, and three fishing edge groups. The v02 atlas replaces the noisy generated water/mask rows with a deterministic polish pass while preserving the same Godot raw-atlas layout.

## 2026-06-07 Props Pass

`basemap_props_v01.png` adds bottom-center y-sorted props for the first playable map read: trees, pines, boulders, bushes, flowers, reeds, a signpost, and a short lake dock. `basemap_mid_lake_v01.json` now includes `props.items`, `props.atlas_regions`, `collision.solid_props`, and a `prop_placement_contract` using the 16px visual grid.

## 2026-06-07 Image Asset Correction

The atlas direction was corrected away from procedural/vector-like generated tiles. The current runtime map uses image-generated raster assets that are normalized into Godot atlas layouts:

- Terrain: `basemap_raw_atlas_v06_16px.png`
- Props: `basemap_props_v02.png`

The terrain atlas is composed from generated raw atlas images and post-processed only to remove baked guide-line/seam artifacts. The prop atlas is cropped from generated prop art and normalized into fixed bottom-center Sprite2D regions.

## 2026-06-07 Walkability Pass

`collision.solid_props` now uses the Dictionary cell format consumed by `RegionMap.gd`, not string keys. The base map tests also verify that the spawn tile can reach every fishing edge, and `VerifyDualGridPrototype.gd` now instantiates `RegionMap` to confirm solid props are indexed and spawn is walkable.

Verification:

```powershell
python -m pytest tests\test_basemap_mid_lake_v01.py -q
& $godot --headless --path godot_fishing_aquarium --script res://scripts/tools/VerifyDualGridPrototype.gd
```

## 2026-06-08 Water Layer and Fish-Pool Contract

The promoted basemap now uses a four-layer runtime tile contract:

- `ground`
- `water_base`
- `shore_detail_overlay`
- `water_life_overlay`

`water_base` owns the water tiles and has `material: repeated_water_overlay`, with `basemap_water_overlay_v03.png` as the repeated texture input. This keeps water-only texture experiments separate from grass/path tiles.

`ground` uses `material: repeated_texture_overlay`, with `basemap_ground_overlay_v01.png` as a larger `256x256` raster texture. This pass reduces broad grass repetition without changing tile ids, walkability, water zones, or fishing edges.

`shore_detail_overlay` is visual-only foam/reed/cattail scatter on water cells touching land, used to soften long repeated shore edges without changing collision or fishing-zone authoring.

The terrain atlas current runtime version is `basemap_raw_atlas_v12_16px.png`. `v12` is still image-generated raster art, with post-processing only for tile-boundary cleanup and stronger broad-fill repetition reduction.

Fishing data now separates the central lake, river, and east pond:

- `base_lake_01` -> `base_lake_mixed`
- `base_river_01` -> `base_river_shallow`
- `base_pond_01` -> `base_pond_shallow`

Tests verify that fishing edges resolve to water zones, touch actual water cells in `water_base`, and resolve to fish pools.

`tools/run_verification.py` now includes explicit basemap steps:

- `basemap_contract`: `python -m pytest tests/test_basemap_mid_lake_v01.py -q`
- `basemap_preview_render`: `python tools/render_dual_grid_map_preview.py`
- `basemap_shoreline_quality`: `python tools/measure_shoreline_quality.py`
- `basemap_fishing_access`: `python tools/build_basemap_fishing_access_report.py`
- `basemap_visual_review`: `python tools/build_basemap_visual_review.py`
- `basemap_completion_audit`: `python tools/build_basemap_completion_audit.py`
- `basemap_review_packet`: `python tools/build_basemap_review_packet.py`
- Godot tilemap smoke: `--tilemap-smoke`
- Godot tilemap review smoke: `--tilemap-region-snapshot-smoke`
- Godot walkability smoke: `--walkability-rule-smoke`
- Godot fishing edge smoke: `--fishing-hotspot-smoke`

For map-art iteration, prefer the dedicated basemap gate:

```powershell
python tools\run_basemap_verification.py
```

It runs only the current generated-raster basemap checks and writes:

- `reports/basemap_verification_summary.json`
- `reports/basemap_verification_summary.md`

Full-suite pytest now passes after deleted pre-basemap map/region/tile-quality artifact checks were reclassified as skipped legacy checks. Current basemap work is covered by `tests/test_basemap_mid_lake_v01.py`.

Latest structural shoreline metrics are written to `reports/shoreline_quality_report.md`. The metric checks edge runs, corner rate, and transition coverage; it does not replace visual review of generated art.

The compact current-state review is written to `reports/basemap_review_packet.md`. It includes the preview path, layer counts, water zones, fish pools, shoreline metrics, and required verification commands.

## 2026-06-08 Viewport Coverage Pass

`basemap_mid_lake_v01.json` now uses a `112x64` tile canvas at `16px`, for a `1792x1024px` map. This covers the current `1366x768` windowed gameplay snapshot camera positions without exposing empty grey space at the right or bottom edge.

Windowed Godot snapshot evidence is written to:

- `reports/basemap_windowed_snapshots/02_basemap_full.png`
- `reports/basemap_windowed_snapshots/02_basemap_lake.png`
- `reports/basemap_windowed_snapshots/02_basemap_pond.png`
- `reports/basemap_windowed_snapshots/02_basemap_spawn_path.png`

`tools/build_basemap_review_packet.py` includes these snapshot paths so visual review starts from the actual Godot-rendered screen, not only the PIL preview.

The visual review contact sheet originally exposed off-map grey space in the full/spawn camera views. `tools/expand_basemap_canvas_to_viewport.py` now pads the map to `112x64`, and `tools/build_basemap_visual_review.py` checks grey-void pixel counts so this regression is caught automatically.

`tools/build_basemap_visual_review.py` also checks that reviewed windowed snapshots are newer than `basemap_mid_lake_v01.json`, preventing stale visual evidence after map, prop, or overlay changes.

## 2026-06-08 Grass Repetition Pass

`basemap_raw_atlas_v08_16px.png` replaces v07 as the current runtime atlas. It preserves the same `16x16` raw Godot atlas layout and image-generated raster source, but rewrites the broad grass variants from safe generated grass tiles so they do not introduce sand-like vertical artifacts.

`tools/apply_basemap_ground_variation_v08.py` distributes only conservative grass-family variants across non-water, non-path, non-shore ground cells. This reduces the broad grass field repetition while keeping flowers and tall grass sparse enough that they read as terrain texture rather than separate props.

## 2026-06-08 Shore Detail Pass

`shore_detail_overlay` now uses a denser but still visual-only scatter pass on water cells touching land. The overlay uses foam, ripple, reed, cattail, and water-grass tiles from the image-generated atlas to break up long square water edges without changing collision, walkability, water zones, or fish-pool authoring.

The current target range is roughly `90-145` shore detail cells. Latest structural shoreline metrics pass with `317` transition/detail cells after the v02 denser long-edge accent pass.

## 2026-06-08 Field Prop Pass

`tools/add_basemap_field_props_v01.py` adds a moderate placement pass using the image-generated `basemap_props_v02.png` atlas. It places trees, pines, boulders, bushes, flowers, and reed clumps across the previously empty grass fields, especially around the right and lower map edges.

The pass keeps prop placement bottom-center anchored on the `16px` grid and avoids water cells and path cells. Solid collision is added only for blocker-style props. After the field, landmark, and fishing landmark passes, current map totals are `63` props and `41` solid prop cells.

## 2026-06-08 Landmark Prop Pass

`tools/add_basemap_landmark_props_v01.py` adds `18` additional lower-field props from the same generated `basemap_props_v02.png` atlas. These create small grove, pine-line, and rock-cluster memory points across the expanded southern field while still avoiding water and path cells.

The report is `reports/basemap_landmark_props_report.json`. This pass is visual composition only; it does not change water zones, fish pools, or fishing edges.

## 2026-06-08 Fishing Landmark Pass

`tools/add_basemap_fishing_landmarks_v01.py` adds `9` generated-atlas props around the three authored fishing edges:

- `south_lake_bank_marker`
- `east_pond_bank_marker`
- `south_river_bank_marker`

Each cluster uses one `signpost`, one `dock_short`, and one `reed_clump`. Signposts sit on land and contribute solid collision; docks and reeds sit on water-edge cells and remain visual-only. This makes the playable fishing banks easier to read without changing `water_zones[]`, `fish_pool_id`, fishing edge data, collision water tiles, or catch logic.

The report is `reports/basemap_fishing_landmarks_report.json`.

## 2026-06-08 Shoreline Candidate Art

`art_sources/tileset_samples/basemap_shoreline_transition_art_v01.png` is a new image-generated raster source sheet for better grass-water transition art. The prompt is saved next to it as `basemap_shoreline_transition_art_v01.prompt.txt`.

`tools/process_shoreline_transition_art_v01.py` extracts the generated sheet into:

- `godot_fishing_aquarium/assets/tilesets/basemap_shoreline_transition_v01_16px.png`
- `godot_fishing_aquarium/assets/tilesets/basemap_shoreline_transition_v01_16px.json`
- `reports/basemap_shoreline_transition_v01_contact.png`
- `reports/basemap_shoreline_transition_v01_report.json`

This source fed the next `basemap_raw_atlas_v09` pass. Full row replacement was rejected because the generated tile order did not match the existing `grass_water_mask_00..15` bit semantics and produced repeated diagonal blocks in the map preview.

## 2026-06-08 Runtime Shore Atlas v09

`basemap_raw_atlas_v09_16px.png` was the first accepted runtime terrain atlas. It keeps the v08 atlas layout and existing grass-water mask silhouettes, then blends in harmonized texture from the generated shoreline candidate. This preserves Godot tile IDs and mask behavior while softening the water edge texture.

Evidence:

- `reports/basemap_raw_atlas_v09_shore_contact.png`: top row v08 masks, bottom row blended v09 masks.
- `reports/basemap_raw_atlas_v09_report.json`: records the rejected full replacement and accepted blended v09 promotion.
- `reports/basemap_mid_lake_preview_v01.png`: current runtime preview.
- `reports/basemap_windowed_snapshots/02_basemap_lake.png`: current Godot-rendered snapshot.

## 2026-06-08 Runtime Visual Polish Atlas v10

`basemap_raw_atlas_v10_16px.png` was the first visual-polish runtime terrain atlas. It preserves the v09 image-generated raster layout and tile ids, then softens broad grass and stable water tile borders so large `TileMap` fills show less hard 16px repetition.

Evidence:

- `reports/basemap_raw_atlas_v10_contact.png`: before/after contact sheet for the polished broad grass and water tiles.
- `reports/basemap_raw_atlas_v10_report.json`: records `mean_seam_energy_before` and `mean_seam_energy_after`.
- `reports/basemap_visual_review_contact.png`: Godot-windowed review sheet after v10 promotion.

## 2026-06-08 Water Texture Pass

Directly distributing many `water_base_00..15` variants inside `water_base` was rejected because the 16px tile interiors made the lake read as a visible grid. The runtime map keeps stable shallow/deep water fills:

- `water_base_00` for shallow water
- `water_base_07` for deep water

Water-surface variety is carried by `basemap_water_overlay_v03.png` instead. The v03 overlay is a wider `256x256` repeated raster texture with soft arcs and subtle shader drift, so it adds slow water detail without changing collision, fish detection, or water-zone authoring.

## 2026-06-08 Water Overlay v03 Pass

`tools/build_basemap_water_overlay_texture_v03.py` builds the current `basemap_water_overlay_v03.png` from generated raster water-detail tiles plus soft large ripple arcs. The runtime water layer now uses:

- `overlay_texture`: `res://assets/tilesets/basemap_water_overlay_v03.png`
- `overlay_world_scale`: `[256.0, 256.0]`
- `overlay_strength`: `0.34`
- `overlay_scroll_speed`: `[0.003, 0.0015]`

`repeated_water_overlay.gdshader` samples the overlay twice with tiny opposite drift. This gives the base map water a little motion/readability while preserving stable tile ids, collision, water zones, fishing edges, and fish-pool data.

## 2026-06-08 Water-Life Zone Pass

`tools/apply_basemap_water_life_by_zone_v01.py` rebuilds the visual-only `water_life_overlay` per water zone. The visible fish/ripple/lily/reed tiles are suggestive map art only; catch species remain authoritative in `fish_pools_basemap_v01.json` via each zone's `fish_pool_id`.

Current visual counts:

- `base_lake_01` / `base_lake_mixed`: 9 water-life tiles
- `base_river_01` / `base_river_shallow`: 9 water-life tiles
- `base_pond_01` / `base_pond_shallow`: 8 water-life tiles

The audit report is `reports/basemap_water_life_report.json`.

## 2026-06-08 Fishing Access Pass

`tools/build_basemap_fishing_access_report.py` audits the playable route from spawn to every authored fishing edge. It treats water and solid props as blocked, finds the nearest reachable edge tile, and writes:

- `reports/basemap_fishing_access_report.json`
- `reports/basemap_fishing_access_report.md`
- `reports/basemap_fishing_access_overlay.png`

Current distances from spawn tile `[8, 34]`:

- `south_river_bank` / `base_river_shallow`: 26 tiles
- `south_lake_bank` / `base_lake_mixed`: 29 tiles
- `east_pond_bank` / `base_pond_shallow`: 54 tiles

This report is included in `tools/run_verification.py` as `basemap_fishing_access`.

The Godot runtime smoke path now also checks the base map's passive `RegionMap` query node. `--walkability-rule-smoke` verifies that the `water_base` layer blocks movement, solid props block movement, spawn is walkable, and every `fishing_edges[]` entry exposes a walkable bank tile. `--fishing-hotspot-smoke` verifies that each fishing edge faces water inside its linked `water_zones[]` bounds and returns a `FishingDetector` context.

## 2026-06-08 Completion Audit

`tools/build_basemap_completion_audit.py` builds a requirement-level audit from the current map and reports. It separates hard structural requirements from final human visual approval.

Outputs:

- `reports/basemap_completion_audit.json`
- `reports/basemap_completion_audit.md`

Current result is `REVIEW_READY`: runtime map, viewport coverage, layer contract, image-generated v12 atlas, water overlay, shoreline quality, fish-pool zones, water-life distribution, fishing access, prop dressing, and windowed snapshot evidence pass. `visual_approval` remains `REVIEW`, because final art cohesion still needs a human snapshot check.

Explicit final visual approval is recorded with:

```powershell
python tools\record_basemap_visual_approval.py --approve --reviewer "심보승" --note "기본맵 첫 버전으로 사용 OK"
```

The approval record is accepted only when the visual review packet is fresh against the current map JSON. Until then, `tools/build_basemap_completion_audit.py` keeps `visual_approval` as `REVIEW`.
`tools/record_basemap_visual_approval.py` refreshes the completion audit, review packet, release manifest, checklist, and HTML board after recording approval or rejection.

This audit is included in `tools/run_verification.py` as `basemap_completion_audit`.

## 2026-06-08 Basemap-Only Verification Gate

`tools/run_basemap_verification.py` is the first command to run after changing generated raster tile art, sliced atlas layout, map layers, fish-zone data, prop placement, or the tilemap renderer. It intentionally excludes RunPod, deleted legacy regional maps, and broader vertical-slice checks so the current base-map signal stays readable.

The gate covers:

- current basemap pytest contract
- PIL preview render
- shoreline structural quality
- fishing-edge access report
- visual review freshness and grey-void checks
- completion audit and review packet
- Godot tilemap load, snapshot, walkability, fishing detector, and dual-grid prototype smoke
- release manifest generation at `reports/basemap_release_manifest.md`

`tools/build_basemap_release_manifest.py` summarizes the current base-map release candidate: map path, current v12 terrain atlas, v03 water overlay, fish pools, water zones, fishing edges, prop counts, visual review contact sheet, verification status, and the explicit approval command.

`tools/build_basemap_visual_approval_checklist.py` writes `reports/basemap_visual_approval_checklist.md`, a short human checklist for judging the latest windowed snapshots before recording final approval or rejection.

`tools/build_basemap_visual_approval_board.py` writes `reports/basemap_visual_approval_board.html`, a standalone image board that embeds the contact sheet, each review snapshot, and the approve/reject commands.

`tools/validate_basemap_visual_approval_board.py` writes `reports/basemap_visual_approval_board_validation.md` and checks that all embedded image paths resolve and that windowed snapshots remain `1366x768`.

## 2026-06-08 Runtime Grid Softening Atlas v11

`basemap_raw_atlas_v11_16px.png` was the grid-softening runtime terrain atlas before v12. It keeps the generated raster tile IDs and layout from v10, then more aggressively softens only broad repeated fill tiles:

- broad grass tiles
- stable shallow water fill
- stable deep water fill

This pass targets the visible checker/grid read in large fields and water bodies without changing collision, fish zones, water-life overlays, shore mask IDs, or prop placement.

Evidence:

- `reports/basemap_raw_atlas_v11_contact.png`: before/after contact sheet for broad-fill tiles.
- `reports/basemap_raw_atlas_v11_report.json`: records `mean_seam_energy_before=3.094` and `mean_seam_energy_after=0.011`.

## 2026-06-08 Runtime Fill Flattening Atlas v12

`basemap_raw_atlas_v12_16px.png` is now the current runtime terrain atlas. It keeps generated raster tile IDs, shore masks, water-life overlay IDs, and map data unchanged, but flattens broad grass/water fill tiles so wide fields read as continuous terrain rather than repeated texture cards.

Evidence:

- `reports/basemap_raw_atlas_v12_contact.png`: before/after contact sheet for broad-fill readability.
- `reports/basemap_raw_atlas_v12_report.json`: records the current fill flattening pass and accepted runtime promotion.
