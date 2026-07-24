# Tilemap Vision Verification

Use this workflow before promoting any tile art into the production overworld map.

## Scope

Vision verification judges rendered screenshots, not raw tileset PNGs. The goal is to catch AI-slop failure modes before they reach `fishery_overworld_tilemap_v31.json`.

## Surfaces

Primary surface:

- Shows: isolated tile-quality test map.
- Main action: inspect terrain joins and repeated patterns.
- Supporting controls: debug grid, layer overlay, camera pan/zoom.
- Leads to: production `v31` region snapshot only after passing the isolated test.

Secondary surface:

- Shows: production region snapshots.
- Main action: confirm the approved tiles still work in real map context.
- Supporting controls: snapshot folder and review notes.
- Returns to: tile-quality test map when failures appear.

## Snapshot Commands

Headless structural smoke:

```powershell
$godot = "C:\Users\심보승\AppData\Local\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.6.2-stable_win64_console.exe"
& $godot --headless --path godot_fishing_aquarium --scene res://scenes/debug/WorldMapDebugEditor.tscn -- --debug-map=res://assets/maps/tile_quality_testmap_v01.json --debug-editor-snapshot-smoke
```

Visible snapshot for vision review:

```powershell
$godot = "C:\Users\심보승\AppData\Local\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.6.2-stable_win64_console.exe"
& $godot --path godot_fishing_aquarium --scene res://scenes/debug/WorldMapDebugEditor.tscn -- --debug-map=res://assets/maps/tile_quality_testmap_v01.json --debug-editor-snapshot-smoke --snapshot-dir="C:/Users/심보승/Desktop/Projects/fishing game/reports/tile_quality_vision"
```

Expected visible output:

```text
reports/tile_quality_vision/tile_quality_testmap.png
```

## Vision Prompt

Use this prompt when asking a vision model or human reviewer to judge the snapshot:

```text
Judge this top-down 32px pixel-art tilemap test screen for production readiness.
Score 1-5 for cohesion, transition quality, gameplay readability, repetition control, and pixel discipline.
Reject if any shore, raised-bank, water, or path transition reads as pasted AI texture, square stamp, checkerboard repetition, or mixed-resolution art.
Return PASS only if every category meets the thresholds in docs/TILESET_ART_DIRECTION.md.
List the exact visible failures and the map zone where each failure appears.
```

## Promotion Rule

Do not edit `fishery_overworld_tilemap_v31.json` until:

- `python -m pytest tests/test_tile_quality_workflow.py -q` passes.
- The visible test-map snapshot exists.
- Vision review returns PASS on the isolated test map.
- A production region snapshot pass confirms the same tiles in real gameplay context.
