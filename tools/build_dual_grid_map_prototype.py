"""Build the first 16px dual-grid map prototype assets.

This is an art/structure probe, not the final production tileset. It creates a
small Godot-ready tilesheet and a map JSON that can validate whether 16px
dual-grid water edges are worth promoting into the main map pipeline.
"""

from __future__ import annotations

import json
import math
from pathlib import Path

from PIL import Image, ImageDraw


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
TILE = 16
OUT_TILESET = GODOT / "assets" / "tilesets" / "dual_grid_base_v01.png"
OUT_META = GODOT / "assets" / "tilesets" / "dual_grid_base_v01.json"
OUT_MAP = GODOT / "assets" / "maps" / "debug_dual_grid_mid_lake_v01.json"
OUT_DOC = ROOT / "docs" / "DUAL_GRID_BASEMAP_PROTOTYPE.md"


PAL = {
    "grass": (103, 179, 97, 255),
    "grass_dark": (70, 139, 80, 255),
    "grass_light": (142, 204, 116, 255),
    "dirt": (184, 139, 91, 255),
    "dirt_dark": (139, 96, 70, 255),
    "water": (60, 139, 190, 255),
    "water_deep": (44, 88, 154, 255),
    "water_light": (107, 184, 205, 255),
    "foam": (216, 239, 220, 220),
    "reed": (70, 128, 75, 255),
    "fish": (36, 65, 107, 180),
}


def noise(x: int, y: int, seed: int) -> int:
    v = (x * 374761393 + y * 668265263 + seed * 982451653) & 0xFFFFFFFF
    v = (v ^ (v >> 13)) * 1274126177 & 0xFFFFFFFF
    return (v ^ (v >> 16)) & 0xFFFF


def base_tile(color: tuple[int, int, int, int], seed: int) -> Image.Image:
    img = Image.new("RGBA", (TILE, TILE), color)
    px = img.load()
    for y in range(TILE):
        for x in range(TILE):
            n = noise(x, y, seed)
            if n % 17 == 0:
                r, g, b, a = px[x, y]
                delta = 10 if n % 2 else -8
                px[x, y] = (
                    max(0, min(255, r + delta)),
                    max(0, min(255, g + delta)),
                    max(0, min(255, b + delta)),
                    a,
                )
    return img


def water_tile(deep: bool = False) -> Image.Image:
    img = base_tile(PAL["water_deep"] if deep else PAL["water"], 23 if deep else 17)
    draw = ImageDraw.Draw(img)
    if deep:
        draw.arc((3, 7, 12, 13), 15, 160, fill=(82, 136, 178, 150), width=1)
    else:
        draw.arc((2, 6, 13, 12), 15, 160, fill=PAL["water_light"], width=1)
    return img


def path_tile() -> Image.Image:
    img = base_tile(PAL["dirt"], 31)
    draw = ImageDraw.Draw(img)
    for x in range(1, TILE, 5):
        draw.point((x, noise(x, 2, 9) % TILE), fill=PAL["dirt_dark"])
    return img


def dual_edge_tile(mask: int) -> Image.Image:
    """Make a 16px tile from four quadrant bits.

    Bits: 1 top-left water, 2 top-right water, 4 bottom-left water,
    8 bottom-right water.
    """
    img = Image.new("RGBA", (TILE, TILE), PAL["grass"])
    draw = ImageDraw.Draw(img)
    corners = {
        1: (0, 0),
        2: (TILE - 1, 0),
        4: (0, TILE - 1),
        8: (TILE - 1, TILE - 1),
    }
    water_bits = [bit for bit in corners if mask & bit]
    if mask == 15:
        return water_tile(False)
    if not water_bits:
        return img

    for x in range(TILE):
        for y in range(TILE):
            water_score = 0.0
            for bit, (cx, cy) in corners.items():
                dist = math.hypot(x - cx, y - cy)
                if mask & bit:
                    water_score += max(0.0, 1.0 - dist / 15.5)
                else:
                    water_score -= max(0.0, 1.0 - dist / 12.5)
            if water_score > 0.05:
                img.putpixel((x, y), PAL["water"])
            elif water_score > -0.05:
                img.putpixel((x, y), PAL["water_light"])

    for x in range(TILE):
        for y in range(TILE):
            is_waterish = img.getpixel((x, y))[:3] in [PAL["water"][:3], PAL["water_light"][:3]]
            if not is_waterish:
                near_water = False
                for ox, oy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                    nx, ny = x + ox, y + oy
                    if 0 <= nx < TILE and 0 <= ny < TILE:
                        near = img.getpixel((nx, ny))[:3]
                        if near in [PAL["water"][:3], PAL["water_light"][:3]]:
                            near_water = True
                if near_water:
                    img.putpixel((x, y), PAL["grass_light"])
    draw.arc((2, 5, 13, 12), 20, 160, fill=(225, 245, 226, 100), width=1)
    return img


def detail_tile(kind: str) -> Image.Image:
    img = Image.new("RGBA", (TILE, TILE), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    if kind == "reed":
        for x in (4, 7, 10):
            draw.line((x, 14, x + (x % 3) - 1, 4), fill=PAL["reed"], width=1)
    elif kind == "fish":
        draw.ellipse((4, 6, 11, 10), fill=PAL["fish"])
        draw.polygon([(11, 8), (14, 5), (14, 11)], fill=PAL["fish"])
    elif kind == "ripple":
        draw.arc((2, 5, 13, 12), 20, 160, fill=PAL["foam"], width=1)
    return img


def write_tileset() -> dict[str, int]:
    tiles: list[tuple[str, Image.Image]] = []
    tiles.append(("grass_base", base_tile(PAL["grass"], 1)))
    tiles.append(("grass_alt", base_tile(PAL["grass_light"], 2)))
    tiles.append(("path_base", path_tile()))
    tiles.append(("water_base", water_tile(False)))
    tiles.append(("water_deep", water_tile(True)))
    for mask in range(16):
        tiles.append((f"dual_water_mask_{mask:02d}", dual_edge_tile(mask)))
    tiles.append(("reed_overlay", detail_tile("reed")))
    tiles.append(("visible_fish_overlay", detail_tile("fish")))
    tiles.append(("ripple_overlay", detail_tile("ripple")))

    columns = 8
    rows = math.ceil(len(tiles) / columns)
    sheet = Image.new("RGBA", (columns * TILE, rows * TILE), (0, 0, 0, 0))
    index: dict[str, int] = {}
    for i, (name, tile) in enumerate(tiles):
        index[name] = i
        sheet.alpha_composite(tile, ((i % columns) * TILE, (i // columns) * TILE))

    OUT_TILESET.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(OUT_TILESET)
    OUT_META.write_text(
        json.dumps(
            {
                "name": "dual_grid_base_v01",
                "tile_size": TILE,
                "columns": columns,
                "tiles": index,
                "purpose": "16px dual-grid base map prototype",
            },
            ensure_ascii=False,
            indent=2,
        )
        + "\n",
        encoding="utf-8",
    )
    return index


def in_lake(x: int, y: int) -> bool:
    return ((x - 29) / 10.5) ** 2 + ((y - 13) / 6.0) ** 2 <= 1.0


def in_river(x: int, y: int) -> bool:
    center = 6 + 0.22 * x + math.sin(x / 5.0) * 1.7
    return abs(y - center) <= 2.1 and 2 <= x <= 51


def is_water(x: int, y: int) -> bool:
    return in_lake(x, y) or in_river(x, y)


def build_map(tile: dict[str, int]) -> None:
    width, height = 56, 32
    ground = [[tile["grass_base"] for _x in range(width)] for _y in range(height)]
    detail = [[-1 for _x in range(width)] for _y in range(height)]

    for y in range(height):
        for x in range(width):
            if noise(x, y, 77) % 23 == 0:
                ground[y][x] = tile["grass_alt"]
            if is_water(x, y):
                ground[y][x] = tile["water_deep"] if in_lake(x, y) and y > 13 else tile["water_base"]
            else:
                mask = 0
                for bit, ox, oy in ((1, -1, -1), (2, 1, -1), (4, -1, 1), (8, 1, 1)):
                    if is_water(x + ox, y + oy):
                        mask |= bit
                if mask:
                    ground[y][x] = tile[f"dual_water_mask_{mask:02d}"]

    for x in range(7, 48):
        y = 25 + int(math.sin(x / 4.0) * 2)
        if not is_water(x, y):
            ground[y][x] = tile["path_base"]

    for x, y, kind in [
        (21, 11, "reed_overlay"),
        (38, 17, "reed_overlay"),
        (27, 13, "visible_fish_overlay"),
        (33, 11, "visible_fish_overlay"),
        (14, 9, "visible_fish_overlay"),
        (31, 15, "ripple_overlay"),
        (18, 8, "ripple_overlay"),
    ]:
        detail[y][x] = tile[kind]

    data = {
        "schema": "fishing_game.tilemap",
        "name": "debug_dual_grid_mid_lake_v01",
        "description": "First 16px dual-grid baseline map prototype with visible fish and region water-zone data.",
        "tile_size": TILE,
        "width": width,
        "height": height,
        "tileset": "res://assets/tilesets/dual_grid_base_v01.png",
        "layers": [
            {"name": "ground", "z_index": -250, "cells": ground},
            {"name": "water_life_overlay", "z_index": -235, "cells": detail},
        ],
        "water_zones": [
            {
                "id": "mid_lake_01",
                "region": "mid_latitude",
                "water_type": "lake",
                "depth": "mixed",
                "fish_pool_id": "mid_latitude_lake_mixed",
                "bounds_tiles": {"x": 18, "y": 7, "w": 22, "h": 13},
                "visible_fish_density": 0.45,
            },
            {
                "id": "mid_river_01",
                "region": "mid_latitude",
                "water_type": "river",
                "depth": "shallow",
                "fish_pool_id": "mid_latitude_river_shallow",
                "bounds_tiles": {"x": 2, "y": 3, "w": 50, "h": 13},
                "visible_fish_density": 0.25,
            },
        ],
        "prototype_notes": {
            "visual_grid": "16x16 dual-grid",
            "gameplay_grid": "keep separate; do not assume all gameplay systems move to 16px",
            "next_gate": "render in Godot and compare character/prop scale before promotion",
        },
    }
    OUT_MAP.parent.mkdir(parents=True, exist_ok=True)
    OUT_MAP.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def write_doc() -> None:
    OUT_DOC.write_text(
        """# Dual-Grid Basemap Prototype

## Decision Being Tested

Because the previous runtime map assets were removed, the basemap can be re-founded around a `16x16` visual tile grid instead of preserving the old `32x32` map contract.

This pass tests:

- `16x16` visual terrain tiles
- dual-grid-style water/grass transition masks
- visible fish as a separate water-life overlay
- `water_zones[]` with region-specific `fish_pool_id`
- gameplay/collision/prop placement kept separate from the visual tile size

## Generated Assets

- `godot_fishing_aquarium/assets/tilesets/dual_grid_base_v01.png`
- `godot_fishing_aquarium/assets/tilesets/dual_grid_base_v01.json`
- `godot_fishing_aquarium/assets/maps/debug_dual_grid_mid_lake_v01.json`

## Art References

- `art_sources/map_samples/base_map_art_lake_v01.png`
- `art_sources/map_samples/base_map_art_coast_v01.png`
- `art_sources/map_samples/base_map_art_river_pond_v01.png`

## Promotion Gate

Promote this direction only if a Godot snapshot proves:

- water edges look more natural than the old 32px shoreline approach
- the 16px grid does not make the world visually noisy
- player, props, and fish silhouettes still read at gameplay zoom
- water-zone data remains easy to author and inspect
- repeated texture overlay can be layered on grass/water without harming shore edges
""",
        encoding="utf-8",
    )


def main() -> None:
    tile = write_tileset()
    build_map(tile)
    write_doc()
    print(f"wrote {OUT_TILESET}")
    print(f"wrote {OUT_META}")
    print(f"wrote {OUT_MAP}")
    print(f"wrote {OUT_DOC}")


if __name__ == "__main__":
    main()
