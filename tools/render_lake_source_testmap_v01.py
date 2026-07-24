#!/usr/bin/env python
"""Render lake_source_testmap_v01.json to a review PNG."""

from __future__ import annotations

import json
from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
MAP_PATH = GODOT / "assets" / "maps" / "lake_source_testmap_v01.json"
OUT_PATH = ROOT / "reports" / "lake_source_testmap_preview_v01.png"


def godot_path_to_fs(path: str) -> Path:
    if not path.startswith("res://"):
        raise ValueError(f"expected res:// path, got {path}")
    return GODOT / path.removeprefix("res://")


def main() -> int:
    data = json.loads(MAP_PATH.read_text(encoding="utf-8"))
    tile_size = int(data["tile_size"])
    width = int(data["width"])
    height = int(data["height"])
    atlas = Image.open(godot_path_to_fs(data["tileset"])).convert("RGBA")
    columns = atlas.width // tile_size
    canvas = Image.new("RGBA", (width * tile_size, height * tile_size), (24, 42, 36, 255))
    for layer in sorted(data["layers"], key=lambda item: int(item.get("z_index", 0))):
        for y, row in enumerate(layer["cells"]):
            for x, value in enumerate(row):
                tile_index = int(value)
                if tile_index < 0:
                    continue
                sx = (tile_index % columns) * tile_size
                sy = (tile_index // columns) * tile_size
                tile = atlas.crop((sx, sy, sx + tile_size, sy + tile_size))
                canvas.alpha_composite(tile, (x * tile_size, y * tile_size))
    OUT_PATH.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(OUT_PATH)
    print(f"preview={OUT_PATH}")
    print(f"size={canvas.width}x{canvas.height}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
