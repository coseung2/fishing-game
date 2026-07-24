"""Compose v04 basemap atlas from image-generated atlas rows only.

v01 has better grass/path/detail rows. v03 has better water and transition rows.
This composes those generated image assets into one raw 16x6 Godot atlas without
procedurally redrawing tiles.
"""

from __future__ import annotations

import json
from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
V01 = GODOT / "assets" / "tilesets" / "basemap_raw_atlas_v01_16px.png"
V03 = GODOT / "assets" / "tilesets" / "basemap_raw_atlas_v03_16px.png"
BASE_META = GODOT / "assets" / "tilesets" / "basemap_raw_atlas_v03_16px.json"
OUT = GODOT / "assets" / "tilesets" / "basemap_raw_atlas_v04_16px.png"
OUT_META = GODOT / "assets" / "tilesets" / "basemap_raw_atlas_v04_16px.json"

TILE = 16
COLS = 16
ROWS = 6


def paste_row(target: Image.Image, source: Image.Image, source_row: int, target_row: int) -> None:
    box = (0, source_row * TILE, COLS * TILE, (source_row + 1) * TILE)
    target.alpha_composite(source.crop(box), (0, target_row * TILE))


def main() -> None:
    v01 = Image.open(V01).convert("RGBA")
    v03 = Image.open(V03).convert("RGBA")
    out = Image.new("RGBA", (COLS * TILE, ROWS * TILE), (0, 0, 0, 0))
    # Grass/path from the first image-generated raw atlas.
    paste_row(out, v01, 0, 0)
    paste_row(out, v01, 1, 1)
    # Water/shore/depth from the newer image-generated atlas.
    paste_row(out, v03, 1, 2)
    paste_row(out, v03, 2, 3)
    paste_row(out, v03, 3, 4)
    # Details from v01, which has clearer individual overlays.
    paste_row(out, v01, 5, 5)
    out.save(OUT)

    meta = json.loads(BASE_META.read_text(encoding="utf-8"))
    meta["source"] = "imagegen composite: basemap_raw_atlas_v01_16px rows 0,1,5 + basemap_raw_atlas_v03_16px rows 1,2,3"
    meta["atlas"] = "res://assets/tilesets/basemap_raw_atlas_v04_16px.png"
    meta["notes"] = "v04 composed only from image-generated atlas rows; no procedural vector redraw."
    OUT_META.write_text(json.dumps(meta, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"wrote {OUT}")
    print(f"wrote {OUT_META}")


if __name__ == "__main__":
    main()
