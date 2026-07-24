#!/usr/bin/env python
"""Render a basemap preview using the current v10 visual-polish atlas without changing runtime map data."""

from __future__ import annotations

import json
from pathlib import Path

import render_dual_grid_map_preview as renderer


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
SOURCE_MAP = GODOT / "assets" / "maps" / "basemap_mid_lake_v01.json"
PREVIEW_MAP = ROOT / "reports" / "basemap_mid_lake_v09_shore_preview_map.json"
PREVIEW_OUT = ROOT / "reports" / "basemap_mid_lake_v09_shore_preview.png"


def main() -> int:
    data = json.loads(SOURCE_MAP.read_text(encoding="utf-8"))
    data["tileset"] = "res://assets/tilesets/basemap_raw_atlas_v10_16px.png"
    data.setdefault("art_quality_notes", {})["v10_visual_polish_preview"] = (
        "Preview-only map copy using basemap_raw_atlas_v10_16px."
    )
    PREVIEW_MAP.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    old_map = renderer.MAP_PATH
    old_out = renderer.OUT_PATH
    renderer.MAP_PATH = PREVIEW_MAP
    renderer.OUT_PATH = PREVIEW_OUT
    try:
        renderer.main()
    finally:
        renderer.MAP_PATH = old_map
        renderer.OUT_PATH = old_out
    print(f"preview_map={PREVIEW_MAP}")
    print(f"preview_png={PREVIEW_OUT}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
