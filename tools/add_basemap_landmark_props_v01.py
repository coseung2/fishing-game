#!/usr/bin/env python
"""Add lower-field landmark prop clusters to the playable basemap."""

from __future__ import annotations

import json
from pathlib import Path
from typing import Any


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
MAP = GODOT / "assets" / "maps" / "basemap_mid_lake_v01.json"
PROP_META = GODOT / "assets" / "props" / "basemap_props_v02.json"
REPORT = ROOT / "reports" / "basemap_landmark_props_report.json"


SOLID_KINDS = {"tree_round", "pine_small", "boulder", "bush", "signpost"}

PLACEMENTS = [
    ("tree_round", 15, 47, "southwest_grove"),
    ("pine_small", 19, 49, "southwest_grove"),
    ("bush", 22, 48, "southwest_grove"),
    ("flower_patch", 17, 51, "southwest_grove"),
    ("boulder", 24, 52, "southwest_grove"),
    ("tree_round", 38, 45, "meadow_break"),
    ("bush", 41, 47, "meadow_break"),
    ("flower_patch", 44, 46, "meadow_break"),
    ("pine_small", 57, 49, "southern_pine_line"),
    ("tree_round", 62, 48, "southern_pine_line"),
    ("bush", 66, 51, "southern_pine_line"),
    ("flower_patch", 70, 50, "southern_pine_line"),
    ("boulder", 79, 45, "east_field_rocks"),
    ("bush", 83, 47, "east_field_rocks"),
    ("tree_round", 88, 49, "east_field_rocks"),
    ("flower_patch", 92, 46, "east_field_rocks"),
    ("pine_small", 101, 41, "far_east_marker"),
    ("boulder", 105, 44, "far_east_marker"),
]


def layer_by_name(data: dict[str, Any], name: str) -> list[list[int]]:
    for layer in data.get("layers", []):
        if layer.get("name") == name:
            return layer.get("cells", [])
    return []


def prop_tile(item: dict[str, Any]) -> tuple[int, int]:
    pos = item.get("position", [0, 0])
    return int(float(pos[0]) // 16), max(0, int(float(pos[1]) // 16) - 1)


def item_for(kind: str, tile_x: int, tile_y: int, cluster: str, index: int) -> dict[str, Any]:
    position = [tile_x * 16 + 8, tile_y * 16 + 16]
    return {
        "id": f"landmark_prop_{index:02d}_{cluster}_{kind}",
        "kind": kind,
        "position": position,
        "scale": 1.0,
        "y_sort": position[1],
        "cluster": cluster,
    }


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

    existing_items = [
        item
        for item in data.get("props", {}).get("items", [])
        if not str(item.get("id", "")).startswith("landmark_prop_")
    ]
    solid_props = [
        item
        for item in data.get("collision", {}).get("solid_props", [])
        if not (isinstance(item, dict) and str(item.get("id", "")).startswith("landmark_prop_"))
    ]
    blocked = {prop_tile(item) for item in existing_items}
    blocked |= {
        (int(item["x"]), int(item["y"]))
        for item in solid_props
        if isinstance(item, dict) and "x" in item and "y" in item
    }

    added = []
    for index, (kind, tile_x, tile_y, cluster) in enumerate(PLACEMENTS, start=1):
        if kind not in regions:
            raise ValueError(f"unknown prop kind: {kind}")
        if not (0 <= tile_x < width and 0 <= tile_y < height):
            raise ValueError(f"out of bounds prop: {kind} {(tile_x, tile_y)}")
        if (tile_x, tile_y) in water_cells or (tile_x, tile_y) in path_cells or (tile_x, tile_y) in blocked:
            raise ValueError(f"blocked prop: {kind} {(tile_x, tile_y)}")
        item = item_for(kind, tile_x, tile_y, cluster, index)
        existing_items.append(item)
        added.append(item)
        blocked.add((tile_x, tile_y))
        if kind in SOLID_KINDS:
            solid_props.append({"id": item["id"], "x": tile_x, "y": tile_y, "kind": kind})

    data.setdefault("props", {})["items"] = sorted(existing_items, key=lambda item: (float(item.get("y_sort", 0)), str(item.get("id", ""))))
    data.setdefault("collision", {})["solid_props"] = solid_props
    data.setdefault("art_quality_notes", {})["landmark_props_v01"] = (
        "Adds small lower-field grove, rock, and marker clusters from the generated prop atlas to reduce empty grass and improve map memory points."
    )
    MAP.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    REPORT.parent.mkdir(parents=True, exist_ok=True)
    REPORT.write_text(
        json.dumps(
            {
                "map": str(MAP.relative_to(ROOT)).replace("\\", "/"),
                "added_props": len(added),
                "added_solid_props": sum(1 for item in added if item["kind"] in SOLID_KINDS),
                "clusters": sorted({item["cluster"] for item in added}),
                "accepted_for_runtime": True,
            },
            ensure_ascii=False,
            indent=2,
        )
        + "\n",
        encoding="utf-8",
    )
    print(f"added_landmark_props={len(added)}")
    print(f"landmark_report={REPORT}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
