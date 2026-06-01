#!/usr/bin/env python
"""Build local regional fish catalog scaffolds for the 4x expansion maps."""

from __future__ import annotations

import json
from datetime import datetime
from pathlib import Path
from typing import Any


ROOT = Path(__file__).resolve().parents[1]
PLAN_PATH = ROOT / "art_sources" / "PRODUCTION_ASSET_PLAN.json"
OUT_DIR = ROOT / "godot_fishing_aquarium" / "assets" / "data" / "regions"
PROMPT_OUT = ROOT / "art_sources" / "generated" / "prompts"
REPORT_PATH = ROOT / "reports" / "region_fish_catalog_scaffold.json"


SPECIES_PRESETS: dict[str, dict[str, Any]] = {
    "piranha": {"name": "피라냐", "rarity": "uncommon", "value": 38, "appeal": 6, "color": "#c84f3f", "speed": 1.35, "difficulty": 46, "pattern": "erratic", "body_group": "minnow_like"},
    "arowana": {"name": "아로와나", "rarity": "rare", "value": 76, "appeal": 12, "color": "#d9b35f", "speed": 1.05, "difficulty": 62, "pattern": "surface_hookset", "body_group": "carp_like"},
    "tropical_catfish": {"name": "열대 메기", "rarity": "rare", "value": 68, "appeal": 11, "color": "#4b6c4f", "speed": 0.62, "difficulty": 58, "pattern": "dive", "body_group": "catfish_like"},
    "barracuda": {"name": "바라쿠다", "rarity": "rare", "value": 88, "appeal": 14, "color": "#8fb6bd", "speed": 1.55, "difficulty": 74, "pattern": "dash", "body_group": "minnow_like"},
    "reef_rarefish": {"name": "산호 희귀어", "rarity": "legend", "value": 160, "appeal": 26, "color": "#f06da8", "speed": 1.10, "difficulty": 86, "pattern": "erratic", "body_group": "carp_like"},
    "minnow": {"name": "중위도 송사리", "rarity": "common", "value": 8, "appeal": 1, "color": "#d7c76c", "speed": 0.92, "difficulty": 18, "pattern": "steady", "body_group": "minnow_like"},
    "carp": {"name": "중위도 잉어", "rarity": "common", "value": 16, "appeal": 3, "color": "#b88c54", "speed": 0.70, "difficulty": 26, "pattern": "steady", "body_group": "carp_like"},
    "catfish": {"name": "중위도 메기", "rarity": "uncommon", "value": 52, "appeal": 8, "color": "#5b5547", "speed": 0.58, "difficulty": 54, "pattern": "dive", "body_group": "catfish_like"},
    "bass": {"name": "중위도 농어", "rarity": "rare", "value": 78, "appeal": 13, "color": "#4f8070", "speed": 1.18, "difficulty": 68, "pattern": "dash", "body_group": "carp_like"},
    "trout_or_salmon": {"name": "송어/연어", "rarity": "rare", "value": 92, "appeal": 15, "color": "#d87261", "speed": 1.28, "difficulty": 72, "pattern": "pattern_shift", "body_group": "minnow_like"},
    "smelt": {"name": "빙어", "rarity": "common", "value": 10, "appeal": 2, "color": "#dce9ed", "speed": 0.95, "difficulty": 22, "pattern": "small_bite", "body_group": "minnow_like"},
    "cold_trout": {"name": "한랭 송어", "rarity": "uncommon", "value": 45, "appeal": 7, "color": "#8eb3c4", "speed": 1.12, "difficulty": 50, "pattern": "stamina", "body_group": "minnow_like"},
    "cod": {"name": "대구", "rarity": "rare", "value": 84, "appeal": 12, "color": "#b8b3a4", "speed": 0.78, "difficulty": 66, "pattern": "dive", "body_group": "catfish_like"},
    "halibut": {"name": "넙치", "rarity": "rare", "value": 96, "appeal": 14, "color": "#8f8b7b", "speed": 0.62, "difficulty": 74, "pattern": "slack_bait", "body_group": "catfish_like"},
    "polar_rare_largefish": {"name": "극지 대물어", "rarity": "legend", "value": 180, "appeal": 28, "color": "#d6f3ff", "speed": 1.00, "difficulty": 92, "pattern": "long_fight", "body_group": "carp_like"},
}


BAITS_BY_PATTERN = {
    "steady": ["worm", "shrimp"],
    "dash": ["lure", "minnow"],
    "dive": ["minnow", "shrimp"],
    "erratic": ["shrimp", "lure"],
    "surface_hookset": ["lure", "worm"],
    "pattern_shift": ["lure", "minnow"],
    "small_bite": ["worm"],
    "stamina": ["lure", "worm"],
    "slack_bait": ["minnow", "shrimp"],
    "long_fight": ["minnow", "lure"],
}


def read_json(path: Path) -> dict[str, Any]:
    return json.loads(path.read_text(encoding="utf-8"))


def depth_band(depth_range: list[Any], index: int, total: int) -> tuple[float, float]:
    low = float(depth_range[0])
    high = float(depth_range[1])
    span = high - low
    band = span / max(1, total)
    start = low + band * index * 0.82
    end = min(high, start + band * 1.55)
    return round(start, 2), round(max(start + 0.4, end), 2)


def genes_for(species_key: str, preset: dict[str, Any]) -> dict[str, str]:
    pattern = str(preset["pattern"])
    return {
        "body_color": str(preset["color"]),
        "pattern": "spots" if pattern in {"erratic", "small_bite"} else ("stripes" if pattern in {"dash", "stamina"} else "gradient"),
        "tail_type": "fork" if pattern in {"dash", "long_fight"} else ("fan" if pattern in {"surface_hookset", "pattern_shift"} else "round"),
        "fin_type": "long" if pattern in {"dive", "slack_bait"} else ("veil" if "rare" in species_key else "short"),
        "shine": "rainbow" if str(preset["rarity"]) == "legend" else ("silver" if str(preset["rarity"]) == "rare" else "none"),
    }


def build_species(region_key: str, region: dict[str, Any]) -> list[dict[str, Any]]:
    species_keys = list(region.get("candidate_species", []))
    output: list[dict[str, Any]] = []
    for index, species_key in enumerate(species_keys):
        preset = dict(SPECIES_PRESETS.get(species_key, {}))
        if not preset:
            continue
        depth_min, depth_max = depth_band(region.get("depth_range_m", [0.5, 8.0]), index, len(species_keys))
        pattern = str(preset["pattern"])
        output.append(
            {
                "species_id": f"{region_key}_{species_key}",
                "name": preset["name"],
                "region_key": region_key,
                "habitats": list(region.get("themes", [])),
                "baits": BAITS_BY_PATTERN.get(pattern, ["worm"]),
                "rarity": preset["rarity"],
                "value": preset["value"],
                "appeal": preset["appeal"],
                "color": preset["color"],
                "speed": preset["speed"],
                "difficulty": preset["difficulty"],
                "pattern": pattern,
                "depth_min": depth_min,
                "depth_max": depth_max,
                "body_group": preset["body_group"],
                "genes": genes_for(species_key, preset),
                "asset_key": f"fish_{region_key}_{species_key}_swim",
                "turn_asset_key": f"fish_{region_key}_{species_key}_turn",
                "fight_asset_key": f"fish_{region_key}_{species_key}_fight",
                "asset_status": "planned_local_or_comfy_generation",
            }
        )
    return output


def prompt_text(region_key: str, region: dict[str, Any], catalog_path: Path) -> str:
    return "\n".join(
        [
            f"Regional fish catalog scaffold: {region_key} / {region.get('display_name', region_key)}",
            f"Catalog output: {catalog_path.as_posix()}",
            "Use current fish_catalog-compatible fields plus FishIndividual genes for breeding/modular previews.",
            f"Species: {', '.join(region.get('candidate_species', []))}",
            f"Depth range: {region.get('depth_range_m', [])}",
            "Next asset pass: generate swim, turn, fight-visible sheets for each regional species and register them in ASSET_MANIFEST.",
        ]
    )


def main() -> int:
    plan = read_json(PLAN_PATH)
    regions = plan.get("future_region_expansion", {}).get("regions", {})
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    PROMPT_OUT.mkdir(parents=True, exist_ok=True)
    REPORT_PATH.parent.mkdir(parents=True, exist_ok=True)

    outputs: list[dict[str, Any]] = []
    for region_key, region in regions.items():
        catalog = {
            "schema_version": 1,
            "region_key": region_key,
            "display_name": region.get("display_name", region_key),
            "status": "local_species_scaffold",
            "species": build_species(region_key, region),
        }
        out_path = OUT_DIR / f"{region_key}_fish_catalog_v01.json"
        prompt_path = PROMPT_OUT / f"region_{region_key}_fish_catalog_v01.prompt.txt"
        out_path.write_text(json.dumps(catalog, ensure_ascii=False, indent=2), encoding="utf-8")
        prompt_path.write_text(prompt_text(region_key, region, out_path.relative_to(ROOT)), encoding="utf-8")
        outputs.append(
            {
                "region_key": region_key,
                "catalog": str(out_path),
                "prompt": str(prompt_path),
                "species_count": len(catalog["species"]),
            }
        )

    report = {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "outputs": outputs,
    }
    REPORT_PATH.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"region_fish_catalog_scaffold_json={REPORT_PATH}")
    print(f"region_fish_catalog_count={len(outputs)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
