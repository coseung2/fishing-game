#!/usr/bin/env python3
"""Bake region-colored raised-bank shell tiles into existing regional atlases."""

from __future__ import annotations

from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
BASE = GODOT / "assets/tilesets/map_tiles_fishery_raised_bank_v10.png"
TARGETS = {
    "equatorial": GODOT / "assets/tilesets/map_tiles_fishery_equatorial_v01.png",
    "mid_latitude": GODOT / "assets/tilesets/map_tiles_fishery_mid_latitude_v01.png",
    "polar": GODOT / "assets/tilesets/map_tiles_fishery_polar_v01.png",
}
TILE = 32
COLS = 8
SHELL_IDS = [8, 9, 10, 11, 12, 13, 14]


def tile_rect(tile_id: int) -> tuple[int, int, int, int]:
    x = (tile_id % COLS) * TILE
    y = (tile_id // COLS) * TILE
    return x, y, x + TILE, y + TILE


def tint(tile: Image.Image, region: str) -> Image.Image:
    src = tile.convert("RGBA")
    out = Image.new("RGBA", src.size)
    pixels = []
    for r, g, b, a in src.getdata():
        if a == 0:
            pixels.append((r, g, b, a))
            continue
        if region == "equatorial":
            nr = int(r * 0.90 + 10)
            ng = int(g * 1.08 + 12)
            nb = int(b * 0.88)
        elif region == "mid_latitude":
            nr = int(r * 0.92 + 4)
            ng = int(g * 1.00 + 4)
            nb = int(b * 0.96 + 6)
        else:
            gray = int(r * 0.30 + g * 0.42 + b * 0.28)
            nr = int(gray * 0.86 + 54)
            ng = int(gray * 0.92 + 68)
            nb = int(gray * 1.04 + 82)
        pixels.append((max(0, min(255, nr)), max(0, min(255, ng)), max(0, min(255, nb)), a))
    out.putdata(pixels)
    return out


def harmonize_grass(shell: Image.Image, atlas: Image.Image, source_shell: Image.Image) -> Image.Image:
    grass = atlas.crop(tile_rect(0)).convert("RGBA")
    out = shell.convert("RGBA")
    mask_px = source_shell.convert("RGBA").load()
    grass_px = grass.load()
    out_px = out.load()
    for y in range(TILE):
        for x in range(TILE):
            r, g, b, a = mask_px[x, y]
            if a == 0:
                continue
            is_grass_band = y < 19 and g > r + 8 and g > b + 4
            if is_grass_band:
                gr, gg, gb, ga = grass_px[x, y % TILE]
                _or, _og, _ob, oa = out_px[x, y]
                out_px[x, y] = (gr, gg, gb, max(oa, ga))
    return out


def main() -> int:
    base = Image.open(BASE).convert("RGBA")
    for region, path in TARGETS.items():
        atlas = Image.open(path).convert("RGBA")
        for tile_id in SHELL_IDS:
            shell = base.crop(tile_rect(tile_id))
            region_shell = harmonize_grass(tint(shell, region), atlas, shell)
            atlas.paste(region_shell, tile_rect(tile_id))
        atlas.save(path)
        print(f"region_raised_bank_shell={path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
