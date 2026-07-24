#!/usr/bin/env python
"""Distribute shallow/deep water raster variants while preserving water collision ids."""

from __future__ import annotations

import json
from collections import Counter
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
MAP = GODOT / "assets" / "maps" / "basemap_mid_lake_v01.json"
ATLAS_META = GODOT / "assets" / "tilesets" / "basemap_raw_atlas_v12_16px.json"


def noise_int(x: int, y: int, seed: int) -> int:
    value = (x * 374761393 + y * 668265263 + seed * 982451653) & 0xFFFFFFFF
    value = (value ^ (value >> 13)) * 1274126177 & 0xFFFFFFFF
    return (value ^ (value >> 16)) & 0xFFFF


def layer_by_name(data: dict, name: str) -> dict:
    for layer in data.get("layers", []):
        if layer.get("name") == name:
            return layer
    raise KeyError(name)


def main() -> int:
    data = json.loads(MAP.read_text(encoding="utf-8"))
    tiles = json.loads(ATLAS_META.read_text(encoding="utf-8"))["tiles"]
    water_layer = layer_by_name(data, "water_base")
    cells = water_layer["cells"]
    shallow_variants = [tiles[f"water_base_{i:02d}"] for i in range(0, 7)]
    deep_variants = [tiles[f"water_base_{i:02d}"] for i in range(7, 16)]
    shallow_source = set(shallow_variants)
    deep_source = set(deep_variants)
    changed = 0
    counts: Counter[int] = Counter()
    for y, row in enumerate(cells):
        for x, value in enumerate(row):
            value = int(value)
            if value < 0:
                continue
            if value in deep_source:
                variants = deep_variants
                roll = noise_int(x, y, 151)
                # Keep most deep water stable and use quieter nearby variants.
                pick = [0, 0, 0, 0, 0, 0, 1, 1, 2][roll % 9]
            elif value in shallow_source:
                variants = shallow_variants
                roll = noise_int(x, y, 149)
                pick = [0, 0, 0, 0, 0, 0, 0, 1, 1, 2, 3][roll % 11]
            else:
                counts[value] += 1
                continue
            next_value = variants[pick]
            if next_value != value:
                row[x] = next_value
                changed += 1
            counts[next_value] += 1
    data.setdefault("art_quality_notes", {})["water_variation_v01"] = (
        "Distributes image-generated shallow/deep water tile variants within collision-safe water id ranges."
    )
    MAP.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"changed_water_cells={changed}")
    print("water_tile_counts=" + json.dumps(dict(sorted(counts.items())), ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
