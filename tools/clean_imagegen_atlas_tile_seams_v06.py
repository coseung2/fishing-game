"""Remove 16px tile-boundary seam artifacts from the image-generated atlas."""

from __future__ import annotations

import json
from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
SOURCE = GODOT / "assets" / "tilesets" / "basemap_raw_atlas_v05_16px.png"
SOURCE_META = GODOT / "assets" / "tilesets" / "basemap_raw_atlas_v05_16px.json"
OUT = GODOT / "assets" / "tilesets" / "basemap_raw_atlas_v06_16px.png"
OUT_META = GODOT / "assets" / "tilesets" / "basemap_raw_atlas_v06_16px.json"
MAP = GODOT / "assets" / "maps" / "basemap_mid_lake_v01.json"


def avg(colors):
    return tuple(sum(c[i] for c in colors) // len(colors) for i in range(4))


def main() -> None:
    img = Image.open(SOURCE).convert("RGBA")
    px = img.load()
    replacements = {}
    # Rows 2-4 are water, shore, and depth masks. They are where generated grid
    # guide seams are most visible in map repetition.
    for y in range(32, 80):
        for x in range(256):
            on_vertical = x % 16 in (0, 15)
            on_horizontal = y % 16 in (0, 15)
            if not (on_vertical or on_horizontal):
                continue
            samples = []
            for ox, oy in ((-2, 0), (2, 0), (0, -2), (0, 2), (-1, -1), (1, 1)):
                nx, ny = x + ox, y + oy
                if 0 <= nx < 256 and 0 <= ny < 96 and nx % 16 not in (0, 15) and ny % 16 not in (0, 15):
                    samples.append(px[nx, ny])
            if samples:
                replacements[(x, y)] = avg(samples)
    for pos, color in replacements.items():
        px[pos] = color
    img.save(OUT)

    meta = json.loads(SOURCE_META.read_text(encoding="utf-8"))
    meta["source"] = "imagegen atlas v05 with tile-boundary seam cleanup"
    meta["atlas"] = "res://assets/tilesets/basemap_raw_atlas_v06_16px.png"
    meta["notes"] = "v06 removes 16px tile-boundary guide seams from generated water/shore/depth rows."
    OUT_META.write_text(json.dumps(meta, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    data = json.loads(MAP.read_text(encoding="utf-8"))
    data["tileset"] = "res://assets/tilesets/basemap_raw_atlas_v06_16px.png"
    data.setdefault("art_quality_notes", {})["v06"] = "removed visible 16px tile-boundary guide seams from generated atlas rows"
    MAP.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"wrote {OUT}")
    print(f"wrote {OUT_META}")
    print(f"updated {MAP}")
    print(f"replaced {len(replacements)} seam pixels")


if __name__ == "__main__":
    main()
