"""Move water tiles out of ground into a dedicated water_base layer."""

from __future__ import annotations

import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
MAP = GODOT / "assets" / "maps" / "basemap_mid_lake_v01.json"
ATLAS_META = GODOT / "assets" / "tilesets" / "basemap_raw_atlas_v12_16px.json"


def main() -> None:
    data = json.loads(MAP.read_text(encoding="utf-8"))
    tiles = json.loads(ATLAS_META.read_text(encoding="utf-8"))["tiles"]
    water_ids = {tiles[f"water_base_{i:02d}"] for i in range(16)} | {
        tiles[f"shallow_deep_mask_{i:02d}"] for i in range(16)
    }
    width = int(data["width"])
    height = int(data["height"])
    ground_fill = tiles["grass_base"]
    water_cells = [[-1 for _ in range(width)] for _ in range(height)]

    new_layers = []
    inserted_water = False
    for layer in data.get("layers", []):
        if layer.get("name") == "water_base":
            continue
        if layer.get("name") == "ground":
            cells = layer["cells"]
            for y, row in enumerate(cells):
                for x, tile_id in enumerate(row):
                    if int(tile_id) in water_ids:
                        water_cells[y][x] = int(tile_id)
                        row[x] = ground_fill
            new_layers.append(layer)
            new_layers.append(
                {
                    "name": "water_base",
                    "z_index": -248,
                    "material": "repeated_water_overlay",
                    "overlay_texture": "res://assets/tilesets/basemap_water_overlay_v01.png",
                    "cells": water_cells,
                }
            )
            inserted_water = True
        else:
            new_layers.append(layer)

    if not inserted_water:
        raise RuntimeError("ground layer not found")

    data["layers"] = new_layers
    data.setdefault("authoring_contract", {})[
        "water_layer_contract"
    ] = "water tiles live in the water_base layer so repeated texture overlays can affect water only."
    data.setdefault("art_quality_notes", {})[
        "water_layer_split_v01"
    ] = "split water out of ground for Godot TileMapLayer overlay material experimentation"
    MAP.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"updated {MAP}")


if __name__ == "__main__":
    main()
