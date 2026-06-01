#!/usr/bin/env python
"""Promote v26 map with a conservative deep-water block smoothing pass."""

from __future__ import annotations

import json
from datetime import datetime
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
MAPS = ROOT / "godot_fishing_aquarium" / "assets" / "maps"
REPORTS = ROOT / "reports"
SOURCE = MAPS / "fishery_overworld_tilemap_v26.json"
OUTPUT = MAPS / "fishery_overworld_tilemap_v27.json"
REPORT = REPORTS / "tilemap_water_smoothing_v27.json"


def neighbor_values(cells: list[list[int]], x: int, y: int) -> list[int]:
    values: list[int] = []
    for dx, dy in [(-1, 0), (1, 0), (0, -1), (0, 1)]:
        nx = x + dx
        ny = y + dy
        if 0 <= ny < len(cells) and 0 <= nx < len(cells[ny]):
            values.append(cells[ny][nx])
    return values


def main() -> int:
    data = json.loads(SOURCE.read_text(encoding="utf-8"))
    tile_index = data["tile_index"]
    ground = data["layers"][0]["cells"]
    water = {tile_index["water_a"], tile_index["water_b"]}
    deep = {tile_index["deep_water_a"], tile_index["deep_water_b"]}
    water_b = tile_index["water_b"]
    deep_transition = tile_index["deep_water_transition"]
    transition_layer = data["layers"][2]["cells"]
    changed = 0
    transition_added = 0

    for y, row in enumerate(ground):
        for x, tile in enumerate(row):
            if tile not in deep:
                continue
            neighbors = neighbor_values(ground, x, y)
            water_contacts = sum(1 for value in neighbors if value in water)
            deep_contacts = sum(1 for value in neighbors if value in deep)
            if water_contacts > 0 and transition_layer[y][x] < 0 and ((x + y) % 4 == 0):
                transition_layer[y][x] = deep_transition
                transition_added += 1
            elif water_contacts == 0 and deep_contacts >= 3 and transition_layer[y][x] < 0 and ((x * 11 + y * 17) % 23 == 0):
                transition_layer[y][x] = deep_transition
                transition_added += 1

    data["name"] = "fishery_overworld_v27"
    data["source_map"] = "fishery_overworld_tilemap_v26.json"
    data["rejected_previous_water_smoothing_map"] = {
        "path": "fishery_overworld_tilemap_v26.json",
        "reason": "v26 solved the local 32px shore-contact sheet but right-side deep-water blocks still read as large rectangles in multi-camera review.",
    }
    quality = data["map_quality"]
    quality["pass"] = "deep_water_block_smoothing_v27"
    quality["generated_at"] = datetime.now().isoformat(timespec="seconds")
    quality["changes"]["deep_water_boundary_cells_smoothed"] = changed
    quality["changes"]["deep_water_transition_tiles_added"] = transition_added
    quality["changes"]["transition_tiles_added"] = int(quality["changes"].get("transition_tiles_added", 0)) + transition_added
    quality["changes"]["map_cells_changed"] = changed
    quality["source"] = {
        "base_map": "fishery_overworld_tilemap_v26.json",
        "tool": "tools/promote_tilemap_water_smoothing_v27.py",
        "report": "reports/tilemap_water_smoothing_v27.json",
    }
    OUTPUT.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")
    REPORTS.mkdir(parents=True, exist_ok=True)
    REPORT.write_text(
        json.dumps(
            {
                "generated_at": datetime.now().isoformat(timespec="seconds"),
                "source": str(SOURCE),
                "output": str(OUTPUT),
                "deep_water_boundary_cells_smoothed": changed,
                "deep_water_transition_tiles_added": transition_added,
            },
            ensure_ascii=False,
            indent=2,
        ),
        encoding="utf-8",
    )
    print(f"promoted_map={OUTPUT}")
    print(f"deep_water_boundary_cells_smoothed={changed}")
    print(f"deep_water_transition_tiles_added={transition_added}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
