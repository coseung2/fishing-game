"""Add the southeast pond as its own fish-pool water zone."""

from __future__ import annotations

import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
MAP = GODOT / "assets" / "maps" / "basemap_mid_lake_v01.json"
POOLS = GODOT / "assets" / "data" / "fish_pools_basemap_v01.json"


def main() -> None:
    data = json.loads(MAP.read_text(encoding="utf-8"))
    zones = [zone for zone in data["water_zones"] if zone["id"] != "base_pond_01"]
    zones.append(
        {
            "id": "base_pond_01",
            "region": "base",
            "water_type": "pond",
            "depth": "shallow",
            "fish_pool_id": "base_pond_shallow",
            "bounds_tiles": {"x": 54, "y": 23, "w": 18, "h": 7},
            "visible_fish_density": 0.35,
        }
    )
    data["water_zones"] = zones
    for edge in data["fishing_edges"]:
        if edge["id"] == "east_pond_bank":
            edge["zone_id"] = "base_pond_01"
    MAP.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    pools = json.loads(POOLS.read_text(encoding="utf-8"))
    pools["pools"]["base_pond_shallow"] = {
        "region": "base",
        "water_type": "pond",
        "depth": "shallow",
        "visible_species": ["minnow", "crucian_carp", "pale_chub"],
        "catch_species": [
            {"id": "minnow", "weight": 45},
            {"id": "crucian_carp", "weight": 30},
            {"id": "pale_chub", "weight": 20},
            {"id": "gold_crucian", "weight": 5},
        ],
    }
    POOLS.write_text(json.dumps(pools, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"updated {MAP}")
    print(f"updated {POOLS}")


if __name__ == "__main__":
    main()
