#!/usr/bin/env python
"""Promote the basemap atlas to v12 by flattening broad fill tiles for map-scale readability."""

from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageChops, ImageFilter, ImageStat


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
TILESETS = GODOT / "assets" / "tilesets"
SRC_ATLAS = TILESETS / "basemap_raw_atlas_v11_16px.png"
SRC_META = TILESETS / "basemap_raw_atlas_v11_16px.json"
OUT_ATLAS = TILESETS / "basemap_raw_atlas_v12_16px.png"
OUT_META = TILESETS / "basemap_raw_atlas_v12_16px.json"
CONTACT = ROOT / "reports" / "basemap_raw_atlas_v12_contact.png"
REPORT = ROOT / "reports" / "basemap_raw_atlas_v12_report.json"
TILE_SIZE = 16


BROAD_FILL_TILES = {
    "grass_base": 0.10,
    "grass_alt": 0.12,
    "sparse_grass": 0.14,
    "grass_var_08": 0.12,
    "grass_var_09": 0.12,
    "grass_var_10": 0.12,
    "grass_var_13": 0.12,
    "grass_var_14": 0.12,
    "grass_var_15": 0.12,
    "water_base_00": 0.18,
    "water_base_07": 0.16,
}


def tile_box(tile_id: int) -> tuple[int, int, int, int]:
    x = (tile_id % 16) * TILE_SIZE
    y = (tile_id // 16) * TILE_SIZE
    return x, y, x + TILE_SIZE, y + TILE_SIZE


def seam_energy(tile: Image.Image) -> float:
    tile = tile.convert("RGBA")
    left = tile.crop((0, 0, 1, TILE_SIZE))
    right = tile.crop((TILE_SIZE - 1, 0, TILE_SIZE, TILE_SIZE))
    top = tile.crop((0, 0, TILE_SIZE, 1))
    bottom = tile.crop((0, TILE_SIZE - 1, TILE_SIZE, TILE_SIZE))
    horizontal = ImageStat.Stat(ImageChops.difference(left, right)).mean[:3]
    vertical = ImageStat.Stat(ImageChops.difference(top, bottom)).mean[:3]
    return float(sum(horizontal) + sum(vertical)) / 6.0


def average_color(tile: Image.Image) -> tuple[int, int, int, int]:
    stat = ImageStat.Stat(tile.convert("RGBA"))
    return tuple(int(round(value)) for value in stat.mean[:4])


def flatten_fill(tile: Image.Image, detail_amount: float) -> Image.Image:
    tile = tile.convert("RGBA")
    base = Image.new("RGBA", tile.size, average_color(tile))
    detail = tile.filter(ImageFilter.GaussianBlur(radius=0.55))
    return Image.blend(base, detail, detail_amount)


def main() -> int:
    meta = json.loads(SRC_META.read_text(encoding="utf-8"))
    tiles = meta["tiles"]
    src = Image.open(SRC_ATLAS).convert("RGBA")
    out = src.copy()
    before: dict[str, float] = {}
    after: dict[str, float] = {}
    flattened: list[str] = []

    for name, detail_amount in BROAD_FILL_TILES.items():
        tile_id = tiles[name]
        original = src.crop(tile_box(tile_id))
        next_tile = flatten_fill(original, detail_amount)
        before[name] = round(seam_energy(original), 3)
        after[name] = round(seam_energy(next_tile), 3)
        flattened.append(name)
        out.paste(next_tile, tile_box(tile_id))

    OUT_ATLAS.parent.mkdir(parents=True, exist_ok=True)
    out.save(OUT_ATLAS)

    meta["source"] = "v11 image-generated atlas with broad-fill readability flattening"
    meta["atlas"] = "res://assets/tilesets/basemap_raw_atlas_v12_16px.png"
    meta["notes"] = (
        "v12 preserves generated raster tile ids, shore masks, and overlay semantics, then flattens broad grass/water "
        "fill tiles so map-scale fields read as continuous terrain instead of repeated 16px texture cards."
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
                "flattened_tiles": flattened,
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
