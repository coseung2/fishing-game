"""Normalize image-generated prop art into the basemap prop atlas regions."""

from __future__ import annotations

import json
from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
SOURCE = ROOT / "art_sources" / "props_samples" / "basemap_props_art_v02.png"
OUT_ATLAS = GODOT / "assets" / "props" / "basemap_props_v02.png"
OUT_META = GODOT / "assets" / "props" / "basemap_props_v02.json"
MAP = GODOT / "assets" / "maps" / "basemap_mid_lake_v01.json"


REGIONS = {
    "tree_round": [0, 0, 32, 48],
    "pine_small": [32, 0, 32, 48],
    "boulder": [64, 0, 32, 32],
    "bush": [96, 0, 16, 16],
    "signpost": [112, 0, 16, 24],
    "dock_short": [128, 0, 48, 32],
    "reed_clump": [176, 0, 16, 24],
    "flower_patch": [192, 0, 16, 16],
}


# Source crop rectangles in the generated 1855x848 image.
CROPS = {
    "tree_round": (24, 160, 390, 615),
    "pine_small": (425, 270, 600, 620),
    "boulder": (660, 420, 895, 625),
    "bush": (915, 475, 1060, 620),
    "signpost": (1085, 405, 1205, 625),
    "dock_short": (1250, 395, 1515, 630),
    "reed_clump": (1550, 390, 1695, 625),
    "flower_patch": (1730, 505, 1845, 625),
}


def remove_checker_alpha(image: Image.Image) -> Image.Image:
    rgba = image.convert("RGBA")
    px = rgba.load()
    for y in range(rgba.height):
        for x in range(rgba.width):
            r, g, b, a = px[x, y]
            # Generated "transparent" checkerboard is very bright and low saturation.
            if r > 220 and g > 220 and b > 220 and max(r, g, b) - min(r, g, b) < 18:
                px[x, y] = (255, 255, 255, 0)
            elif r > 235 and g > 235 and b > 235:
                px[x, y] = (255, 255, 255, 0)
    return rgba


def trim_alpha(image: Image.Image) -> Image.Image:
    bbox = image.getbbox()
    return image.crop(bbox) if bbox else image


def fit_into_region(sprite: Image.Image, w: int, h: int) -> Image.Image:
    sprite = trim_alpha(sprite)
    scale = min(w / sprite.width, h / sprite.height)
    nw = max(1, int(sprite.width * scale))
    nh = max(1, int(sprite.height * scale))
    resized = sprite.resize((nw, nh), Image.Resampling.LANCZOS)
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    # Bottom-center alignment.
    out.alpha_composite(resized, ((w - nw) // 2, h - nh))
    return out


def main() -> None:
    src = remove_checker_alpha(Image.open(SOURCE))
    atlas = Image.new("RGBA", (208, 48), (0, 0, 0, 0))
    for kind, region in REGIONS.items():
        x, y, w, h = region
        crop = src.crop(CROPS[kind])
        sprite = fit_into_region(crop, w, h)
        atlas.alpha_composite(sprite, (x, y))
    OUT_ATLAS.parent.mkdir(parents=True, exist_ok=True)
    atlas.save(OUT_ATLAS)
    OUT_META.write_text(
        json.dumps(
            {
                "source": str(SOURCE.relative_to(ROOT)).replace("\\", "/"),
                "atlas": "res://assets/props/basemap_props_v02.png",
                "atlas_regions": REGIONS,
                "anchor": "bottom-center",
                "tile_size": 16,
                "notes": "Normalized from image-generated prop art; checker background removed to alpha.",
            },
            ensure_ascii=False,
            indent=2,
        )
        + "\n",
        encoding="utf-8",
    )

    data = json.loads(MAP.read_text(encoding="utf-8"))
    data["props"]["atlas"] = "res://assets/props/basemap_props_v02.png"
    data["props"]["atlas_regions"] = REGIONS
    data.setdefault("art_quality_notes", {})["props_v02"] = "image-generated prop atlas normalized into fixed bottom-center Sprite2D regions"
    MAP.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"wrote {OUT_ATLAS}")
    print(f"wrote {OUT_META}")
    print(f"updated {MAP}")


if __name__ == "__main__":
    main()
