#!/usr/bin/env python
"""Build local 4x-area regional map scaffolds from the accepted overworld map."""

from __future__ import annotations

import json
from datetime import datetime
from pathlib import Path
from typing import Any


ROOT = Path(__file__).resolve().parents[1]
PLAN_PATH = ROOT / "art_sources" / "PRODUCTION_ASSET_PLAN.json"
SOURCE_MAP = ROOT / "godot_fishing_aquarium" / "assets" / "maps" / "fishery_overworld_tilemap_v26.json"
MAP_OUT = ROOT / "godot_fishing_aquarium" / "assets" / "maps"
PROMPT_OUT = ROOT / "art_sources" / "generated" / "prompts"
REPORT_PATH = ROOT / "reports" / "region_expansion_scaffold.json"


def read_json(path: Path) -> dict[str, Any]:
    return json.loads(path.read_text(encoding="utf-8"))


def tile_cells(cells: list[list[int]], width: int, height: int) -> list[list[int]]:
    return [[cells[y % height][x % width] for x in range(width * 2)] for y in range(height * 2)]


def offset_item(item: dict[str, Any], dx: int, dy: int) -> dict[str, Any]:
    clone = json.loads(json.dumps(item, ensure_ascii=False))
    if isinstance(clone.get("position"), list) and len(clone["position"]) >= 2:
        clone["position"][0] = int(clone["position"][0]) + dx
        clone["position"][1] = int(clone["position"][1]) + dy
    return clone


def repeated_items(items: list[dict[str, Any]], pixel_width: int, pixel_height: int) -> list[dict[str, Any]]:
    output: list[dict[str, Any]] = []
    for y_index in range(2):
        for x_index in range(2):
            for item in items:
                clone = offset_item(item, x_index * pixel_width, y_index * pixel_height)
                clone["region_repeat"] = [x_index, y_index]
                output.append(clone)
    return output


def region_prompt(region_key: str, region: dict[str, Any], out_map: Path) -> str:
    return "\n".join(
        [
            f"Region scaffold: {region_key} / {region.get('display_name', region_key)}",
            "Purpose: local 4x-area production planning map scaffold before final regional art pass.",
            "Source: accepted fishery_overworld_tilemap_v26.json, repeated 2x width and 2x height.",
            f"Output map: {out_map.as_posix()}",
            f"Themes: {', '.join(region.get('themes', []))}",
            f"Candidate species: {', '.join(region.get('candidate_species', []))}",
            f"Dominant patterns: {', '.join(region.get('dominant_patterns', []))}",
            "Next art pass should replace repeated terrain with region-specific tiles, props, fishing points, and first-person backgrounds.",
        ]
    )


def build_region_map(region_key: str, region: dict[str, Any], source: dict[str, Any]) -> dict[str, Any]:
    tile_size = int(source["tile_size"])
    source_width = int(source["width"])
    source_height = int(source["height"])
    pixel_width = source_width * tile_size
    pixel_height = source_height * tile_size

    result = json.loads(json.dumps(source, ensure_ascii=False))
    result["name"] = str(region.get("map_key", f"region_{region_key}_map_v01"))
    result["region_key"] = region_key
    result["display_name"] = str(region.get("display_name", region_key))
    result["width"] = source_width * 2
    result["height"] = source_height * 2
    result["source_map"] = "fishery_overworld_tilemap_v26.json"
    result["region_expansion"] = {
        "status": "local_scaffold",
        "area_multiplier": 4,
        "source_width": source_width,
        "source_height": source_height,
        "themes": region.get("themes", []),
        "candidate_species": region.get("candidate_species", []),
        "dominant_patterns": region.get("dominant_patterns", []),
        "depth_range_m": region.get("depth_range_m", []),
        "next_step": "replace repeated terrain with final region-specific tiles and runtime fishing points",
    }
    for layer in result.get("layers", []):
        cells = layer.get("cells")
        if isinstance(cells, list) and cells:
            layer["cells"] = tile_cells(cells, source_width, source_height)
    if isinstance(result.get("props"), dict):
        result["props"]["items"] = repeated_items(result["props"].get("items", []), pixel_width, pixel_height)
    if isinstance(result.get("water_overlays"), dict):
        result["water_overlays"]["items"] = repeated_items(result["water_overlays"].get("items", []), pixel_width, pixel_height)
    result["polish_notes"] = [
        f"{region_key} scaffold is intentionally repeated from v26 for local planning only.",
        "Do not promote to runtime before replacing repeated terrain silhouettes.",
        "Use this file to validate 4x map dimensions, metadata, and downstream asset-card coverage.",
    ]
    return result


def main() -> int:
    plan = read_json(PLAN_PATH)
    source = read_json(SOURCE_MAP)
    regions = plan.get("future_region_expansion", {}).get("regions", {})
    MAP_OUT.mkdir(parents=True, exist_ok=True)
    PROMPT_OUT.mkdir(parents=True, exist_ok=True)
    REPORT_PATH.parent.mkdir(parents=True, exist_ok=True)

    outputs: list[dict[str, Any]] = []
    for region_key, region in regions.items():
        out_map = MAP_OUT / f"region_{region_key}_map_v01.json"
        out_prompt = PROMPT_OUT / f"region_{region_key}_map_v01.prompt.txt"
        region_map = build_region_map(region_key, region, source)
        out_map.write_text(json.dumps(region_map, ensure_ascii=False, indent=2), encoding="utf-8")
        out_prompt.write_text(region_prompt(region_key, region, out_map.relative_to(ROOT)), encoding="utf-8")
        outputs.append(
            {
                "region_key": region_key,
                "map": str(out_map),
                "prompt": str(out_prompt),
                "width": region_map["width"],
                "height": region_map["height"],
                "area_multiplier": region_map["region_expansion"]["area_multiplier"],
            }
        )

    report = {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "source_map": str(SOURCE_MAP),
        "outputs": outputs,
    }
    REPORT_PATH.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"region_expansion_scaffold_json={REPORT_PATH}")
    print(f"region_scaffold_count={len(outputs)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
