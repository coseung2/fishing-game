#!/usr/bin/env python
"""Promote the current image-generated basemap atlas to v08 with softer grass repetition."""

from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageEnhance, ImageFilter


ROOT = Path(__file__).resolve().parents[1]
TILESET_DIR = ROOT / "godot_fishing_aquarium" / "assets" / "tilesets"
SRC_PNG = TILESET_DIR / "basemap_raw_atlas_v07_16px.png"
SRC_JSON = TILESET_DIR / "basemap_raw_atlas_v07_16px.json"
OUT_PNG = TILESET_DIR / "basemap_raw_atlas_v08_16px.png"
OUT_JSON = TILESET_DIR / "basemap_raw_atlas_v08_16px.json"
TILE_SIZE = 16


GRASS_VARIANTS = {
    "grass_alt": (1.01, 1.02),
    "grass_var_08": (0.98, 1.02),
    "grass_var_09": (1.02, 0.99),
    "grass_var_10": (0.97, 1.00),
    "grass_var_13": (1.01, 0.98),
    "grass_var_14": (0.99, 1.03),
    "grass_var_15": (1.02, 1.01),
}


def tile_box(tile_id: int) -> tuple[int, int, int, int]:
    x = (tile_id % 16) * TILE_SIZE
    y = (tile_id // 16) * TILE_SIZE
    return x, y, x + TILE_SIZE, y + TILE_SIZE


def soften_tile_edges(tile: Image.Image) -> Image.Image:
    tile = tile.convert("RGBA")
    blur = tile.filter(ImageFilter.GaussianBlur(radius=0.45))
    px = tile.load()
    bp = blur.load()
    for i in range(TILE_SIZE):
        for x, y in ((i, 0), (i, TILE_SIZE - 1), (0, i), (TILE_SIZE - 1, i)):
            base = px[x, y]
            soft = bp[x, y]
            px[x, y] = tuple(int(round(base[c] * 0.45 + soft[c] * 0.55)) for c in range(4))
    return tile


def tune_variant(tile: Image.Image, brightness: float, color: float) -> Image.Image:
    tuned = ImageEnhance.Brightness(tile).enhance(brightness)
    tuned = ImageEnhance.Color(tuned).enhance(color)
    return soften_tile_edges(tuned)


def blend_tiles(a: Image.Image, b: Image.Image, amount: float) -> Image.Image:
    a = a.convert("RGBA")
    b = b.convert("RGBA")
    out = a.copy()
    ap = out.load()
    bp = b.load()
    for y in range(TILE_SIZE):
        for x in range(TILE_SIZE):
            if (x + y * 3) % 5 == 0:
                base = ap[x, y]
                over = bp[x, y]
                ap[x, y] = tuple(int(round(base[i] * (1.0 - amount) + over[i] * amount)) for i in range(4))
    return out


def main() -> int:
    meta = json.loads(SRC_JSON.read_text(encoding="utf-8"))
    tiles = meta["tiles"]
    atlas = Image.open(SRC_PNG).convert("RGBA")
    out = atlas.copy()

    base = atlas.crop(tile_box(tiles["grass_base"]))
    out.paste(soften_tile_edges(base), tile_box(tiles["grass_base"]))

    safe_detail_tiles = [
        atlas.crop(tile_box(tiles["grass_alt"])),
        atlas.crop(tile_box(tiles["sparse_grass"])),
        atlas.crop(tile_box(tiles["tall_grass"])),
    ]
    for index, (name, tuning) in enumerate(GRASS_VARIANTS.items()):
        tile = blend_tiles(base, safe_detail_tiles[index % len(safe_detail_tiles)], 0.34)
        if index % 2:
            tile = tile.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
        if index % 3 == 2:
            tile = tile.transpose(Image.Transpose.FLIP_TOP_BOTTOM)
        out.paste(tune_variant(tile, *tuning), tile_box(tiles[name]))

    out.save(OUT_PNG)
    meta["source"] = "imagegen atlas v07 with grass repetition cleanup"
    meta["atlas"] = "res://assets/tilesets/basemap_raw_atlas_v08_16px.png"
    meta["notes"] = (
        "v08 keeps the image-generated raster atlas contract, softens grass tile edge repetition, "
        "and tunes existing grass variants for wider ground distribution."
    )
    OUT_JSON.write_text(json.dumps(meta, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"wrote {OUT_PNG}")
    print(f"wrote {OUT_JSON}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
