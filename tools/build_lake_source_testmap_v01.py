#!/usr/bin/env python
"""Slice the approved lake source art into a real Godot TileMap test map.

This packages the approved source image as unique 64px TileMapLayer cells.
It does not procedurally generate terrain art, palette-swap tiles, or synthesize
creative terrain pixels. The only non-source pixels are transparent collision
marker tiles appended after the visual atlas.
"""

from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageStat


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
SOURCE = ROOT / "art_sources" / "tileset_candidates" / "lake_tilemap_art_source_v01.png"
REVIEW = ROOT / "art_sources" / "tileset_candidates" / "lake_tilemap_art_source_v01.review.json"
ATLAS = GODOT / "assets" / "tilesets" / "lake_source_tiles_v01_64px.png"
ATLAS_META = GODOT / "assets" / "tilesets" / "lake_source_tiles_v01_64px.json"
MAP = GODOT / "assets" / "maps" / "lake_source_testmap_v01.json"

TILE_SIZE = 64
WIDTH = 24
# Use the coherent top map area. The source rows below this are tile/prop samples.
HEIGHT = 11
VISUAL_TILE_COUNT = WIDTH * HEIGHT
WATER_A = VISUAL_TILE_COUNT
DEEP_WATER_A = VISUAL_TILE_COUNT + 1
SHORE_TOP = VISUAL_TILE_COUNT + 2
DOCK_PLANKS = VISUAL_TILE_COUNT + 3


def _blank_layer(fill: int = -1) -> list[list[int]]:
    return [[fill for _x in range(WIDTH)] for _y in range(HEIGHT)]


def _visual_layer() -> list[list[int]]:
    return [[y * WIDTH + x for x in range(WIDTH)] for y in range(HEIGHT)]


def _is_blueish(tile: Image.Image) -> bool:
    avg_r, avg_g, avg_b = ImageStat.Stat(tile.convert("RGB")).mean
    return avg_b > avg_r + 18 and avg_g > avg_r + 5


def _is_deep_water(tile: Image.Image) -> bool:
    _avg_r, avg_g, avg_b = ImageStat.Stat(tile.convert("RGB")).mean
    return avg_b > avg_g + 22


def _classify_water(source: Image.Image) -> tuple[set[tuple[int, int]], set[tuple[int, int]]]:
    water: set[tuple[int, int]] = set()
    deep: set[tuple[int, int]] = set()
    for y in range(HEIGHT):
        for x in range(WIDTH):
            tile = source.crop((x * TILE_SIZE, y * TILE_SIZE, (x + 1) * TILE_SIZE, (y + 1) * TILE_SIZE))
            if _is_blueish(tile):
                water.add((x, y))
                if _is_deep_water(tile):
                    deep.add((x, y))
    # Hand-tuned cleanup for mixed shoreline cells in the approved source crop.
    water |= {
        (0, 5), (1, 5), (2, 5), (6, 4), (7, 4), (8, 4), (9, 4),
        (10, 5), (11, 5), (12, 5), (13, 5), (14, 5), (15, 5),
        (16, 5), (17, 5), (18, 5), (19, 5), (20, 5), (21, 5),
        (22, 5), (23, 5),
    }
    # Remove obvious land/path false positives.
    water -= {(1, 0), (2, 0), (3, 0), (4, 0), (5, 0), (6, 0), (7, 0)}
    deep |= {cell for cell in water if cell[0] >= 18 and cell[1] >= 2}
    return water, deep


def _shore_cells(water: set[tuple[int, int]]) -> set[tuple[int, int]]:
    shore: set[tuple[int, int]] = set()
    for x, y in water:
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            nx = x + dx
            ny = y + dy
            if 0 <= nx < WIDTH and 0 <= ny < HEIGHT and (nx, ny) not in water:
                shore.add((nx, ny))
    return shore


def build_atlas() -> None:
    review = json.loads(REVIEW.read_text(encoding="utf-8"))
    if review.get("status") != "approved_source":
        raise RuntimeError(f"source review is not approved: {review.get('status')}")
    source = Image.open(SOURCE).convert("RGBA")
    atlas = Image.new("RGBA", (WIDTH * TILE_SIZE, (HEIGHT + 1) * TILE_SIZE), (0, 0, 0, 0))
    for y in range(HEIGHT):
        for x in range(WIDTH):
            crop = source.crop((x * TILE_SIZE, y * TILE_SIZE, (x + 1) * TILE_SIZE, (y + 1) * TILE_SIZE))
            atlas.alpha_composite(crop, (x * TILE_SIZE, y * TILE_SIZE))
    # Transparent collision/semantic markers. These are data markers, not art.
    marker_y = HEIGHT * TILE_SIZE
    for index in range(4):
        marker_x = index * TILE_SIZE
        transparent_tile = Image.new("RGBA", (TILE_SIZE, TILE_SIZE), (0, 0, 0, 0))
        atlas.alpha_composite(transparent_tile, (marker_x, marker_y))
    ATLAS.parent.mkdir(parents=True, exist_ok=True)
    atlas.save(ATLAS)
    tiles = {
        "water_a": WATER_A,
        "deep_water_a": DEEP_WATER_A,
        "shore_top": SHORE_TOP,
        "dock_planks": DOCK_PLANKS,
    }
    for y in range(HEIGHT):
        for x in range(WIDTH):
            tiles[f"source_{x:02d}_{y:02d}"] = y * WIDTH + x
    ATLAS_META.write_text(
        json.dumps(
            {
                "asset_key": "lake_source_tiles_v01_64px",
                "status": "vision_testmap_candidate",
                "source_path": "art_sources/tileset_candidates/lake_tilemap_art_source_v01.png",
                "review_path": "art_sources/tileset_candidates/lake_tilemap_art_source_v01.review.json",
                "tile_size": TILE_SIZE,
                "columns": WIDTH,
                "rows": HEIGHT + 1,
                "visual_region": [0, 0, WIDTH * TILE_SIZE, HEIGHT * TILE_SIZE],
                "atlas_path": "res://assets/tilesets/lake_source_tiles_v01_64px.png",
                "pixel_policy": "visual tiles are exact 64x64 crops from approved source; only transparent collision markers are appended",
                "tiles": tiles,
                "marker_tiles": {
                    "water_a": WATER_A,
                    "deep_water_a": DEEP_WATER_A,
                    "shore_top": SHORE_TOP,
                    "dock_planks": DOCK_PLANKS,
                },
            },
            ensure_ascii=False,
            indent=2,
        )
        + "\n",
        encoding="utf-8",
    )


def build_map() -> dict:
    source = Image.open(SOURCE).convert("RGBA")
    water_cells, deep_cells = _classify_water(source)
    shore_cells = _shore_cells(water_cells)
    water_layer = _blank_layer()
    shore_layer = _blank_layer()
    dock_layer = _blank_layer()
    for x, y in water_cells:
        water_layer[y][x] = DEEP_WATER_A if (x, y) in deep_cells else WATER_A
    for x, y in shore_cells:
        shore_layer[y][x] = SHORE_TOP
    # Mark the visible dock/fishing platform from the approved source.
    for cell in [(21, 8), (22, 8), (22, 9), (23, 9)]:
        x, y = cell
        if 0 <= x < WIDTH and 0 <= y < HEIGHT:
            dock_layer[y][x] = DOCK_PLANKS

    return {
        "schema": "fishing_game.tilemap",
        "name": "lake_source_testmap_v01",
        "description": "Vision-verified lake test map sliced from approved lake_tilemap_art_source_v01.",
        "map_role": "visual_testmap",
        "region": "lake_source_test",
        "tile_size": TILE_SIZE,
        "width": WIDTH,
        "height": HEIGHT,
        "tileset": "res://assets/tilesets/lake_source_tiles_v01_64px.png",
        "tile_index": {
            "water_a": WATER_A,
            "deep_water_a": DEEP_WATER_A,
            "shore_top": SHORE_TOP,
            "dock_planks": DOCK_PLANKS,
        },
        "spawn": [224, 160],
        "region_expansion": {"themes": ["lake"]},
        "layers": [
            {"name": "water_base", "z_index": -270, "cells": water_layer},
            {"name": "ground", "z_index": -260, "cells": shore_layer},
            {"name": "dock_layer", "z_index": -255, "cells": dock_layer},
            {"name": "visual_source", "z_index": -250, "cells": _visual_layer()},
        ],
        "water_zones": [
            {
                "id": "lake_source_main_lake",
                "fish_pool_id": "base_lake_mixed",
                "water_type": "lake",
                "bounds_tiles": {"x": 11, "y": 0, "w": 13, "h": 11},
            },
            {
                "id": "lake_source_cove",
                "fish_pool_id": "base_pond_shallow",
                "water_type": "cove",
                "bounds_tiles": {"x": 0, "y": 3, "w": 11, "h": 7},
            },
        ],
        "fishing_edges": [
            {
                "id": "main_dock_edge",
                "zone_id": "lake_source_main_lake",
                "tiles": [[21, 8], [22, 8], [22, 9], [23, 9]],
            },
            {
                "id": "west_cove_bank",
                "zone_id": "lake_source_cove",
                "tiles": [[2, 5], [3, 5], [4, 6]],
            },
            {
                "id": "north_lake_bank",
                "zone_id": "lake_source_main_lake",
                "tiles": [[18, 1], [19, 1], [20, 1]],
            },
        ],
        "props": {"atlas": "", "atlas_regions": {}, "items": []},
        "collision": {
            "water_tiles": [WATER_A, DEEP_WATER_A],
            "solid_props": [],
        },
        "source_art": {
            "approved_source": "art_sources/tileset_candidates/lake_tilemap_art_source_v01.png",
            "review": "art_sources/tileset_candidates/lake_tilemap_art_source_v01.review.json",
            "slicing_policy": "top 1536x704 source region sliced into unique 64px visual tiles; transparent semantic markers carry collision/fishing data",
        },
        "vision_test_contract": {
            "purpose": "Verify whether the approved lake source art can support a playable Godot TileMapLayer-style test map.",
            "required_reads": [
                "lake identity",
                "walkable path",
                "fishable bank/dock",
                "shoreline continuity",
                "water depth separation",
                "detail readability",
            ],
        },
    }


def main() -> int:
    build_atlas()
    MAP.parent.mkdir(parents=True, exist_ok=True)
    MAP.write_text(json.dumps(build_map(), ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"atlas={ATLAS}")
    print(f"atlas_meta={ATLAS_META}")
    print(f"map={MAP}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
