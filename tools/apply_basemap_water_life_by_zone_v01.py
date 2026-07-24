#!/usr/bin/env python
"""Populate visual water-life details per basemap water zone."""

from __future__ import annotations

import json
from pathlib import Path
from typing import Any


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
MAP = GODOT / "assets" / "maps" / "basemap_mid_lake_v01.json"
ATLAS_META = GODOT / "assets" / "tilesets" / "basemap_raw_atlas_v12_16px.json"
REPORT = ROOT / "reports" / "basemap_water_life_report.json"


ZONE_PLACEMENTS = {
    "base_lake_01": [
        (31, 14, "visible_fish_shadow"),
        (42, 18, "visible_fish_shadow"),
        (36, 21, "visible_fish_shadow"),
        (39, 15, "ripple_ring"),
        (45, 13, "lily_pad"),
        (26, 16, "lily_pad"),
        (29, 23, "reed"),
        (47, 21, "reed"),
        (34, 12, "bubble"),
    ],
    "base_river_01": [
        (11, 11, "visible_fish_shadow"),
        (18, 13, "visible_fish_shadow"),
        (22, 13, "ripple_ring"),
        (2, 12, "ripple_ring"),
        (44, 15, "visible_fish_shadow"),
        (64, 17, "visible_fish_shadow"),
        (69, 18, "ripple_ring"),
        (21, 14, "reed"),
        (58, 17, "bubble"),
    ],
    "base_pond_01": [
        (59, 26, "visible_fish_shadow"),
        (62, 25, "ripple_ring"),
        (65, 27, "visible_fish_shadow"),
        (68, 26, "ripple_ring"),
        (55, 25, "cattail"),
        (67, 28, "reed"),
        (66, 28, "lily_pad"),
        (56, 27, "bubble"),
    ],
}


def layer_by_name(data: dict[str, Any], name: str) -> dict[str, Any]:
    for layer in data.get("layers", []):
        if layer.get("name") == name:
            return layer
    raise KeyError(name)


def in_zone(zone: dict[str, Any], x: int, y: int) -> bool:
    bounds = zone.get("bounds_tiles", {})
    return (
        int(bounds.get("x", 0)) <= x < int(bounds.get("x", 0)) + int(bounds.get("w", 0))
        and int(bounds.get("y", 0)) <= y < int(bounds.get("y", 0)) + int(bounds.get("h", 0))
    )


def main() -> int:
    data = json.loads(MAP.read_text(encoding="utf-8"))
    tiles = json.loads(ATLAS_META.read_text(encoding="utf-8"))["tiles"]
    width = int(data["width"])
    height = int(data["height"])
    water = layer_by_name(data, "water_base")["cells"]
    water_cells = {(x, y) for y, row in enumerate(water) for x, value in enumerate(row) if int(value) >= 0}
    zones = {zone["id"]: zone for zone in data.get("water_zones", [])}
    overlay = [[-1 for _ in range(width)] for _ in range(height)]
    report_rows = []
    for zone_id, placements in ZONE_PLACEMENTS.items():
        if zone_id not in zones:
            raise ValueError(f"missing water zone: {zone_id}")
        placed = []
        for x, y, tile_name in placements:
            if tile_name not in tiles:
                raise ValueError(f"unknown tile: {tile_name}")
            if not (0 <= x < width and 0 <= y < height):
                raise ValueError(f"out of bounds water-life tile: {zone_id} {(x, y)}")
            if (x, y) not in water_cells:
                raise ValueError(f"water-life tile is not on water: {zone_id} {(x, y)}")
            if not in_zone(zones[zone_id], x, y):
                raise ValueError(f"water-life tile is outside zone bounds: {zone_id} {(x, y)}")
            overlay[y][x] = tiles[tile_name]
            placed.append({"x": x, "y": y, "tile": tile_name, "tile_id": tiles[tile_name]})
        report_rows.append(
            {
                "zone_id": zone_id,
                "fish_pool_id": zones[zone_id].get("fish_pool_id", ""),
                "water_type": zones[zone_id].get("water_type", ""),
                "count": len(placed),
                "placements": placed,
            }
        )
    layer_by_name(data, "water_life_overlay")["cells"] = overlay
    data.setdefault("art_quality_notes", {})["water_life_by_zone_v01"] = (
        "Visual-only water-life overlay is distributed per water zone; fish pools remain authoritative for catch species."
    )
    MAP.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    REPORT.parent.mkdir(parents=True, exist_ok=True)
    REPORT.write_text(
        json.dumps(
            {
                "map": "godot_fishing_aquarium/assets/maps/basemap_mid_lake_v01.json",
                "runtime_contract": "Visible fish/water-life art is suggestive only; catch species come from fish_pool_id per water zone.",
                "zones": report_rows,
            },
            ensure_ascii=False,
            indent=2,
        )
        + "\n",
        encoding="utf-8",
    )
    print(f"updated {MAP}")
    print(f"water_life_report={REPORT}")
    print(f"water_life_count={sum(row['count'] for row in report_rows)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
