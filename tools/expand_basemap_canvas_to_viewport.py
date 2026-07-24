"""Pad the basemap so windowed snapshot camera positions do not expose empty space."""

from __future__ import annotations

import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
MAP = GODOT / "assets" / "maps" / "basemap_mid_lake_v01.json"
ATLAS_META = GODOT / "assets" / "tilesets" / "basemap_raw_atlas_v12_16px.json"
TARGET_WIDTH = 112
TARGET_HEIGHT = 64


def pad_layer(cells: list[list[int]], fill: int) -> list[list[int]]:
    rows = [list(row) + [fill] * max(0, TARGET_WIDTH - len(row)) for row in cells]
    while len(rows) < TARGET_HEIGHT:
        rows.append([fill] * TARGET_WIDTH)
    return [row[:TARGET_WIDTH] for row in rows[:TARGET_HEIGHT]]


def main() -> None:
    data = json.loads(MAP.read_text(encoding="utf-8"))
    tiles = json.loads(ATLAS_META.read_text(encoding="utf-8"))["tiles"]
    for layer in data.get("layers", []):
        fill = tiles["grass_base"] if layer.get("name") == "ground" else -1
        layer["cells"] = pad_layer(layer.get("cells", []), fill)
    data["width"] = TARGET_WIDTH
    data["height"] = TARGET_HEIGHT
    data.setdefault("art_quality_notes", {})[
        "viewport_canvas_pad_v02"
    ] = "padded basemap to 112x64 tiles so windowed review camera positions do not expose empty grey space"
    MAP.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"updated {MAP}")


if __name__ == "__main__":
    main()
