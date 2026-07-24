"""Create a cleaner v02 16px atlas for the promoted base map.

The generated raw atlas v01 had the right Godot layout, but its water and mask
rows retained visible cell seams. This script keeps the same 16x6 index layout
and replaces terrain-critical rows with deterministic tileable pixel art.
"""

from __future__ import annotations

import json
import math
from pathlib import Path

from PIL import Image, ImageDraw


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
SOURCE_META = GODOT / "assets" / "tilesets" / "basemap_raw_atlas_v01_16px.json"
OUT_ATLAS = GODOT / "assets" / "tilesets" / "basemap_raw_atlas_v02_16px.png"
OUT_META = GODOT / "assets" / "tilesets" / "basemap_raw_atlas_v02_16px.json"
TILE = 16
COLS = 16
ROWS = 6


PAL = {
    "grass": (102, 177, 70, 255),
    "grass_2": (116, 190, 78, 255),
    "grass_dark": (65, 126, 57, 255),
    "grass_light": (151, 214, 92, 255),
    "dirt": (182, 126, 69, 255),
    "dirt_2": (205, 153, 88, 255),
    "sand": (218, 185, 117, 255),
    "water": (62, 177, 184, 255),
    "water_2": (73, 190, 196, 255),
    "water_dark": (38, 104, 154, 255),
    "water_deep": (35, 80, 139, 255),
    "foam": (219, 244, 220, 210),
    "fish": (25, 67, 103, 180),
    "reed": (56, 126, 69, 255),
    "stone": (105, 118, 110, 255),
}


def n01(x: int, y: int, seed: int) -> float:
    v = (x * 374761393 + y * 668265263 + seed * 982451653) & 0xFFFFFFFF
    v = (v ^ (v >> 13)) * 1274126177 & 0xFFFFFFFF
    return ((v ^ (v >> 16)) & 0xFFFF) / 65535.0


def put(sheet: Image.Image, index: int, tile: Image.Image) -> None:
    sheet.alpha_composite(tile, ((index % COLS) * TILE, (index // COLS) * TILE))


def base(color: tuple[int, int, int, int], seed: int, fleck: tuple[int, int, int, int] | None = None) -> Image.Image:
    img = Image.new("RGBA", (TILE, TILE), color)
    px = img.load()
    for y in range(TILE):
        for x in range(TILE):
            v = n01(x, y, seed)
            if v < 0.055:
                r, g, b, a = color
                delta = -10 if v < 0.025 else 10
                px[x, y] = (max(0, min(255, r + delta)), max(0, min(255, g + delta)), max(0, min(255, b + delta)), a)
            if fleck and v > 0.965:
                px[x, y] = fleck
    return img


def grass(seed: int = 1) -> Image.Image:
    img = base(PAL["grass"], seed, PAL["grass_dark"])
    draw = ImageDraw.Draw(img)
    if seed % 3 == 0:
        draw.line((4, 13, 5, 9), fill=PAL["grass_dark"])
        draw.line((6, 13, 7, 8), fill=PAL["grass_dark"])
    if seed % 5 == 0:
        draw.point((11, 10), fill=(242, 224, 92, 255))
        draw.point((12, 11), fill=(242, 224, 92, 255))
    return img


def path(seed: int = 10) -> Image.Image:
    img = base(PAL["dirt"], seed, PAL["dirt_2"])
    draw = ImageDraw.Draw(img)
    for _ in range(6):
        x = int(n01(seed, _, 21) * 15)
        y = int(n01(_, seed, 22) * 15)
        draw.point((x, y), fill=(134, 86, 56, 255))
    return img


def water(deep: bool, seed: int) -> Image.Image:
    color = PAL["water_deep"] if deep else PAL["water"]
    img = base(color, seed, PAL["water_2"] if not deep else PAL["water_dark"])
    draw = ImageDraw.Draw(img)
    accent = (101, 211, 211, 125) if not deep else (73, 139, 190, 120)
    if seed % 2 == 0:
        draw.arc((2, 5, 12, 11), 18, 162, fill=accent, width=1)
    else:
        draw.line((3, 7, 6, 7), fill=accent)
        draw.line((10, 11, 13, 11), fill=accent)
    return img


def quadrant_mask(mask: int, water_color: tuple[int, int, int, int], land_color: tuple[int, int, int, int], seed: int) -> Image.Image:
    img = Image.new("RGBA", (TILE, TILE), land_color)
    px = img.load()
    corners = {
        1: (0, 0),
        2: (15, 0),
        4: (0, 15),
        8: (15, 15),
    }
    for y in range(TILE):
        for x in range(TILE):
            score = 0.0
            for bit, (cx, cy) in corners.items():
                dist = math.hypot(x - cx, y - cy)
                influence = max(0.0, 1.0 - dist / 14.0)
                score += influence if mask & bit else -influence * 0.82
            score += (n01(x, y, seed) - 0.5) * 0.10
            if score > 0.02:
                px[x, y] = water_color
            elif score > -0.06:
                px[x, y] = PAL["foam"] if water_color == PAL["water"] else (68, 154, 183, 230)

    draw = ImageDraw.Draw(img)
    if 0 < mask < 15 and water_color == PAL["water"]:
        # A few pale pixels at the contact edge read better than a hard outline.
        for y in range(TILE):
            for x in range(TILE):
                if px[x, y][:3] != water_color[:3]:
                    continue
                for ox, oy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    nx, ny = x + ox, y + oy
                    if 0 <= nx < TILE and 0 <= ny < TILE and px[nx, ny][:3] == land_color[:3]:
                        if n01(x, y, seed + 40) > 0.72:
                            draw.point((x, y), fill=PAL["foam"])
                        break
    return img


def detail(kind: str) -> Image.Image:
    img = Image.new("RGBA", (TILE, TILE), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    if kind == "ripple_ring":
        draw.ellipse((3, 4, 12, 12), outline=PAL["foam"])
        draw.ellipse((6, 7, 9, 10), outline=(219, 244, 220, 150))
    elif kind == "bubble":
        draw.ellipse((4, 4, 6, 6), outline=PAL["foam"])
        draw.ellipse((10, 9, 12, 11), outline=PAL["foam"])
    elif kind == "foam_line":
        draw.arc((0, 2, 15, 12), 205, 335, fill=PAL["foam"], width=1)
    elif kind in ("reed", "cattail", "water_grass"):
        for x in (4, 7, 10):
            draw.line((x, 15, x + (x % 3) - 1, 5), fill=PAL["reed"], width=1)
        if kind == "cattail":
            draw.rectangle((9, 5, 10, 8), fill=(126, 86, 44, 255))
    elif kind == "lily_pad":
        draw.ellipse((4, 6, 12, 13), fill=(63, 143, 70, 230))
        draw.polygon([(8, 9), (12, 7), (12, 10)], fill=(0, 0, 0, 0))
    elif kind == "visible_fish_shadow":
        draw.ellipse((4, 6, 11, 10), fill=PAL["fish"])
        draw.polygon([(11, 8), (14, 5), (14, 11)], fill=PAL["fish"])
    elif kind == "stone_overlay":
        draw.ellipse((4, 7, 12, 12), fill=PAL["stone"], outline=(65, 75, 70, 255))
    elif kind == "flower_overlay":
        draw.point((7, 7), fill=(243, 226, 96, 255))
        draw.point((8, 7), fill=(243, 226, 96, 255))
        draw.point((7, 8), fill=(243, 226, 96, 255))
    else:
        draw.arc((2, 6, 13, 11), 20, 160, fill=(219, 244, 220, 120), width=1)
    return img


def main() -> None:
    meta = json.loads(SOURCE_META.read_text(encoding="utf-8"))
    names: dict[str, int] = meta["tiles"]
    sheet = Image.new("RGBA", (COLS * TILE, ROWS * TILE), (0, 0, 0, 0))

    for index in range(COLS * ROWS):
        put(sheet, index, grass(index))

    for name, index in names.items():
        if name.startswith("grass") or name.startswith("sand"):
            put(sheet, index, grass(index))
        elif name.startswith("path") or name.startswith("dirt"):
            put(sheet, index, path(index))
        elif name.startswith("water_base"):
            num = int(name.rsplit("_", 1)[1])
            put(sheet, index, water(num >= 7, index))
        elif name.startswith("grass_water_mask"):
            num = int(name.rsplit("_", 1)[1])
            put(sheet, index, quadrant_mask(num, PAL["water"], PAL["grass"], index))
        elif name.startswith("shallow_deep_mask"):
            num = int(name.rsplit("_", 1)[1])
            put(sheet, index, quadrant_mask(num, PAL["water_deep"], PAL["water"], index))
        elif name in {
            "ripple_ring",
            "bubble",
            "foam_line",
            "reed",
            "cattail",
            "lily_pad",
            "flower_overlay",
            "stone_overlay",
            "water_grass",
            "visible_fish_shadow",
        }:
            put(sheet, index, detail(name))
        else:
            put(sheet, index, detail(name))

    OUT_ATLAS.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(OUT_ATLAS)
    meta["source"] = "tools/polish_basemap_atlas_v02.py"
    meta["atlas"] = "res://assets/tilesets/basemap_raw_atlas_v02_16px.png"
    meta["notes"] = "v02 deterministic polish pass: cleaner water, shore masks, depth masks, and overlay details while preserving v01 index layout."
    OUT_META.write_text(json.dumps(meta, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"wrote {OUT_ATLAS}")
    print(f"wrote {OUT_META}")


if __name__ == "__main__":
    main()
