"""Build the first playable basemap layout with the v12 image-generated 16px atlas."""

from __future__ import annotations

import json
import math
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
META = GODOT / "assets" / "tilesets" / "basemap_raw_atlas_v12_16px.json"
OUT = GODOT / "assets" / "maps" / "basemap_mid_lake_v01.json"
TILE_SIZE = 16


def noise(x: int, y: int, seed: int) -> float:
    v = (x * 374761393 + y * 668265263 + seed * 982451653) & 0xFFFFFFFF
    v = (v ^ (v >> 13)) * 1274126177 & 0xFFFFFFFF
    return ((v ^ (v >> 16)) & 0xFFFF) / 65535.0


def noise_int(x: int, y: int, seed: int) -> int:
    v = (x * 374761393 + y * 668265263 + seed * 982451653) & 0xFFFFFFFF
    v = (v ^ (v >> 13)) * 1274126177 & 0xFFFFFFFF
    return (v ^ (v >> 16)) & 0xFFFF


def line_points(points: list[tuple[int, int]], width: float) -> set[tuple[int, int]]:
    out: set[tuple[int, int]] = set()
    for (x0, y0), (x1, y1) in zip(points, points[1:]):
        steps = max(abs(x1 - x0), abs(y1 - y0), 1)
        for i in range(steps + 1):
            t = i / steps
            cx = x0 + (x1 - x0) * t
            cy = y0 + (y1 - y0) * t
            r = int(math.ceil(width))
            for y in range(int(cy) - r, int(cy) + r + 1):
                for x in range(int(cx) - r, int(cx) + r + 1):
                    if math.hypot(x - cx, y - cy) <= width:
                        out.add((x, y))
    return out


def main() -> None:
    meta = json.loads(META.read_text(encoding="utf-8"))
    t = meta["tiles"]
    width, height = 88, 48
    ground = [[t["grass_base"] for _ in range(width)] for _ in range(height)]
    detail = [[-1 for _ in range(width)] for _ in range(height)]

    def in_bounds(x: int, y: int) -> bool:
        return 0 <= x < width and 0 <= y < height

    def in_lake(x: int, y: int) -> bool:
        return ((x - 37) / 13.0) ** 2 + ((y - 17) / 8.0) ** 2 <= 1.0

    river_cells = line_points([(0, 11), (14, 13), (27, 14), (37, 17), (51, 16), (71, 18)], 2.7)
    pond_cells = line_points([(56, 26), (63, 25), (69, 27)], 2.2)

    def is_water(x: int, y: int) -> bool:
        return in_lake(x, y) or (x, y) in river_cells or (x, y) in pond_cells

    def is_deep(x: int, y: int) -> bool:
        return ((x - 37) / 8.0) ** 2 + ((y - 18) / 4.8) ** 2 <= 1.0

    for y in range(height):
        for x in range(width):
            if noise(x, y, 7) < 0.08:
                ground[y][x] = t["grass_alt"]
            if is_water(x, y):
                ground[y][x] = t["water_base_07"] if is_deep(x, y) else t["water_base_00"]

    # Shore transition masks on land cells near water.
    for y in range(height):
        for x in range(width):
            if is_water(x, y):
                continue
            mask = 0
            for bit, ox, oy in ((1, -1, -1), (2, 1, -1), (4, -1, 1), (8, 1, 1)):
                if is_water(x + ox, y + oy):
                    mask |= bit
            if mask:
                ground[y][x] = t[f"grass_water_mask_{mask:02d}"]

    # Dirt path: entry path from south, branching toward two fishing edges.
    path_cells = set()
    path_cells |= line_points([(8, 34), (19, 33), (29, 30), (33, 24)], 1.35)
    path_cells |= line_points([(29, 30), (46, 30), (58, 32)], 1.25)
    path_cells |= line_points([(33, 24), (31, 22)], 0.9)
    for x, y in path_cells:
        if in_bounds(x, y) and not is_water(x, y):
            ground[y][x] = t["path_base"]

    # Details and visible fish.
    for x, y, name in [
        (31, 14, "visible_fish_shadow"),
        (42, 18, "visible_fish_shadow"),
        (59, 26, "visible_fish_shadow"),
        (22, 13, "ripple_ring"),
        (39, 15, "ripple_ring"),
        (62, 25, "ripple_ring"),
        (29, 23, "reed"),
        (47, 21, "reed"),
        (55, 25, "cattail"),
        (45, 13, "lily_pad"),
        (26, 16, "lily_pad"),
        (21, 29, "flower_overlay"),
        (52, 31, "stone_overlay"),
        (10, 31, "flower_overlay"),
    ]:
        if in_bounds(x, y):
            detail[y][x] = t[name]

    water_ids = {t[f"water_base_{i:02d}"] for i in range(16)}
    water_ids |= {t[f"shallow_deep_mask_{i:02d}"] for i in range(16)}
    water_base = [[-1 for _ in range(width)] for _ in range(height)]
    shore_detail = [[-1 for _ in range(width)] for _ in range(height)]
    for y in range(height):
        for x in range(width):
            if ground[y][x] in water_ids:
                water_base[y][x] = ground[y][x]
                ground[y][x] = t["grass_base"]
    water_cells = {(x, y) for y in range(height) for x in range(width) if water_base[y][x] >= 0}
    for x, y in sorted(water_cells):
        land_neighbors = 0
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            nx, ny = x + dx, y + dy
            if in_bounds(nx, ny) and (nx, ny) not in water_cells:
                land_neighbors += 1
        if land_neighbors <= 0:
            continue
        roll = noise_int(x, y, 31) % 100
        if roll < 7:
            shore_detail[y][x] = t["foam_line"]
        elif roll < 11:
            shore_detail[y][x] = t["reed"]
        elif roll < 14:
            shore_detail[y][x] = t["cattail"]

    data = {
        "schema": "fishing_game.tilemap",
        "name": "basemap_mid_lake_v01",
        "description": "First real base map: 16px raw-atlas dual-grid lake, river, path, visible fish, and fish-pool water zones.",
        "tile_size": TILE_SIZE,
        "width": width,
        "height": height,
        "tileset": "res://assets/tilesets/basemap_raw_atlas_v12_16px.png",
        "tile_index": {
            "water_a": t["water_base_00"],
            "water_b": t["water_base_01"],
            "deep_water_a": t["water_base_07"],
            "deep_water_b": t["water_base_08"],
            "shallow_water_base": t["water_base_00"],
            "deep_water_base": t["water_base_07"],
            "shallow_water_transition": t["grass_water_mask_01"],
            "deep_water_transition": t["shallow_deep_mask_01"],
            "water_foam": t["foam_line"],
            "water_detail_soft": t["ripple_ring"],
        },
        "is_debug": False,
        "region": "base",
        "map_role": "base_map",
        "fish_pool_manifest": "res://assets/data/fish_pools_basemap_v01.json",
        "spawn": [8 * TILE_SIZE + 8, 34 * TILE_SIZE + 8],
        "layers": [
            {"name": "ground", "z_index": -250, "cells": ground},
            {
                "name": "water_base",
                "z_index": -248,
                "material": "repeated_water_overlay",
                "overlay_texture": "res://assets/tilesets/basemap_water_overlay_v01.png",
                "cells": water_base,
            },
            {"name": "shore_detail_overlay", "z_index": -238, "cells": shore_detail},
            {"name": "water_life_overlay", "z_index": -235, "cells": detail},
        ],
        "water_zones": [
            {
                "id": "base_lake_01",
                "region": "base",
                "water_type": "lake",
                "depth": "mixed",
                "fish_pool_id": "base_lake_mixed",
                "bounds_tiles": {"x": 24, "y": 8, "w": 28, "h": 18},
                "visible_fish_density": 0.45,
            },
            {
                "id": "base_river_01",
                "region": "base",
                "water_type": "river",
                "depth": "shallow",
                "fish_pool_id": "base_river_shallow",
                "bounds_tiles": {"x": 0, "y": 7, "w": 72, "h": 15},
                "visible_fish_density": 0.25,
            },
            {
                "id": "base_pond_01",
                "region": "base",
                "water_type": "pond",
                "depth": "shallow",
                "fish_pool_id": "base_pond_shallow",
                "bounds_tiles": {"x": 54, "y": 23, "w": 18, "h": 7},
                "visible_fish_density": 0.35,
            },
        ],
        "fishing_edges": [
            {"id": "south_lake_bank", "zone_id": "base_lake_01", "tiles": [[27, 24], [28, 24], [29, 24], [30, 24]]},
            {"id": "east_pond_bank", "zone_id": "base_pond_01", "tiles": [[57, 29], [58, 29], [59, 29]]},
            {"id": "south_river_bank", "zone_id": "base_river_01", "tiles": [[16, 16], [17, 16], [18, 17]]},
        ],
        "authoring_contract": {
            "atlas_properties": {
                "texture_region_size": [16, 16],
                "margins": [0, 0],
                "separation": [0, 0],
            },
            "visual_tile_size": 16,
            "gameplay_contract": "water_zones and fishing_edges are authoritative for fish pools and interaction targeting.",
            "water_layer_contract": "water tiles live in the water_base layer so repeated texture overlays can affect water only.",
        },
        "collision": {
            "water_tiles": [t[f"water_base_{i:02d}"] for i in range(16)]
            + [t[f"shallow_deep_mask_{i:02d}"] for i in range(16)],
            "solid_props": [],
        },
        "art_quality_notes": {
            "v02": "deterministic polish pass for cleaner water, shore masks, and depth masks",
            "remaining": "needs authored props, better unique shore motifs, and repeated texture overlay experiment",
        },
    }
    OUT.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"wrote {OUT}")


if __name__ == "__main__":
    main()
