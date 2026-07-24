#!/usr/bin/env python3
"""Bake production ground, water, path, and raised-bank tiles into region atlases.

This is an asset-generation step: runtime map code only places tile ids from the
PNG atlas. It does not synthesize textures or shoreline art while the game runs.
"""

from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageDraw


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
TILESET_DIR = GODOT / "assets/tilesets"
TILE = 32
COLS = 8

TARGETS = {
    "equatorial": TILESET_DIR / "map_tiles_fishery_equatorial_v01.png",
    "mid_latitude": TILESET_DIR / "map_tiles_fishery_mid_latitude_v01.png",
    "polar": TILESET_DIR / "map_tiles_fishery_polar_v01.png",
}

PALETTES = {
    "equatorial": {
        "grass": [(31, 134, 45), (38, 157, 52), (54, 183, 58), (80, 207, 69)],
        "path": [(142, 103, 50), (176, 129, 62), (219, 168, 83)],
        "water": [(8, 105, 131), (16, 145, 166), (68, 207, 194)],
        "bank": [(72, 55, 30), (112, 83, 42), (153, 113, 57), (220, 224, 186)],
    },
    "mid_latitude": {
        "grass": [(48, 118, 58), (73, 145, 68), (105, 170, 79), (144, 192, 94)],
        "path": [(132, 96, 57), (174, 129, 75), (217, 174, 106)],
        "water": [(31, 91, 132), (57, 137, 171), (119, 196, 203)],
        "bank": [(67, 60, 45), (103, 91, 62), (144, 128, 82), (207, 214, 184)],
    },
    "polar": {
        "grass": [(143, 177, 180), (181, 207, 205), (216, 232, 226), (239, 247, 242)],
        "path": [(134, 146, 145), (176, 188, 185), (219, 228, 222)],
        "water": [(26, 83, 126), (61, 145, 184), (162, 222, 234)],
        "bank": [(87, 100, 108), (122, 141, 149), (169, 188, 194), (232, 244, 245)],
    },
}

TILE_NAMES = {
    0: "ground_base",
    1: "ground_light",
    2: "ground_dark",
    6: "path_base",
    8: "raised_bank_water_below_land",
    9: "raised_bank_water_above_land",
    10: "raised_bank_water_right_of_land",
    11: "raised_bank_water_left_of_land",
    12: "raised_bank_water_below_left_of_land",
    13: "raised_bank_water_below_right_of_land",
    14: "raised_bank_inner_corner",
    15: "water_base",
    26: "path_edge_ground",
}


def tile_rect(tile_id: int) -> tuple[int, int, int, int]:
    x = (tile_id % COLS) * TILE
    y = (tile_id // COLS) * TILE
    return x, y, x + TILE, y + TILE


def noise(x: int, y: int, seed: int) -> int:
    value = (x * 92837111 + y * 689287499 + seed * 283923481) & 0xFFFFFFFF
    value ^= value >> 13
    value = (value * 1274126177) & 0xFFFFFFFF
    return value ^ (value >> 16)


def put_px(image: Image.Image, x: int, y: int, color: tuple[int, int, int]) -> None:
    if 0 <= x < TILE and 0 <= y < TILE:
        image.putpixel((x, y), (*color, 255))


def make_ground(region: str, variant: int) -> Image.Image:
    ramp = PALETTES[region]["grass"]
    image = Image.new("RGBA", (TILE, TILE), (*ramp[1], 255))
    for y in range(TILE):
        for x in range(TILE):
            n = noise(x, y, 10 + variant * 17)
            color = ramp[1]
            if n % 100 < 14 + variant * 3:
                color = ramp[2]
            elif n % 100 > 88:
                color = ramp[0]
            put_px(image, x, y, color)
            if (x + y * 2 + variant) % 17 == 0:
                put_px(image, x, y, ramp[3])
            if (x * 3 - y + variant) % 29 == 0:
                put_px(image, x, y, ramp[0])
    return image


def make_path(region: str, edge: bool = False) -> Image.Image:
    path = PALETTES[region]["path"]
    grass = PALETTES[region]["grass"]
    image = Image.new("RGBA", (TILE, TILE), (*path[1], 255))
    for y in range(TILE):
        for x in range(TILE):
            n = noise(x, y, 51)
            color = path[1]
            if n % 100 < 18:
                color = path[2]
            elif n % 100 > 82:
                color = path[0]
            if edge and (x < 4 or x > 27 or y < 4 or y > 27):
                color = grass[1 if n % 2 == 0 else 2]
            put_px(image, x, y, color)
    return image


def make_water(region: str) -> Image.Image:
    water = PALETTES[region]["water"]
    image = Image.new("RGBA", (TILE, TILE), (*water[1], 255))
    for y in range(TILE):
        for x in range(TILE):
            n = noise(x, y, 73)
            color = water[1]
            if n % 100 < 18:
                color = water[2]
            elif n % 100 > 84:
                color = water[0]
            if (x * 2 + y) % 11 == 0:
                color = water[2]
            put_px(image, x, y, color)
    return image


def paint_grass_area(image: Image.Image, region: str, predicate) -> None:
    grass = make_ground(region, 0)
    src = grass.load()
    for y in range(TILE):
        for x in range(TILE):
            if predicate(x, y):
                image.putpixel((x, y), src[x, y])


def paint_water_area(image: Image.Image, region: str, predicate) -> None:
    water = make_water(region)
    src = water.load()
    for y in range(TILE):
        for x in range(TILE):
            if predicate(x, y):
                image.putpixel((x, y), src[x, y])


def paint_bank_face(image: Image.Image, region: str, orientation: str) -> None:
    bank = PALETTES[region]["bank"]
    draw = ImageDraw.Draw(image)
    if orientation in {"below", "above"}:
        y0, y1 = (18, 31) if orientation == "below" else (0, 13)
        for y in range(y0, y1 + 1):
            t = (y - y0) / max(1, y1 - y0)
            color = bank[1] if t < 0.55 else bank[0]
            draw.line([(0, y), (31, y)], fill=(*color, 255))
        draw.line([(0, y0), (31, y0)], fill=(*bank[2], 255), width=2)
        draw.line([(0, y1), (31, y1)], fill=(*bank[3], 255), width=1)
        for x in range(0, TILE, 5):
            draw.line([(x, y0 + 2), (x - 3, y1 - 1)], fill=(*bank[0], 255), width=1)
    else:
        x0, x1 = (18, 31) if orientation == "right" else (0, 13)
        for x in range(x0, x1 + 1):
            t = (x - x0) / max(1, x1 - x0)
            color = bank[1] if t < 0.55 else bank[0]
            draw.line([(x, 0), (x, 31)], fill=(*color, 255))
        draw.line([(x0, 0), (x0, 31)], fill=(*bank[2], 255), width=2)
        draw.line([(x1, 0), (x1, 31)], fill=(*bank[3], 255), width=1)
        for y in range(0, TILE, 5):
            draw.line([(x0 + 2, y), (x1 - 1, y - 3)], fill=(*bank[0], 255), width=1)


def make_bank(region: str, tile_id: int) -> Image.Image:
    image = Image.new("RGBA", (TILE, TILE), (0, 0, 0, 0))
    if tile_id == 8:
        paint_grass_area(image, region, lambda _x, y: y < 20)
        paint_bank_face(image, region, "below")
    elif tile_id == 9:
        paint_water_area(image, region, lambda _x, y: y < 7)
        paint_bank_face(image, region, "above")
        paint_grass_area(image, region, lambda _x, y: y > 12)
    elif tile_id == 10:
        paint_grass_area(image, region, lambda x, _y: x < 20)
        paint_bank_face(image, region, "right")
        paint_water_area(image, region, lambda x, _y: x > 27)
    elif tile_id == 11:
        paint_water_area(image, region, lambda x, _y: x < 5)
        paint_bank_face(image, region, "left")
        paint_grass_area(image, region, lambda x, _y: x > 12)
    elif tile_id == 12:
        paint_grass_area(image, region, lambda x, y: x > 10 or y < 20)
        paint_bank_face(image, region, "below")
        paint_bank_face(image, region, "left")
        paint_water_area(image, region, lambda x, y: x < 6 and y > 24)
    elif tile_id == 13:
        paint_grass_area(image, region, lambda x, y: x < 21 or y < 20)
        paint_bank_face(image, region, "below")
        paint_bank_face(image, region, "right")
        paint_water_area(image, region, lambda x, y: x > 26 and y > 24)
    else:
        paint_grass_area(image, region, lambda x, y: x > 10 and y > 10)
        paint_bank_face(image, region, "above")
        paint_bank_face(image, region, "left")
        paint_water_area(image, region, lambda x, y: x < 7 or y < 7)
    return image


def paste_tile(atlas: Image.Image, tile_id: int, tile: Image.Image) -> None:
    atlas.paste(tile, tile_rect(tile_id))


def write_manifest(path: Path, region: str) -> None:
    manifest = path.with_suffix(".json")
    data = json.loads(manifest.read_text(encoding="utf-8")) if manifest.exists() else {}
    data.update(
        {
            "asset_key": path.stem,
            "category": "tileset",
            "path": "res://" + path.relative_to(GODOT).as_posix(),
            "source_method": "generated_region_production_tiles",
            "cell_width": TILE,
            "cell_height": TILE,
            "generated_tiles": {str(k): v for k, v in TILE_NAMES.items()},
            "region_palette": region,
        }
    )
    manifest.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def main() -> int:
    for region, path in TARGETS.items():
        atlas = Image.open(path).convert("RGBA")
        paste_tile(atlas, 0, make_ground(region, 0))
        paste_tile(atlas, 1, make_ground(region, 1))
        paste_tile(atlas, 2, make_ground(region, 2))
        paste_tile(atlas, 6, make_path(region))
        paste_tile(atlas, 15, make_water(region))
        paste_tile(atlas, 26, make_path(region, edge=True))
        for tile_id in [8, 9, 10, 11, 12, 13, 14]:
            paste_tile(atlas, tile_id, make_bank(region, tile_id))
        atlas.save(path)
        write_manifest(path, region)
        print(f"region_production_tiles={path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
