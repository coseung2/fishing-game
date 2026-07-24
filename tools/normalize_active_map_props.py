#!/usr/bin/env python
"""Normalize prop y_sort for active maps without changing the map schema."""

from __future__ import annotations

import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
MAP_DIR = ROOT / "godot_fishing_aquarium" / "assets" / "maps"
ACTIVE_MAPS = [
    "fishery_overworld_tilemap_v31.json",
    "region_equatorial_map_v01.json",
    "region_mid_latitude_map_v01.json",
    "region_polar_map_v01.json",
]


def normalize(path: Path) -> int:
    data = json.loads(path.read_text(encoding="utf-8"))
    changed = 0
    props = data.get("props", {})
    if not isinstance(props, dict):
        return 0
    for item in props.get("items", []):
        if not isinstance(item, dict):
            continue
        pos = item.get("position", [])
        if not isinstance(pos, list) or len(pos) < 2:
            continue
        y = float(pos[1])
        if abs(float(item.get("y_sort", y)) - y) > 0.01:
            item["y_sort"] = y
            changed += 1
    if changed:
        path.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"{path.name}: normalized {changed} props")
    return changed


def main() -> int:
    for name in ACTIVE_MAPS:
        normalize(MAP_DIR / name)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
