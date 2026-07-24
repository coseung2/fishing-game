"""Add a visual-only shoreline detail overlay to the basemap."""

from __future__ import annotations

import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
MAP = GODOT / "assets" / "maps" / "basemap_mid_lake_v01.json"
ATLAS_META = GODOT / "assets" / "tilesets" / "basemap_raw_atlas_v12_16px.json"


def noise(x: int, y: int, seed: int) -> int:
    value = (x * 374761393 + y * 668265263 + seed * 982451653) & 0xFFFFFFFF
    value = (value ^ (value >> 13)) * 1274126177 & 0xFFFFFFFF
    return (value ^ (value >> 16)) & 0xFFFF


def main() -> None:
    data = json.loads(MAP.read_text(encoding="utf-8"))
    tiles = json.loads(ATLAS_META.read_text(encoding="utf-8"))["tiles"]
    width = int(data["width"])
    height = int(data["height"])
    water = next(layer["cells"] for layer in data["layers"] if layer["name"] == "water_base")
    overlay = [[-1 for _ in range(width)] for _ in range(height)]

    water_cells = {(x, y) for y, row in enumerate(water) for x, value in enumerate(row) if int(value) >= 0}
    for x, y in sorted(water_cells):
        land_neighbors = 0
        diagonal_land_neighbors = 0
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            nx, ny = x + dx, y + dy
            if 0 <= nx < width and 0 <= ny < height and (nx, ny) not in water_cells:
                land_neighbors += 1
        for dx, dy in ((1, 1), (1, -1), (-1, 1), (-1, -1)):
            nx, ny = x + dx, y + dy
            if 0 <= nx < width and 0 <= ny < height and (nx, ny) not in water_cells:
                diagonal_land_neighbors += 1
        if land_neighbors <= 0:
            continue
        roll = noise(x, y, 31) % 100
        run_roll = noise(x // 2, y // 2, 73) % 100
        if land_neighbors >= 2 and roll < 34:
            overlay[y][x] = tiles["foam_accent"]
        elif roll < 20:
            overlay[y][x] = tiles["foam_line"]
        elif roll < 28:
            overlay[y][x] = tiles["water_grass"]
        elif roll < 33:
            overlay[y][x] = tiles["ripple_ring"]
        elif roll < 39:
            overlay[y][x] = tiles["reed"]
        elif roll < 45 and diagonal_land_neighbors > 0:
            overlay[y][x] = tiles["cattail"]
        elif land_neighbors == 1 and run_roll < 18:
            overlay[y][x] = tiles["foam_line"]

    layers = [layer for layer in data["layers"] if layer.get("name") != "shore_detail_overlay"]
    insert_at = 0
    for index, layer in enumerate(layers):
        if layer.get("name") == "water_base":
            insert_at = index + 1
            break
    layers.insert(insert_at, {"name": "shore_detail_overlay", "z_index": -238, "cells": overlay})
    data["layers"] = layers
    data.setdefault("art_quality_notes", {})[
        "shore_detail_overlay_v02"
    ] = "visual-only foam/ripple/reed/water-grass scatter on water cells touching land, with denser long-edge accents to soften blocky shore steps"
    MAP.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"updated {MAP}")


if __name__ == "__main__":
    main()
