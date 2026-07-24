#!/usr/bin/env python
"""Promote the basemap atlas to v11 by reducing visible 16px fill-grid seams."""

from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageChops, ImageEnhance, ImageFilter, ImageStat


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
TILESETS = GODOT / "assets" / "tilesets"
SRC_ATLAS = TILESETS / "basemap_raw_atlas_v10_16px.png"
SRC_META = TILESETS / "basemap_raw_atlas_v10_16px.json"
OUT_ATLAS = TILESETS / "basemap_raw_atlas_v11_16px.png"
OUT_META = TILESETS / "basemap_raw_atlas_v11_16px.json"
CONTACT = ROOT / "reports" / "basemap_raw_atlas_v11_contact.png"
REPORT = ROOT / "reports" / "basemap_raw_atlas_v11_report.json"
TILE_SIZE = 16


BROAD_FILL_TILES = {
    "grass_base": (0.78, 0.96, 0.74),
    "grass_alt": (0.72, 0.92, 0.78),
    "sparse_grass": (0.70, 0.92, 0.82),
    "grass_var_08": (0.76, 0.95, 0.76),
    "grass_var_09": (0.76, 0.95, 0.76),
    "grass_var_10": (0.76, 0.95, 0.76),
    "grass_var_13": (0.74, 0.94, 0.78),
    "grass_var_14": (0.74, 0.94, 0.78),
    "grass_var_15": (0.74, 0.94, 0.78),
    "water_base_00": (0.28, 0.78, 0.86),
    "water_base_07": (0.26, 0.76, 0.88),
}


def tile_box(tile_id: int) -> tuple[int, int, int, int]:
    x = (tile_id % 16) * TILE_SIZE
    y = (tile_id // 16) * TILE_SIZE
    return x, y, x + TILE_SIZE, y + TILE_SIZE


def blend(a: tuple[int, int, int, int], b: tuple[int, int, int, int], amount: float) -> tuple[int, int, int, int]:
    return tuple(int(round(a[i] * (1.0 - amount) + b[i] * amount)) for i in range(4))


def seam_energy(tile: Image.Image) -> float:
    tile = tile.convert("RGBA")
    left = tile.crop((0, 0, 1, TILE_SIZE))
    right = tile.crop((TILE_SIZE - 1, 0, TILE_SIZE, TILE_SIZE))
    top = tile.crop((0, 0, TILE_SIZE, 1))
    bottom = tile.crop((0, TILE_SIZE - 1, TILE_SIZE, TILE_SIZE))
    horizontal = ImageStat.Stat(ImageChops.difference(left, right)).mean[:3]
    vertical = ImageStat.Stat(ImageChops.difference(top, bottom)).mean[:3]
    return float(sum(horizontal) + sum(vertical)) / 6.0


def soften_fill_tile(tile: Image.Image, blur_amount: float, edge_amount: float, contrast: float) -> Image.Image:
    tile = tile.convert("RGBA")
    softened = Image.blend(tile, tile.filter(ImageFilter.GaussianBlur(radius=0.70)), blur_amount)
    softened = ImageEnhance.Contrast(softened).enhance(contrast)
    px = softened.load()

    for _ in range(2):
        for i in range(TILE_SIZE):
            top = px[i, 0]
            bottom = px[i, TILE_SIZE - 1]
            avg = blend(top, bottom, 0.5)
            px[i, 0] = blend(top, avg, edge_amount)
            px[i, TILE_SIZE - 1] = blend(bottom, avg, edge_amount)

            left = px[0, i]
            right = px[TILE_SIZE - 1, i]
            avg = blend(left, right, 0.5)
            px[0, i] = blend(left, avg, edge_amount)
            px[TILE_SIZE - 1, i] = blend(right, avg, edge_amount)

        for i in range(1, TILE_SIZE - 1):
            px[i, 1] = blend(px[i, 1], px[i, 0], 0.48)
            px[i, TILE_SIZE - 2] = blend(px[i, TILE_SIZE - 2], px[i, TILE_SIZE - 1], 0.48)
            px[1, i] = blend(px[1, i], px[0, i], 0.48)
            px[TILE_SIZE - 2, i] = blend(px[TILE_SIZE - 2, i], px[TILE_SIZE - 1, i], 0.48)

    return softened


def main() -> int:
    meta = json.loads(SRC_META.read_text(encoding="utf-8"))
    tiles = meta["tiles"]
    src = Image.open(SRC_ATLAS).convert("RGBA")
    out = src.copy()
    before: dict[str, float] = {}
    after: dict[str, float] = {}
    polished: list[str] = []

    for name, settings in BROAD_FILL_TILES.items():
        tile_id = tiles[name]
        original = src.crop(tile_box(tile_id))
        blur_amount, edge_amount, contrast = settings
        next_tile = soften_fill_tile(original, blur_amount, edge_amount, contrast)
        before[name] = round(seam_energy(original), 3)
        after[name] = round(seam_energy(next_tile), 3)
        polished.append(name)
        out.paste(next_tile, tile_box(tile_id))

    OUT_ATLAS.parent.mkdir(parents=True, exist_ok=True)
    out.save(OUT_ATLAS)

    meta["source"] = "v10 image-generated atlas with stronger broad-fill grid softening"
    meta["atlas"] = "res://assets/tilesets/basemap_raw_atlas_v11_16px.png"
    meta["notes"] = (
        "v11 preserves the generated raster atlas layout and tile ids, then further softens broad grass and stable "
        "water fill tiles so large map areas read less like a visible 16px checker grid."
    )
    OUT_META.write_text(json.dumps(meta, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    names = ["grass_base", "grass_alt", "sparse_grass", "grass_var_08", "grass_var_09", "grass_var_10", "water_base_00", "water_base_07"]
    contact = Image.new("RGBA", (TILE_SIZE * 8 * 2, TILE_SIZE * 4), (18, 24, 20, 255))
    for idx, name in enumerate(names):
        tile_id = tiles[name]
        x = idx * TILE_SIZE * 2
        contact.alpha_composite(src.crop(tile_box(tile_id)).resize((TILE_SIZE * 2, TILE_SIZE * 2), Image.Resampling.NEAREST), (x, 0))
        contact.alpha_composite(out.crop(tile_box(tile_id)).resize((TILE_SIZE * 2, TILE_SIZE * 2), Image.Resampling.NEAREST), (x, TILE_SIZE * 2))
    CONTACT.parent.mkdir(parents=True, exist_ok=True)
    contact.save(CONTACT)

    mean_before = sum(before.values()) / len(before)
    mean_after = sum(after.values()) / len(after)
    REPORT.write_text(
        json.dumps(
            {
                "source_atlas": str(SRC_ATLAS.relative_to(ROOT)).replace("\\", "/"),
                "output_atlas": str(OUT_ATLAS.relative_to(ROOT)).replace("\\", "/"),
                "output_meta": str(OUT_META.relative_to(ROOT)).replace("\\", "/"),
                "contact": str(CONTACT.relative_to(ROOT)).replace("\\", "/"),
                "accepted_for_runtime": True,
                "polished_tiles": polished,
                "mean_seam_energy_before": round(mean_before, 3),
                "mean_seam_energy_after": round(mean_after, 3),
                "seam_energy_before": before,
                "seam_energy_after": after,
            },
            ensure_ascii=False,
            indent=2,
        )
        + "\n",
        encoding="utf-8",
    )
    print(f"wrote {OUT_ATLAS}")
    print(f"wrote {OUT_META}")
    print(f"wrote {CONTACT}")
    print(f"wrote {REPORT}")
    print(f"mean_seam_energy_before={mean_before:.3f}")
    print(f"mean_seam_energy_after={mean_after:.3f}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
