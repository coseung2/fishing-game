"""Apply the normalized generated art atlas to the dual-grid prototype map."""

from __future__ import annotations

import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
MAP_PATH = ROOT / "godot_fishing_aquarium" / "assets" / "maps" / "debug_dual_grid_mid_lake_v01.json"
ART_META = ROOT / "godot_fishing_aquarium" / "assets" / "tilesets" / "basemap_raw_atlas_v01_16px.json"


def main() -> None:
    data = json.loads(MAP_PATH.read_text(encoding="utf-8"))
    meta = json.loads(ART_META.read_text(encoding="utf-8"))
    tiles = meta["tiles"]

    index_map = {
        0: tiles["grass_base"],
        1: tiles["grass_alt"],
        2: tiles["path_base"],
        3: tiles["water_base_00"],
        4: tiles["water_base_07"],
        21: tiles["reed"],
        22: tiles["visible_fish_shadow"],
        23: tiles["ripple_ring"],
    }
    for mask in range(16):
        index_map[5 + mask] = tiles[f"grass_water_mask_{mask:02d}"]

    for layer in data["layers"]:
        cells = layer["cells"]
        for y, row in enumerate(cells):
            for x, value in enumerate(row):
                if int(value) in index_map:
                    cells[y][x] = index_map[int(value)]

    data["tileset"] = "res://assets/tilesets/basemap_raw_atlas_v01_16px.png"
    data.setdefault("prototype_notes", {})["art_atlas"] = "basemap_raw_atlas_v01_16px"
    MAP_PATH.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"updated {MAP_PATH}")


if __name__ == "__main__":
    main()
