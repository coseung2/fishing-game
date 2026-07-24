#!/usr/bin/env python
"""Build path/access audit artifacts for basemap fishing edges."""

from __future__ import annotations

import json
from collections import deque
from pathlib import Path
from typing import Any

from PIL import Image, ImageDraw

import render_dual_grid_map_preview as renderer


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
MAP = GODOT / "assets" / "maps" / "basemap_mid_lake_v01.json"
REPORT_JSON = ROOT / "reports" / "basemap_fishing_access_report.json"
REPORT_MD = ROOT / "reports" / "basemap_fishing_access_report.md"
OVERLAY = ROOT / "reports" / "basemap_fishing_access_overlay.png"
BASE_PREVIEW = ROOT / "reports" / "basemap_mid_lake_preview_v01.png"


def load_json(path: Path) -> dict[str, Any]:
    return json.loads(path.read_text(encoding="utf-8"))


def water_cells(data: dict[str, Any]) -> set[tuple[int, int]]:
    layer = next(layer["cells"] for layer in data["layers"] if layer["name"] == "water_base")
    return {(x, y) for y, row in enumerate(layer) for x, value in enumerate(row) if int(value) >= 0}


def shortest_paths(start: tuple[int, int], width: int, height: int, blocked: set[tuple[int, int]]) -> dict[tuple[int, int], tuple[int, tuple[int, int] | None]]:
    queue = deque([start])
    seen: dict[tuple[int, int], tuple[int, tuple[int, int] | None]] = {start: (0, None)}
    while queue:
        x, y = queue.popleft()
        distance, _prev = seen[(x, y)]
        for nxt in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
            nx, ny = nxt
            if nx < 0 or ny < 0 or nx >= width or ny >= height or nxt in blocked or nxt in seen:
                continue
            seen[nxt] = (distance + 1, (x, y))
            queue.append(nxt)
    return seen


def reconstruct_path(paths: dict[tuple[int, int], tuple[int, tuple[int, int] | None]], target: tuple[int, int]) -> list[tuple[int, int]]:
    out = []
    current: tuple[int, int] | None = target
    while current is not None:
        out.append(current)
        current = paths[current][1]
    return list(reversed(out))


def draw_overlay(data: dict[str, Any], rows: list[dict[str, Any]], paths: dict[str, list[tuple[int, int]]]) -> None:
    if not BASE_PREVIEW.exists():
        renderer.main()
    image = Image.open(BASE_PREVIEW).convert("RGBA")
    mark = Image.new("RGBA", image.size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(mark)
    tile_size = int(data["tile_size"])
    colors = {
        "base_lake_01": (255, 214, 82, 190),
        "base_river_01": (82, 207, 255, 190),
        "base_pond_01": (255, 126, 214, 190),
    }
    spawn = (int(data["spawn"][0] // tile_size), int(data["spawn"][1] // tile_size))
    sx, sy = spawn
    draw.rectangle((sx * tile_size, sy * tile_size, (sx + 1) * tile_size - 1, (sy + 1) * tile_size - 1), outline=(255, 255, 255, 255), width=2)
    for row in rows:
        zone_id = row["zone_id"]
        color = colors.get(zone_id, (255, 255, 255, 180))
        for x, y in paths[row["id"]][::2]:
            draw.rectangle((x * tile_size + 5, y * tile_size + 5, x * tile_size + 10, y * tile_size + 10), fill=color)
        tx, ty = row["target_tile"]
        draw.rectangle((tx * tile_size + 2, ty * tile_size + 2, (tx + 1) * tile_size - 3, (ty + 1) * tile_size - 3), outline=color, width=3)
    image.alpha_composite(mark)
    OVERLAY.parent.mkdir(parents=True, exist_ok=True)
    image.save(OVERLAY)


def main() -> int:
    data = load_json(MAP)
    width = int(data["width"])
    height = int(data["height"])
    tile_size = int(data["tile_size"])
    start = (int(data["spawn"][0] // tile_size), int(data["spawn"][1] // tile_size))
    water = water_cells(data)
    solid = {(int(item["x"]), int(item["y"])) for item in data.get("collision", {}).get("solid_props", []) if isinstance(item, dict)}
    blocked = water | solid
    paths = shortest_paths(start, width, height, blocked)
    zones = {zone["id"]: zone for zone in data["water_zones"]}
    rows = []
    path_rows: dict[str, list[tuple[int, int]]] = {}
    for edge in data["fishing_edges"]:
        candidates = [tuple(tile) for tile in edge["tiles"]]
        reachable = [(paths[tile][0], tile) for tile in candidates if tile in paths]
        if not reachable:
            raise RuntimeError(f"no reachable fishing edge tile: {edge['id']}")
        distance, target = min(reachable)
        zone = zones[edge["zone_id"]]
        route = reconstruct_path(paths, target)
        path_rows[edge["id"]] = route
        rows.append(
            {
                "id": edge["id"],
                "zone_id": edge["zone_id"],
                "fish_pool_id": zone["fish_pool_id"],
                "water_type": zone["water_type"],
                "target_tile": list(target),
                "distance_tiles": distance,
                "path_length_tiles": len(route),
            }
        )
    draw_overlay(data, rows, path_rows)
    payload = {
        "map": str(MAP.relative_to(ROOT)).replace("\\", "/"),
        "spawn_tile": list(start),
        "overlay": str(OVERLAY.relative_to(ROOT)).replace("\\", "/"),
        "edges": rows,
        "passed": all(row["distance_tiles"] <= 90 for row in rows),
    }
    REPORT_JSON.parent.mkdir(parents=True, exist_ok=True)
    REPORT_JSON.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    lines = [
        "# Basemap Fishing Access Report",
        "",
        f"- Map: `{payload['map']}`",
        f"- Spawn tile: `{payload['spawn_tile']}`",
        f"- Overlay: `{payload['overlay']}`",
        f"- Result: {'PASS' if payload['passed'] else 'FAIL'}",
        "",
        "| Edge | Zone | Pool | Target | Distance |",
        "|---|---|---|---|---:|",
    ]
    for row in rows:
        lines.append(
            f"| `{row['id']}` | `{row['zone_id']}` | `{row['fish_pool_id']}` | `{row['target_tile']}` | {row['distance_tiles']} |"
        )
    REPORT_MD.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"fishing_access_json={REPORT_JSON}")
    print(f"fishing_access_md={REPORT_MD}")
    print(f"fishing_access_overlay={OVERLAY}")
    return 0 if payload["passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
