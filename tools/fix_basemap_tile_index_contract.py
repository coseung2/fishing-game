"""Attach runtime water-tile aliases to the generated basemap.

The art atlas uses production names such as water_base_00. Existing fishing
runtime code detects water through legacy-friendly tile_index aliases.
"""

from __future__ import annotations

import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
MAP = GODOT / "assets" / "maps" / "basemap_mid_lake_v01.json"
ATLAS_META = GODOT / "assets" / "tilesets" / "basemap_raw_atlas_v06_16px.json"


def main() -> None:
    data = json.loads(MAP.read_text(encoding="utf-8"))
    meta = json.loads(ATLAS_META.read_text(encoding="utf-8"))
    tiles = meta["tiles"]

    data["tileset"] = "res://assets/tilesets/basemap_raw_atlas_v06_16px.png"
    tile_index = data.setdefault("tile_index", {})
    tile_index.update(
        {
            "water_a": tiles["water_base_00"],
            "water_b": tiles["water_base_01"],
            "deep_water_a": tiles["water_base_07"],
            "deep_water_b": tiles["water_base_08"],
            "shallow_water_base": tiles["water_base_00"],
            "deep_water_base": tiles["water_base_07"],
            "shallow_water_transition": tiles["grass_water_mask_01"],
            "deep_water_transition": tiles["shallow_deep_mask_01"],
            "water_foam": tiles["foam_line"],
            "water_detail_soft": tiles["ripple_ring"],
        }
    )

    collision = data.setdefault("collision", {})
    collision["water_tiles"] = [tiles[f"water_base_{i:02d}"] for i in range(16)] + [
        tiles[f"shallow_deep_mask_{i:02d}"] for i in range(16)
    ]
    collision.setdefault("solid_props", [])

    data.setdefault("authoring_contract", {})[
        "runtime_tile_index_contract"
    ] = "tile_index aliases map image-generated atlas ids to FishingDetector water/depth names."
    MAP.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"updated {MAP}")


if __name__ == "__main__":
    main()
