"""Reduce visible tile-boundary artifacts in the image-generated basemap atlas."""

from __future__ import annotations

import json
from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
SRC_ATLAS = GODOT / "assets" / "tilesets" / "basemap_raw_atlas_v06_16px.png"
SRC_META = GODOT / "assets" / "tilesets" / "basemap_raw_atlas_v06_16px.json"
OUT_ATLAS = GODOT / "assets" / "tilesets" / "basemap_raw_atlas_v07_16px.png"
OUT_META = GODOT / "assets" / "tilesets" / "basemap_raw_atlas_v07_16px.json"
MAP = GODOT / "assets" / "maps" / "basemap_mid_lake_v01.json"
BUILDER = ROOT / "tools" / "build_basemap_mid_lake_v01.py"
TEST = ROOT / "tests" / "test_basemap_mid_lake_v01.py"


def blend(a: tuple[int, int, int, int], b: tuple[int, int, int, int], weight: float = 0.5) -> tuple[int, int, int, int]:
    return tuple(round(a[i] * (1.0 - weight) + b[i] * weight) for i in range(4))


def soften_tile_edges(img: Image.Image, tile_x: int, tile_y: int, border: int = 2) -> None:
    px = img.load()
    ox = tile_x * 16
    oy = tile_y * 16
    for i in range(16):
        for b in range(border):
            left_src = px[ox + border + 1, oy + i]
            right_src = px[ox + 15 - border - 1, oy + i]
            top_src = px[ox + i, oy + border + 1]
            bottom_src = px[ox + i, oy + 15 - border - 1]
            px[ox + b, oy + i] = blend(px[ox + b, oy + i], left_src, 0.85)
            px[ox + 15 - b, oy + i] = blend(px[ox + 15 - b, oy + i], right_src, 0.85)
            px[ox + i, oy + b] = blend(px[ox + i, oy + b], top_src, 0.85)
            px[ox + i, oy + 15 - b] = blend(px[ox + i, oy + 15 - b], bottom_src, 0.85)


def replace_text(path: Path, old: str, new: str) -> None:
    text = path.read_text(encoding="utf-8")
    if old in text:
        path.write_text(text.replace(old, new), encoding="utf-8")


def main() -> None:
    img = Image.open(SRC_ATLAS).convert("RGBA")

    # Rows 2, 3, and 4 contain water, grass-water masks, and depth masks.
    for tile_y in (2, 3, 4):
        for tile_x in range(16):
            soften_tile_edges(img, tile_x, tile_y)

    img.save(OUT_ATLAS)

    meta = json.loads(SRC_META.read_text(encoding="utf-8"))
    meta["source"] = "imagegen atlas v06 with stronger water/shore boundary cleanup"
    meta["atlas"] = "res://assets/tilesets/basemap_raw_atlas_v07_16px.png"
    meta["notes"] = "v07 softens raster tile-edge artifacts on generated water, shore-mask, and depth-mask rows."
    OUT_META.write_text(json.dumps(meta, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    data = json.loads(MAP.read_text(encoding="utf-8"))
    data["tileset"] = "res://assets/tilesets/basemap_raw_atlas_v07_16px.png"
    data.setdefault("art_quality_notes", {})[
        "v07"
    ] = "softened image-generated water/shore/depth tile boundaries for less visible grid repetition"
    MAP.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    replace_text(BUILDER, "basemap_raw_atlas_v06_16px", "basemap_raw_atlas_v07_16px")
    replace_text(TEST, "basemap_raw_atlas_v06_16px", "basemap_raw_atlas_v07_16px")

    print(f"wrote {OUT_ATLAS}")
    print(f"wrote {OUT_META}")
    print(f"updated {MAP}")


if __name__ == "__main__":
    main()
