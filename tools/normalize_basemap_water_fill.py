"""Restore stable shallow/deep water fills for the current basemap."""

from __future__ import annotations

import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
MAP = GODOT / "assets" / "maps" / "basemap_mid_lake_v01.json"
ATLAS_META = GODOT / "assets" / "tilesets" / "basemap_raw_atlas_v12_16px.json"


def main() -> None:
    data = json.loads(MAP.read_text(encoding="utf-8"))
    tiles = json.loads(ATLAS_META.read_text(encoding="utf-8"))["tiles"]
    shallow_ids = {tiles[f"water_base_{i:02d}"] for i in range(0, 7)}
    deep_ids = {tiles[f"water_base_{i:02d}"] for i in range(7, 16)}

    for layer in data.get("layers", []):
        if layer.get("name") not in {"ground", "water_base"}:
            continue
        for row in layer.get("cells", []):
            for x, tile_id in enumerate(row):
                tile_id = int(tile_id)
                if tile_id in shallow_ids:
                    row[x] = tiles["water_base_00"]
                elif tile_id in deep_ids:
                    row[x] = tiles["water_base_07"]

    data.setdefault("art_quality_notes", {})[
        "water_fill_v01"
    ] = "restored stable shallow/deep image tiles; variant mixing is deferred to a repeated texture overlay pass"
    MAP.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"updated {MAP}")


if __name__ == "__main__":
    main()
