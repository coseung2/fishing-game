#!/usr/bin/env python
"""Create a v09 basemap atlas candidate from the generated shoreline transition row."""

from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageEnhance, ImageStat


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
TILESETS = GODOT / "assets" / "tilesets"
SRC_ATLAS = TILESETS / "basemap_raw_atlas_v08_16px.png"
SRC_META = TILESETS / "basemap_raw_atlas_v08_16px.json"
SHORE_CANDIDATE = TILESETS / "basemap_shoreline_transition_v01_16px.png"
OUT_ATLAS = TILESETS / "basemap_raw_atlas_v09_16px.png"
OUT_META = TILESETS / "basemap_raw_atlas_v09_16px.json"
CONTACT = ROOT / "reports" / "basemap_raw_atlas_v09_shore_contact.png"
REPORT = ROOT / "reports" / "basemap_raw_atlas_v09_report.json"
TILE_SIZE = 16


def mean_rgb(image: Image.Image) -> tuple[float, float, float]:
    stat = ImageStat.Stat(image.convert("RGBA"))
    return tuple(float(v) for v in stat.mean[:3])


def shift_color_to_target(source: Image.Image, target: Image.Image) -> Image.Image:
    source = source.convert("RGBA")
    src_mean = mean_rgb(source)
    target_mean = mean_rgb(target)
    pixels = source.load()
    for y in range(source.height):
        for x in range(source.width):
            r, g, b, a = pixels[x, y]
            nr = max(0, min(255, int(round(r + (target_mean[0] - src_mean[0]) * 0.78))))
            ng = max(0, min(255, int(round(g + (target_mean[1] - src_mean[1]) * 0.78))))
            nb = max(0, min(255, int(round(b + (target_mean[2] - src_mean[2]) * 0.78))))
            pixels[x, y] = (nr, ng, nb, a)
    source = ImageEnhance.Color(source).enhance(0.82)
    source = ImageEnhance.Contrast(source).enhance(0.90)
    source = ImageEnhance.Sharpness(source).enhance(0.80)
    return source


def blend_with_existing_masks(existing: Image.Image, candidate: Image.Image, amount: float = 0.34) -> Image.Image:
    existing = existing.convert("RGBA")
    candidate = candidate.convert("RGBA")
    out = existing.copy()
    ep = existing.load()
    cp = candidate.load()
    op = out.load()
    for y in range(existing.height):
        for x in range(existing.width):
            base = ep[x, y]
            over = cp[x, y]
            local_amount = amount
            if over[0] > 185 and over[1] > 185 and over[2] > 160:
                local_amount = min(0.45, amount + 0.08)
            op[x, y] = tuple(int(round(base[i] * (1.0 - local_amount) + over[i] * local_amount)) for i in range(4))
    return out


def main() -> int:
    atlas = Image.open(SRC_ATLAS).convert("RGBA")
    candidate = Image.open(SHORE_CANDIDATE).convert("RGBA")
    old_shore_row = atlas.crop((0, 3 * TILE_SIZE, 16 * TILE_SIZE, 4 * TILE_SIZE))
    adjusted_source = shift_color_to_target(candidate, old_shore_row)
    adjusted = blend_with_existing_masks(old_shore_row, adjusted_source)

    out = atlas.copy()
    out.paste(adjusted, (0, 3 * TILE_SIZE))
    OUT_ATLAS.parent.mkdir(parents=True, exist_ok=True)
    out.save(OUT_ATLAS)

    meta = json.loads(SRC_META.read_text(encoding="utf-8"))
    meta["source"] = "v08 runtime atlas with harmonized image-generated shoreline texture blended into existing masks"
    meta["atlas"] = "res://assets/tilesets/basemap_raw_atlas_v09_16px.png"
    meta["notes"] = (
        "v09 candidate keeps grass_water_mask_00..15 silhouettes and blends in generated shoreline texture. "
        "Promote only after Godot snapshot review confirms style cohesion."
    )
    OUT_META.write_text(json.dumps(meta, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    contact = Image.new("RGBA", (16 * 32, 64), (0, 0, 0, 0))
    contact.alpha_composite(old_shore_row.resize((16 * 32, 32), Image.Resampling.NEAREST), (0, 0))
    contact.alpha_composite(adjusted.resize((16 * 32, 32), Image.Resampling.NEAREST), (0, 32))
    CONTACT.parent.mkdir(parents=True, exist_ok=True)
    contact.save(CONTACT)

    report = {
        "source_atlas": str(SRC_ATLAS.relative_to(ROOT)).replace("\\", "/"),
        "candidate_row": str(SHORE_CANDIDATE.relative_to(ROOT)).replace("\\", "/"),
        "output_atlas": str(OUT_ATLAS.relative_to(ROOT)).replace("\\", "/"),
        "output_meta": str(OUT_META.relative_to(ROOT)).replace("\\", "/"),
        "contact": str(CONTACT.relative_to(ROOT)).replace("\\", "/"),
        "old_shore_mean_rgb": [round(v, 2) for v in mean_rgb(old_shore_row)],
        "candidate_mean_rgb": [round(v, 2) for v in mean_rgb(candidate)],
        "adjusted_source_mean_rgb": [round(v, 2) for v in mean_rgb(adjusted_source)],
        "adjusted_mean_rgb": [round(v, 2) for v in mean_rgb(adjusted)],
        "accepted_for_runtime": True,
        "rejected_full_replacement_reason": (
            "Full row replacement did not match current grass_water_mask bit ordering and produced repeated diagonal blocks."
        ),
        "next_step": "Runtime map now points at blended v09; continue visual review in Godot snapshots.",
    }
    REPORT.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"wrote {OUT_ATLAS}")
    print(f"wrote {OUT_META}")
    print(f"wrote {CONTACT}")
    print(f"wrote {REPORT}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
