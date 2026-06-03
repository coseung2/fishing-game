#!/usr/bin/env python3
"""Phase 8: 밀도 패스 — 기준 화면 빈 공간 분석 + 장식 배치"""
import json, sys
from pathlib import Path

PROJECT = Path(__file__).resolve().parent.parent / "godot_fishing_aquarium"
MAP = PROJECT / "assets" / "maps" / "fishery_overworld_tilemap_v28.json"

with open(MAP) as f:
    data = json.load(f)

w, h = data["width"], data["height"]
layers = data.get("layers", [])

# === Phase 8 분석 ===
print("=== Phase 8: 기준 화면 밀도 분석 ===")

# Find ground and detail layers
ground_layer = None
detail_layer = None
for lyr in layers:
    if lyr["name"] == "ground":
        ground_layer = lyr
    elif lyr["name"] == "detail_tiles":
        detail_layer = lyr

if not ground_layer:
    print("ERROR: ground layer not found")
    sys.exit(1)

# Map format: cells is list of rows (29 rows for height=29)
# Each row is list of 72 tile indices (width=72)
ground_cells = ground_layer["cells"]  # list of rows
detail_cells = detail_layer["cells"] if detail_layer else None

# Reference screen (tiles): x=14..56, y=3..27
ref_x0, ref_y0 = 14, 3
ref_x1, ref_y1 = 56, 27

print(f"Reference screen: ({ref_x0},{ref_y0}) to ({ref_x1},{ref_y1})")

# v08 tile index → type mapping
GRASS_INDICES = {0, 1, 2, 3, 4, 5}
WATER_INDICES = {14, 15, 16, 17, 18, 19}
PATH_INDICES = {6, 7, 8, 9, 10, 11, 12, 13}
BRIDGE_INDICES = {20, 21}
PLAZA_INDICES = {22, 23}
TRANSITION_INDICES = {24, 25, 26, 27, 28, 29, 30, 31}

# Classify each cell in reference area
grass_tiles = []
water_tiles = []
path_tiles = []
detail_filled = 0

for y, row in enumerate(ground_cells):
    if y < ref_y0 or y > ref_y1:
        continue
    for x in range(ref_x0, ref_x1 + 1):
        tile_idx = row[x]
        if tile_idx in GRASS_INDICES:
            grass_tiles.append((x, y))
        elif tile_idx in WATER_INDICES:
            water_tiles.append((x, y))
        elif tile_idx in (PATH_INDICES | BRIDGE_INDICES | PLAZA_INDICES | TRANSITION_INDICES):
            path_tiles.append((x, y))

# Check detail layer
if detail_cells:
    for y, row in enumerate(detail_cells):
        if y < ref_y0 or y > ref_y1:
            continue
        for x in range(ref_x0, ref_x1 + 1):
            if row[x] != -1:
                detail_filled += 1

total_ref_tiles = (ref_x1 - ref_x0 + 1) * (ref_y1 - ref_y0 + 1)
print(f"\nReference coverage ({total_ref_tiles} tiles):")
print(f"  Grass: {len(grass_tiles)} ({len(grass_tiles)*100//total_ref_tiles}%)")
print(f"  Water: {len(water_tiles)} ({len(water_tiles)*100//total_ref_tiles}%)")
print(f"  Path/Bridge/Plaza: {len(path_tiles)} ({len(path_tiles)*100//total_ref_tiles}%)")
print(f"  Detail-filled: {detail_filled} ({detail_filled*100//total_ref_tiles}%)")

# Find water-adjacent grass tiles (decor candidates)
water_set = set(water_tiles)
grass_water_edge = []
for gx, gy in grass_tiles:
    for dx, dy in [(0,1),(1,0),(0,-1),(-1,0),(1,1),(1,-1),(-1,1),(-1,-1)]:
        if (gx+dx, gy+dy) in water_set:
            grass_water_edge.append((gx, gy))
            break

print(f"\n  Water-edge grass tiles: {len(grass_water_edge)}")

# Find empty detail positions (grass that could use decoration)
empty_grass = []
for gx, gy in grass_tiles:
    if detail_cells:
        if detail_cells[gy][gx] == -1:
            empty_grass.append((gx, gy))
    else:
        empty_grass.append((gx, gy))

print(f"  Grass with no detail: {len(empty_grass)}")

# === Detail placement strategy ===
# v08 detail tiles (32-63 range planned for Phase 8+):
# For now, reuse existing detail/variation tiles from v08 tileset:
# Tile 30 (transition/grass variation), Tile 31
# But those are TRANSITION_INDICES, not true detail

# Instead, modify the detail_layer to add florals/details
# We use tile indices from v08 where possible:
# Index 2 (GRASS_DARK) for visual variety instead of GRASS_LIGHT(0)
# Index 4 (GRASS_LIME) for bright spots  
# Or better: use the detail tiles index directly

print(f"\n=== Phase 8: Detail Placement ===")
# Strategy: Place special tiles on 30% of empty grass tiles
# Prioritize water-edge areas, then random grass
import random
random.seed(42 * 28)  # deterministic

# Detail tile mapping (using existing v08 indices):
# 4 = GRASS_LIME (bright green accent)
# 5 = GRASS_DEEP (dark green accent)
# Use these as "detail" variations over empty grass
DETAIL_MAP = {0: 4, 1: 5, 3: 4, 2: 5}  # base → detail swap

placements = []
density = 0  # tiles placed

# 1. Water-edge: place detail every 2nd tile  
water_edge_set = set()
for gx, gy in grass_water_edge:
    if (gx, gy) not in water_edge_set:
        water_edge_set.add((gx, gy))
        if random.random() < 0.50:  # 50% placement on edge
            base_tile = ground_cells[gy][gx] if gy < len(ground_cells) and gx < len(ground_cells[gy]) else 0
            detail_idx = DETAIL_MAP.get(base_tile, 4)
            placements.append({"x": gx, "y": gy, "layer": "detail_tiles", "tile": detail_idx})
            density += 1

# 2. Grass interior: place detail on 20% of remaining empty grass
non_edge_grass = [p for p in empty_grass if p not in water_edge_set]
random.shuffle(non_edge_grass)
for gx, gy in non_edge_grass:
    if density >= 100:  # cap at 100 placements
        break
    if random.random() < 0.20:
        base_tile = ground_cells[gy][gx] if gy < len(ground_cells) and gx < len(ground_cells[gy]) else 0
        detail_idx = DETAIL_MAP.get(base_tile, random.choice([4, 5]))
        placements.append({"x": gx, "y": gy, "layer": "detail_tiles", "tile": detail_idx})
        density += 1

print(f"  New detail tiles: {len(placements)}")

# Apply to detail_layer
if detail_cells:
    for p in placements:
        x, y = p["x"], p["y"]
        if y < len(detail_cells) and x < len(detail_cells[y]):
            # Only place if empty
            if detail_cells[y][x] == -1:
                detail_cells[y][x] = p["tile"]

    # Save
    out_path = MAP
    with open(out_path, "w") as f:
        json.dump(data, f, indent=2)
    print(f"\n✅ Map updated: {out_path}")

    # Final stats
    new_detail_filled = sum(1 for y, row in enumerate(detail_cells)
                           if ref_y0 <= y <= ref_y1
                           for x in range(ref_x0, ref_x1 + 1) if row[x] != -1)
    print(f"  Detail tiles (before): {detail_filled}")
    print(f"  Detail tiles (after):  {new_detail_filled}")
    print(f"  Density increase: {((new_detail_filled - detail_filled) * 100 // detail_filled) if detail_filled else 'inf'}%")
else:
    print("WARNING: No detail layer found")
