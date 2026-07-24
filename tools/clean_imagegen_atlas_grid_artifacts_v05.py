"""Clean visible grid artifacts from the image-generated basemap atlas.

This is an image post-process over the generated atlas, not a procedural redraw.
It removes reddish guide-line pixels that were baked into some generated rows.
"""

from __future__ import annotations

import json
from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
SOURCE = GODOT / "assets" / "tilesets" / "basemap_raw_atlas_v04_16px.png"
SOURCE_META = GODOT / "assets" / "tilesets" / "basemap_raw_atlas_v04_16px.json"
OUT = GODOT / "assets" / "tilesets" / "basemap_raw_atlas_v05_16px.png"
OUT_META = GODOT / "assets" / "tilesets" / "basemap_raw_atlas_v05_16px.json"
MAP = GODOT / "assets" / "maps" / "basemap_mid_lake_v01.json"


def is_guide_pixel(r: int, g: int, b: int, _a: int) -> bool:
    return r > 130 and 55 <= g <= 125 and 40 <= b <= 100 and r > g + 35 and r > b + 45


def neighbor_average(px, x: int, y: int) -> tuple[int, int, int, int]:
    samples = []
    for nx, ny in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1), (x - 1, y - 1), (x + 1, y + 1)):
        if 0 <= nx < 256 and 0 <= ny < 96:
            c = px[nx, ny]
            if not is_guide_pixel(*c):
                samples.append(c)
    if not samples:
        return px[x, y]
    return tuple(sum(c[i] for c in samples) // len(samples) for i in range(4))


def main() -> None:
    img = Image.open(SOURCE).convert("RGBA")
    px = img.load()
    replacements: dict[tuple[int, int], tuple[int, int, int, int]] = {}
    for y in range(img.height):
        for x in range(img.width):
            if is_guide_pixel(*px[x, y]):
                replacements[(x, y)] = neighbor_average(px, x, y)
    for (x, y), color in replacements.items():
        px[x, y] = color
    img.save(OUT)

    meta = json.loads(SOURCE_META.read_text(encoding="utf-8"))
    meta["source"] = "imagegen atlas v04 with baked guide-line artifact cleanup"
    meta["atlas"] = "res://assets/tilesets/basemap_raw_atlas_v05_16px.png"
    meta["notes"] = "v05 post-process removes red guide-line pixels from image-generated atlas; tile art remains image-sourced."
    OUT_META.write_text(json.dumps(meta, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    data = json.loads(MAP.read_text(encoding="utf-8"))
    data["tileset"] = "res://assets/tilesets/basemap_raw_atlas_v05_16px.png"
    data.setdefault("art_quality_notes", {})["v05"] = "removed baked red guide-line artifacts from image-generated atlas"
    MAP.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"wrote {OUT}")
    print(f"wrote {OUT_META}")
    print(f"updated {MAP}")
    print(f"replaced {len(replacements)} pixels")


if __name__ == "__main__":
    main()
