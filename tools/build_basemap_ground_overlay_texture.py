#!/usr/bin/env python
"""Build a subtle raster ground overlay and attach it to the basemap ground layer."""

from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
MAP = GODOT / "assets" / "maps" / "basemap_mid_lake_v01.json"
OUT = GODOT / "assets" / "tilesets" / "basemap_ground_overlay_v01.png"
REPORT = ROOT / "reports" / "basemap_ground_overlay_report.json"
SIZE = 256


def n01(x: int, y: int, seed: int) -> float:
    v = (x * 374761393 + y * 668265263 + seed * 982451653) & 0xFFFFFFFF
    v = (v ^ (v >> 13)) * 1274126177 & 0xFFFFFFFF
    return ((v ^ (v >> 16)) & 0xFFFF) / 65535.0


def build_overlay() -> Image.Image:
    img = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img, "RGBA")

    for y in range(SIZE):
        for x in range(SIZE):
            broad = n01(x // 8, y // 8, 41)
            fine = n01(x, y, 97)
            if broad > 0.74 and fine > 0.58:
                alpha = int(10 + fine * 16)
                draw.point((x, y), fill=(48, 93, 40, alpha))
            elif broad < 0.18 and fine > 0.66:
                alpha = int(7 + fine * 10)
                draw.point((x, y), fill=(180, 222, 92, alpha))

    # Larger, very low-alpha patches break the perfect 16px cadence without
    # reading as separate props.
    for i in range(42):
        cx = int(n01(i, 3, 211) * SIZE)
        cy = int(n01(7, i, 223) * SIZE)
        rx = int(10 + n01(i, 11, 227) * 22)
        ry = int(6 + n01(13, i, 229) * 14)
        color = (44, 104, 43, 11) if i % 3 else (169, 215, 81, 9)
        draw.ellipse((cx - rx, cy - ry, cx + rx, cy + ry), fill=color)

    for i in range(75):
        x = int(n01(i, 17, 307) * SIZE)
        y = int(n01(19, i, 311) * SIZE)
        length = int(3 + n01(i, 23, 313) * 5)
        color = (42, 96, 43, 22)
        draw.line((x, y + length, x + 1, y), fill=color, width=1)

    return img.filter(ImageFilter.GaussianBlur(radius=0.35))


def update_map() -> None:
    data = json.loads(MAP.read_text(encoding="utf-8"))
    for layer in data.get("layers", []):
        if layer.get("name") != "ground":
            continue
        layer["material"] = "repeated_texture_overlay"
        layer["overlay_texture"] = "res://assets/tilesets/basemap_ground_overlay_v01.png"
        layer["overlay_world_scale"] = [256.0, 256.0]
        layer["overlay_strength"] = 0.28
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
                "material": "repeated_texture_overlay",
                "overlay_world_scale": [256.0, 256.0],
                "overlay_strength": 0.28,
                "accepted_for_runtime": True,
                "purpose": "subtle raster overlay to break broad grass 16px tile repetition without changing walkability or fish zones",
            },
            ensure_ascii=False,
            indent=2,
        )
        + "\n",
        encoding="utf-8",
    )
    print(f"ground_overlay={OUT}")
    print(f"ground_overlay_report={REPORT}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
