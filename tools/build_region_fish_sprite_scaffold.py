#!/usr/bin/env python
"""Generate local regional fish swim/fight sprite scaffolds from accepted sheets."""

from __future__ import annotations

import json
from datetime import datetime
from pathlib import Path
from typing import Any

from PIL import Image, ImageColor, ImageEnhance


ROOT = Path(__file__).resolve().parents[1]
FISH_DIR = ROOT / "godot_fishing_aquarium" / "assets" / "sprites" / "fish"
REGION_DIR = ROOT / "godot_fishing_aquarium" / "assets" / "data" / "regions"
MANIFEST = ROOT / "godot_fishing_aquarium" / "assets" / "sprites" / "ASSET_MANIFEST.json"
PROMPT_OUT = ROOT / "art_sources" / "generated" / "prompts"
REPORT_PATH = ROOT / "reports" / "region_fish_sprite_scaffold.json"


SOURCE_BY_BODY_GROUP = {
    "minnow_like": "fish_minnow_swim_96x64_4f_v01.json",
    "carp_like": "fish_carp_swim_64x32_4f_v06.json",
    "catfish_like": "fish_catfish_swim_96x64_4f_v01.json",
}

TURN_SOURCE_BY_BODY_GROUP = {
    "minnow_like": "fish_minnow_turn_128x96_8f_v01.json",
    "carp_like": "fish_carp_turn_128x96_8f_v02.json",
    "catfish_like": "fish_catfish_turn_128x96_8f_v01.json",
}


def read_json(path: Path) -> dict[str, Any]:
    return json.loads(path.read_text(encoding="utf-8"))


def write_json(path: Path, data: dict[str, Any]) -> None:
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def res_to_path(res_path: str) -> Path:
    return ROOT / "godot_fishing_aquarium" / res_path.removeprefix("res://")


def tinted_sheet(source_png: Path, color_hex: str, fight: bool = False) -> Image.Image:
    image = Image.open(source_png).convert("RGBA")
    target = ImageColor.getrgb(color_hex)
    pixels = image.load()
    for y in range(image.height):
        for x in range(image.width):
            r, g, b, a = pixels[x, y]
            if a == 0:
                continue
            luminance = (r * 0.299 + g * 0.587 + b * 0.114) / 255.0
            blend = 0.56 if not fight else 0.42
            nr = int(r * (1.0 - blend) + target[0] * blend * (0.62 + luminance * 0.44))
            ng = int(g * (1.0 - blend) + target[1] * blend * (0.62 + luminance * 0.44))
            nb = int(b * (1.0 - blend) + target[2] * blend * (0.62 + luminance * 0.44))
            if fight:
                nr = int(nr * 0.45 + 10)
                ng = int(ng * 0.62 + 34)
                nb = int(nb * 0.74 + 48)
                a = int(a * 0.76)
            pixels[x, y] = (max(0, min(255, nr)), max(0, min(255, ng)), max(0, min(255, nb)), a)
    if fight:
        image = ImageEnhance.Contrast(image).enhance(0.84)
    return image


def metadata(asset_key: str, png_name: str, source_meta: dict[str, Any], source_png: Path, contexts: list[str], method: str, species_id: str, notes: str | None = None) -> dict[str, Any]:
    return {
        "asset_key": asset_key,
        "category": "icon_sheet",
        "source": str(source_png),
        "path": f"res://assets/sprites/fish/{png_name}",
        "cell_width": int(source_meta["cell_width"]),
        "cell_height": int(source_meta["cell_height"]),
        "frames": int(source_meta["frames"]),
        "columns": int(source_meta["columns"]),
        "rows": int(source_meta["rows"]),
        "fps": int(source_meta.get("fps", 6)),
        "contexts": contexts,
        "source_method": method,
        "warnings": [],
        "source_asset": source_meta.get("asset_key", ""),
        "species_id": species_id,
        "notes": notes or "Local regional scaffold generated from accepted body-group sheet for production runtime coverage.",
    }


def prompt_text(fish: dict[str, Any], source_meta: dict[str, Any], fight: bool) -> str:
    mode = "fight-visible underwater variant" if fight else "regional swim scaffold"
    return "\n".join(
        [
            f"Asset: {fish['asset_key'] if not fight else fish['fight_asset_key']}",
            f"Species: {fish['species_id']} / {fish['name']}",
            f"Mode: {mode}",
            f"Source body-group sheet: {source_meta.get('asset_key', '')}",
            f"Body group: {fish.get('body_group', '')}",
            f"Genes: {json.dumps(fish.get('genes', {}), ensure_ascii=False)}",
            "Purpose: local scaffold for A13 regional fish runtime coverage before final hand-authored/Comfy sprite pass.",
        ]
    )


def main() -> int:
    PROMPT_OUT.mkdir(parents=True, exist_ok=True)
    REPORT_PATH.parent.mkdir(parents=True, exist_ok=True)
    manifest = read_json(MANIFEST)
    outputs: list[dict[str, Any]] = []

    for catalog_path in sorted(REGION_DIR.glob("*_fish_catalog_v01.json")):
        catalog = read_json(catalog_path)
        changed = False
        for fish in catalog.get("species", []):
            body_group = str(fish.get("body_group", ""))
            source_meta_path = FISH_DIR / SOURCE_BY_BODY_GROUP.get(body_group, SOURCE_BY_BODY_GROUP["minnow_like"])
            turn_meta_path = FISH_DIR / TURN_SOURCE_BY_BODY_GROUP.get(body_group, TURN_SOURCE_BY_BODY_GROUP["minnow_like"])
            source_meta = read_json(source_meta_path)
            turn_meta = read_json(turn_meta_path)
            source_png = res_to_path(str(source_meta["path"]))
            turn_source_png = res_to_path(str(turn_meta["path"]))
            color_hex = str(fish.get("genes", {}).get("body_color", fish.get("color", "#cccccc")))
            swim_key = str(fish["asset_key"])
            turn_key = str(fish["turn_asset_key"])
            fight_key = str(fish["fight_asset_key"])
            stem_base = f"{swim_key}_{source_meta['cell_width']}x{source_meta['cell_height']}_{source_meta['frames']}f_v01"
            turn_stem = f"{turn_key}_{turn_meta['cell_width']}x{turn_meta['cell_height']}_{turn_meta['frames']}f_v01"
            fight_stem = f"{fight_key}_{source_meta['cell_width']}x{source_meta['cell_height']}_{source_meta['frames']}f_v01"
            swim_png = FISH_DIR / f"{stem_base}.png"
            turn_png = FISH_DIR / f"{turn_stem}.png"
            fight_png = FISH_DIR / f"{fight_stem}.png"
            swim_json = FISH_DIR / f"{stem_base}.json"
            turn_json = FISH_DIR / f"{turn_stem}.json"
            fight_json = FISH_DIR / f"{fight_stem}.json"

            tinted_sheet(source_png, color_hex, False).save(swim_png)
            tinted_sheet(turn_source_png, color_hex, False).save(turn_png)
            tinted_sheet(source_png, color_hex, True).save(fight_png)
            write_json(swim_json, metadata(swim_key, swim_png.name, source_meta, source_png, ["region_expansion", "aquarium", "collection", "result"], "local_tint_from_body_group_swim_sheet", str(fish["species_id"])))
            write_json(turn_json, metadata(turn_key, turn_png.name, turn_meta, turn_source_png, ["region_expansion", "aquarium_turn", "collection_turn"], "local_tint_from_body_group_turn_sheet", str(fish["species_id"])))
            write_json(fight_json, metadata(fight_key, fight_png.name, source_meta, source_png, ["region_expansion", "fight_visibility", "underwater_silhouette"], "local_tint_from_body_group_swim_sheet", str(fish["species_id"])))
            manifest[swim_key] = f"res://assets/sprites/fish/{swim_json.name}"
            manifest[turn_key] = f"res://assets/sprites/fish/{turn_json.name}"
            manifest[fight_key] = f"res://assets/sprites/fish/{fight_json.name}"

            (PROMPT_OUT / f"{stem_base}.prompt.txt").write_text(prompt_text(fish, source_meta, False), encoding="utf-8")
            (PROMPT_OUT / f"{turn_stem}.prompt.txt").write_text(prompt_text({**fish, "asset_key": turn_key}, turn_meta, False), encoding="utf-8")
            (PROMPT_OUT / f"{fight_stem}.prompt.txt").write_text(prompt_text(fish, source_meta, True), encoding="utf-8")
            fish["asset_status"] = "local_runtime_sprite_set_generated"
            changed = True
            outputs.append({"species_id": fish["species_id"], "swim_key": swim_key, "turn_key": turn_key, "fight_key": fight_key, "swim": str(swim_json), "turn": str(turn_json), "fight": str(fight_json)})
        if changed:
            write_json(catalog_path, catalog)

    write_json(MANIFEST, manifest)
    write_json(REPORT_PATH, {"generated_at": datetime.now().isoformat(timespec="seconds"), "outputs": outputs})
    print(f"region_fish_sprite_scaffold_json={REPORT_PATH}")
    print(f"region_fish_sprite_assets={len(outputs) * 3}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
