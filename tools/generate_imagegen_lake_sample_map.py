#!/usr/bin/env python3
"""Build a small image-generated tileset lake sample and preview image."""

from __future__ import annotations

import json
from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
TILE = 32
WIDTH = 32
HEIGHT = 24
TILESET_DIR = GODOT / "assets/tilesets/imagegen_overworld_v01"
META_PATH = TILESET_DIR / "imagegen_overworld_tileset_v01.json"
MAP_PATH = GODOT / "assets/maps/debug_imagegen_lake_sample_v01.json"
REPORT_DIR = ROOT / "reports/imagegen_lake_sample_v01"
PREVIEW_PATH = REPORT_DIR / "debug_imagegen_lake_sample_v01.png"


def load_tile_ids() -> tuple[dict[str, int], dict]:
    meta = json.loads(META_PATH.read_text(encoding="utf-8"))
    return {tile["name"]: int(tile["id"]) for tile in meta["tiles"]}, meta


def blank(tile_name: str, tile_ids: dict[str, int]) -> list[list[int]]:
    return [[tile_ids[tile_name] for _x in range(WIDTH)] for _y in range(HEIGHT)]


def empty() -> list[list[int]]:
    return [[-1 for _x in range(WIDTH)] for _y in range(HEIGHT)]


def lake_cells() -> set[tuple[int, int]]:
    cells: set[tuple[int, int]] = set()
    for y in range(7, 17):
        for x in range(8, 24):
            cells.add((x, y))
    return cells


def deep_cells(lake: set[tuple[int, int]]) -> set[tuple[int, int]]:
    deep: set[tuple[int, int]] = set()
    for x, y in lake:
        if all((x + dx, y + dy) in lake for dx, dy in ((0, -1), (1, 0), (0, 1), (-1, 0))):
            if 8 <= x <= 23 and 8 <= y <= 14:
                deep.add((x, y))
    return deep


def choose_shore_tile(x: int, y: int, lake: set[tuple[int, int]]) -> str | None:
    land_top = (x, y - 1) not in lake
    land_bottom = (x, y + 1) not in lake
    land_left = (x - 1, y) not in lake
    land_right = (x + 1, y) not in lake

    # Name-based orientation: each tile is placed on a water cell and named for
    # the side where land touches that water cell.
    if land_top and land_left:
        return "shore_outer_tl"
    if land_top and land_right:
        return "shore_outer_tr"
    if land_bottom and land_left:
        return "shore_outer_bl"
    if land_bottom and land_right:
        return "shore_outer_br"
    if land_top:
        return "shore_top"
    if land_bottom:
        return "shore_bottom"
    if land_left:
        return "shore_left"
    if land_right:
        return "shore_right"
    return None


def choose_deep_transition(x: int, y: int, deep: set[tuple[int, int]]) -> str | None:
    shallow_top = (x, y - 1) not in deep
    shallow_bottom = (x, y + 1) not in deep
    shallow_left = (x - 1, y) not in deep
    shallow_right = (x + 1, y) not in deep
    if shallow_top and shallow_left:
        return "shallow_to_deep_outer_tl"
    if shallow_top and shallow_right:
        return "shallow_to_deep_outer_tr"
    if shallow_bottom and shallow_left:
        return "shallow_to_deep_outer_bl"
    if shallow_bottom and shallow_right:
        return "shallow_to_deep_outer_br"
    if shallow_top:
        return "shallow_to_deep_top"
    if shallow_bottom:
        return "shallow_to_deep_bottom"
    if shallow_left:
        return "shallow_to_deep_left"
    if shallow_right:
        return "shallow_to_deep_right"
    return None


def build_map() -> dict:
    tile_ids, meta = load_tile_ids()
    lake = lake_cells()
    deep = deep_cells(lake)

    ground = blank("grass_base_01", tile_ids)
    water = empty()
    shoreline = empty()
    transition = empty()
    overlay = empty()

    for y in range(HEIGHT):
        for x in range(WIDTH):
            if (x, y) in lake:
                water[y][x] = tile_ids["shallow_water_02"] if (x, y) in deep else tile_ids["shallow_water_03"]
                shore_name = choose_shore_tile(x, y, lake)
                if shore_name is not None:
                    shoreline[y][x] = tile_ids[shore_name]
                # Keep the first acceptance sample focused on shoreline
                # direction. The generated deep-transition tiles need a
                # separate pass before broad repeated placement.

    for x, y, name in [
        (4, 5, "grass_flower_small"),
        (9, 5, "dirt_patch_small"),
        (25, 7, "reed_edge_overlay"),
        (23, 15, "lily_pad_tile"),
        (7, 17, "pebble_overlay"),
        (15, 17, "shoreline_grass_overlay"),
    ]:
        overlay[y][x] = tile_ids[name]

    for x in range(10, 22):
        ground[19][x] = tile_ids["dirt_path_center"]
    for y in range(3, 20):
        ground[y][3] = tile_ids["dirt_path_center"]

    return {
        "name": "debug_imagegen_lake_sample_v01",
        "tile_size": TILE,
        "width": WIDTH,
        "height": HEIGHT,
        "tileset": meta["atlas_path"],
        "spawn": {"x": 16, "y": 4},
        "tile_index": {name: tile_ids[name] for name in sorted(tile_ids)},
        "layers": [
            {"name": "ground", "z_index": -260, "cells": ground},
            {"name": "water_base", "z_index": -250, "cells": water},
            {"name": "shoreline_named_direction", "z_index": -240, "cells": shoreline},
            {"name": "deep_water_transition", "z_index": -235, "cells": transition},
            {"name": "detail_tiles", "z_index": -230, "cells": overlay},
        ],
        "hotspot_zones": [
            {
                "id": "sample_lake",
                "kind": "lake",
                "x": 5,
                "y": 6,
                "w": 22,
                "h": 11,
                "interest_radius_px": 160.0,
                "spawn_rate_mult": 1.0,
                "max_duration": 120.0,
                "weight": 1.0,
            }
        ],
        "collision": {"solid_props": []},
        "props": {"items": []},
    }


def render_preview(map_data: dict) -> None:
    atlas_path = GODOT / map_data["tileset"].replace("res://", "")
    atlas = Image.open(atlas_path).convert("RGBA")
    columns = atlas.width // TILE
    canvas = Image.new("RGBA", (WIDTH * TILE, HEIGHT * TILE), (0, 0, 0, 255))
    for layer in map_data["layers"]:
        for y, row in enumerate(layer["cells"]):
            for x, tile_id in enumerate(row):
                if tile_id < 0:
                    continue
                tx = (tile_id % columns) * TILE
                ty = (tile_id // columns) * TILE
                tile = atlas.crop((tx, ty, tx + TILE, ty + TILE))
                canvas.alpha_composite(tile, (x * TILE, y * TILE))
    REPORT_DIR.mkdir(parents=True, exist_ok=True)
    canvas.save(PREVIEW_PATH)


def main() -> int:
    map_data = build_map()
    MAP_PATH.write_text(json.dumps(map_data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    render_preview(map_data)
    print(f"wrote map: {MAP_PATH}")
    print(f"wrote preview: {PREVIEW_PATH}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
