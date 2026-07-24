"""Rewrite basemap solid prop collision cells into RegionMap's dictionary format."""

from __future__ import annotations

import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
MAP = ROOT / "godot_fishing_aquarium" / "assets" / "maps" / "basemap_mid_lake_v01.json"

FOOTPRINTS = {
    "tree_round": [[0, 0]],
    "pine_small": [[0, 0]],
    "boulder": [[0, 0]],
    "bush": [[0, 0]],
    "signpost": [[0, 0]],
    "dock_short": [[0, 0], [1, 0], [2, 0]],
    "reed_clump": [],
    "flower_patch": [],
}


def main() -> None:
    data = json.loads(MAP.read_text(encoding="utf-8"))
    solid = {}
    for item in data.get("props", {}).get("items", []):
        kind = item["kind"]
        x = int((float(item["position"][0]) - 8) // 16)
        y = int((float(item["position"][1]) - 16) // 16)
        for ox, oy in FOOTPRINTS.get(kind, [[0, 0]]):
            cell = {"x": x + ox, "y": y + oy, "kind": kind}
            solid[f"{cell['x']},{cell['y']}"] = cell
    collision = data.setdefault("collision", {})
    collision["solid_props"] = [solid[key] for key in sorted(solid)]
    collision["notes"] = "Prop foot cells use 16px basemap tile coordinates and RegionMap dictionary format."
    MAP.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"updated {MAP}")
    print(f"solid_props {len(collision['solid_props'])}")


if __name__ == "__main__":
    main()
