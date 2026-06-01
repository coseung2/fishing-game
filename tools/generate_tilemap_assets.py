from __future__ import annotations

import json
import random
from pathlib import Path

from PIL import Image, ImageDraw


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
TILESET_DIR = GODOT / "assets" / "tilesets"
MAP_DIR = GODOT / "assets" / "maps"
PROP_DIR = GODOT / "assets" / "props"
TILE_SIZE = 32
MAP_W = 72
MAP_H = 29


TILES = {
    "grass_a": 0,
    "grass_b": 1,
    "grass_flower": 2,
    "path_a": 3,
    "path_b": 4,
    "path_edge_h": 5,
    "path_edge_v": 6,
    "water_a": 7,
    "water_b": 8,
    "deep_water_a": 9,
    "deep_water_b": 10,
    "shore_top": 11,
    "shore_left": 12,
    "dock_planks": 13,
    "dock_shadow": 14,
    "shop_floor": 15,
    "water_foam": 16,
    "sand": 17,
    "reed_edge": 18,
    "stone_path": 19,
    "dark_grass": 20,
    "cliff_shadow": 21,
    "pier_end": 22,
    "empty": 23,
}

PROPS = {
    "maple_tree": (0, 0, 64, 96),
    "pine_tree": (64, 0, 64, 96),
    "fishing_sign": (128, 0, 64, 64),
    "tackle_stall": (192, 0, 96, 96),
    "reed_cluster": (288, 0, 64, 64),
    "boulder": (352, 0, 64, 64),
    "dock_lantern": (416, 0, 64, 64),
    "barrel_crate": (480, 0, 64, 64),
    "water_lily": (544, 0, 64, 64),
    "small_shrub": (608, 0, 64, 64),
}


def ensure_dirs() -> None:
    TILESET_DIR.mkdir(parents=True, exist_ok=True)
    MAP_DIR.mkdir(parents=True, exist_ok=True)
    PROP_DIR.mkdir(parents=True, exist_ok=True)


def tile_rect(index: int) -> tuple[int, int, int, int]:
    x = (index % 8) * TILE_SIZE
    y = (index // 8) * TILE_SIZE
    return x, y, x + TILE_SIZE - 1, y + TILE_SIZE - 1


def fill_tile(draw: ImageDraw.ImageDraw, index: int, fill: tuple[int, int, int, int]) -> tuple[int, int]:
    x0, y0, x1, y1 = tile_rect(index)
    draw.rectangle((x0, y0, x1, y1), fill=fill)
    return x0, y0


def add_grass_blades(draw: ImageDraw.ImageDraw, x0: int, y0: int, seed: int, density: int = 14) -> None:
    rng = random.Random(seed)
    for _ in range(density):
        x = x0 + rng.randrange(2, 30)
        y = y0 + rng.randrange(6, 31)
        color = rng.choice([(72, 139, 77, 170), (96, 160, 86, 155), (54, 119, 70, 150)])
        draw.line((x, y, x + rng.randrange(-2, 3), y - rng.randrange(3, 8)), fill=color, width=1)


def add_water_streaks(draw: ImageDraw.ImageDraw, x0: int, y0: int, seed: int, bright: bool = False) -> None:
    rng = random.Random(seed)
    for _ in range(4):
        x = x0 + rng.randrange(1, 17)
        y = y0 + rng.randrange(5, 29)
        length = rng.randrange(9, 23)
        color = (156, 222, 222, 125) if bright else (100, 177, 190, 105)
        draw.rectangle((x, y, min(x0 + 30, x + length), y + 1), fill=color)


def generate_tileset() -> None:
    img = Image.new("RGBA", (8 * TILE_SIZE, 3 * TILE_SIZE), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)

    x, y = fill_tile(draw, TILES["grass_a"], (126, 176, 101, 255))
    add_grass_blades(draw, x, y, 1)
    x, y = fill_tile(draw, TILES["grass_b"], (116, 164, 92, 255))
    add_grass_blades(draw, x, y, 2, 18)
    x, y = fill_tile(draw, TILES["grass_flower"], (129, 179, 104, 255))
    add_grass_blades(draw, x, y, 3, 12)
    for fx, fy, color in [(8, 11, (236, 204, 76, 220)), (24, 20, (236, 142, 104, 220)), (17, 27, (238, 236, 216, 220))]:
        draw.rectangle((x + fx, y + fy, x + fx + 1, y + fy + 1), fill=color)

    for name, base, seed in [("path_a", (215, 187, 129, 255), 4), ("path_b", (199, 169, 111, 255), 5)]:
        x, y = fill_tile(draw, TILES[name], base)
        rng = random.Random(seed)
        for _ in range(16):
            px = x + rng.randrange(2, 30)
            py = y + rng.randrange(3, 29)
            draw.rectangle((px, py, px + rng.randrange(2, 6), py + 1), fill=(142, 119, 82, 120))

    x, y = fill_tile(draw, TILES["path_edge_h"], (128, 176, 100, 255))
    add_grass_blades(draw, x, y, 6, 9)
    draw.rectangle((x, y + 10, x + 31, y + 24), fill=(215, 187, 129, 255))
    draw.rectangle((x, y + 9, x + 31, y + 10), fill=(95, 137, 82, 185))
    draw.rectangle((x, y + 24, x + 31, y + 25), fill=(95, 137, 82, 185))

    x, y = fill_tile(draw, TILES["path_edge_v"], (128, 176, 100, 255))
    add_grass_blades(draw, x, y, 7, 9)
    draw.rectangle((x + 10, y, x + 24, y + 31), fill=(215, 187, 129, 255))
    draw.rectangle((x + 9, y, x + 10, y + 31), fill=(95, 137, 82, 185))
    draw.rectangle((x + 24, y, x + 25, y + 31), fill=(95, 137, 82, 185))

    for name, base, seed in [
        ("water_a", (28, 136, 164, 255), 8),
        ("water_b", (24, 127, 156, 255), 9),
        ("deep_water_a", (12, 90, 122, 255), 10),
        ("deep_water_b", (10, 80, 110, 255), 11),
    ]:
        x, y = fill_tile(draw, TILES[name], base)
        add_water_streaks(draw, x, y, seed, "water" in name and "deep" not in name)

    x, y = fill_tile(draw, TILES["shore_top"], (176, 178, 110, 255))
    draw.rectangle((x, y + 14, x + 31, y + 31), fill=(28, 136, 164, 255))
    draw.rectangle((x, y + 12, x + 31, y + 15), fill=(227, 209, 145, 180))
    add_water_streaks(draw, x, y + 8, 12, True)

    x, y = fill_tile(draw, TILES["shore_left"], (176, 178, 110, 255))
    draw.rectangle((x + 14, y, x + 31, y + 31), fill=(28, 136, 164, 255))
    draw.rectangle((x + 12, y, x + 15, y + 31), fill=(227, 209, 145, 180))
    add_water_streaks(draw, x + 8, y, 13, True)

    x, y = fill_tile(draw, TILES["dock_planks"], (137, 93, 59, 255))
    for px in range(x + 3, x + 32, 7):
        draw.rectangle((px, y, px + 2, y + 31), fill=(81, 50, 32, 135))
    draw.rectangle((x, y + 5, x + 31, y + 7), fill=(184, 128, 78, 120))
    draw.rectangle((x, y + 22, x + 31, y + 24), fill=(81, 50, 32, 115))

    x, y = fill_tile(draw, TILES["dock_shadow"], (74, 51, 40, 255))
    draw.rectangle((x, y, x + 31, y + 11), fill=(137, 93, 59, 255))
    draw.rectangle((x, y + 12, x + 31, y + 31), fill=(54, 41, 38, 255))
    for px in range(x + 3, x + 32, 7):
        draw.rectangle((px, y, px + 2, y + 31), fill=(39, 30, 28, 115))

    x, y = fill_tile(draw, TILES["shop_floor"], (127, 93, 65, 255))
    draw.rectangle((x, y, x + 31, y + 7), fill=(77, 60, 51, 255))
    draw.rectangle((x + 3, y + 12, x + 28, y + 27), fill=(156, 109, 69, 255))
    draw.rectangle((x + 6, y + 15, x + 25, y + 17), fill=(198, 148, 89, 100))

    x, y = fill_tile(draw, TILES["water_foam"], (0, 0, 0, 0))
    for yy in [8, 17, 25]:
        draw.rectangle((x + 4, y + yy, x + 28, y + yy + 2), fill=(206, 239, 232, 150))
        draw.rectangle((x + 20, y + yy + 3, x + 30, y + yy + 4), fill=(206, 239, 232, 80))

    x, y = fill_tile(draw, TILES["sand"], (221, 199, 143, 255))
    rng = random.Random(18)
    for _ in range(18):
        px = x + rng.randrange(2, 30)
        py = y + rng.randrange(2, 30)
        draw.point((px, py), fill=(160, 130, 80, 130))

    x, y = fill_tile(draw, TILES["reed_edge"], (119, 167, 95, 255))
    for px in [5, 9, 14, 19, 25]:
        draw.polygon([(x + px, y + 31), (x + px + 3, y + 8), (x + px + 7, y + 31)], fill=(49, 126, 89, 230))

    x, y = fill_tile(draw, TILES["stone_path"], (158, 156, 139, 255))
    for rect in [(3, 5, 13, 12), (16, 4, 28, 11), (5, 17, 17, 25), (20, 18, 30, 27)]:
        draw.rounded_rectangle((x + rect[0], y + rect[1], x + rect[2], y + rect[3]), radius=2, fill=(119, 128, 123, 255), outline=(87, 97, 93, 180))

    x, y = fill_tile(draw, TILES["dark_grass"], (85, 137, 78, 255))
    add_grass_blades(draw, x, y, 20, 22)

    x, y = fill_tile(draw, TILES["cliff_shadow"], (82, 105, 76, 255))
    draw.polygon([(x, y), (x + 31, y), (x + 31, y + 18), (x, y + 31)], fill=(61, 88, 71, 255))

    x, y = fill_tile(draw, TILES["pier_end"], (121, 77, 49, 255))
    draw.rectangle((x + 3, y + 3, x + 28, y + 28), fill=(149, 99, 61, 255), outline=(70, 47, 34, 255))
    for px in [9, 17, 25]:
        draw.rectangle((x + px, y + 4, x + px + 2, y + 27), fill=(84, 53, 33, 125))

    fill_tile(draw, TILES["empty"], (0, 0, 0, 0))
    img.save(TILESET_DIR / "fishery_tileset_v02.png")


def draw_tree(draw: ImageDraw.ImageDraw, ox: int, oy: int, trunk: tuple[int, int, int], leaves: tuple[int, int, int]) -> None:
    draw.ellipse((ox + 14, oy + 76, ox + 52, oy + 90), fill=(0, 0, 0, 52))
    draw.rectangle((ox + 28, oy + 48, ox + 37, oy + 82), fill=(*trunk, 255))
    draw.rectangle((ox + 32, oy + 50, ox + 36, oy + 83), fill=(trunk[0] + 25, trunk[1] + 18, trunk[2] + 10, 170))
    for box, shade in [
        ((7, 28, 38, 65), -18),
        ((22, 11, 58, 51), 0),
        ((2, 47, 43, 81), 12),
        ((26, 42, 63, 77), -8),
    ]:
        color = tuple(max(0, min(255, c + shade)) for c in leaves)
        draw.ellipse((ox + box[0], oy + box[1], ox + box[2], oy + box[3]), fill=(*color, 255))
    draw.rectangle((ox + 19, oy + 33, ox + 22, oy + 36), fill=(215, 220, 126, 210))


def generate_props() -> None:
    img = Image.new("RGBA", (672, 96), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    draw_tree(draw, 0, 0, (92, 61, 39), (67, 130, 78))
    draw_tree(draw, 64, 0, (80, 56, 38), (48, 112, 82))
    for i, width in enumerate([42, 34, 28]):
        y = 74 - i * 22
        draw.polygon([(96, y), (128, y - 42), (160, y)], fill=(45 + i * 10, 109 + i * 12, 76 + i * 4, 255))
    draw.rectangle((123, 61, 133, 90), fill=(82, 56, 37, 255))

    ox, oy = 128, 0
    draw.ellipse((ox + 18, oy + 54, ox + 47, oy + 62), fill=(0, 0, 0, 45))
    draw.rectangle((ox + 30, oy + 26, ox + 34, oy + 59), fill=(83, 55, 34, 255))
    draw.rectangle((ox + 9, oy + 13, ox + 56, oy + 34), fill=(166, 112, 63, 255), outline=(70, 46, 30, 255), width=2)
    draw.rectangle((ox + 14, oy + 18, ox + 51, oy + 20), fill=(215, 166, 97, 170))
    draw.polygon([(ox + 43, oy + 34), (ox + 56, oy + 26), (ox + 56, oy + 40)], fill=(166, 112, 63, 255), outline=(70, 46, 30, 255))

    ox, oy = 192, 0
    draw.ellipse((ox + 6, oy + 82, ox + 88, oy + 94), fill=(0, 0, 0, 52))
    draw.rectangle((ox + 8, oy + 36, ox + 86, oy + 82), fill=(124, 86, 58, 255))
    draw.rectangle((ox + 14, oy + 43, ox + 38, oy + 68), fill=(217, 184, 113, 255), outline=(79, 55, 40, 255))
    draw.rectangle((ox + 48, oy + 45, ox + 78, oy + 75), fill=(75, 101, 92, 255), outline=(52, 69, 66, 255))
    draw.polygon((ox + 2, oy + 38, ox + 47, oy + 8, ox + 92, oy + 38), fill=(95, 58, 45, 255))
    draw.polygon((ox + 8, oy + 38, ox + 47, oy + 15, ox + 86, oy + 38), fill=(181, 94, 62, 255))
    draw.rectangle((ox + 34, oy + 69, ox + 44, oy + 82), fill=(63, 44, 34, 255))

    ox, oy = 288, 0
    draw.ellipse((ox + 11, oy + 51, ox + 52, oy + 61), fill=(0, 0, 0, 42))
    for px in [13, 18, 24, 31, 37, 44]:
        draw.polygon([(ox + px, oy + 58), (ox + px + 4, oy + 14), (ox + px + 8, oy + 58)], fill=(42, 132, 92, 255))
        draw.line((ox + px + 4, oy + 56, ox + px + 4, oy + 18), fill=(26, 88, 70, 180), width=1)

    ox, oy = 352, 0
    draw.ellipse((ox + 9, oy + 50, ox + 55, oy + 61), fill=(0, 0, 0, 45))
    draw.polygon([(ox + 8, oy + 50), (ox + 18, oy + 31), (ox + 42, oy + 24), (ox + 58, oy + 52)], fill=(105, 117, 116, 255))
    draw.polygon([(ox + 18, oy + 31), (ox + 28, oy + 18), (ox + 42, oy + 24)], fill=(151, 158, 151, 255))
    draw.line((ox + 19, oy + 35, ox + 47, oy + 48), fill=(72, 82, 82, 130), width=2)

    ox, oy = 416, 0
    draw.ellipse((ox + 18, oy + 52, ox + 47, oy + 60), fill=(0, 0, 0, 40))
    draw.rectangle((ox + 30, oy + 17, ox + 34, oy + 57), fill=(76, 50, 35, 255))
    draw.rectangle((ox + 21, oy + 9, ox + 43, oy + 20), fill=(74, 47, 34, 255))
    draw.rectangle((ox + 24, oy + 20, ox + 40, oy + 40), fill=(245, 188, 86, 230), outline=(75, 52, 38, 255), width=2)
    draw.rectangle((ox + 26, oy + 22, ox + 38, oy + 25), fill=(255, 238, 151, 170))

    ox, oy = 480, 0
    draw.ellipse((ox + 8, oy + 52, ox + 56, oy + 61), fill=(0, 0, 0, 40))
    draw.rectangle((ox + 9, oy + 35, ox + 31, oy + 55), fill=(138, 91, 51, 255), outline=(73, 48, 33, 255), width=2)
    draw.ellipse((ox + 35, oy + 29, ox + 55, oy + 56), fill=(120, 71, 43, 255), outline=(68, 42, 30, 255), width=2)
    draw.rectangle((ox + 37, oy + 40, ox + 53, oy + 43), fill=(189, 131, 75, 150))

    ox, oy = 544, 0
    draw.ellipse((ox + 6, oy + 36, ox + 58, oy + 52), fill=(59, 149, 134, 150))
    for cx, cy in [(20, 39), (34, 43), (46, 35)]:
        draw.ellipse((ox + cx - 7, oy + cy - 4, ox + cx + 8, oy + cy + 5), fill=(78, 161, 91, 230))
        draw.rectangle((ox + cx, oy + cy - 1, ox + cx + 1, oy + cy + 1), fill=(236, 207, 92, 220))

    ox, oy = 608, 0
    draw.ellipse((ox + 12, oy + 48, ox + 54, oy + 59), fill=(0, 0, 0, 40))
    for box, color in [
        ((9, 31, 31, 55), (67, 132, 77, 255)),
        ((24, 25, 51, 56), (82, 154, 85, 255)),
        ((17, 17, 40, 44), (72, 145, 86, 255)),
    ]:
        draw.ellipse((ox + box[0], oy + box[1], ox + box[2], oy + box[3]), fill=color)

    img.save(PROP_DIR / "fishery_props_atlas_v01.png")


def fill_rect(grid: list[list[int]], x: int, y: int, w: int, h: int, tile: int) -> None:
    for ty in range(max(0, y), min(MAP_H, y + h)):
        for tx in range(max(0, x), min(MAP_W, x + w)):
            grid[ty][tx] = tile


def generate_map_data() -> None:
    ground = [[TILES["grass_a"] for _ in range(MAP_W)] for _ in range(MAP_H)]
    detail = [[-1 for _ in range(MAP_W)] for _ in range(MAP_H)]
    rng = random.Random(42)

    for y in range(MAP_H):
        for x in range(MAP_W):
            roll = (x * 13 + y * 7 + rng.randrange(5)) % 31
            if roll == 0:
                ground[y][x] = TILES["grass_flower"]
            elif roll in [1, 2, 3]:
                ground[y][x] = TILES["grass_b"]
            elif roll == 4:
                ground[y][x] = TILES["dark_grass"]

    fill_rect(ground, 2, 12, 59, 3, TILES["path_a"])
    fill_rect(ground, 6, 4, 4, 14, TILES["path_b"])
    fill_rect(ground, 30, 6, 4, 11, TILES["path_b"])
    fill_rect(ground, 54, 6, 4, 11, TILES["path_b"])
    for x in range(2, 61):
        ground[11][x] = TILES["path_edge_h"]
        ground[15][x] = TILES["path_edge_h"]
    for y in range(4, 18):
        ground[y][5] = TILES["path_edge_v"]
        ground[y][10] = TILES["path_edge_v"]

    fill_rect(ground, 11, 3, 6, 18, TILES["water_a"])
    fill_rect(ground, 29, 5, 12, 12, TILES["water_a"])
    fill_rect(ground, 49, 0, 23, 29, TILES["deep_water_a"])
    fill_rect(ground, 42, 16, 30, 6, TILES["deep_water_b"])
    for y in range(4, 20):
        ground[y][10] = TILES["shore_left"]
        ground[y][17] = TILES["shore_left"]
    for x in range(29, 42):
        ground[5][x] = TILES["shore_top"]
        ground[16][x] = TILES["shore_top"]
    for y in [4, 8, 12, 18, 22, 25]:
        for x in [14, 34, 57, 63, 68]:
            if 0 <= x < MAP_W and 0 <= y < MAP_H:
                detail[y][x] = TILES["water_foam"]

    for rect in [(11, 12, 6, 3), (30, 10, 7, 3), (50, 14, 10, 3), (52, 6, 13, 3)]:
        fill_rect(ground, *rect, TILES["dock_planks"])
        fill_rect(detail, rect[0], rect[1] + rect[3] - 1, rect[2], 1, TILES["dock_shadow"])
        detail[rect[1]][rect[0] + rect[2] - 1] = TILES["pier_end"]

    fill_rect(ground, 2, 3, 5, 3, TILES["shop_floor"])
    for x, y in [(35, 17), (50, 19), (18, 20)]:
        detail[y][x] = TILES["reed_edge"]
    for x, y in [(22, 13), (24, 12), (26, 14), (44, 12)]:
        detail[y][x] = TILES["stone_path"]

    props = [
        prop("tackle_stall", 150, 120, 1.0, "shop/tackle"),
        prop("fishing_sign", 308, 348, 1.0, "lake sign"),
        prop("dock_lantern", 438, 392, 1.0, "river dock light"),
        prop("reed_cluster", 1030, 410, 1.0, "lake reeds"),
        prop("boulder", 878, 382, 1.0, "lake rock"),
        prop("barrel_crate", 1646, 420, 1.0, "sea dock supplies"),
        prop("dock_lantern", 1816, 486, 1.0, "breakwater light"),
        prop("reed_cluster", 1570, 590, 1.0, "sea reeds"),
        prop("water_lily", 1110, 356, 1.0, "lake surface"),
        prop("maple_tree", 145, 560, 1.0, "shade tree"),
        prop("pine_tree", 622, 244, 1.0, "pine"),
        prop("small_shrub", 740, 618, 1.0, "shrub"),
        prop("maple_tree", 1260, 690, 1.0, "south tree"),
        prop("pine_tree", 1480, 346, 1.0, "pine ridge"),
        prop("small_shrub", 2058, 770, 1.0, "coastal shrub"),
    ]

    data = {
        "name": "fishery_overworld_v02",
        "tile_size": TILE_SIZE,
        "width": MAP_W,
        "height": MAP_H,
        "tileset": "res://assets/tilesets/fishery_tileset_v02.png",
        "tile_index": TILES,
        "layers": [
            {"name": "ground", "z_index": -240, "cells": ground},
            {"name": "detail_tiles", "z_index": -230, "cells": detail},
        ],
        "props": {
            "atlas": "res://assets/props/fishery_props_atlas_v01.png",
            "atlas_regions": {key: list(value) for key, value in PROPS.items()},
            "items": props,
        },
        "collision": {
            "water_tiles": ["water_a", "water_b", "deep_water_a", "deep_water_b"],
            "solid_props": ["maple_tree", "pine_tree", "tackle_stall", "boulder"],
        },
    }
    (MAP_DIR / "fishery_overworld_tilemap_v02.json").write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")


def prop(kind: str, x: int, y: int, scale: float, label: str) -> dict:
    return {
        "kind": kind,
        "position": [x, y],
        "scale": scale,
        "y_sort": y,
        "label": label,
    }


def main() -> None:
    ensure_dirs()
    generate_tileset()
    generate_props()
    generate_map_data()


if __name__ == "__main__":
    main()
