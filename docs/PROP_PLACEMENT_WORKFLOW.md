# Prop Placement Workflow

This project renders world props from JSON as bottom-center anchored sprites.
Do not hand-type raw pixel coordinates into map JSON.

## Runtime Contract

`WorldPropRenderer.gd` renders each prop like this:

```gdscript
sprite.position = Vector2(position_x, position_y)
sprite.offset = Vector2(0, -region_height * 0.5)
sprite.z_index = y_sort
```

Treat `props.items[].position` as the object's foot point, not its image center.

For a prop placed on tile `(tx, ty)`:

```text
prop_x = tx * 32 + 16
prop_y = ty * 32 + 32
y_sort = prop_y
```

Tile cells still use normal tile coordinates:

```text
cells[ty][tx] = TILE_ID
```

## Python Builder

Use [tools/prop_placement.py](../tools/prop_placement.py) for map prop placement and normalization.

```python
from tools.prop_placement import prop_at

item = prop_at("pine_tree", 10, 20, 1.0, "forest pine 01")
```

Result:

```json
{
  "kind": "pine_tree",
  "position": [336.0, 672.0],
  "scale": 1.0,
  "y_sort": 672.0,
  "label": "forest pine 01"
}
```

To normalize an existing map and regenerate prop footprints:

```powershell
python tools\prop_placement.py godot_fishing_aquarium\assets\maps\fishery_overworld_tilemap_v31.json
```

The tool also writes `collision.solid_props` from `PROP_FOOTPRINT` so collisions match each prop's foot area instead of the full image.

## Godot Placement Cursor

The in-game debug cursor lives at:

[PropPlacementCursor.gd](../godot_fishing_aquarium/scripts/tools/PropPlacementCursor.gd)

Controls:

```text
Ctrl+P   Toggle placement cursor
G        Use 32px grid snap while held
Shift    Use 16px half-grid snap while held
Enter    Copy current prop JSON item to clipboard
```

The cursor displays current pixel and tile coordinates. It copies JSON in the same bottom-center format used by the map.

## Current Map Contract

Current production map:

[fishery_overworld_tilemap_v31.json](../godot_fishing_aquarium/assets/maps/fishery_overworld_tilemap_v31.json)

Important fields:

```json
"prop_placement_contract": {
  "coordinate_space": "pixels",
  "anchor": "bottom-center",
  "formula": "x = tile_x * 32 + 16; y = tile_y * 32 + 32; y_sort = y",
  "builder": "tools/prop_placement.py"
}
```

## Verification

Run these after changing map placement:

```powershell
pytest tests\test_tilemap_assets.py -q
```

```powershell
$exe = Get-ChildItem -Path "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe" -Recurse -File -Filter "Godot_v4.6.2-stable_win64_console.exe" | Select-Object -First 1 -ExpandProperty FullName
& $exe --headless --path "C:\Users\심보승\Desktop\Projects\fishing game\godot_fishing_aquarium" -- --tilemap-smoke
& $exe --path "C:\Users\심보승\Desktop\Projects\fishing game\godot_fishing_aquarium" -- --tilemap-region-snapshot-smoke
```

Open the latest snapshot:

```text
C:\Users\심보승\AppData\Roaming\Godot\app_userdata\Fishing Aquarium Tycoon\tilemap_region_snapshots\02_map_mid.png
```

## Rules For Future Sessions

- Do not place props by raw pixel guesses.
- Use `prop_at(kind, tx, ty)` or the Godot placement cursor.
- Keep JSON schema unchanged; put offsets in builder tables.
- Keep prop collision as foot-area footprints.
- Verify both tests and rendered snapshots before calling placement done.
