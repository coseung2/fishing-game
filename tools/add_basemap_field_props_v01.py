#!/usr/bin/env python
"""Add a moderate y-sorted prop pass to the current basemap using the v02 prop atlas."""

from __future__ import annotations

import json
from pathlib import Path
from typing import Any


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
MAP = GODOT / "assets" / "maps" / "basemap_mid_lake_v01.json"
PROP_META = GODOT / "assets" / "props" / "basemap_props_v02.json"


SOLID_KINDS = {"tree_round", "pine_small", "boulder", "bush", "signpost"}


PLACEMENTS = [
    ("tree_round", 79, 12),
    ("pine_small", 83, 18),
    ("bush", 75, 20),
    ("flower_patch", 72, 14),
    ("flower_patch", 85, 25),
    ("boulder", 76, 31),
    ("tree_round", 69, 35),
    ("pine_small", 82, 38),
    ("bush", 63, 34),
    ("flower_patch", 61, 37),
    ("tree_round", 7, 20),
    ("boulder", 13, 22),
    ("bush", 19, 25),
    ("flower_patch", 4, 29),
    ("pine_small", 16, 39),
    ("flower_patch", 30, 37),
    ("reed_clump", 51, 21),
    ("reed_clump", 67, 29),
    ("reed_clump", 21, 17),
    ("flower_patch", 40, 35),
]


def layer_by_name(data: dict[str, Any], name: str) -> list[list[int]]:
    for layer in data.get("layers", []):
        if layer.get("name") == name:
            return layer.get("cells", [])
    return []


def item_for(kind: str, tile_x: int, tile_y: int) -> dict[str, Any]:
    position = [tile_x * 16 + 8, tile_y * 16 + 16]
    return {"kind": kind, "position": position, "scale": 1.0, "y_sort": position[1]}


def main() -> int:
    data = json.loads(MAP.read_text(encoding="utf-8"))
    prop_meta = json.loads(PROP_META.read_text(encoding="utf-8"))
    regions = prop_meta["atlas_regions"]
    width = int(data["width"])
    height = int(data["height"])
    water = layer_by_name(data, "water_base")
    ground = layer_by_name(data, "ground")

    water_cells = {(x, y) for y, row in enumerate(water) for x, value in enumerate(row) if int(value) >= 0}
    path_cells = {(x, y) for y, row in enumerate(ground) for x, value in enumerate(row) if 16 <= int(value) <= 31}
    existing_items = data.get("props", {}).get("items", [])
    existing_positions = {
        (int(item.get("position", [0, 0])[0]) // 16, max(0, int(item.get("position", [0, 0])[1]) // 16 - 1))
        for item in existing_items
    }
    existing_solid = {
        (int(item["x"]), int(item["y"]))
        for item in data.get("collision", {}).get("solid_props", [])
        if isinstance(item, dict) and "x" in item and "y" in item
    }

    items = [item for item in existing_items if not str(item.get("id", "")).startswith("field_prop_")]
    solid_props = [
        item
        for item in data.get("collision", {}).get("solid_props", [])
        if not (isinstance(item, dict) and str(item.get("id", "")).startswith("field_prop_"))
    ]
    added = 0
    added_solid = 0
    blocked = set(existing_positions) | set(existing_solid)
    for kind, tile_x, tile_y in PLACEMENTS:
        if kind not in regions:
            raise ValueError(f"unknown prop kind: {kind}")
        if not (0 <= tile_x < width and 0 <= tile_y < height):
            raise ValueError(f"out of bounds prop: {kind} {(tile_x, tile_y)}")
        if (tile_x, tile_y) in water_cells or (tile_x, tile_y) in path_cells or (tile_x, tile_y) in blocked:
            raise ValueError(f"blocked prop: {kind} {(tile_x, tile_y)}")
        item = item_for(kind, tile_x, tile_y)
        item["id"] = f"field_prop_{added + 1:02d}_{kind}"
        items.append(item)
        added += 1
        blocked.add((tile_x, tile_y))
        if kind in SOLID_KINDS:
            solid_props.append({"id": item["id"], "x": tile_x, "y": tile_y, "kind": kind})
            added_solid += 1

    data.setdefault("props", {})["items"] = sorted(items, key=lambda item: (float(item.get("y_sort", 0)), str(item.get("id", ""))))
    data.setdefault("collision", {})["solid_props"] = solid_props
    data.setdefault("art_quality_notes", {})["field_props_v01"] = (
        "Adds moderate generated-prop atlas placement to reduce empty grass fields while keeping paths and fishing edges clear."
    )
    MAP.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"added_props={added}")
    print(f"added_solid_props={added_solid}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
