#!/usr/bin/env python3
"""Polish the active base map shoreline without changing the JSON schema."""

from __future__ import annotations

import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
MAP_PATH = ROOT / "godot_fishing_aquarium/assets/maps/fishery_overworld_tilemap_v31.json"


def noise(x: int, y: int, seed: int) -> int:
    return (x * 73856093 ^ y * 19349663 ^ seed * 83492791) & 0x7FFFFFFF


def layer_by_name(data: dict, name: str) -> dict | None:
    for layer in data.get("layers", []):
        if isinstance(layer, dict) and layer.get("name") == name:
            return layer
    return None


def blank(width: int, height: int, fill: int = -1) -> list[list[int]]:
    return [[fill for _x in range(width)] for _y in range(height)]


def water_ids(data: dict) -> set[int]:
    return {int(value) for value in data.get("collision", {}).get("water_tiles", [])}


def is_water(cells: list[list[int]], ids: set[int], x: int, y: int) -> bool:
    if y < 0 or x < 0 or y >= len(cells) or x >= len(cells[0]):
        return False
    return int(cells[y][x]) in ids


def run_lengths(values: list[bool]) -> list[tuple[int, int]]:
    runs: list[tuple[int, int]] = []
    start = -1
    for index, value in enumerate(values + [False]):
        if value and start < 0:
            start = index
        elif not value and start >= 0:
            runs.append((start, index - start))
            start = -1
    return runs


def edge_cells(cells: list[list[int]], ids: set[int]) -> list[list[bool]]:
    height = len(cells)
    width = len(cells[0])
    edges = blank(width, height, 0)
    for y in range(height):
        for x in range(width):
            if not is_water(cells, ids, x, y):
                continue
            if any(not is_water(cells, ids, x + dx, y + dy) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                edges[y][x] = 1
    return [[bool(value) for value in row] for row in edges]


def roughen_long_runs(cells: list[list[int]], ids: set[int]) -> None:
    height = len(cells)
    width = len(cells[0])
    source = [row[:] for row in cells]
    edges = edge_cells(source, ids)
    for x in range(width):
        column = [edges[y][x] for y in range(height)]
        for start, length in run_lengths(column):
            if length < 28:
                continue
            for y in range(start + 5, start + length - 5, 9):
                if noise(x, y, 311) % 100 >= 72:
                    continue
                if is_water(source, ids, x - 1, y) and not is_water(source, ids, x + 1, y):
                    cells[y][x] = -1
                    if y + 1 < height:
                        cells[y + 1][x] = -1
                elif is_water(source, ids, x + 1, y) and not is_water(source, ids, x - 1, y):
                    cells[y][x] = -1
                    if y - 1 >= 0:
                        cells[y - 1][x] = -1
    source = [row[:] for row in cells]
    edges = edge_cells(source, ids)
    for y in range(height):
        for start, length in run_lengths(edges[y]):
            if length < 28:
                continue
            for x in range(start + 5, start + length - 5, 10):
                if noise(x, y, 317) % 100 >= 68:
                    continue
                if is_water(source, ids, x, y - 1) and not is_water(source, ids, x, y + 1):
                    cells[y][x] = -1
                    if x + 1 < width:
                        cells[y][x + 1] = -1
                elif is_water(source, ids, x, y + 1) and not is_water(source, ids, x, y - 1):
                    cells[y][x] = -1
                    if x - 1 >= 0:
                        cells[y][x - 1] = -1


def ensure_layer(data: dict, name: str, z_index: int) -> dict:
    for layer in data.get("layers", []):
        if isinstance(layer, dict) and layer.get("name") == name:
            layer["z_index"] = z_index
            return layer
    layer = {
        "name": name,
        "z_index": z_index,
        "tileset": data.get("tileset", ""),
        "tileset_columns": 8,
        "cells": blank(int(data["width"]), int(data["height"])),
    }
    data.setdefault("layers", []).append(layer)
    return layer


def apply_boundary_shells(data: dict, water_cells: list[list[int]], ids: set[int]) -> None:
    width = int(data["width"])
    height = int(data["height"])
    ground_layer = layer_by_name(data, "ground")
    detail = ensure_layer(data, "detail_tiles", -226)
    water_overlay = ensure_layer(data, "water_fill_overlay", -232)
    ground_cells = ground_layer.get("cells", blank(width, height)) if ground_layer is not None else blank(width, height)
    detail_cells = detail.setdefault("cells", blank(width, height))
    overlay_cells = water_overlay.setdefault("cells", blank(width, height))
    for y in range(height):
        for x in range(width):
            if detail_cells[y][x] in (20, 21, 22, 23):
                detail_cells[y][x] = -1
            if overlay_cells[y][x] in (15, 24, 25, 26):
                overlay_cells[y][x] = -1
    if ground_layer is not None:
        for y in range(height):
            for x in range(width):
                if ground_cells[y][x] in (20, 21, 22, 23):
                    ground_cells[y][x] = 1
    for y in range(height):
        for x in range(width):
            if is_water(water_cells, ids, x, y):
                land_dirs = []
                for dx, dy in ((0, -1), (0, 1), (-1, 0), (1, 0)):
                    if not is_water(water_cells, ids, x + dx, y + dy):
                        land_dirs.append((dx, dy))
                if land_dirs:
                    n = noise(x, y, 401) % 100
                    if n < 48:
                        overlay_cells[y][x] = 26
                    elif n < 56:
                        overlay_cells[y][x] = 24 if land_dirs[0][1] != 0 else 25
                continue
            water_dirs = []
            for dx, dy in ((0, -1), (0, 1), (-1, 0), (1, 0)):
                if is_water(water_cells, ids, x + dx, y + dy):
                    water_dirs.append((dx, dy))
            if not water_dirs:
                continue
            if noise(x, y, 419) % 100 < 42:
                detail_cells[y][x] = 29


def remove_region_shore_layer_from_base(data: dict) -> None:
    data["layers"] = [
        layer
        for layer in data.get("layers", [])
        if not (isinstance(layer, dict) and layer.get("name") == "shore_transition_tiles")
    ]


def main() -> int:
    data = json.loads(MAP_PATH.read_text(encoding="utf-8"))
    water_layer = layer_by_name(data, "water_base")
    if water_layer is None:
        raise SystemExit("water_base layer missing")
    water_cells = water_layer.get("cells", [])
    ids = water_ids(data)
    roughen_long_runs(water_cells, ids)
    apply_boundary_shells(data, water_cells, ids)
    remove_region_shore_layer_from_base(data)
    MAP_PATH.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"polished_base_shoreline={MAP_PATH}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
