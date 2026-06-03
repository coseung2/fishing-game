#!/usr/bin/env python3
"""Phase 8: 밀도 패스 분석 — 기준 화면 빈 공간 찾기"""
import json, sys
from pathlib import Path

PROJECT = Path(__file__).resolve().parent.parent / "godot_fishing_aquarium"
MAP = PROJECT / "assets" / "maps" / "fishery_overworld_tilemap_v28.json"

with open(MAP) as f:
    data = json.load(f)

w, h = data["width"], data["height"]
print(f"Map: {w}x{h} tiles ({w*32}x{h*32}px)")

layers = data.get("layers", [])
print(f"Layers: type={type(layers).__name__}, len={len(layers)}")
if layers:
    if isinstance(layers, dict):
        layer_key = list(layers.keys())[0]
        tiles = layers[layer_key]
    elif isinstance(layers, list):
        # layers[0] is a list of tile dicts, or each element is a tile dict
        if layers and isinstance(layers[0], dict) and "x" in layers[0]:
            tiles = layers
        elif layers and isinstance(layers[0], list):
            tiles = layers[0]
        else:
            # Try to find tile list
            tiles = [t for lst in layers if isinstance(lst, list) for t in lst] if layers else []
        layer_key = "flattened_list"
    print(f"Layer data: {len(tiles)} tiles")

# Reference screen tile rect: (437,96) to (1803,864) = tiles 14..56, 3..27
ref_x0, ref_y0, ref_x1, ref_y1 = 14, 3, 56, 27
print(f"Reference screen tile rect: ({ref_x0},{ref_y0}) to ({ref_x1},{ref_y1})")

ref_tiles = {}
for t in tiles:
    tx, ty = t["x"], t["y"]
    if ref_x0 <= tx <= ref_x1 and ref_y0 <= ty <= ref_y1:
        name = t.get("tile", "unknown")
        ref_tiles[name] = ref_tiles.get(name, 0) + 1

print(f"\nReference area tile breakdown ({len(ref_tiles)} types):")
for name, count in sorted(ref_tiles.items(), key=lambda x: -x[1])[:20]:
    print(f"  {name}: {count}")
print(f"  ... and {len(ref_tiles)-20} more")
print(f"Total tiles in ref area: {sum(ref_tiles.values())}")

# Find empty grass tiles (no objects nearby)
ref_set = set()
for t in tiles:
    if ref_x0 <= t["x"] <= ref_x1 and ref_y0 <= t["y"] <= ref_y1:
        ref_set.add((t["x"], t["y"]))

# Find potentially sparse areas: 3x3+ blocks of only ground tiles with no water nearby
# Let's check which tile names are "ground" vs "decor"
water_tiles = {"water", "water_shallow", "water_deep", "water_mid"}
path_tiles = {"path", "path_edge", "path_light", "plaza", "bridge", "bridge_rail", "path_main"}

# Count by type
water_count = sum(c for n, c in ref_tiles.items() if any(w in n.lower() for w in ["water"]))
grass_count = sum(c for n, c in ref_tiles.items() if any(g in n.lower() for g in ["grass"]))
path_count = sum(c for n, c in ref_tiles.items() if any(p in n.lower() for p in ["path", "plaza", "bridge"]))

print(f"\nCoverage breakdown:")
print(f"  Grass/dirt: {grass_count}")
print(f"  Water: {water_count}")
print(f"  Path/bridge/plaza: {path_count}")
print(f"  Total: {grass_count + water_count + path_count}")

# Check if any tiles are in the reference area but NOT in the current tile set (empty = should be grass)
all_ref_positions = set()
for tx in range(ref_x0, ref_x1 + 1):
    for ty in range(ref_y0, ref_y1 + 1):
        all_ref_positions.add((tx, ty))

empty_positions = all_ref_positions - ref_set
print(f"\nEmpty positions (grass fill needed): {len(empty_positions)}")

# Find contiguous empty areas (potential sparse zones)
from itertools import groupby

def find_clusters(points):
    """Find clusters of empty tiles (4-connectivity)"""
    if not points:
        return []
    point_set = set(points)
    visited = set()
    clusters = []
    
    for p in point_set:
        if p in visited:
            continue
        stack = [p]
        cluster = []
        while stack:
            cp = stack.pop()
            if cp in visited:
                continue
            visited.add(cp)
            cluster.append(cp)
            for dx, dy in [(0,1),(1,0),(0,-1),(-1,0)]:
                np = (cp[0]+dx, cp[1]+dy)
                if np in point_set and np not in visited:
                    stack.append(np)
        if len(cluster) >= 4:  # meaningful cluster
            clusters.append(cluster)
    
    return sorted(clusters, key=len, reverse=True)

clusters = find_clusters(empty_positions)
print(f"Empty clusters (>=4 tiles): {len(clusters)}")
for i, c in enumerate(clusters[:10]):
    xs = [p[0] for p in c]
    ys = [p[1] for p in c]
    print(f"  Cluster {i+1}: {len(c)} tiles, x=[{min(xs)}..{max(xs)}], y=[{min(ys)}..{max(ys)}]")

# Find water edge tiles (potential for shore decorations)
water_positions = set()
for t in tiles:
    name = t.get("tile", "")
    if "water" in name.lower() and ref_x0 <= t["x"] <= ref_x1 and ref_y0 <= t["y"] <= ref_y1:
        water_positions.add((t["x"], t["y"]))

water_edge = set()
for wx, wy in water_positions:
    for dx, dy in [(0,1),(1,0),(0,-1),(-1,0),(1,1),(1,-1),(-1,1),(-1,-1)]:
        np = (wx+dx, wy+dy)
        if np in all_ref_positions and np not in water_positions:
            water_edge.add(np)

print(f"\nWater edge tiles (decor candidates): {len(water_edge)}")
PYEOF