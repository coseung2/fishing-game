from __future__ import annotations

import argparse
import json
from pathlib import Path
from typing import Any


TILE_SIZE = 32

PROP_OFFSET: dict[str, tuple[int, int]] = {
    "pine_tree": (0, 0),
    "leafy_tree": (0, 0),
    "small_bush": (0, 0),
    "large_bush": (0, 0),
    "grass_clump": (0, 0),
    "reed_cluster": (0, 0),
    "water_lily": (0, 0),
    "small_rock": (0, 0),
    "large_boulder": (0, 0),
    "fallen_log": (0, 0),
    "tackle_stall": (0, 0),
    "fish_crate": (0, 0),
    "bait_bucket": (0, 0),
    "barrel": (0, 0),
    "wooden_sign": (0, 0),
    "fishing_rod_rack": (0, 0),
    "dock_post": (0, -4),
    "bridge_rail": (0, -8),
}


PROP_FOOTPRINT: dict[str, list[list[int]]] = {
    "pine_tree": [[0, 0]],
    "leafy_tree": [[0, 0]],
    "small_bush": [[0, 0]],
    "large_bush": [[0, 0]],
    "grass_clump": [],
    "reed_cluster": [],
    "water_lily": [],
    "small_rock": [[0, 0]],
    "large_boulder": [[0, 0], [1, 0], [0, -1], [1, -1]],
    "fallen_log": [[0, 0], [1, 0]],
    "tackle_stall": [[-1, 0], [0, 0], [1, 0], [-1, -1], [0, -1], [1, -1]],
    "fish_crate": [[0, 0]],
    "bait_bucket": [[0, 0]],
    "barrel": [[0, 0]],
    "wooden_sign": [[0, 0]],
    "fishing_rod_rack": [[0, 0]],
    "dock_post": [],
    "bridge_rail": [],
}


def prop_at(
    kind: str,
    tx: int,
    ty: int,
    scale: float = 1.0,
    label: str = "",
    offset: tuple[int, int] | None = None,
) -> dict[str, Any]:
    ox, oy = offset if offset is not None else PROP_OFFSET.get(kind, (0, 0))
    x = tx * TILE_SIZE + 16 + ox
    y = ty * TILE_SIZE + 32 + oy
    return {
        "kind": kind,
        "position": [float(x), float(y)],
        "scale": float(scale),
        "y_sort": float(y),
        "label": label or f"{kind}_{tx}_{ty}",
    }


def tile_from_prop_position(position: list[float] | tuple[float, float]) -> tuple[int, int]:
    x, y = float(position[0]), float(position[1])
    return int((x - 16) // TILE_SIZE), int((y - 32) // TILE_SIZE)


def normalize_prop_item(item: dict[str, Any]) -> dict[str, Any]:
    kind = str(item.get("kind", ""))
    position = item.get("position", [0.0, 0.0])
    tx, ty = tile_from_prop_position(position)
    return prop_at(
        kind,
        tx,
        ty,
        float(item.get("scale", 1.0)),
        str(item.get("label", "")),
    )


def sync_collision_footprints(map_data: dict[str, Any]) -> None:
    solid: list[dict[str, Any]] = []
    for item in map_data.get("props", {}).get("items", []):
        if not isinstance(item, dict):
            continue
        kind = str(item.get("kind", ""))
        footprint = PROP_FOOTPRINT.get(kind, [[0, 0]])
        if not footprint:
            continue
        tx, ty = tile_from_prop_position(item.get("position", [0.0, 0.0]))
        for dx, dy in footprint:
            solid.append(
                {
                    "kind": kind,
                    "x": int(tx + dx),
                    "y": int(ty + dy),
                    "label": str(item.get("label", kind)),
                }
            )
    collision = map_data.setdefault("collision", {})
    collision["solid_props"] = solid


def normalize_map(map_path: Path, output_path: Path | None = None) -> Path:
    data = json.loads(map_path.read_text(encoding="utf-8-sig"))
    prop_data = data.setdefault("props", {})
    items = prop_data.setdefault("items", [])
    prop_data["items"] = [normalize_prop_item(item) for item in items if isinstance(item, dict)]
    sync_collision_footprints(data)
    data["prop_placement_contract"] = {
        "coordinate_space": "pixels",
        "anchor": "bottom-center",
        "formula": "x = tile_x * 32 + 16; y = tile_y * 32 + 32; y_sort = y",
        "builder": "tools/prop_placement.py",
    }
    target = output_path or map_path
    target.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")
    return target


def main() -> None:
    parser = argparse.ArgumentParser(description="Normalize map props to bottom-center tile placement.")
    parser.add_argument("map", type=Path)
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    target = normalize_map(args.map, args.output)
    print(target)


if __name__ == "__main__":
    main()
