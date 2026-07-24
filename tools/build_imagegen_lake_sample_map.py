#!/usr/bin/env python3
"""Build a small lake sample map using the image-generated tileset.

Scope is intentionally tiny: prove shoreline direction mapping on one lake
before touching production maps.
"""

from __future__ import annotations

import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
TILESET_META = GODOT / "assets/tilesets/imagegen_overworld_v01/imagegen_overworld_tileset_v01.json"
OUT = GODOT / "assets/maps/imagegen_small_lake_sample_v01.json"
WIDTH = 34
HEIGHT = 24


def blank(value: int = -1) -> list[list[int]]:
    return [[value for _x in range(WIDTH)] for _y in range(HEIGHT)]


def load_tile_ids() -> dict[str, int]:
    data = json.loads(TILESET_META.read_text(encoding="utf-8"))
    return {tile["name"]: int(tile["id"]) for tile in data["tiles"]}


def lake_mask() -> list[list[bool]]:
    mask = [[False for _x in range(WIDTH)] for _y in range(HEIGHT)]
    cx, cy = 17.0, 12.0
    for y in range(HEIGHT):
        for x in range(WIDTH):
            nx = (x - cx) / 8.8
            ny = (y - cy) / 5.8
            wobble = ((x * 13 + y * 17) % 7 - 3) * 0.035
            if nx * nx + ny * ny < 1.0 + wobble:
                mask[y][x] = True
    for x, y in [(9, 9), (10, 8), (24, 10), (25, 11), (13, 17), (21, 7), (22, 7)]:
        if 0 <= x < WIDTH and 0 <= y < HEIGHT:
            mask[y][x] = not mask[y][x]
    return mask


def is_water(mask: list[list[bool]], x: int, y: int) -> bool:
    return 0 <= x < WIDTH and 0 <= y < HEIGHT and mask[y][x]


def shoreline_tile(tile: dict[str, int], mask: list[list[bool]], x: int, y: int) -> int:
    water_up = is_water(mask, x, y - 1)
    water_down = is_water(mask, x, y + 1)
    water_left = is_water(mask, x - 1, y)
    water_right = is_water(mask, x + 1, y)
    count = sum([water_up, water_down, water_left, water_right])
    if count >= 2:
        if water_up and water_left:
            return tile["shore_inner_tl"]
        if water_up and water_right:
            return tile["shore_inner_tr"]
        if water_down and water_left:
            return tile["shore_inner_bl"]
        if water_down and water_right:
            return tile["shore_inner_br"]
        return tile["wet_sand_01"]
    if water_up:
        return tile["shore_top"]
    if water_down:
        return tile["shore_bottom"]
    if water_left:
        return tile["shore_left"]
    if water_right:
        return tile["shore_right"]
    diag_up_left = is_water(mask, x - 1, y - 1)
    diag_up_right = is_water(mask, x + 1, y - 1)
    diag_down_left = is_water(mask, x - 1, y + 1)
    diag_down_right = is_water(mask, x + 1, y + 1)
    if diag_up_left:
        return tile["shore_outer_tl"]
    if diag_up_right:
        return tile["shore_outer_tr"]
    if diag_down_left:
        return tile["shore_outer_bl"]
    if diag_down_right:
        return tile["shore_outer_br"]
    return -1


def build() -> dict:
    tile = load_tile_ids()
    mask = lake_mask()
    ground = blank(tile["grass_base_01"])
    water = blank()
    shore = blank()
    overlay = blank()
    for y in range(HEIGHT):
        for x in range(WIDTH):
            if (x * 5 + y * 7) % 23 == 0:
                ground[y][x] = tile["grass_base_02"]
            if (x * 11 + y * 3) % 41 == 0:
                ground[y][x] = tile["grass_dark_01"]
            if mask[y][x]:
                ground[y][x] = tile["wet_sand_01"]
                water[y][x] = tile["deep_water_01"] if 12 <= x <= 22 and 9 <= y <= 15 else tile["shallow_water_01"]
                if (x + y) % 11 == 0:
                    overlay[y][x] = tile["water_detail_ripple"]
            else:
                shore_id = shoreline_tile(tile, mask, x, y)
                if shore_id >= 0:
                    ground[y][x] = tile["sand_base_01"]
                    shore[y][x] = shore_id
                    if (x * 3 + y) % 13 == 0:
                        overlay[y][x] = tile["shoreline_grass_overlay"]
    # One tiny path approaching the lake, still outside the production map.
    for x in range(1, 10):
        ground[18][x] = tile["dirt_path_center"]
    ground[18][10] = tile["dirt_path_edge_right"]
    overlay[16][11] = tile["reed_edge_overlay"]
    overlay[8][22] = tile["reed_edge_overlay"]
    overlay[13][24] = tile["small_rock_water_edge"]
    overlay[12][16] = tile["lily_pad_tile"]
    return {
        "id": "imagegen_small_lake_sample_v01",
        "name": "ImageGen Small Lake Sample",
        "width": WIDTH,
        "height": HEIGHT,
        "tile_size": 32,
        "tileset": "res://assets/tilesets/imagegen_overworld_v01/atlas/imagegen_overworld_tileset_v01.png",
        "tile_index": tile,
        "shoreline_direction_contract": {
            "shore_top": "land tile with water above it",
            "shore_bottom": "land tile with water below it",
            "shore_left": "land tile with water left of it",
            "shore_right": "land tile with water right of it",
            "shore_inner_*": "orthogonal water touches two sides of the land tile",
            "shore_outer_*": "diagonal water touches the land tile corner only",
        },
        "layers": [
            {"name": "ground", "z_index": -240, "cells": ground},
            {"name": "water_base", "z_index": -270, "cells": water},
            {"name": "shoreline", "z_index": -232, "cells": shore},
            {"name": "detail_tiles", "z_index": -226, "cells": overlay},
        ],
        "props": {"items": [], "atlas": "", "atlas_regions": {}},
        "collision": {"water_tiles": [tile["shallow_water_01"], tile["deep_water_01"]], "solid_props": []},
        "hotspot_zones": [{"id": "sample_lake", "kind": "lake", "x": 8, "y": 6, "w": 18, "h": 12}],
    }


def main() -> int:
    data = build()
    OUT.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"sample_map={OUT}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
