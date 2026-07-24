#!/usr/bin/env python
"""Expand active overworld maps to 4x area while adding concept terrain bands."""

from __future__ import annotations

import json
from copy import deepcopy
from pathlib import Path
from typing import Any


ROOT = Path(__file__).resolve().parents[1]
MAP_DIR = ROOT / "godot_fishing_aquarium" / "assets" / "maps"
ACTIVE_MAPS = [
    "fishery_overworld_tilemap_v31.json",
    "region_equatorial_map_v01.json",
    "region_mid_latitude_map_v01.json",
    "region_polar_map_v01.json",
]
TARGET_SIZES = {
    "fishery_overworld_tilemap_v31.json": (512, 288),
    "region_equatorial_map_v01.json": (288, 116),
    "region_mid_latitude_map_v01.json": (288, 116),
    "region_polar_map_v01.json": (288, 116),
}


def load(path: Path) -> dict[str, Any]:
    return json.loads(path.read_text(encoding="utf-8"))


def tile_id(data: dict[str, Any], *names: str, default: int = -1) -> int:
    index = data.get("tile_index", {})
    if not isinstance(index, dict):
        return default
    for name in names:
        if name in index:
            return int(index[name])
    return default


def layer_by_name(data: dict[str, Any], name: str) -> dict[str, Any] | None:
    for layer in data.get("layers", []):
        if isinstance(layer, dict) and str(layer.get("name", "")) == name:
            return layer
    return None


def ensure_layer(data: dict[str, Any], name: str, z_index: int, fill: int = -1) -> dict[str, Any]:
    layer = layer_by_name(data, name)
    if layer is None:
        layer = {"name": name, "z_index": z_index, "cells": []}
        data.setdefault("layers", []).append(layer)
    width = int(data["width"])
    height = int(data["height"])
    cells = layer.setdefault("cells", [])
    while len(cells) < height:
        cells.append([fill for _ in range(width)])
    for y, row in enumerate(cells):
        if not isinstance(row, list):
            cells[y] = [fill for _ in range(width)]
        elif len(row) < width:
            row.extend([fill for _ in range(width - len(row))])
        elif len(row) > width:
            del row[width:]
    return layer


def expand_cells(layer: dict[str, Any], old_w: int, old_h: int, new_w: int, new_h: int, fill: int) -> None:
    old_cells = layer.get("cells", [])
    new_cells: list[list[int]] = []
    for y in range(new_h):
        if y < old_h and y < len(old_cells) and isinstance(old_cells[y], list):
            row = [int(v) for v in old_cells[y][:old_w]]
            row.extend([fill for _ in range(new_w - old_w)])
        else:
            row = [fill for _ in range(new_w)]
        new_cells.append(row)
    layer["cells"] = new_cells


def expand_matrix(data: dict[str, Any], key: str, old_w: int, old_h: int, new_w: int, new_h: int, fill: float) -> None:
    matrix = data.get(key, [])
    if not isinstance(matrix, list) or not matrix:
        return
    out: list[list[float]] = []
    for y in range(new_h):
        if y < old_h and y < len(matrix) and isinstance(matrix[y], list):
            row = [matrix[y][x] if x < len(matrix[y]) else fill for x in range(old_w)]
            row.extend([fill for _ in range(new_w - old_w)])
        else:
            row = [fill for _ in range(new_w)]
        out.append(row)
    data[key] = out


def paint_rect(cells: list[list[int]], x0: int, y0: int, w: int, h: int, value: int) -> None:
    if value < 0:
        return
    height = len(cells)
    width = len(cells[0]) if height else 0
    for y in range(max(0, y0), min(height, y0 + h)):
        row = cells[y]
        for x in range(max(0, x0), min(width, x0 + w)):
            row[x] = value


def paint_blob(cells: list[list[int]], cx: int, cy: int, rx: int, ry: int, value: int, wobble: int = 3) -> None:
    if value < 0:
        return
    height = len(cells)
    width = len(cells[0]) if height else 0
    for y in range(max(0, cy - ry - wobble), min(height, cy + ry + wobble + 1)):
        for x in range(max(0, cx - rx - wobble), min(width, cx + rx + wobble + 1)):
            nx = (x - cx) / max(1.0, float(rx))
            ny = (y - cy) / max(1.0, float(ry))
            edge = ((x * 17 + y * 11) % (wobble + 5)) / 18.0
            if nx * nx + ny * ny <= 1.0 + edge:
                cells[y][x] = value


def paint_line(cells: list[list[int]], points: list[tuple[int, int]], radius: int, value: int) -> None:
    if value < 0:
        return
    for (ax, ay), (bx, by) in zip(points, points[1:]):
        steps = max(abs(bx - ax), abs(by - ay), 1)
        for i in range(steps + 1):
            t = i / steps
            x = round(ax + (bx - ax) * t)
            y = round(ay + (by - ay) * t)
            paint_blob(cells, x, y, radius, radius, value, 1)


def add_prop(data: dict[str, Any], kind: str, tile_x: int, tile_y: int, label: str) -> None:
    props = data.setdefault("props", {})
    if not isinstance(props, dict):
        return
    items = props.setdefault("items", [])
    atlas_regions = props.get("atlas_regions", {})
    if isinstance(atlas_regions, dict) and kind not in atlas_regions:
        return
    px = tile_x * 32 + 16
    py = tile_y * 32 + 32
    item = {"kind": kind, "position": [px, py], "y_sort": py, "label": label}
    items.append(item)


def add_solid(data: dict[str, Any], kind: str, tile_x: int, tile_y: int, label: str) -> None:
    collision = data.setdefault("collision", {})
    if not isinstance(collision, dict):
        return
    solid = collision.setdefault("solid_props", [])
    solid.append({"kind": kind, "x": tile_x, "y": tile_y, "label": label})


def add_hotspot(data: dict[str, Any], id_: str, kind: str, x: int, y: int, w: int, h: int, weight: float) -> None:
    zones = data.setdefault("hotspot_zones", [])
    if not isinstance(zones, list):
        return
    if any(isinstance(z, dict) and z.get("id") == id_ for z in zones):
        return
    zones.append({
        "id": id_,
        "kind": kind,
        "x": x,
        "y": y,
        "w": w,
        "h": h,
        "interest_radius_px": 224.0,
        "spawn_rate_mult": 2.0 if kind != "shop" else 0.0,
        "max_duration": 180.0 if kind != "shop" else 0.0,
        "weight": weight,
    })


def paint_base_concepts(data: dict[str, Any], old_w: int, old_h: int) -> None:
    ground = ensure_layer(data, "ground", -245)
    water = ensure_layer(data, "water_base", -270)
    wall = ensure_layer(data, "raised_bank_wall", -238)
    detail = ensure_layer(data, "detail_tiles", -226)
    fill = ensure_layer(data, "water_fill_overlay", -232)
    grass = tile_id(data, "grass_high_base", default=0)
    dirt = tile_id(data, "dirt_high_base", default=grass)
    shallow = tile_id(data, "shallow_water_base")
    deep = tile_id(data, "deep_water_base", default=shallow)
    bank_bottom = tile_id(data, "raised_bank_bottom_edge")
    bank_top = tile_id(data, "raised_bank_top_edge", default=bank_bottom)
    ripple = tile_id(data, "water_ripple_overlay")
    grass_detail = tile_id(data, "grass_edge_fringe_overlay")
    pebble = tile_id(data, "dirt_pebble_detail_overlay")
    w, h = int(data["width"]), int(data["height"])

    paint_rect(ground["cells"], old_w, 0, w - old_w, h, grass)
    paint_rect(ground["cells"], 0, old_h, w, h - old_h, grass)
    paint_rect(ground["cells"], old_w + 16, 54, 86, 30, dirt)
    paint_rect(ground["cells"], old_w + 104, 96, 102, 34, dirt)
    paint_line(ground["cells"], [(old_w - 4, 68), (old_w + 72, 72), (old_w + 146, 112), (w - 24, 116)], 3, dirt)

    paint_line(water["cells"], [(old_w + 30, 16), (old_w + 74, 38), (old_w + 128, 44), (old_w + 186, 72), (w - 24, 92)], 8, shallow)
    paint_line(water["cells"], [(old_w + 36, 20), (old_w + 82, 38), (old_w + 136, 48), (old_w + 186, 74)], 4, deep)
    paint_blob(water["cells"], old_w + 72, old_h + 58, 30, 18, shallow, 4)
    paint_blob(water["cells"], old_w + 72, old_h + 58, 18, 10, deep, 3)
    paint_line(wall["cells"], [(old_w + 22, 12), (old_w + 70, 34), (old_w + 128, 40), (old_w + 188, 68)], 1, bank_bottom)
    paint_line(wall["cells"], [(old_w + 34, old_h + 40), (old_w + 72, old_h + 39), (old_w + 104, old_h + 48)], 1, bank_top)
    paint_line(fill["cells"], [(old_w + 32, 17), (old_w + 78, 38), (old_w + 130, 45), (old_w + 184, 72)], 1, ripple)

    for x in range(old_w + 8, w - 16, 13):
        for y in range(8, h - 8, 17):
            if (x * 3 + y * 5) % 4 == 0:
                detail["cells"][y][x] = grass_detail
    for x in range(old_w + 24, w - 24, 19):
        detail["cells"][old_h + 42 + (x % 11)][x] = pebble

    for x, y in [(old_w + 28, 74), (old_w + 34, 78), (old_w + 44, 72), (old_w + 160, 116), (old_w + 170, 120)]:
        add_prop(data, "pine_tree", x, y, "expanded forest pine")
        add_solid(data, "pine_tree", x, y, "expanded forest pine")
    for x, y in [(old_w + 70, old_h + 42), (old_w + 84, old_h + 65), (old_w + 105, old_h + 54)]:
        add_prop(data, "large_boulder", x, y, "expanded valley boulder")
        add_solid(data, "large_boulder", x, y, "expanded valley boulder")
    for x, y in [(old_w + 48, old_h + 44), (old_w + 92, old_h + 50), (old_w + 114, 44)]:
        add_prop(data, "reed_cluster", x, y, "expanded shore reeds")
    add_hotspot(data, "expanded_valley_lake", "lake", old_w + 42, old_h + 42, 62, 34, 1.25)
    add_hotspot(data, "expanded_river_run", "river", old_w + 28, 16, 172, 72, 1.15)


def paint_regional_concepts(data: dict[str, Any], region_key: str, old_w: int, old_h: int) -> None:
    ground = ensure_layer(data, "ground", -240)
    shore = ensure_layer(data, "shore_transition_tiles", -236)
    detail = ensure_layer(data, "detail_tiles", -230)
    grass = tile_id(data, "grass_a", "grass_b", default=0)
    dark_grass = tile_id(data, "dark_grass", "grass_b", default=grass)
    path = tile_id(data, "path_a", "stone_path", default=grass)
    sand = tile_id(data, "sand", "path_b", default=path)
    water = tile_id(data, "water_a")
    deep = tile_id(data, "deep_water_a", default=water)
    foam = tile_id(data, "water_foam", "shore_top")
    cliff = tile_id(data, "cliff_shadow", "shore_left", default=foam)
    detail_grass = tile_id(data, "grass_detail_soft", "grass_flower")
    water_detail = tile_id(data, "water_detail_soft", "shoreline_foam_corner", default=foam)
    w, h = int(data["width"]), int(data["height"])

    paint_rect(ground["cells"], old_w, 0, w - old_w, h, grass)
    paint_rect(ground["cells"], 0, old_h, w, h - old_h, grass)
    paint_rect(ground["cells"], old_w + 8, 8, 44, h - 16, dark_grass)
    paint_rect(ground["cells"], old_w + 58, 16, 40, 28, path)
    paint_line(ground["cells"], [(old_w - 8, 30), (old_w + 36, 38), (old_w + 92, 58), (w - 18, 76)], 2, path)

    if region_key == "equatorial":
        valley_points = [(old_w + 16, 12), (old_w + 52, 28), (old_w + 82, 48), (old_w + 112, 84)]
        forest_kind = "maple_tree"
        hotspot_kind = "river"
    elif region_key == "mid_latitude":
        valley_points = [(old_w + 8, 84), (old_w + 48, 62), (old_w + 96, 50), (w - 20, 38)]
        forest_kind = "pine_tree"
        hotspot_kind = "lake"
    else:
        valley_points = [(old_w + 4, 24), (old_w + 48, 30), (old_w + 92, 68), (w - 12, 88)]
        forest_kind = "pine_tree"
        hotspot_kind = "sea"

    paint_line(ground["cells"], valley_points, 5, water)
    paint_line(ground["cells"], valley_points[1:-1], 3, deep)
    paint_line(shore["cells"], valley_points, 6, foam)
    paint_line(detail["cells"], valley_points, 2, water_detail)
    paint_line(shore["cells"], [(old_w + 4, old_h + 8), (old_w + 44, old_h + 26), (old_w + 92, old_h + 22)], 3, cliff)

    for x in range(old_w + 6, w - 8, 11):
        for y in range(8, h - 6, 13):
            if (x + y) % 3 == 0:
                detail["cells"][y][x] = detail_grass
    for x, y in [(old_w + 14, 20), (old_w + 24, 32), (old_w + 34, 22), (old_w + 20, old_h + 24), (old_w + 32, old_h + 35)]:
        add_prop(data, forest_kind, x, y, f"{region_key} expanded forest")
        add_solid(data, forest_kind, x, y, f"{region_key} expanded forest")
    for x, y in [(old_w + 72, 52), (old_w + 86, 58), (old_w + 104, 66)]:
        add_prop(data, "boulder", x, y, f"{region_key} expanded valley rock")
        add_solid(data, "boulder", x, y, f"{region_key} expanded valley rock")
    for x, y in [(old_w + 54, 42), (old_w + 76, 54), (old_w + 96, 72)]:
        add_prop(data, "reed_cluster", x, y, f"{region_key} expanded water edge")
    add_hotspot(data, f"{region_key}_expanded_water", hotspot_kind, old_w + 38, 24, max(24, w - old_w - 54), 58, 1.25)


def expand_map(path: Path) -> None:
    data = load(path)
    old_w = int(data.get("width", 0))
    old_h = int(data.get("height", 0))
    target = TARGET_SIZES.get(path.name, (old_w * 2, old_h * 2))
    new_w, new_h = target
    if old_w <= 0 or old_h <= 0:
        return
    if old_w >= new_w and old_h >= new_h:
        print(f"already expanded {path.name}: {old_w}x{old_h}")
        return
    for layer in data.get("layers", []):
        if isinstance(layer, dict):
            expand_cells(layer, old_w, old_h, new_w, new_h, -1)
    data["width"] = new_w
    data["height"] = new_h
    expand_matrix(data, "depth_layer", old_w, old_h, new_w, new_h, -1.0)
    expand_matrix(data, "height_layer", old_w, old_h, new_w, new_h, 1.0)
    expand_matrix(data, "water_depth_layer", old_w, old_h, new_w, new_h, -1.0)
    region_key = "base"
    if "equatorial" in path.name:
        region_key = "equatorial"
    elif "mid_latitude" in path.name:
        region_key = "mid_latitude"
    elif "polar" in path.name:
        region_key = "polar"
    if region_key == "base":
        paint_base_concepts(data, old_w, old_h)
    else:
        paint_regional_concepts(data, region_key, old_w, old_h)
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"expanded {path.name}: {old_w}x{old_h} -> {new_w}x{new_h}")


def main() -> int:
    for name in ACTIVE_MAPS:
        expand_map(MAP_DIR / name)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
