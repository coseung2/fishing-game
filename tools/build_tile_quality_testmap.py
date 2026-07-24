#!/usr/bin/env python
"""Build an isolated tile-quality test map for overworld art review."""

from __future__ import annotations

import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
OUTPUT = GODOT / "assets" / "maps" / "tile_quality_testmap_v01.json"

WIDTH = 40
HEIGHT = 24
TILESET = "res://assets/tilesets/map_tiles_fishery_raised_bank_v10.png"

TILE_INDEX = {
    "grass_high_base": 0,
    "dirt_high_base": 1,
    "grass_edge_fringe_overlay": 2,
    "dirt_pebble_detail_overlay": 3,
    "deep_water_base": 4,
    "shallow_water_base": 5,
    "water_ripple_overlay": 6,
    "submerged_rocks_overlay": 7,
    "raised_bank_bottom_edge": 8,
    "raised_bank_top_edge": 9,
    "raised_bank_left_edge": 10,
    "raised_bank_right_edge": 11,
    "raised_bank_outer_corner_bottom_left": 12,
    "raised_bank_outer_corner_bottom_right": 13,
    "raised_bank_inner_corner": 14,
    "raised_bank_wet_shadow_overlay": 15,
    "grass_to_dirt_north": 16,
    "grass_to_dirt_south": 17,
    "grass_to_dirt_west": 18,
    "grass_to_dirt_east": 19,
    "dirt_to_water_north": 20,
    "dirt_to_water_south": 21,
    "dirt_to_water_west": 22,
    "dirt_to_water_east": 23,
    "foam_line_horizontal_overlay": 24,
    "foam_line_vertical_overlay": 25,
    "water_fill_lip_overlay": 26,
    "bank_crack_detail_overlay": 27,
    "tall_grass_overhang_overlay": 28,
    "wet_stones_waterline_overlay": 29,
    "wooden_fishing_ledge_edge": 30,
    "empty": 31,
}


def layer(fill: int = -1) -> list[list[int]]:
    return [[fill for _x in range(WIDTH)] for _y in range(HEIGHT)]


def rect(cells: list[list[int]], x: int, y: int, w: int, h: int, value: int) -> None:
    for yy in range(y, y + h):
        for xx in range(x, x + w):
            if 0 <= xx < WIDTH and 0 <= yy < HEIGHT:
                cells[yy][xx] = value


def hline(cells: list[list[int]], x: int, y: int, w: int, value: int) -> None:
    rect(cells, x, y, w, 1, value)


def vline(cells: list[list[int]], x: int, y: int, h: int, value: int) -> None:
    rect(cells, x, y, 1, h, value)


def build_map() -> dict:
    idx = TILE_INDEX
    water = layer()
    underwater_detail = layer()
    shore_transition = layer()
    ground = layer(idx["grass_high_base"])
    bank = layer()
    water_fill = layer()
    detail = layer()

    # Large lake: exposes long straight shore, corners, water variation, and overlay repetition.
    rect(water, 2, 2, 14, 9, idx["deep_water_base"])
    rect(water, 3, 3, 12, 7, idx["shallow_water_base"])
    rect(ground, 2, 2, 14, 9, -1)
    for x in range(3, 15, 3):
        water[5][x] = idx["deep_water_base"]
        water_fill[4][x] = idx["water_fill_lip_overlay"]
    hline(detail, 2, 1, 14, idx["foam_line_horizontal_overlay"])
    hline(detail, 2, 11, 14, idx["foam_line_horizontal_overlay"])
    vline(detail, 1, 2, 9, idx["foam_line_vertical_overlay"])
    vline(detail, 16, 2, 9, idx["foam_line_vertical_overlay"])
    detail[1][1] = idx["wet_stones_waterline_overlay"]
    detail[11][16] = idx["wet_stones_waterline_overlay"]

    # Thin river: catches one-tile-wide water edge problems.
    rect(water, 20, 2, 3, 16, idx["shallow_water_base"])
    rect(ground, 20, 2, 3, 16, -1)
    for y in range(2, 18, 2):
        water[y][21] = idx["deep_water_base"]
        detail[y][19] = idx["foam_line_vertical_overlay"]
        detail[y][23] = idx["foam_line_vertical_overlay"]

    # Small pond: exposes tight corner behavior.
    rect(water, 28, 3, 6, 5, idx["shallow_water_base"])
    rect(ground, 28, 3, 6, 5, -1)
    water[5][30] = idx["deep_water_base"]
    detail[2][29] = idx["foam_line_horizontal_overlay"]
    detail[8][32] = idx["foam_line_horizontal_overlay"]
    detail[4][27] = idx["foam_line_vertical_overlay"]
    detail[6][34] = idx["foam_line_vertical_overlay"]

    # Dirt island and path crossing: catches sticker-like ground transitions.
    rect(ground, 4, 15, 12, 6, idx["dirt_high_base"])
    hline(detail, 4, 14, 12, idx["grass_to_dirt_north"])
    hline(detail, 4, 21, 12, idx["grass_to_dirt_south"])
    vline(detail, 3, 15, 6, idx["grass_to_dirt_west"])
    vline(detail, 16, 15, 6, idx["grass_to_dirt_east"])
    hline(ground, 6, 18, 9, idx["wooden_fishing_ledge_edge"])
    vline(ground, 10, 15, 6, idx["wooden_fishing_ledge_edge"])

    # Raised bank rectangle: exposes edge direction and corner consistency.
    rect(bank, 25, 13, 10, 6, idx["raised_bank_wet_shadow_overlay"])
    hline(bank, 25, 13, 10, idx["raised_bank_top_edge"])
    hline(bank, 25, 18, 10, idx["raised_bank_bottom_edge"])
    vline(bank, 25, 14, 4, idx["raised_bank_left_edge"])
    vline(bank, 34, 14, 4, idx["raised_bank_right_edge"])
    bank[18][25] = idx["raised_bank_outer_corner_bottom_left"]
    bank[18][34] = idx["raised_bank_outer_corner_bottom_right"]
    bank[13][25] = idx["raised_bank_inner_corner"]
    bank[13][34] = idx["raised_bank_inner_corner"]
    detail[15][27] = idx["bank_crack_detail_overlay"]
    detail[17][31] = idx["tall_grass_overhang_overlay"]

    for yy in range(HEIGHT):
        for xx in range(WIDTH):
            if water[yy][xx] < 0:
                continue
            touches_land = False
            horizontal_edge = False
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx = xx + dx
                ny = yy + dy
                if 0 <= nx < WIDTH and 0 <= ny < HEIGHT and ground[ny][nx] >= 0:
                    touches_land = True
                    if dy != 0:
                        horizontal_edge = True
            if touches_land:
                shore_transition[yy][xx] = (
                    idx["foam_line_horizontal_overlay"] if horizontal_edge else idx["foam_line_vertical_overlay"]
                )

    return {
        "name": "tile_quality_testmap_v01",
        "tile_size": 32,
        "width": WIDTH,
        "height": HEIGHT,
        "tileset": TILESET,
        "spawn": {"x": 6, "y": 13},
        "tile_index": idx,
        "layers": [
            {"name": "water_base", "z_index": -270, "cells": water},
            {"name": "underwater_detail", "z_index": -260, "cells": underwater_detail},
            {"name": "shore_transition_tiles", "z_index": -255, "cells": shore_transition},
            {"name": "ground", "z_index": -250, "cells": ground},
            {"name": "raised_bank_wall", "z_index": -245, "cells": bank},
            {"name": "water_fill_overlay", "z_index": -238, "cells": water_fill},
            {"name": "detail_tiles", "z_index": -230, "cells": detail},
        ],
        "props": {"atlas": "", "items": []},
        "water_overlays": {"atlas": "", "atlas_regions": {}, "items": []},
        "water_overlay_groups": [],
        "collision": {
            "water_tiles": ["deep_water_base", "shallow_water_base"],
            "wall_tiles": [
                "raised_bank_bottom_edge",
                "raised_bank_top_edge",
                "raised_bank_left_edge",
                "raised_bank_right_edge",
                "raised_bank_outer_corner_bottom_left",
                "raised_bank_outer_corner_bottom_right",
                "raised_bank_inner_corner",
            ],
            "solid_props": [],
        },
        "vision_test_contract": {
            "purpose": "Reject incoherent tile art before production map promotion.",
            "required_zones": [
                "large_lake",
                "thin_river",
                "small_pond",
                "dirt_path_crossing",
                "raised_bank_rectangle",
            ],
            "rubric": "docs/TILESET_ART_DIRECTION.md",
            "snapshot_doc": "docs/TILESET_VISION_VERIFICATION.md",
        },
    }


def main() -> int:
    OUTPUT.write_text(json.dumps(build_map(), ensure_ascii=False, indent=2), encoding="utf-8")
    print(OUTPUT)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
