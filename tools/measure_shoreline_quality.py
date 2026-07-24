#!/usr/bin/env python3
"""Measure tile-grid shoreline quality for active production maps.

The score focuses on long axis-aligned water/land runs and hard 90-degree
corner density. It does not replace visual review, but it catches the most
obvious "square tile boundary" failures before opening Godot.
"""

from __future__ import annotations

import json
from dataclasses import dataclass
from pathlib import Path
from typing import Any


ROOT = Path(__file__).resolve().parents[1]
MAP_DIR = ROOT / "godot_fishing_aquarium/assets/maps"
REPORT_DIR = ROOT / "reports"
ACTIVE_MAPS = [
    MAP_DIR / "basemap_mid_lake_v01.json",
]


@dataclass
class ShorelineMetrics:
    path: str
    width: int
    height: int
    edge_count: int
    corner_count: int
    max_horizontal_run: int
    max_vertical_run: int
    long_run_count: int
    transition_cells: int

    @property
    def corner_rate(self) -> float:
        return self.corner_count / max(1, self.edge_count)

    @property
    def long_run_rate(self) -> float:
        return self.long_run_count / max(1, self.edge_count)

    @property
    def passed(self) -> bool:
        return (
            self.transition_cells >= 64
            and self.max_horizontal_run <= 34
            and self.max_vertical_run <= 34
            and self.long_run_rate <= 0.24
            and self.corner_rate <= 0.70
        )


def load_json(path: Path) -> dict[str, Any]:
    return json.loads(path.read_text(encoding="utf-8"))


def water_ids(data: dict[str, Any]) -> set[int]:
    collision = data.get("collision", {})
    ids = collision.get("water_tiles", []) if isinstance(collision, dict) else []
    result = {int(value) for value in ids if isinstance(value, (int, float))}
    if result:
        return result
    tile_index = data.get("tile_index", {})
    if isinstance(tile_index, dict):
        for key, value in tile_index.items():
            if "water" in str(key).lower() and isinstance(value, (int, float)):
                result.add(int(value))
    return result or {15}


def layer_by_name(data: dict[str, Any], name: str) -> list[list[int]]:
    for layer in data.get("layers", []):
        if isinstance(layer, dict) and layer.get("name") == name:
            cells = layer.get("cells", [])
            if isinstance(cells, list):
                return cells
    return []


def water_grid(data: dict[str, Any]) -> list[list[bool]]:
    width = int(data.get("width", 0))
    height = int(data.get("height", 0))
    ids = water_ids(data)
    grid = [[False for _x in range(width)] for _y in range(height)]
    for layer_name in ("ground", "water_base", "water", "water_detail"):
        cells = layer_by_name(data, layer_name)
        for y, row in enumerate(cells[:height]):
            if not isinstance(row, list):
                continue
            for x, value in enumerate(row[:width]):
                if isinstance(value, (int, float)) and int(value) in ids:
                    grid[y][x] = True
    return grid


def run_lengths(values: list[bool]) -> list[int]:
    lengths: list[int] = []
    current = 0
    for value in values + [False]:
        if value:
            current += 1
        elif current:
            lengths.append(current)
            current = 0
    return lengths


def transition_cell_count(data: dict[str, Any]) -> int:
    count = 0
    tile_index = data.get("tile_index", {})
    transition_ids: set[int] = set()
    if isinstance(tile_index, dict):
        transition_ids = {
            int(value)
            for name, value in tile_index.items()
            if isinstance(value, (int, float)) and ("transition" in str(name).lower() or "shore" in str(name).lower())
        }
    tileset_meta_path = str(data.get("tileset", "")).replace("res://", "godot_fishing_aquarium/")
    meta_path = ROOT / tileset_meta_path.replace(".png", ".json")
    if meta_path.exists():
        meta = load_json(meta_path)
        tiles = meta.get("tiles", {})
        if isinstance(tiles, dict):
            transition_ids |= {
                int(value)
                for name, value in tiles.items()
                if isinstance(value, (int, float)) and ("water_mask" in str(name).lower() or "shore" in str(name).lower())
            }
    if transition_ids:
        for name in ("ground", "shore_detail_overlay", "shore_transition_tiles", "transition_tiles", "shore_overlay", "water_fill_overlay"):
            cells = layer_by_name(data, name)
            for row in cells:
                if isinstance(row, list):
                    count += sum(1 for value in row if isinstance(value, (int, float)) and int(value) in transition_ids)
    for name in ("shore_detail_overlay", "shore_transition_tiles", "transition_tiles", "shore_overlay", "water_fill_overlay"):
        cells = layer_by_name(data, name)
        for row in cells:
            if isinstance(row, list):
                count += sum(1 for value in row if isinstance(value, (int, float)) and int(value) >= 0)
    return count


def measure(path: Path) -> ShorelineMetrics:
    data = load_json(path)
    grid = water_grid(data)
    height = len(grid)
    width = len(grid[0]) if height else 0
    edge_cells = [[False for _x in range(width)] for _y in range(height)]
    corner_count = 0
    edge_count = 0
    for y in range(height):
        for x in range(width):
            if not grid[y][x]:
                continue
            card = 0
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                xx = x + dx
                yy = y + dy
                if xx < 0 or yy < 0 or xx >= width or yy >= height or not grid[yy][xx]:
                    card += 1
            if card:
                edge_cells[y][x] = True
                edge_count += 1
                horizontal_land = (
                    x == 0 or not grid[y][x - 1],
                    x == width - 1 or not grid[y][x + 1],
                )
                vertical_land = (
                    y == 0 or not grid[y - 1][x],
                    y == height - 1 or not grid[y + 1][x],
                )
                if any(horizontal_land) and any(vertical_land):
                    corner_count += 1
    horizontal_runs = [length for row in edge_cells for length in run_lengths(row)]
    vertical_runs: list[int] = []
    for x in range(width):
        vertical_runs.extend(run_lengths([edge_cells[y][x] for y in range(height)]))
    long_runs = [length for length in horizontal_runs + vertical_runs if length >= 18]
    return ShorelineMetrics(
        path=str(path.relative_to(ROOT)),
        width=width,
        height=height,
        edge_count=edge_count,
        corner_count=corner_count,
        max_horizontal_run=max(horizontal_runs or [0]),
        max_vertical_run=max(vertical_runs or [0]),
        long_run_count=len(long_runs),
        transition_cells=transition_cell_count(data),
    )


def main() -> int:
    REPORT_DIR.mkdir(parents=True, exist_ok=True)
    metrics = [measure(path) for path in ACTIVE_MAPS if path.exists()]
    payload = {
        "maps": [
            {
                "path": item.path,
                "width": item.width,
                "height": item.height,
                "edge_count": item.edge_count,
                "corner_count": item.corner_count,
                "corner_rate": round(item.corner_rate, 4),
                "max_horizontal_run": item.max_horizontal_run,
                "max_vertical_run": item.max_vertical_run,
                "long_run_count": item.long_run_count,
                "long_run_rate": round(item.long_run_rate, 4),
                "transition_cells": item.transition_cells,
                "passed": item.passed,
            }
            for item in metrics
        ],
    }
    json_path = REPORT_DIR / "shoreline_quality_report.json"
    md_path = REPORT_DIR / "shoreline_quality_report.md"
    json_path.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    lines = ["# Shoreline Quality Report", "", "| Map | Result | Edge | Corner Rate | Max H | Max V | Long Runs | Transition |", "|---|---|---:|---:|---:|---:|---:|---:|"]
    for item in metrics:
        lines.append(
            f"| `{item.path}` | {'PASS' if item.passed else 'FAIL'} | {item.edge_count} | {item.corner_rate:.3f} | "
            f"{item.max_horizontal_run} | {item.max_vertical_run} | {item.long_run_count} | {item.transition_cells} |"
        )
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"shoreline_quality_json={json_path}")
    print(f"shoreline_quality_md={md_path}")
    return 0 if all(item.passed for item in metrics) else 1


if __name__ == "__main__":
    raise SystemExit(main())
