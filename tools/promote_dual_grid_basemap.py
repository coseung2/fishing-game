"""Promote the dual-grid prototype into the first real basemap asset."""

from __future__ import annotations

import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
SOURCE_MAP = GODOT / "assets" / "maps" / "debug_dual_grid_mid_lake_v01.json"
OUT_MAP = GODOT / "assets" / "maps" / "basemap_mid_lake_v01.json"
OUT_FISH_POOLS = GODOT / "assets" / "data" / "fish_pools_basemap_v01.json"


FISH_POOLS = {
    "schema": "fishing_game.fish_pools",
    "version": 1,
    "pools": {
        "base_lake_mixed": {
            "region": "base",
            "water_type": "lake",
            "depth": "mixed",
            "visible_species": ["minnow", "crucian_carp", "small_carp"],
            "catch_species": [
                {"id": "minnow", "weight": 45},
                {"id": "crucian_carp", "weight": 35},
                {"id": "small_carp", "weight": 15},
                {"id": "gold_crucian", "weight": 5},
            ],
        },
        "base_river_shallow": {
            "region": "base",
            "water_type": "river",
            "depth": "shallow",
            "visible_species": ["minnow", "pale_chub"],
            "catch_species": [
                {"id": "minnow", "weight": 55},
                {"id": "pale_chub", "weight": 35},
                {"id": "river_carp", "weight": 10},
            ],
        },
    },
}


def main() -> None:
    data = json.loads(SOURCE_MAP.read_text(encoding="utf-8"))
    data["name"] = "basemap_mid_lake_v01"
    data["description"] = "First real base map: 16px raw-atlas dual-grid lake and river test field with region fish-pool data."
    data["is_debug"] = False
    data["region"] = "base"
    data["map_role"] = "base_map"
    data["fish_pool_manifest"] = "res://assets/data/fish_pools_basemap_v01.json"
    for zone in data.get("water_zones", []):
        zone["region"] = "base"
        if zone["water_type"] == "lake":
            zone["fish_pool_id"] = "base_lake_mixed"
        elif zone["water_type"] == "river":
            zone["fish_pool_id"] = "base_river_shallow"
    data.setdefault("prototype_notes", {})["promoted_to"] = "basemap_mid_lake_v01"
    data.setdefault("authoring_contract", {})["atlas_properties"] = {
        "texture_region_size": [16, 16],
        "margins": [0, 0],
        "separation": [0, 0],
    }
    data["spawn"] = [12 * int(data["tile_size"]) + 8, 24 * int(data["tile_size"]) + 8]

    OUT_MAP.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    OUT_FISH_POOLS.parent.mkdir(parents=True, exist_ok=True)
    OUT_FISH_POOLS.write_text(json.dumps(FISH_POOLS, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"wrote {OUT_MAP}")
    print(f"wrote {OUT_FISH_POOLS}")


if __name__ == "__main__":
    main()
