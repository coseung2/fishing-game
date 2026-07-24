#!/usr/bin/env python
"""Build a wider, softer raster water overlay for the current basemap."""

from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageEnhance, ImageFilter


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
MAP = GODOT / "assets" / "maps" / "basemap_mid_lake_v01.json"
ATLAS = GODOT / "assets" / "tilesets" / "basemap_raw_atlas_v12_16px.png"
OUT = GODOT / "assets" / "tilesets" / "basemap_water_overlay_v03.png"
REPORT = ROOT / "reports" / "basemap_water_overlay_v03_report.json"
SIZE = 256


def n01(x: int, y: int, seed: int) -> float:
    value = (x * 374761393 + y * 668265263 + seed * 982451653) & 0xFFFFFFFF
    value = (value ^ (value >> 13)) * 1274126177 & 0xFFFFFFFF
    return ((value ^ (value >> 16)) & 0xFFFF) / 65535.0


def build_overlay() -> Image.Image:
    atlas = Image.open(ATLAS).convert("RGBA")
    overlay = Image.new("RGBA", (SIZE, SIZE), (255, 255, 255, 0))
    draw = ImageDraw.Draw(overlay, "RGBA")

    detail_tiles = [
        atlas.crop((0, 80, 16, 96)),
        atlas.crop((16, 80, 32, 96)),
        atlas.crop((32, 80, 48, 96)),
        atlas.crop((128, 80, 144, 96)),
        atlas.crop((144, 80, 160, 96)),
        atlas.crop((160, 80, 176, 96)),
    ]
    for i in range(18):
        x = int(n01(i, 3, 701) * (SIZE - 20))
        y = int(n01(5, i, 709) * (SIZE - 20))
        tile = detail_tiles[i % len(detail_tiles)].copy()
        alpha = tile.getchannel("A")
        tile = ImageEnhance.Contrast(tile).enhance(1.12)
        tile.putalpha(alpha.point(lambda a: int(a * (0.12 + 0.05 * n01(i, 9, 719)))))
        overlay.alpha_composite(tile, (x, y))

    for i in range(30):
        x = int(n01(i, 11, 733) * SIZE)
        y = int(n01(13, i, 739) * SIZE)
        length = int(12 + n01(i, 17, 743) * 30)
        alpha = int(10 + n01(i, 19, 751) * 15)
        color = (210, 245, 238, alpha) if i % 3 else (82, 158, 190, alpha)
        draw.arc((x - length, y - 6, x + length, y + 10), 195, 345, fill=color, width=1)

    return overlay.filter(ImageFilter.GaussianBlur(radius=0.55))


def update_map() -> None:
    data = json.loads(MAP.read_text(encoding="utf-8"))
    for layer in data.get("layers", []):
        if layer.get("name") != "water_base":
            continue
        layer["material"] = "repeated_water_overlay"
        layer["overlay_texture"] = "res://assets/tilesets/basemap_water_overlay_v03.png"
        layer["overlay_world_scale"] = [256.0, 256.0]
        layer["overlay_strength"] = 0.34
        layer["overlay_scroll_speed"] = [0.003, 0.0015]
        break
    MAP.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def main() -> int:
    OUT.parent.mkdir(parents=True, exist_ok=True)
    overlay = build_overlay()
    overlay.save(OUT)
    update_map()
    REPORT.parent.mkdir(parents=True, exist_ok=True)
    REPORT.write_text(
        json.dumps(
            {
                "output": str(OUT.relative_to(ROOT)).replace("\\", "/"),
                "map": str(MAP.relative_to(ROOT)).replace("\\", "/"),
                "overlay_world_scale": [256.0, 256.0],
                "overlay_strength": 0.34,
                "overlay_scroll_speed": [0.003, 0.0015],
                "accepted_for_runtime": True,
                "purpose": "soft repeated raster water surface detail with very subtle shader drift",
            },
            ensure_ascii=False,
            indent=2,
        )
        + "\n",
        encoding="utf-8",
    )
    print(f"water_overlay={OUT}")
    print(f"water_overlay_report={REPORT}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
