#!/usr/bin/env python
"""Build local fight-visible fish variants from accepted swim sheets."""

from __future__ import annotations

import json
from datetime import datetime
from pathlib import Path

from PIL import Image, ImageEnhance


ROOT = Path(__file__).resolve().parents[1]
FISH_DIR = ROOT / "godot_fishing_aquarium" / "assets" / "sprites" / "fish"
MANIFEST = ROOT / "godot_fishing_aquarium" / "assets" / "sprites" / "ASSET_MANIFEST.json"
PROMPTS = ROOT / "art_sources" / "generated" / "prompts"
REPORTS = ROOT / "reports"

SOURCES = {
    "fish_minnow_fight": "fish_minnow_swim_96x64_4f_v01.json",
    "fish_carp_fight": "fish_carp_swim_64x32_4f_v06.json",
    "fish_catfish_fight": "fish_catfish_swim_96x64_4f_v01.json",
    "fish_bass_fight": "fish_bass_swim_96x64_4f_v01.json",
    "fish_tuna_fight": "fish_tuna_swim_128x64_4f_v01.json",
}


def godot_path(path: Path) -> str:
    return "res://" + str(path.relative_to(ROOT / "godot_fishing_aquarium")).replace("\\", "/")


def build_variant(asset_key: str, source_meta_name: str) -> dict:
    source_meta_path = FISH_DIR / source_meta_name
    meta = json.loads(source_meta_path.read_text(encoding="utf-8"))
    source_png = ROOT / "godot_fishing_aquarium" / str(meta["path"]).removeprefix("res://")
    image = Image.open(source_png).convert("RGBA")
    alpha = image.getchannel("A")
    silhouette = Image.new("RGBA", image.size, (21, 57, 72, 0))
    silhouette.putalpha(alpha.point(lambda value: int(value * 0.62)))
    detail = ImageEnhance.Contrast(image).enhance(0.45)
    detail = ImageEnhance.Brightness(detail).enhance(0.58)
    blended = Image.alpha_composite(silhouette, detail)
    # Keep only subdued colors so distant fish reads as underwater motion, not aquarium display.
    r, g, b, a = blended.split()
    tinted = Image.merge("RGBA", (r.point(lambda v: int(v * 0.58)), g.point(lambda v: int(v * 0.72)), b.point(lambda v: min(255, int(v * 0.95 + 18))), a))

    stem = source_meta_path.stem.replace("_swim_", "_fight_")
    output_png = FISH_DIR / f"{stem}.png"
    output_json = FISH_DIR / f"{stem}.json"
    tinted.save(output_png)
    variant_meta = dict(meta)
    variant_meta.update(
        {
            "asset_key": asset_key,
            "path": godot_path(output_png),
            "source_method": "local_postprocess_from_swim_sheet",
            "source_asset": meta.get("asset_key", source_meta_path.stem),
            "contexts": ["fight_visibility", "underwater_silhouette"],
            "notes": "Subdued fight-visible variant generated locally from accepted swim frames; used only in first-person fight visibility.",
        }
    )
    output_json.write_text(json.dumps(variant_meta, ensure_ascii=False, indent=2), encoding="utf-8")
    PROMPTS.mkdir(parents=True, exist_ok=True)
    (PROMPTS / f"{stem}.prompt.txt").write_text(
        "Local postprocess from accepted swim sheet: lower brightness, preserve alpha silhouette, blue-green underwater tint, "
        "for first-person fight visibility only.\n",
        encoding="utf-8",
    )
    return {"asset_key": asset_key, "metadata": output_json, "png": output_png}


def main() -> int:
    generated = [build_variant(asset_key, source) for asset_key, source in SOURCES.items()]
    manifest = json.loads(MANIFEST.read_text(encoding="utf-8"))
    for item in generated:
        manifest[item["asset_key"]] = godot_path(item["metadata"])
    MANIFEST.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    REPORTS.mkdir(parents=True, exist_ok=True)
    report = {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "variants": [
            {"asset_key": item["asset_key"], "metadata": str(item["metadata"]), "png": str(item["png"])}
            for item in generated
        ],
    }
    (REPORTS / "fight_visible_fish_variants.json").write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"fight_visible_variants={len(generated)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
