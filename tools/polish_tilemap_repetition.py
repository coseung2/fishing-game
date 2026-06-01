#!/usr/bin/env python
"""Create a less repetitive fishery overworld map from the accepted raster tileset."""

from __future__ import annotations

import argparse
import json
from collections import Counter
from copy import deepcopy
from datetime import datetime
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
MAP_DIR = ROOT / "godot_fishing_aquarium" / "assets" / "maps"
REPORT_DIR = ROOT / "reports"
DEFAULT_INPUT = MAP_DIR / "fishery_overworld_tilemap_v11.json"
DEFAULT_OUTPUT = MAP_DIR / "fishery_overworld_tilemap_v12.json"


def contiguous_run_stats(cells: list[list[int]], watched: set[int] | None = None) -> dict:
    max_run = 0
    max_tile = -1
    run_count = 0
    long_runs = 0
    for row in cells:
        previous = None
        length = 0
        for tile in row + [None]:
            if tile == previous:
                length += 1
                continue
            if previous is not None and previous >= 0 and (watched is None or previous in watched):
                run_count += 1
                if length > max_run:
                    max_run = length
                    max_tile = previous
                if length >= 16:
                    long_runs += 1
            previous = tile
            length = 1
    return {"max_run": max_run, "max_tile": max_tile, "run_count": run_count, "long_runs_16_plus": long_runs}


def analyze_map(data: dict) -> dict:
    tile_index = data["tile_index"]
    reverse = {value: key for key, value in tile_index.items()}
    layers = {layer["name"]: layer["cells"] for layer in data["layers"]}
    ground = layers["ground"]
    details = layers["detail_tiles"]
    water_tiles = {
        tile_index["water_a"],
        tile_index["water_b"],
        tile_index["deep_water_a"],
        tile_index["deep_water_b"],
    }
    grass_tiles = {
        tile_index["grass_a"],
        tile_index["grass_b"],
        tile_index["grass_flower"],
        tile_index["dark_grass"],
    }
    ground_counts = Counter(tile for row in ground for tile in row if tile >= 0)
    detail_counts = Counter(tile for row in details for tile in row if tile >= 0)
    water_stats = contiguous_run_stats(ground, water_tiles)
    grass_stats = contiguous_run_stats(ground, grass_tiles)
    all_stats = contiguous_run_stats(ground)
    return {
        "name": data.get("name", ""),
        "width": data.get("width", 0),
        "height": data.get("height", 0),
        "tileset": data.get("tileset", ""),
        "ground_counts": {reverse.get(tile, str(tile)): count for tile, count in ground_counts.items()},
        "detail_counts": {reverse.get(tile, str(tile)): count for tile, count in detail_counts.items()},
        "water_run": {**water_stats, "max_tile_name": reverse.get(water_stats["max_tile"], "")},
        "grass_run": {**grass_stats, "max_tile_name": reverse.get(grass_stats["max_tile"], "")},
        "all_run": {**all_stats, "max_tile_name": reverse.get(all_stats["max_tile"], "")},
        "detail_count": sum(detail_counts.values()),
        "prop_count": len(data.get("props", {}).get("items", [])),
    }


def patch_long_runs(row: list[int], variants: list[int], target: int, y: int) -> int:
    changed = 0
    variant_set = set(variants)
    x = 0
    while x < len(row):
        tile = row[x]
        start = x
        while x < len(row) and row[x] == tile:
            x += 1
        end = x
        run_len = end - start
        if tile not in variant_set or run_len <= target:
            continue
        cursor = start + max(4, target // 2)
        segment_index = 0
        while cursor < end:
            segment = 4 + ((cursor + y + segment_index * 3) % 4)
            replacement = variants[(variants.index(tile) + 1 + segment_index) % len(variants)]
            for px in range(cursor, min(end, cursor + segment)):
                row[px] = replacement
                changed += 1
            cursor += segment + 5 + ((cursor + y) % 3)
            segment_index += 1
    return changed


def enforce_run_limit(cells: list[list[int]], variants: list[int], target: int) -> int:
    changed = 0
    variant_set = set(variants)
    changed_this_pass = True
    while changed_this_pass:
        changed_this_pass = False
        for y, row in enumerate(cells):
            x = 0
            while x < len(row):
                tile = row[x]
                start = x
                while x < len(row) and row[x] == tile:
                    x += 1
                end = x
                run_len = end - start
                if tile not in variant_set or run_len <= target:
                    continue
                replacement_index = (variants.index(tile) + 1 + y + start) % len(variants)
                replacement = variants[replacement_index]
                if replacement == tile:
                    replacement = variants[(replacement_index + 1) % len(variants)]
                patch_start = start + target - 2
                patch_end = min(end, patch_start + 3)
                for px in range(patch_start, patch_end):
                    row[px] = replacement
                    changed += 1
                    changed_this_pass = True
    return changed


def has_neighbor(cells: list[list[int]], x: int, y: int, candidates: set[int]) -> bool:
    for dx, dy in [(-1, 0), (1, 0), (0, -1), (0, 1)]:
        nx = x + dx
        ny = y + dy
        if 0 <= ny < len(cells) and 0 <= nx < len(cells[ny]) and cells[ny][nx] in candidates:
            return True
    return False


def polish_map(data: dict) -> tuple[dict, dict]:
    polished = deepcopy(data)
    tile_index = polished["tile_index"]
    layers = {layer["name"]: layer["cells"] for layer in polished["layers"]}
    ground = layers["ground"]
    details = layers["detail_tiles"]
    water_variants = [tile_index["water_a"], tile_index["water_b"]]
    deep_variants = [tile_index["deep_water_a"], tile_index["deep_water_b"]]
    grass_variants = [tile_index["grass_a"], tile_index["grass_b"], tile_index["dark_grass"]]
    water_tiles = set(water_variants + deep_variants)
    shore_tiles = {tile_index["shore_top"], tile_index["shore_left"], tile_index["sand"]}

    changed_ground = 0
    for y, row in enumerate(ground):
        changed_ground += patch_long_runs(row, deep_variants, 14, y)
        changed_ground += patch_long_runs(row, water_variants, 12, y)
        changed_ground += patch_long_runs(row, grass_variants, 12, y)
    changed_ground += enforce_run_limit(ground, deep_variants, 18)
    changed_ground += enforce_run_limit(ground, water_variants, 18)
    changed_ground += enforce_run_limit(ground, grass_variants, 16)

    added_detail = 0
    for y, row in enumerate(ground):
        for x, tile in enumerate(row):
            if details[y][x] >= 0:
                continue
            if tile in water_tiles and (x * 17 + y * 11) % 23 == 0:
                details[y][x] = tile_index["water_foam"]
                added_detail += 1
            elif tile in shore_tiles and has_neighbor(ground, x, y, water_tiles) and (x * 13 + y * 7) % 5 == 0:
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
        if prop["label"] in existing_labels:
            continue
        items.append(prop)
        added_props += 1
    props["items"] = items
    polished["props"] = props

    polished["name"] = "fishery_overworld_v12"
    polished["source_map"] = "fishery_overworld_tilemap_v11.json"
    polished["rejected_previous_map"] = "fishery_overworld_tilemap_v10.json"
    polished["polish_notes"] = [
        "v12 keeps the accepted generated v05 raster tileset and changes only map data.",
        "Long water, deep-water, and grass runs are broken into coarse organic patches instead of one-cell checker variation.",
        "Additional detail tiles and small props are placed as separate runtime layers, not baked into the background.",
    ]
    polished["map_quality"] = {
        "pass": "tile_repetition_polish_v12",
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "source": "fishery_overworld_tilemap_v11.json",
        "targets": {
            "water_max_horizontal_run": 18,
            "grass_max_horizontal_run": 16,
            "detail_tiles_min": 110,
            "props_min": 30,
        },
        "changes": {
            "ground_cells_repatterned": changed_ground,
            "detail_tiles_added": added_detail,
            "props_added": added_props,
        },
    }
    return polished, polished["map_quality"]["changes"]


def write_report(before: dict, after: dict, output_base: Path) -> tuple[Path, Path]:
    REPORT_DIR.mkdir(parents=True, exist_ok=True)
    report = {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "input": str(DEFAULT_INPUT),
        "output": str(output_base),
        "before": before,
        "after": after,
    }
    json_path = REPORT_DIR / "tilemap_repetition_v12.json"
    md_path = REPORT_DIR / "tilemap_repetition_v12.md"
    json_path.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    lines = [
        "# Tilemap Repetition Polish v12",
        "",
        f"- Generated: {report['generated_at']}",
        f"- Output: `{output_base}`",
        "",
        "| Metric | Before | After |",
        "|---|---:|---:|",
        f"| Water max horizontal run | {before['water_run']['max_run']} | {after['water_run']['max_run']} |",
        f"| Grass max horizontal run | {before['grass_run']['max_run']} | {after['grass_run']['max_run']} |",
        f"| Detail tile count | {before['detail_count']} | {after['detail_count']} |",
        f"| Prop count | {before['prop_count']} | {after['prop_count']} |",
        "",
        "v12는 새 이미지를 절차적으로 그리지 않고, 승인된 generated v05 tileset과 prop atlas를 유지한 채 JSON 배치만 더 자연스럽게 조정한다.",
    ]
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return json_path, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Polish fishery overworld tile repetition.")
    parser.add_argument("--input", default=str(DEFAULT_INPUT))
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT))
    parser.add_argument("--apply", action="store_true")
    args = parser.parse_args()

    input_path = Path(args.input)
    output_path = Path(args.output)
    data = json.loads(input_path.read_text(encoding="utf-8"))
    before = analyze_map(data)
    polished, _changes = polish_map(data)
    after = analyze_map(polished)
    json_path, md_path = write_report(before, after, output_path)
    if args.apply:
        output_path.write_text(json.dumps(polished, ensure_ascii=False, indent=2), encoding="utf-8")
        print(f"tilemap_output={output_path}")
    else:
        print("dry_run=true")
    print(f"tilemap_repetition_report_json={json_path}")
    print(f"tilemap_repetition_report_md={md_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
