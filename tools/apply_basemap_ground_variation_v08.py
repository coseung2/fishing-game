#!/usr/bin/env python
"""Apply v08 atlas and distribute raster grass variants across the current basemap."""

from __future__ import annotations

import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
MAP = GODOT / "assets" / "maps" / "basemap_mid_lake_v01.json"
META = GODOT / "assets" / "tilesets" / "basemap_raw_atlas_v12_16px.json"


def noise_int(x: int, y: int, seed: int) -> int:
    value = (x * 374761393 + y * 668265263 + seed * 982451653) & 0xFFFFFFFF
    value = (value ^ (value >> 13)) * 1274126177 & 0xFFFFFFFF
    return (value ^ (value >> 16)) & 0xFFFF


def main() -> int:
    data = json.loads(MAP.read_text(encoding="utf-8"))
    tiles = json.loads(META.read_text(encoding="utf-8"))["tiles"]
    data["tileset"] = "res://assets/tilesets/basemap_raw_atlas_v12_16px.png"

    ground_layer = next(layer for layer in data["layers"] if layer["name"] == "ground")
    water_layer = next(layer for layer in data["layers"] if layer["name"] == "water_base")
    ground = ground_layer["cells"]
    water = water_layer["cells"]
    protected = {
        tiles["path_base"],
        tiles["path_vertical"],
        tiles["path_horizontal"],
        tiles["path_corner_nw"],
        tiles["path_corner_ne"],
        tiles["path_corner_sw"],
        tiles["path_corner_se"],
        tiles["path_t"],
        tiles["path_cross"],
    }
    protected |= {tiles[f"grass_water_mask_{index:02d}"] for index in range(16)}
    variants = [
        tiles["grass_base"],
        tiles["grass_alt"],
        tiles["sparse_grass"],
        tiles["grass_var_08"],
        tiles["grass_var_09"],
        tiles["grass_var_10"],
    ]
    weights = [0, 0, 0, 0, 1, 1, 2, 3, 4, 5]
    changed = 0
    for y, row in enumerate(ground):
        for x, tile_id in enumerate(row):
            if int(water[y][x]) >= 0 or int(tile_id) in protected:
                continue
            roll = noise_int(x, y, 83) % 100
            if roll < 30:
                next_tile = variants[weights[(noise_int(x, y, 97) + x + y) % len(weights)]]
            elif roll < 34:
                next_tile = tiles["tall_grass"]
            elif roll < 37:
                next_tile = tiles["flower_grass"]
            else:
                next_tile = tiles["grass_base"]
            if int(tile_id) != next_tile:
                row[x] = next_tile
                changed += 1

    data.setdefault("art_quality_notes", {})["v08"] = (
        "Uses the v08 image-generated atlas cleanup and distributes raster grass variants across broad grass fields."
    )
    MAP.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"updated {MAP}")
    print(f"ground_variant_cells_changed={changed}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
