"""Normalize image-generated basemap atlas art into a 256x96 raw Godot atlas.

Unlike the deterministic v02 polish script, this keeps the generated raster art
as the source of truth and only center-crops/resizes it into the required
16x6, 16px TileSet layout.
"""

from __future__ import annotations

import json
from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
SOURCE = ROOT / "art_sources" / "tileset_samples" / "basemap_raw_atlas_art_v03.png"
BASE_META = GODOT / "assets" / "tilesets" / "basemap_raw_atlas_v02_16px.json"
OUT_ATLAS = GODOT / "assets" / "tilesets" / "basemap_raw_atlas_v03_16px.png"
OUT_META = GODOT / "assets" / "tilesets" / "basemap_raw_atlas_v03_16px.json"

COLS = 16
ROWS = 6
TILE = 16
TARGET_RATIO = COLS / ROWS


def center_crop_to_ratio(image: Image.Image, ratio: float) -> Image.Image:
    w, h = image.size
    current = w / h
    if current > ratio:
        new_w = int(round(h * ratio))
        x0 = (w - new_w) // 2
        return image.crop((x0, 0, x0 + new_w, h))
    new_h = int(round(w / ratio))
    y0 = (h - new_h) // 2
    return image.crop((0, y0, w, y0 + new_h))


def main() -> None:
    source = Image.open(SOURCE).convert("RGBA")
    cropped = center_crop_to_ratio(source, TARGET_RATIO)
    atlas = cropped.resize((COLS * TILE, ROWS * TILE), Image.Resampling.LANCZOS)
    OUT_ATLAS.parent.mkdir(parents=True, exist_ok=True)
    atlas.save(OUT_ATLAS)

    meta = json.loads(BASE_META.read_text(encoding="utf-8"))
    meta["source"] = str(SOURCE.relative_to(ROOT)).replace("\\", "/")
    meta["atlas"] = "res://assets/tilesets/basemap_raw_atlas_v03_16px.png"
    meta["notes"] = "v03 normalized directly from image-generated raster atlas art; no procedural redraw."
    OUT_META.write_text(json.dumps(meta, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"wrote {OUT_ATLAS}")
    print(f"wrote {OUT_META}")
    print(f"source {source.size} crop {cropped.size} atlas {atlas.size}")


if __name__ == "__main__":
    main()
