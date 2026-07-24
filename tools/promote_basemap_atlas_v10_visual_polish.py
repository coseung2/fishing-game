#!/usr/bin/env python
"""Promote the basemap atlas to v10 with softer repeated-tile seams."""

from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageChops, ImageFilter, ImageStat


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
TILESETS = GODOT / "assets" / "tilesets"
SRC_ATLAS = TILESETS / "basemap_raw_atlas_v09_16px.png"
SRC_META = TILESETS / "basemap_raw_atlas_v09_16px.json"
OUT_ATLAS = TILESETS / "basemap_raw_atlas_v10_16px.png"
OUT_META = TILESETS / "basemap_raw_atlas_v10_16px.json"
CONTACT = ROOT / "reports" / "basemap_raw_atlas_v10_contact.png"
REPORT = ROOT / "reports" / "basemap_raw_atlas_v10_report.json"
TILE_SIZE = 16


BROAD_GRASS_TILES = {
    "grass_base",
    "grass_alt",
    "sparse_grass",
    "grass_var_08",
    "grass_var_09",
    "grass_var_10",
    "grass_var_13",
    "grass_var_14",
    "grass_var_15",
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


def blend(a: tuple[int, int, int, int], b: tuple[int, int, int, int], amount: float) -> tuple[int, int, int, int]:
    return tuple(int(round(a[i] * (1.0 - amount) + b[i] * amount)) for i in range(4))


def soften_repeated_tile(tile: Image.Image, blur_amount: float, edge_amount: float) -> Image.Image:
    tile = tile.convert("RGBA")
    softened = Image.blend(tile, tile.filter(ImageFilter.GaussianBlur(radius=0.42)), blur_amount)
    px = softened.load()
    for i in range(TILE_SIZE):
        top = px[i, 0]
        bottom = px[i, TILE_SIZE - 1]
        vertical_average = blend(top, bottom, 0.5)
        px[i, 0] = blend(top, vertical_average, edge_amount)
        px[i, TILE_SIZE - 1] = blend(bottom, vertical_average, edge_amount)

        left = px[0, i]
        right = px[TILE_SIZE - 1, i]
        horizontal_average = blend(left, right, 0.5)
        px[0, i] = blend(left, horizontal_average, edge_amount)
        px[TILE_SIZE - 1, i] = blend(right, horizontal_average, edge_amount)

    # The one-pixel edge is what repeats most loudly at 16px. Pull the inner
    # ring slightly toward the softened border so adjacent tiles read as one
    # larger painted surface.
    for i in range(1, TILE_SIZE - 1):
        px[i, 1] = blend(px[i, 1], px[i, 0], 0.22)
        px[i, TILE_SIZE - 2] = blend(px[i, TILE_SIZE - 2], px[i, TILE_SIZE - 1], 0.22)
        px[1, i] = blend(px[1, i], px[0, i], 0.22)
        px[TILE_SIZE - 2, i] = blend(px[TILE_SIZE - 2, i], px[TILE_SIZE - 1, i], 0.22)
    return softened


def main() -> int:
    meta = json.loads(SRC_META.read_text(encoding="utf-8"))
    tiles = meta["tiles"]
    src = Image.open(SRC_ATLAS).convert("RGBA")
    out = src.copy()

    before: dict[str, float] = {}
    after: dict[str, float] = {}
    polished_names: list[str] = []

    for name, tile_id in tiles.items():
        if name in BROAD_GRASS_TILES:
            amount = (0.18, 0.72)
        elif name in {"water_base_00", "water_base_07"}:
            amount = (0.12, 0.62)
        else:
            continue
        original = src.crop(tile_box(tile_id))
        polished = soften_repeated_tile(original, amount[0], amount[1])
        before[name] = round(seam_energy(original), 3)
        after[name] = round(seam_energy(polished), 3)
        polished_names.append(name)
        out.paste(polished, tile_box(tile_id))

    OUT_ATLAS.parent.mkdir(parents=True, exist_ok=True)
    out.save(OUT_ATLAS)

    meta["source"] = "v09 image-generated atlas with repeated-tile visual polish"
    meta["atlas"] = "res://assets/tilesets/basemap_raw_atlas_v10_16px.png"
    meta["notes"] = (
        "v10 preserves the v09 image-generated raster atlas layout and tile ids, then softens broad grass and stable "
        "water tile borders so large TileMap fills show less 16px grid repetition."
    )
    OUT_META.write_text(json.dumps(meta, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    contact = Image.new("RGBA", (TILE_SIZE * 8 * 2, TILE_SIZE * 4), (18, 24, 20, 255))
    names_for_contact = [
        "grass_base",
        "grass_alt",
        "sparse_grass",
        "grass_var_08",
        "grass_var_09",
        "grass_var_10",
        "water_base_00",
        "water_base_07",
    ]
    for idx, name in enumerate(names_for_contact):
        tile_id = tiles[name]
        x = idx * TILE_SIZE * 2
        contact.alpha_composite(src.crop(tile_box(tile_id)).resize((TILE_SIZE * 2, TILE_SIZE * 2), Image.Resampling.NEAREST), (x, 0))
        contact.alpha_composite(out.crop(tile_box(tile_id)).resize((TILE_SIZE * 2, TILE_SIZE * 2), Image.Resampling.NEAREST), (x, TILE_SIZE * 2))
    CONTACT.parent.mkdir(parents=True, exist_ok=True)
    contact.save(CONTACT)

    mean_before = sum(before.values()) / max(1, len(before))
    mean_after = sum(after.values()) / max(1, len(after))
    REPORT.write_text(
        json.dumps(
            {
                "source_atlas": str(SRC_ATLAS.relative_to(ROOT)).replace("\\", "/"),
                "output_atlas": str(OUT_ATLAS.relative_to(ROOT)).replace("\\", "/"),
                "output_meta": str(OUT_META.relative_to(ROOT)).replace("\\", "/"),
                "contact": str(CONTACT.relative_to(ROOT)).replace("\\", "/"),
                "accepted_for_runtime": True,
                "polished_tiles": polished_names,
                "mean_seam_energy_before": round(mean_before, 3),
                "mean_seam_energy_after": round(mean_after, 3),
                "seam_energy_before": before,
                "seam_energy_after": after,
                "next_step": "Runtime map points at v10; inspect basemap visual review contact sheet before final visual approval.",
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
