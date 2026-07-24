#!/usr/bin/env python3
"""Generate non-boxy 32px shoreline transition accents.

This replaces ruler-like tile borders with broken pixel clusters and short
organic foam strokes. It is intentionally raster/pixel-art, not vector-like.
"""

from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageDraw


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
OUT = GODOT / "assets/tilesets/map_shore_transition_soft_v01.png"
META = OUT.with_suffix(".json")
TILE = 32
COLS = 8
ROWS = 2
MASKS = [1, 2, 4, 8, 3, 6, 12, 9, 5, 10, 7, 14, 13, 11, 15, 0]
REGION_WATER = {
    "equatorial": (19, 151, 164, 104),
    "mid_latitude": (55, 137, 171, 96),
    "polar": (92, 156, 194, 86),
}


def jitter(seed: int, i: int, span: int) -> int:
    return ((seed * 1103515245 + i * 12345) >> 8) % span


def draw_edge(draw: ImageDraw.ImageDraw, mask: int, seed: int) -> None:
    foam = (235, 250, 241, 38)
    glint = (248, 255, 252, 34)
    if mask & 1:
        for i in range(7):
            x = 2 + i * 5 + jitter(seed, i, 3) - 1
            y = 2 + jitter(seed + 3, i, 5)
            draw.line((x, y, min(31, x + 3 + jitter(seed, i + 9, 5)), y + jitter(seed, i + 2, 2)), fill=foam, width=1)
            if i % 2 == 0:
                draw.point((min(31, x + 2), min(31, y + 3)), fill=glint)
    if mask & 4:
        for i in range(7):
            x = 2 + i * 5 + jitter(seed + 11, i, 3) - 1
            y = 27 - jitter(seed + 13, i, 5)
            draw.line((x, y, min(31, x + 3 + jitter(seed, i + 5, 5)), y - jitter(seed, i + 6, 2)), fill=foam, width=1)
            if i % 2 == 1:
                draw.point((min(31, x + 2), max(0, y - 3)), fill=glint)
    if mask & 8:
        for i in range(7):
            x = 2 + jitter(seed + 19, i, 5)
            y = 2 + i * 5 + jitter(seed + 23, i, 3) - 1
            draw.line((x, y, x + jitter(seed, i + 4, 2), min(31, y + 3 + jitter(seed, i + 8, 5))), fill=foam, width=1)
            if i % 2 == 0:
                draw.point((min(31, x + 3), min(31, y + 2)), fill=glint)
    if mask & 2:
        for i in range(7):
            x = 27 - jitter(seed + 31, i, 5)
            y = 2 + i * 5 + jitter(seed + 37, i, 3) - 1
            draw.line((x, y, x - jitter(seed, i + 1, 2), min(31, y + 3 + jitter(seed, i + 12, 5))), fill=foam, width=1)
            if i % 2 == 1:
                draw.point((max(0, x - 3), min(31, y + 2)), fill=glint)
    for x, y in ((3, 3), (24, 3), (24, 24), (3, 24)):
        if jitter(seed + x + y, 0, 100) < 55:
            draw.arc((x, y, x + 6, y + 6), 20, 250, fill=(235, 250, 241, 45), width=1)


def draw_land_side_wash(draw: ImageDraw.ImageDraw, mask: int, seed: int, water: tuple[int, int, int, int]) -> None:
    foam = (235, 250, 241, 108)
    glint = (248, 255, 252, 76)
    for y in range(TILE):
        for x in range(TILE):
            influence = 0
            if mask & 1:
                wave = 10 + jitter(seed + x, y, 7)
                if y <= wave:
                    influence = max(influence, wave - y + 1)
            if mask & 4:
                wave = 21 - jitter(seed + x + 7, y, 7)
                if y >= wave:
                    influence = max(influence, y - wave + 1)
            if mask & 8:
                wave = 10 + jitter(seed + y + 13, x, 7)
                if x <= wave:
                    influence = max(influence, wave - x + 1)
            if mask & 2:
                wave = 21 - jitter(seed + y + 19, x, 7)
                if x >= wave:
                    influence = max(influence, x - wave + 1)
            if influence <= 0:
                continue
            a = min(water[3], 20 + influence * 10)
            noise_gate = (x * 17 + y * 11 + seed) % 100
            corner_boost = (mask in (3, 6, 9, 12, 7, 11, 13, 14, 15))
            if noise_gate < 72 or (corner_boost and influence >= 6 and noise_gate < 90):
                draw.point((x, y), fill=(water[0], water[1], water[2], a))
                if corner_boost and influence >= 7 and (x + y + seed) % 5 == 0:
                    draw.point((x, y), fill=(water[0], water[1], water[2], min(128, a + 24)))
    draw_edge(draw, mask, seed)
    for i in range(18):
        x = (i * 7 + seed * 3) % TILE
        y = (i * 5 + seed * 5) % TILE
        if ((mask & 1) and y < 14) or ((mask & 4) and y > 17) or ((mask & 8) and x < 14) or ((mask & 2) and x > 17):
            draw.point((x, y), fill=glint if i % 3 == 0 else foam)


def write_sheet(path: Path, *, region: str = "") -> None:
    sheet = Image.new("RGBA", (COLS * TILE, ROWS * TILE), (0, 0, 0, 0))
    for idx, mask in enumerate(MASKS):
        tile = Image.new("RGBA", (TILE, TILE), (0, 0, 0, 0))
        draw = ImageDraw.Draw(tile)
        if region:
            draw_land_side_wash(draw, mask, idx + 301, REGION_WATER[region])
        else:
            draw_edge(draw, mask, idx + 101)
        sheet.alpha_composite(tile, ((idx % COLS) * TILE, (idx // COLS) * TILE))
    path.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(path)
    path.with_suffix(".json").write_text(
        json.dumps(
            {
                "asset_key": path.stem,
                "category": "vfx_sheet",
                "path": "res://" + path.relative_to(GODOT).as_posix(),
                "cell_width": TILE,
                "cell_height": TILE,
                "frames": COLS * ROWS,
                "columns": COLS,
                "rows": ROWS,
                "source_method": "local_pixel_postprocess",
            },
            ensure_ascii=False,
            indent=2,
        )
        + "\n",
        encoding="utf-8",
    )


def main() -> int:
    write_sheet(OUT)
    for region in REGION_WATER:
        write_sheet(GODOT / f"assets/tilesets/map_shore_transition_soft_{region}_v01.png", region=region)
    print(f"soft_shore_transition={OUT}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
