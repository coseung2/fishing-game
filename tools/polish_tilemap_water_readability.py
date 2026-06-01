#!/usr/bin/env python
"""Create a calmer fishery overworld map that avoids checker-like water variation."""

from __future__ import annotations

import argparse
import json
from copy import deepcopy
from datetime import datetime
from pathlib import Path

from polish_tilemap_repetition import analyze_map, enforce_run_limit, has_neighbor


ROOT = Path(__file__).resolve().parents[1]
MAP_DIR = ROOT / "godot_fishing_aquarium" / "assets" / "maps"
REPORT_DIR = ROOT / "reports"
DEFAULT_INPUT = MAP_DIR / "fishery_overworld_tilemap_v11.json"
DEFAULT_OUTPUT = MAP_DIR / "fishery_overworld_tilemap_v13.json"


def water_transition_ratio(cells: list[list[int]], water_tiles: set[int]) -> float:
    checked = 0
    transitions = 0
    for y, row in enumerate(cells):
        for x, tile in enumerate(row):
            if tile not in water_tiles:
                continue
            for dx, dy in [(1, 0), (0, 1)]:
                nx = x + dx
                ny = y + dy
                if 0 <= ny < len(cells) and 0 <= nx < len(cells[ny]) and cells[ny][nx] in water_tiles:
                    checked += 1
                    if cells[ny][nx] != tile:
                        transitions += 1
    return 0.0 if checked == 0 else transitions / checked


def polish_water_readability(data: dict) -> dict:
    polished = deepcopy(data)
    tile_index = polished["tile_index"]
    layers = {layer["name"]: layer["cells"] for layer in polished["layers"]}
    ground = layers["ground"]
    details = layers["detail_tiles"]

    shallow = {tile_index["water_a"], tile_index["water_b"]}
    deep = {tile_index["deep_water_a"], tile_index["deep_water_b"]}
    water_tiles = shallow | deep
    shore_tiles = {tile_index["shore_top"], tile_index["shore_left"], tile_index["sand"]}
    grass_variants = [tile_index["grass_a"], tile_index["grass_b"], tile_index["dark_grass"]]

    changed_ground = 0
    for y, row in enumerate(ground):
        for x, tile in enumerate(row):
            if tile in shallow:
                replacement = tile_index["water_b"] if ((x // 11 + y // 7) % 9 == 0 and x % 3 != 0) else tile_index["water_a"]
                if row[x] != replacement:
                    row[x] = replacement
                    changed_ground += 1
            elif tile in deep:
                replacement = tile_index["deep_water_b"] if ((x // 14 + y // 6) % 11 == 0 and y % 2 == 0) else tile_index["deep_water_a"]
                if row[x] != replacement:
                    row[x] = replacement
                    changed_ground += 1
    changed_ground += enforce_run_limit(ground, grass_variants, 16)

    added_detail = 0
    for y, row in enumerate(ground):
        for x, tile in enumerate(row):
            if details[y][x] >= 0:
                continue
            if tile in water_tiles and (x * 19 + y * 7) % 31 == 0:
                details[y][x] = tile_index["water_foam"]
                added_detail += 1
            elif tile in shore_tiles and has_neighbor(ground, x, y, water_tiles) and (x * 11 + y * 5) % 4 == 0:
                details[y][x] = tile_index["reed_edge"]
                added_detail += 1

    props = polished.get("props", {})
    items = props.get("items", [])
    extra_props = [
        {"kind": "water_lily", "position": [1584, 158], "scale": 0.56, "y_sort": 158, "label": "deep water lily cluster"},
        {"kind": "water_lily", "position": [1888, 286], "scale": 0.52, "y_sort": 286, "label": "lake surface lily"},
        {"kind": "water_lily", "position": [1784, 508], "scale": 0.48, "y_sort": 508, "label": "harbor surface lily"},
        {"kind": "reed_cluster", "position": [1378, 348], "scale": 0.62, "y_sort": 348, "label": "shore reed depth break"},
        {"kind": "reed_cluster", "position": [2048, 430], "scale": 0.58, "y_sort": 430, "label": "far shore reeds"},
        {"kind": "boulder", "position": [696, 708], "scale": 0.58, "y_sort": 708, "label": "path edge rock"},
    ]
    existing_labels = {item.get("label", "") for item in items if isinstance(item, dict)}
    added_props = 0
    for prop in extra_props:
        if prop["label"] not in existing_labels:
            items.append(prop)
            added_props += 1
    props["items"] = items
    polished["props"] = props

    water_ratio = water_transition_ratio(ground, water_tiles)
    polished["name"] = "fishery_overworld_v13"
    polished["source_map"] = "fishery_overworld_tilemap_v11.json"
    polished["rejected_previous_map"] = "fishery_overworld_tilemap_v12.json"
    polished["polish_notes"] = [
        "v13 rejects the checker-like water feel found in v12 visual review.",
        "Water uses larger calm patches; surface variety comes mainly from detail tiles and separate props.",
        "Grass repetition is still broken with coarse patches, but water avoids high-frequency tile alternation.",
    ]
    polished["map_quality"] = {
        "pass": "tile_water_readability_v13",
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "source": "fishery_overworld_tilemap_v11.json",
        "targets": {
            "water_transition_ratio_max": 0.24,
            "grass_max_horizontal_run": 16,
            "detail_tiles_min": 120,
            "props_min": 30,
        },
        "changes": {
            "ground_cells_repatterned": changed_ground,
            "detail_tiles_added": added_detail,
            "props_added": added_props,
            "water_transition_ratio": round(water_ratio, 4),
        },
    }
    return polished


def write_report(before: dict, after: dict, before_ratio: float, after_ratio: float, output_path: Path) -> tuple[Path, Path]:
    REPORT_DIR.mkdir(parents=True, exist_ok=True)
    report = {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "input": str(DEFAULT_INPUT),
        "output": str(output_path),
        "before": before,
        "after": after,
        "before_water_transition_ratio": before_ratio,
        "after_water_transition_ratio": after_ratio,
    }
    json_path = REPORT_DIR / "tilemap_water_readability_v13.json"
    md_path = REPORT_DIR / "tilemap_water_readability_v13.md"
    json_path.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    lines = [
        "# Tilemap Water Readability v13",
        "",
        f"- Generated: {report['generated_at']}",
        f"- Output: `{output_path}`",
        "",
        "| Metric | Before | After |",
        "|---|---:|---:|",
        f"| Water transition ratio | {before_ratio:.3f} | {after_ratio:.3f} |",
        f"| Water max horizontal run | {before['water_run']['max_run']} | {after['water_run']['max_run']} |",
        f"| Grass max horizontal run | {before['grass_run']['max_run']} | {after['grass_run']['max_run']} |",
        f"| Detail tile count | {before['detail_count']} | {after['detail_count']} |",
        f"| Prop count | {before['prop_count']} | {after['prop_count']} |",
        "",
        "v13은 v12의 체커처럼 보이는 물 타일 전환을 거부하고, 물은 큰 면으로 안정시키며 변화는 foam/detail/prop 레이어에 맡긴다.",
    ]
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return json_path, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Polish fishery overworld water readability.")
    parser.add_argument("--input", default=str(DEFAULT_INPUT))
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT))
    parser.add_argument("--apply", action="store_true")
    args = parser.parse_args()

    input_path = Path(args.input)
    output_path = Path(args.output)
    data = json.loads(input_path.read_text(encoding="utf-8"))
    tile_index = data["tile_index"]
    water_tiles = {
        tile_index["water_a"],
        tile_index["water_b"],
        tile_index["deep_water_a"],
        tile_index["deep_water_b"],
    }
    before = analyze_map(data)
    before_ratio = water_transition_ratio(data["layers"][0]["cells"], water_tiles)
    polished = polish_water_readability(data)
    after = analyze_map(polished)
    after_ratio = water_transition_ratio(polished["layers"][0]["cells"], water_tiles)
    json_path, md_path = write_report(before, after, before_ratio, after_ratio, output_path)
    if args.apply:
        output_path.write_text(json.dumps(polished, ensure_ascii=False, indent=2), encoding="utf-8")
        print(f"tilemap_output={output_path}")
    else:
        print("dry_run=true")
    print(f"tilemap_water_report_json={json_path}")
    print(f"tilemap_water_report_md={md_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
