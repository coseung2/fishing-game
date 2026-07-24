#!/usr/bin/env python3
"""Repaint regional maps with distinct biome layouts using existing schema."""

from __future__ import annotations

import json
import math
from collections import deque
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
MAP_DIR = ROOT / "godot_fishing_aquarium/assets/maps"
ACTIVE_MAP = MAP_DIR / "fishery_overworld_tilemap_v31.json"
DESIGN_WIDTH = 288
DESIGN_HEIGHT = 116
MAPS = {
    "equatorial": MAP_DIR / "region_equatorial_map_v01.json",
    "mid_latitude": MAP_DIR / "region_mid_latitude_map_v01.json",
    "polar": MAP_DIR / "region_polar_map_v01.json",
}

T = {
    "grass": 0,
    "grass_lime": 1,
    "grass_dark": 2,
    "grass_edge_water": 4,
    "grass_edge_path": 5,
    "grass_corner": 7,
    "path": 6,
    "path_v": 8,
    "path_h": 9,
    "path_t": 10,
    "path_cross": 11,
    "path_corner": 12,
    "path_edge_grass": 26,
    "path_edge_water": 30,
    "water_shallow": 15,
    "water_mid": 15,
    "water_deep": 15,
    "water_edge_grass": 18,
    "water_edge_path": 19,
    "water_edge_corner": 16,
    "bridge_h": 13,
    "bridge_v": 13,
    "sand": 6,
    "sand_edge": 26,
}

WATER = {15}
RAISED_BANK_TILE_BY_WATER_SIDE = {
    "water_below_land": 8,
    "water_above_land": 9,
    "water_right_of_land": 10,
    "water_left_of_land": 11,
    "water_below_left_of_land": 12,
    "water_below_right_of_land": 13,
    "inner_corner": 14,
}
SHORE_TRANSITION_TILESETS = {
    "equatorial": "res://assets/tilesets/map_shore_transition_soft_equatorial_v01.png",
    "mid_latitude": "res://assets/tilesets/map_shore_transition_soft_mid_latitude_v01.png",
    "polar": "res://assets/tilesets/map_shore_transition_soft_polar_v01.png",
}
SHORE_MASKS = [1, 2, 4, 8, 3, 6, 12, 9, 5, 10, 7, 14, 13, 11, 15, 0]
SHORE_MASK_TO_INDEX = {mask: index for index, mask in enumerate(SHORE_MASKS)}
VISUAL_TILE_INDEX = {
    "grass_a": 0,
    "grass_b": 1,
    "dark_grass": 2,
    "water_shallow": 3,
    "grass_edge_water": 4,
    "grass_edge_path": 5,
    "sand_path": 6,
    "grass_corner": 7,
    "sand_path_left": 8,
    "sand_path_center": 9,
    "sand_path_right": 10,
    "sand_path_detail": 11,
    "sand_path_corner": 12,
    "dock_planks": 13,
    "grass_detail_soft": 14,
    "deep_water_a": 15,
    "deep_water_b": 16,
    "water_mid_a": 17,
    "water_mid_b": 18,
    "water_mid_c": 19,
    "dock_side_edge": 20,
    "dock_shadow": 21,
    "plain_light": 22,
    "forest_ground": 23,
    "plain_soft": 24,
    "plain_detail": 25,
    "wet_shore_corner": 26,
    "shoreline_foam_corner": 27,
    "dock_bridge": 28,
    "dock_vertical": 29,
    "stone_path": 30,
    "forest_edge": 31,
}


def blank(width: int, height: int, value: int = -1) -> list[list[int]]:
    return [[value for _x in range(width)] for _y in range(height)]


def noise(x: int, y: int, seed: int) -> int:
    h = (x * 374761393 + y * 668265263 + seed * 2246822519) & 0xFFFFFFFF
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
    return (h ^ (h >> 16)) & 0xFFFF


def fill_noise_ground(cells: list[list[int]], region: str) -> None:
    for y, row in enumerate(cells):
        for x in range(len(row)):
            n = noise(x, y, {"equatorial": 11, "mid_latitude": 17, "polar": 23}[region]) % 100
            if region == "equatorial":
                row[x] = T["grass_dark"] if n < 10 else T["grass"]
            elif region == "mid_latitude":
                row[x] = T["grass_dark"] if n < 8 else T["grass"]
            else:
                row[x] = T["grass"]


def paint_rect(cells: list[list[int]], x0: int, y0: int, w: int, h: int, tile: int) -> None:
    height = len(cells)
    width = len(cells[0])
    for y in range(max(0, y0), min(height, y0 + h)):
        for x in range(max(0, x0), min(width, x0 + w)):
            cells[y][x] = tile


def active_map_size() -> tuple[int, int]:
    data = json.loads(ACTIVE_MAP.read_text(encoding="utf-8"))
    return int(data.get("width", DESIGN_WIDTH)), int(data.get("height", DESIGN_HEIGHT))


def scaled_points(points: list[tuple[float, float]], sx: float, sy: float) -> list[tuple[float, float]]:
    return [(x * sx, y * sy) for x, y in points]


def paint_ellipse(cells: list[list[int]], cx: float, cy: float, rx: float, ry: float, tile: int) -> None:
    height = len(cells)
    width = len(cells[0])
    for y in range(max(0, int(cy - ry - 2)), min(height, int(cy + ry + 3))):
        for x in range(max(0, int(cx - rx - 2)), min(width, int(cx + rx + 3))):
            dx = (x - cx) / max(1.0, rx)
            dy = (y - cy) / max(1.0, ry)
            if dx * dx + dy * dy <= 1.0:
                cells[y][x] = tile


def paint_river(cells: list[list[int]], points: list[tuple[float, float]], radius: float) -> None:
    for a, b in zip(points, points[1:]):
        ax, ay = a
        bx, by = b
        steps = max(1, int(math.hypot(bx - ax, by - ay) * 2))
        for i in range(steps + 1):
            t = i / steps
            cx = ax + (bx - ax) * t
            cy = ay + (by - ay) * t
            paint_ellipse(cells, cx, cy, radius, radius * 0.75, T["water_mid"])
            paint_ellipse(cells, cx, cy, max(1.0, radius - 2), max(1.0, radius * 0.5), T["water_deep"])


def smooth_water_outline(cells: list[list[int]], passes: int = 2) -> None:
    height = len(cells)
    width = len(cells[0])
    protected = {T["path"], T["path_v"], T["path_h"], T["sand"], T["sand_edge"], T["path_edge_grass"], T["path_edge_water"]}
    for _ in range(passes):
        source = [row[:] for row in cells]
        for y in range(1, height - 1):
            for x in range(1, width - 1):
                if source[y][x] in protected:
                    continue
                card = sum(1 for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)) if source[y + dy][x + dx] in WATER)
                diag = sum(1 for dx, dy in ((1, 1), (-1, 1), (1, -1), (-1, -1)) if source[y + dy][x + dx] in WATER)
                if source[y][x] not in WATER and (card >= 4 or (card >= 3 and diag >= 2)):
                    cells[y][x] = T["water_mid"]
                elif source[y][x] in WATER and card <= 1 and diag <= 1:
                    cells[y][x] = T["grass"]


def apply_shores(cells: list[list[int]], region: str) -> None:
    source = [row[:] for row in cells]
    height = len(cells)
    width = len(cells[0])
    land_near_water: set[tuple[int, int]] = set()
    for y in range(height):
        for x in range(width):
            if source[y][x] in WATER:
                touches_land = False
                for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                    yy = y + dy
                    xx = x + dx
                    if 0 <= yy < height and 0 <= xx < width and source[yy][xx] not in WATER:
                        touches_land = True
                        break
                if touches_land:
                    cells[y][x] = T["water_mid"]
            elif source[y][x] not in (T["path"], T["path_v"], T["path_h"], T["sand"], T["sand_edge"]):
                for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                    yy = y + dy
                    xx = x + dx
                    if 0 <= yy < height and 0 <= xx < width and source[yy][xx] in WATER:
                        land_near_water.add((x, y))
                        if (noise(x, y, 131) % 100) < 36:
                            cells[y][x] = T["grass_lime"] if region == "polar" else T["grass_dark"]
                        break
    for x, y in sorted(land_near_water):
        if source[y][x] in (T["path"], T["path_v"], T["path_h"]):
            continue
        n = noise(x, y, 137) % 100
        if n < 54:
            cells[y][x] = T["grass_dark"]


def roughen_water_edges(cells: list[list[int]], region: str) -> None:
    source = [row[:] for row in cells]
    height = len(cells)
    width = len(cells[0])
    fill_chance = {"equatorial": 7, "mid_latitude": 6, "polar": 5}[region]
    for y in range(1, height - 1):
        for x in range(1, width - 1):
            water_neighbors = 0
            land_neighbors = 0
            for dy in (-1, 0, 1):
                for dx in (-1, 0, 1):
                    if dx == 0 and dy == 0:
                        continue
                    if source[y + dy][x + dx] in WATER:
                        water_neighbors += 1
                    else:
                        land_neighbors += 1
            n = noise(x, y, 149) % 100
            if source[y][x] in WATER:
                continue
            elif water_neighbors >= 4 and n < fill_chance:
                cells[y][x] = T["water_mid"] if water_neighbors >= 5 else T["water_shallow"]


def remove_single_tile_islands(cells: list[list[int]], region: str) -> None:
    height = len(cells)
    width = len(cells[0])
    land_fill = T["grass_dark"] if region == "equatorial" else T["grass"]
    for _pass in range(3):
        source = [row[:] for row in cells]
        for y in range(1, height - 1):
            for x in range(1, width - 1):
                water_neighbors = 0
                land_neighbors = 0
                for dy in (-1, 0, 1):
                    for dx in (-1, 0, 1):
                        if dx == 0 and dy == 0:
                            continue
                        if source[y + dy][x + dx] in WATER:
                            water_neighbors += 1
                        else:
                            land_neighbors += 1
                if source[y][x] in WATER and land_neighbors >= 7:
                    cells[y][x] = land_fill
                elif source[y][x] not in WATER:
                    narrow_vertical = source[y][x - 1] in WATER and source[y][x + 1] in WATER
                    narrow_horizontal = source[y - 1][x] in WATER and source[y + 1][x] in WATER
                    if water_neighbors >= 6 or (water_neighbors >= 5 and (narrow_vertical or narrow_horizontal)):
                        cells[y][x] = T["water_mid"]


def dissolve_small_land_components(cells: list[list[int]], max_size: int = 10) -> None:
    height = len(cells)
    width = len(cells[0])
    seen: set[tuple[int, int]] = set()
    protected = {T["path"], T["path_v"], T["path_h"], T["sand"], T["sand_edge"]}
    for y in range(1, height - 1):
        for x in range(1, width - 1):
            if (x, y) in seen or cells[y][x] in WATER or cells[y][x] in protected:
                continue
            stack = [(x, y)]
            component: list[tuple[int, int]] = []
            touches_edge = False
            touches_protected = False
            while stack:
                cx, cy = stack.pop()
                if (cx, cy) in seen:
                    continue
                seen.add((cx, cy))
                if cells[cy][cx] in WATER:
                    continue
                if cells[cy][cx] in protected:
                    touches_protected = True
                    continue
                component.append((cx, cy))
                if cx <= 1 or cy <= 1 or cx >= width - 2 or cy >= height - 2:
                    touches_edge = True
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    nx, ny = cx + dx, cy + dy
                    if 0 <= nx < width and 0 <= ny < height and (nx, ny) not in seen:
                        if cells[ny][nx] not in WATER:
                            stack.append((nx, ny))
            if component and len(component) <= max_size and not touches_edge and not touches_protected:
                for cx, cy in component:
                    cells[cy][cx] = T["water_mid"]


def pull_paths_back_from_water(cells: list[list[int]], region: str) -> None:
    source = [row[:] for row in cells]
    height = len(cells)
    width = len(cells[0])
    path_tiles = {T["path"], T["path_v"], T["path_h"], T["sand"], T["sand_edge"], T["path_edge_grass"], T["path_edge_water"]}
    fill = T["grass_dark"] if region == "equatorial" else (T["grass_lime"] if region == "polar" else T["grass"])
    for y in range(1, height - 1):
        for x in range(1, width - 1):
            if source[y][x] not in path_tiles:
                continue
            adjacent_water = any(source[y + dy][x + dx] in WATER for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
            diagonal_water = any(source[y + dy][x + dx] in WATER for dx, dy in ((1, 1), (-1, 1), (1, -1), (-1, -1)))
            if adjacent_water or (diagonal_water and noise(x, y, 239) % 100 < 55):
                cells[y][x] = fill


def shore_transition_cells(ground: list[list[int]]) -> list[list[int]]:
    height = len(ground)
    width = len(ground[0])
    cells = blank(width, height)
    for y in range(height):
        for x in range(width):
            mask = 0
            for bit, dx, dy in ((1, 0, -1), (2, 1, 0), (4, 0, 1), (8, -1, 0)):
                yy = y + dy
                xx = x + dx
                if not (0 <= yy < height and 0 <= xx < width):
                    continue
                if ground[y][x] in WATER:
                    if ground[yy][xx] not in WATER:
                        mask |= bit
                elif ground[yy][xx] in WATER:
                    mask |= bit
            if mask:
                cells[y][x] = SHORE_MASK_TO_INDEX.get(mask, 15)
    return cells


def split_terrain_layers(terrain: list[list[int]]) -> tuple[list[list[int]], list[list[int]]]:
    height = len(terrain)
    width = len(terrain[0])
    water_base = blank(width, height)
    ground = blank(width, height)
    for y in range(height):
        for x in range(width):
            tile = terrain[y][x]
            if tile in WATER:
                water_base[y][x] = tile
            else:
                ground[y][x] = tile
    return water_base, ground


def raised_bank_shell_cells(terrain: list[list[int]]) -> list[list[int]]:
    height = len(terrain)
    width = len(terrain[0])
    cells = blank(width, height)
    for y in range(height):
        for x in range(width):
            if terrain[y][x] in WATER:
                continue
            water_up = y > 0 and terrain[y - 1][x] in WATER
            water_down = y < height - 1 and terrain[y + 1][x] in WATER
            water_left = x > 0 and terrain[y][x - 1] in WATER
            water_right = x < width - 1 and terrain[y][x + 1] in WATER
            count = int(water_up) + int(water_down) + int(water_left) + int(water_right)
            if count <= 0:
                continue
            if count >= 2:
                if water_down and water_left:
                    cells[y][x] = RAISED_BANK_TILE_BY_WATER_SIDE["water_below_left_of_land"]
                elif water_down and water_right:
                    cells[y][x] = RAISED_BANK_TILE_BY_WATER_SIDE["water_below_right_of_land"]
                else:
                    cells[y][x] = RAISED_BANK_TILE_BY_WATER_SIDE["inner_corner"]
            elif water_down:
                cells[y][x] = RAISED_BANK_TILE_BY_WATER_SIDE["water_below_land"]
            elif water_up:
                cells[y][x] = RAISED_BANK_TILE_BY_WATER_SIDE["water_above_land"]
            elif water_left:
                cells[y][x] = RAISED_BANK_TILE_BY_WATER_SIDE["water_left_of_land"]
            elif water_right:
                cells[y][x] = RAISED_BANK_TILE_BY_WATER_SIDE["water_right_of_land"]
    return cells


def upsert_layer(data: dict, name: str, z_index: int, cells: list[list[int]], tileset: str = "", columns: int = 8) -> None:
    layers = data.setdefault("layers", [])
    target = None
    for layer in layers:
        if isinstance(layer, dict) and layer.get("name") == name:
            target = layer
            break
    if target is None:
        target = {"name": name}
        layers.append(target)
    target["z_index"] = z_index
    if tileset:
        target["tileset"] = tileset
        target["tileset_columns"] = columns
    else:
        target.pop("tileset", None)
        target.pop("tileset_columns", None)
    target["cells"] = cells


def reorder_region_layers(data: dict) -> None:
    order = {
        "water_base": -270,
        "ground": -240,
        "raised_bank_wall": -238,
        "shore_transition_tiles": -236,
        "transition_tiles": -235,
        "detail_tiles": -230,
    }
    layers = [layer for layer in data.get("layers", []) if isinstance(layer, dict)]
    layers.sort(key=lambda layer: (order.get(str(layer.get("name", "")), int(layer.get("z_index", 0))), str(layer.get("name", ""))))
    data["layers"] = layers


def depth_layer_from_ground(ground: list[list[int]], region: str) -> list[list[float]]:
    height = len(ground)
    width = len(ground[0])
    depth = [[-1.0 for _x in range(width)] for _y in range(height)]
    dist = [[9999 for _x in range(width)] for _y in range(height)]
    queue: deque[tuple[int, int]] = deque()
    for y in range(height):
        for x in range(width):
            if ground[y][x] not in WATER:
                continue
            touches_land = False
            for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                yy = y + dy
                xx = x + dx
                if 0 <= yy < height and 0 <= xx < width and ground[yy][xx] not in WATER:
                    touches_land = True
                    break
            if touches_land:
                dist[y][x] = 0
                queue.append((x, y))
    while queue:
        x, y = queue.popleft()
        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
            yy = y + dy
            xx = x + dx
            if not (0 <= yy < height and 0 <= xx < width):
                continue
            if ground[yy][xx] not in WATER:
                continue
            if dist[yy][xx] > dist[y][x] + 1:
                dist[yy][xx] = dist[y][x] + 1
                queue.append((xx, yy))

    region_bias = {"equatorial": 0.25, "mid_latitude": 0.0, "polar": -0.15}[region]
    for y in range(height):
        for x in range(width):
            if ground[y][x] not in WATER:
                continue
            d = min(dist[y][x], 8)
            n = (noise(x, y, 97) % 100) / 100.0
            if d <= 0:
                value = 1.05 + n * 0.25
            elif d <= 2:
                value = 1.35 + d * 0.22 + n * 0.25
            elif d <= 4:
                value = 2.05 + (d - 2) * 0.35 + n * 0.35
            elif d <= 6:
                value = 3.0 + (d - 4) * 0.38 + n * 0.35
            else:
                value = 4.05 + min(1.35, (d - 6) * 0.42) + n * 0.45
            if ground[y][x] == T["water_deep"]:
                value += 0.45
            elif ground[y][x] == T["water_shallow"] or ground[y][x] == T["water_edge_grass"]:
                value -= 0.15
            depth[y][x] = round(max(0.8, min(5.8, value + region_bias)), 2)
    return depth


def paint_path(cells: list[list[int]], points: list[tuple[int, int]], tile: int = T["path"]) -> None:
    for a, b in zip(points, points[1:]):
        ax, ay = a
        bx, by = b
        steps = max(1, int(math.hypot(bx - ax, by - ay) * 2))
        for i in range(steps + 1):
            t = i / steps
            x = round(ax + (bx - ax) * t)
            y = round(ay + (by - ay) * t)
            paint_rect(cells, x - 1, y - 1, 3, 3, tile)


def scatter_path_texture(cells: list[list[int]], region: str) -> None:
    path_tiles = {T["path"], T["sand"], T["path_edge_grass"]}
    height = len(cells)
    width = len(cells[0])
    for y in range(1, height - 1):
        for x in range(1, width - 1):
            if cells[y][x] not in path_tiles:
                continue
            n = noise(x, y, 631) % 100
            if n < 16:
                cells[y][x] = T["path"]


def add_prop(data: dict, kind: str, tx: int, ty: int, scale: float = 1.0) -> None:
    props = data.setdefault("props", {})
    regions = props.get("atlas_regions", {})
    if kind not in regions:
        return
    items = props.setdefault("items", [])
    x = tx * 32 + 16
    y = ty * 32 + 32
    items.append({"kind": kind, "position": [x, y], "y_sort": y, "scale": scale})


def replace_props(data: dict, region: str) -> None:
    props = data.get("props", {})
    old = props.get("items", [])
    kept = [item for item in old if isinstance(item, dict) and item.get("kind") in {"dock_lantern", "fishing_sign", "bait_bucket", "tackle_box"}][:10]
    props["items"] = kept
    sx = int(data.get("width", DESIGN_WIDTH)) / DESIGN_WIDTH
    sy = int(data.get("height", DESIGN_HEIGHT)) / DESIGN_HEIGHT

    def add_scaled(kind: str, tx: int, ty: int, scale: float = 1.0) -> None:
        add_prop(data, kind, round(tx * sx), round(ty * sy), scale)

    if region == "equatorial":
        for tx, ty in [(24, 28), (39, 33), (55, 24), (71, 42), (92, 30), (126, 38), (165, 24), (205, 36), (242, 48)]:
            add_scaled("maple_tree", tx, ty, 1.05)
        for tx, ty in [(33, 43), (48, 51), (78, 57), (118, 66), (158, 54), (188, 30), (228, 62), (265, 43)]:
            add_scaled("reed_cluster", tx, ty, 1.1)
        for tx, ty in [(61, 67), (138, 29), (176, 71), (222, 26), (251, 69)]:
            add_scaled("water_lily", tx, ty, 0.9)
        for tx, ty in [(88, 45), (146, 72), (233, 57)]:
            add_scaled("boulder", tx, ty, 0.85)
        for tx, ty in [(104, 43), (146, 58), (211, 52)]:
            add_scaled("foot_bridge", tx, ty, 1.0)
    elif region == "mid_latitude":
        for tx, ty in [(21, 31), (42, 52), (66, 35), (112, 26), (158, 43), (194, 67), (232, 38), (262, 64)]:
            add_scaled("pine_tree", tx, ty, 1.0)
        for tx, ty in [(83, 48), (130, 62), (174, 33), (214, 54), (252, 28)]:
            add_scaled("boulder", tx, ty, 1.0)
        for tx, ty in [(96, 73), (142, 78), (199, 74)]:
            add_scaled("reed_cluster", tx, ty, 0.95)
    else:
        for tx, ty in [(28, 38), (56, 57), (92, 31), (136, 69), (176, 42), (223, 63), (259, 36)]:
            add_scaled("boulder", tx, ty, 1.05)
        for tx, ty in [(43, 46), (118, 54), (198, 32), (244, 72)]:
            add_scaled("pine_tree", tx, ty, 0.9)
        for tx, ty in [(77, 71), (151, 76), (219, 75)]:
            add_scaled("shell_pebbles", tx, ty, 1.0)


def add_shoreline_props(data: dict, ground: list[list[int]], region: str) -> None:
    height = len(ground)
    width = len(ground[0])
    candidates: list[tuple[int, int]] = []
    for y in range(3, height - 3):
        for x in range(3, width - 3):
            if ground[y][x] in WATER:
                continue
            adjacent_water = False
            for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                if ground[y + dy][x + dx] in WATER:
                    adjacent_water = True
                    break
            if adjacent_water and (noise(x, y, 181) % 100) < 46:
                candidates.append((x, y))
    target_count = {"equatorial": 118, "mid_latitude": 92, "polar": 82}[region]
    buckets: dict[tuple[int, int], tuple[int, int]] = {}
    for tx, ty in candidates:
        key = (tx // 12, ty // 8)
        current = buckets.get(key)
        if current is None or noise(tx, ty, 199) < noise(current[0], current[1], 199):
            buckets[key] = (tx, ty)
    selected = sorted(buckets.values(), key=lambda pos: noise(pos[0], pos[1], 211))[:target_count]
    if len(selected) < target_count:
        used = set(selected)
        for pos in sorted(candidates, key=lambda p: noise(p[0], p[1], 223)):
            if pos in used:
                continue
            selected.append(pos)
            used.add(pos)
            if len(selected) >= target_count:
                break
    for idx, (tx, ty) in enumerate(selected):
        if region == "equatorial":
            kind = "reed_cluster" if idx % 3 != 0 else "water_lily"
            scale = 0.85 + (idx % 4) * 0.08
        elif region == "mid_latitude":
            kind = "boulder" if idx % 4 == 0 else "reed_cluster"
            scale = 0.8 + (idx % 5) * 0.06
        else:
            kind = "boulder" if idx % 3 == 0 else "shell_pebbles"
            scale = 0.75 + (idx % 4) * 0.08
        add_prop(data, kind, tx, ty, scale)


def add_pathside_props(data: dict, region: str) -> None:
    sx = int(data.get("width", DESIGN_WIDTH)) / DESIGN_WIDTH
    sy = int(data.get("height", DESIGN_HEIGHT)) / DESIGN_HEIGHT

    def add_scaled(kind: str, tx: int, ty: int, scale: float = 1.0) -> None:
        add_prop(data, kind, round(tx * sx), round(ty * sy), scale)

    if region == "equatorial":
        props = [
            ("fishing_sign", 58, 86, 0.9), ("barrel_crate", 90, 89, 0.85),
            ("small_shrub", 118, 84, 0.9), ("bait_bucket", 151, 86, 0.9),
            ("small_shrub", 198, 88, 0.9), ("tackle_box", 238, 83, 0.8),
        ]
    elif region == "mid_latitude":
        props = [
            ("fishing_sign", 43, 34, 0.9), ("barrel_crate", 92, 44, 0.9),
            ("small_shrub", 126, 56, 0.9), ("bait_bucket", 151, 58, 0.9),
            ("fishing_sign", 205, 55, 0.9), ("tackle_box", 246, 49, 0.85),
        ]
    else:
        props = [
            ("fishing_sign", 52, 97, 0.9), ("boulder", 92, 99, 0.8),
            ("bait_bucket", 141, 97, 0.85), ("shell_pebbles", 178, 92, 0.85),
            ("fishing_sign", 226, 94, 0.9), ("tackle_box", 260, 88, 0.8),
        ]
    for kind, tx, ty, scale in props:
        add_scaled(kind, tx, ty, scale)


def add_generated_pathside_decor(data: dict, ground: list[list[int]], region: str) -> None:
    path_tiles = {T["path"], T["sand"], T["path_edge_grass"]}
    height = len(ground)
    width = len(ground[0])
    candidates: list[tuple[int, int]] = []
    for y in range(4, height - 4):
        for x in range(4, width - 4):
            if ground[y][x] in WATER or ground[y][x] in path_tiles:
                continue
            near_path = any(ground[y + dy][x + dx] in path_tiles for dx, dy in ((2, 0), (-2, 0), (0, 2), (0, -2), (1, 1), (-1, 1), (1, -1), (-1, -1)))
            near_water = any(ground[y + dy][x + dx] in WATER for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
            if near_path and not near_water and noise(x, y, 701) % 100 < 42:
                candidates.append((x, y))
    buckets: dict[tuple[int, int], tuple[int, int]] = {}
    for tx, ty in candidates:
        key = (tx // 10, ty // 7)
        current = buckets.get(key)
        if current is None or noise(tx, ty, 709) < noise(current[0], current[1], 709):
            buckets[key] = (tx, ty)
    selected = sorted(buckets.values(), key=lambda pos: noise(pos[0], pos[1], 719))[: {"equatorial": 44, "mid_latitude": 38, "polar": 32}[region]]
    for idx, (tx, ty) in enumerate(selected):
        if region == "equatorial":
            kind = ["small_shrub", "maple_tree", "barrel_crate", "fishing_sign"][idx % 4]
            scale = 0.72 if kind == "maple_tree" else 0.82
        elif region == "mid_latitude":
            kind = ["small_shrub", "pine_tree", "boulder", "fishing_sign"][idx % 4]
            scale = 0.68 if kind == "pine_tree" else 0.82
        else:
            kind = ["boulder", "pine_tree", "shell_pebbles", "fishing_sign"][idx % 4]
            scale = 0.68 if kind == "pine_tree" else 0.82
        add_prop(data, kind, tx, ty, scale)


def repaint(region: str, data: dict) -> None:
    width, height = active_map_size()
    data["width"] = width
    data["height"] = height
    sx = width / DESIGN_WIDTH
    sy = height / DESIGN_HEIGHT

    def pts(values: list[tuple[float, float]]) -> list[tuple[float, float]]:
        return scaled_points(values, sx, sy)

    def ellipse(cx: float, cy: float, rx: float, ry: float, tile: int) -> None:
        paint_ellipse(ground, cx * sx, cy * sy, rx * sx, ry * sy, tile)

    def rect(x: int, y: int, w: int, h: int, tile: int) -> None:
        paint_rect(ground, round(x * sx), round(y * sy), max(1, round(w * sx)), max(1, round(h * sy)), tile)

    def zone(zone_id: str, kind: str, x: int, y: int, w: int, h: int, radius: float, rate: float, weight: float) -> dict:
        return {
            "id": zone_id,
            "kind": kind,
            "x": round(x * sx),
            "y": round(y * sy),
            "w": max(1, round(w * sx)),
            "h": max(1, round(h * sy)),
            "interest_radius_px": radius * max(sx, sy),
            "spawn_rate_mult": rate,
            "max_duration": 180.0,
            "weight": weight,
        }

    data["tile_index"] = VISUAL_TILE_INDEX
    ground = blank(width, height, T["grass"])
    fill_noise_ground(ground, region)

    if region == "equatorial":
        paint_river(ground, pts([(0, 22), (25, 26), (48, 28), (72, 23), (98, 19), (124, 25), (151, 32), (179, 27), (210, 34), (240, 32), (287, 28)]), 4.8 * min(sx, sy))
        paint_river(ground, pts([(52, 115), (64, 101), (82, 90), (107, 78), (132, 73), (158, 77), (184, 72), (212, 64), (246, 69), (287, 74)]), 5.1 * min(sx, sy))
        for cx, cy, rx, ry in [(38, 72, 13, 7), (103, 51, 16, 9), (196, 88, 22, 9), (252, 54, 14, 7)]:
            ellipse(cx, cy, rx, ry, T["water_deep"])
        for cx, cy, rx, ry in [(30, 32, 18, 14), (76, 36, 24, 18), (124, 28, 27, 17), (176, 44, 31, 20), (231, 34, 35, 22)]:
            ellipse(cx, cy, rx, ry, T["grass_dark"])
        paint_path(ground, pts([(10, 94), (62, 84), (105, 91), (154, 82), (204, 91), (270, 84)]), T["path"])
        paint_path(ground, pts([(58, 84), (72, 67), (92, 52), (111, 39), (124, 28)]), T["sand"])
        paint_path(ground, pts([(154, 82), (164, 68), (178, 52), (196, 44)]), T["path"])
        paint_path(ground, pts([(204, 91), (221, 80), (240, 68), (252, 54)]), T["sand"])
        hotspots = [zone("equatorial_jungle_lagoon", "river", 78, 16, 158, 77, 256.0, 2.1, 1.35)]
    elif region == "mid_latitude":
        paint_river(ground, pts([(4, 95), (25, 86), (48, 74), (75, 64), (102, 52), (128, 43), (154, 47), (183, 36), (214, 32), (247, 30), (287, 18)]), 4.0 * min(sx, sy))
        ellipse(204, 72, 41, 19, T["water_deep"])
        ellipse(72, 91, 28, 13, T["water_mid"])
        for cx, cy, rx, ry in [(50, 42, 25, 11), (119, 71, 34, 12), (169, 84, 24, 8), (246, 58, 30, 9)]:
            ellipse(cx, cy, rx, ry, T["grass_dark"])
        paint_path(ground, pts([(8, 28), (55, 33), (99, 45), (139, 58), (190, 58), (240, 47), (281, 52)]), T["path"])
        paint_path(ground, pts([(74, 89), (95, 76), (119, 71), (139, 58)]), T["sand"])
        paint_path(ground, pts([(139, 58), (158, 70), (174, 83), (196, 93), (236, 94)]), T["path"])
        paint_path(ground, pts([(190, 58), (205, 71), (215, 83), (224, 95)]), T["sand"])
        rect(135, 52, 16, 9, T["sand"])
        hotspots = [zone("mid_latitude_valley_lake", "lake", 164, 49, 88, 48, 240.0, 1.9, 1.2)]
    else:
        paint_river(ground, pts([(0, 76), (31, 72), (61, 70), (92, 75), (123, 78), (156, 68), (188, 66), (223, 71), (255, 68), (287, 60)]), 6.2 * min(sx, sy))
        ellipse(221, 29, 50, 15, T["water_deep"])
        ellipse(79, 34, 33, 11, T["water_mid"])
        for cx, cy, rx, ry in [(36, 49, 26, 8), (126, 47, 38, 10), (186, 92, 46, 10), (254, 84, 28, 9)]:
            ellipse(cx, cy, rx, ry, T["sand"])
        paint_path(ground, pts([(14, 101), (67, 96), (116, 101), (171, 93), (226, 96), (278, 88)]), T["path_edge_grass"])
        paint_path(ground, pts([(67, 96), (78, 78), (84, 60), (79, 34)]), T["path_edge_grass"])
        paint_path(ground, pts([(171, 93), (185, 75), (201, 55), (221, 29)]), T["path_edge_grass"])
        paint_path(ground, pts([(226, 96), (242, 91), (254, 84)]), T["sand"])
        hotspots = [zone("polar_icewater_shelf", "lake", 169, 13, 103, 42, 240.0, 1.85, 1.15)]

    scatter_path_texture(ground, region)
    smooth_water_outline(ground, 1)
    roughen_water_edges(ground, region)
    remove_single_tile_islands(ground, region)
    apply_shores(ground, region)
    dissolve_small_land_components(ground, 12)
    pull_paths_back_from_water(ground, region)
    terrain = ground
    water_base, ground_layer = split_terrain_layers(terrain)
    raised_bank_wall = raised_bank_shell_cells(terrain)
    detail = blank(width, height)
    shore_transition = shore_transition_cells(terrain)
    data["depth_layer"] = depth_layer_from_ground(terrain, region)
    upsert_layer(data, "water_base", -270, water_base)
    upsert_layer(data, "ground", -240, ground_layer)
    upsert_layer(data, "raised_bank_wall", -238, raised_bank_wall)
    upsert_layer(data, "shore_transition_tiles", -236, shore_transition, SHORE_TRANSITION_TILESETS[region], 8)
    upsert_layer(data, "transition_tiles", -235, blank(width, height))
    upsert_layer(data, "detail_tiles", -230, detail)
    reorder_region_layers(data)

    data["hotspot_zones"] = hotspots
    collision = data.setdefault("collision", {})
    collision["water_tiles"] = sorted(WATER)
    replace_props(data, region)
    add_pathside_props(data, region)
    add_generated_pathside_decor(data, terrain, region)
    add_shoreline_props(data, terrain, region)


def main() -> int:
    for region, path in MAPS.items():
        data = json.loads(path.read_text(encoding="utf-8"))
        repaint(region, data)
        path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        print(f"[repaint] {region}: {data['width']}x{data['height']}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
