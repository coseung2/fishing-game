#!/usr/bin/env python
"""Build Phase 0 production map inventory and issue matrix reports."""

from __future__ import annotations

import json
from collections import Counter
from dataclasses import dataclass
from datetime import datetime
from pathlib import Path
from typing import Any


ROOT = Path(__file__).resolve().parents[1]
MAP_DIR = ROOT / "godot_fishing_aquarium" / "assets" / "maps"
REPORT_DIR = ROOT / "reports"
RUNTIME_MAP = MAP_DIR / "fishery_overworld_tilemap_v31.json"
ACTIVE_RUNTIME_MAPS = {
    "base": MAP_DIR / "fishery_overworld_tilemap_v31.json",
    "equatorial": MAP_DIR / "region_equatorial_map_v01.json",
    "mid_latitude": MAP_DIR / "region_mid_latitude_map_v01.json",
    "polar": MAP_DIR / "region_polar_map_v01.json",
}
EXPECTED_ACTIVE_SIZES = {
    "base": (512, 288),
    "equatorial": (512, 288),
    "mid_latitude": (512, 288),
    "polar": (512, 288),
}


@dataclass
class MapInventory:
    path: Path
    name: str
    width: int
    height: int
    tile_size: int
    tileset: str
    layer_count: int
    layer_names: list[str]
    props_count: int
    prop_kinds: list[str]
    hotspot_count: int
    hotspot_ids: list[str]
    collision_summary: str
    concept_summary: str
    warnings: list[str]


def load_json(path: Path) -> dict[str, Any]:
    return json.loads(path.read_text(encoding="utf-8"))


def row_width_warnings(data: dict[str, Any]) -> list[str]:
    warnings: list[str] = []
    width = int(data.get("width", 0))
    height = int(data.get("height", 0))
    for index, layer in enumerate(data.get("layers", [])):
        if not isinstance(layer, dict):
            warnings.append(f"layer[{index}] is not object")
            continue
        cells = layer.get("cells", [])
        name = str(layer.get("name", f"layer_{index}"))
        if not isinstance(cells, list):
            warnings.append(f"{name}: cells is not array")
            continue
        if len(cells) != height:
            warnings.append(f"{name}: height {len(cells)} != {height}")
        for y, row in enumerate(cells):
            if not isinstance(row, list):
                warnings.append(f"{name}: row {y} is not array")
            elif len(row) != width:
                warnings.append(f"{name}: row {y} width {len(row)} != {width}")
                break
    return warnings


def depth_layer_warnings(data: dict[str, Any], require_depth: bool) -> list[str]:
    warnings: list[str] = []
    width = int(data.get("width", 0))
    height = int(data.get("height", 0))
    depth_layer = data.get("depth_layer")
    if not isinstance(depth_layer, list):
        if require_depth:
            warnings.append("missing required depth_layer")
        return warnings
    if len(depth_layer) != height:
        warnings.append(f"depth_layer: height {len(depth_layer)} != {height}")
    water_values: list[float] = []
    for y, row in enumerate(depth_layer):
        if not isinstance(row, list):
            warnings.append(f"depth_layer: row {y} is not array")
            continue
        if len(row) != width:
            warnings.append(f"depth_layer: row {y} width {len(row)} != {width}")
            break
        for raw in row:
            if isinstance(raw, (int, float)) and float(raw) >= 0.0:
                water_values.append(float(raw))
    if require_depth:
        if not water_values:
            warnings.append("depth_layer has no water depth values")
        elif len({round(value, 2) for value in water_values}) < 8:
            warnings.append("depth_layer lacks production depth variation")
    return warnings


def tile_usage(data: dict[str, Any]) -> Counter[int]:
    counts: Counter[int] = Counter()
    for layer in data.get("layers", []):
        if not isinstance(layer, dict):
            continue
        for row in layer.get("cells", []):
            if isinstance(row, list):
                counts.update(int(value) for value in row if int(value) >= 0)
    return counts


def concept_counts(data: dict[str, Any]) -> Counter[str]:
    tile_index = data.get("tile_index", {})
    reverse = {int(value): str(key).lower() for key, value in tile_index.items()} if isinstance(tile_index, dict) else {}
    counts: Counter[str] = Counter()
    for layer in data.get("layers", []):
        if not isinstance(layer, dict):
            continue
        layer_name = str(layer.get("name", "")).lower()
        for row in layer.get("cells", []):
            if not isinstance(row, list):
                continue
            for raw in row:
                tile_id = int(raw)
                if tile_id < 0:
                    continue
                name = reverse.get(tile_id, "")
                if "water" in name or "foam" in name or "submerged" in name or "water" in layer_name:
                    counts["water"] += 1
                if "grass" in name:
                    counts["plain"] += 1
                if "dark_grass" in name or "forest" in name:
                    counts["forest_ground"] += 1
                if "path" in name or "dirt" in name or "sand" in name or "stone" in name:
                    counts["path_plain"] += 1
                if "cliff" in name or "bank" in name:
                    counts["valley_edge"] += 1
                if "shore" in name or "edge" in name or "wet" in name:
                    counts["shore"] += 1
    props = data.get("props", {})
    if isinstance(props, dict):
        for item in props.get("items", []):
            if not isinstance(item, dict):
                continue
            kind = str(item.get("kind", "")).lower()
            if "tree" in kind or "shrub" in kind or "bush" in kind:
                counts["forest_props"] += 1
            if "boulder" in kind or "rock" in kind:
                counts["valley_props"] += 1
            if "reed" in kind or "lily" in kind:
                counts["shore_props"] += 1
            if "pebble" in kind or "shell" in kind:
                counts["shore_props"] += 1
    for zone in data.get("hotspot_zones", []):
        if isinstance(zone, dict) and str(zone.get("kind", "")).lower() in {"lake", "river", "sea", "fishing"}:
            counts["fishing_hotspots"] += 1
    return counts


def active_map_key(path: Path) -> str:
    for key, active_path in ACTIVE_RUNTIME_MAPS.items():
        if path == active_path:
            return key
    return ""


def issue_warnings(data: dict[str, Any]) -> list[str]:
    warnings = row_width_warnings(data)
    key = active_map_key(Path(str(data.get("__path", ""))))
    require_depth = bool(key)
    warnings.extend(depth_layer_warnings(data, require_depth))
    tile_index = data.get("tile_index", {})
    known_ids = {int(value) for value in tile_index.values()} if isinstance(tile_index, dict) else set()
    unknown_ids = sorted(tile_id for tile_id in tile_usage(data) if tile_id not in known_ids)
    if unknown_ids:
        warnings.append(f"unknown tile ids: {unknown_ids[:12]}")
    props = data.get("props", {})
    if isinstance(props, dict):
        regions = props.get("atlas_regions", {})
        for item in props.get("items", []):
            if not isinstance(item, dict):
                warnings.append("prop item is not object")
                continue
            kind = str(item.get("kind", ""))
            if isinstance(regions, dict) and kind and kind not in regions:
                warnings.append(f"prop kind missing atlas region: {kind}")
            pos = item.get("position", [])
            if isinstance(pos, list) and len(pos) >= 2:
                y = float(pos[1])
                if abs(float(item.get("y_sort", y)) - y) > 1.0:
                    warnings.append(f"prop y_sort mismatch: {kind}")
    for zone in data.get("hotspot_zones", []):
        if not isinstance(zone, dict):
            warnings.append("hotspot zone is not object")
            continue
        if int(zone.get("w", 0)) <= 0 or int(zone.get("h", 0)) <= 0:
            warnings.append(f"hotspot empty: {zone.get('id', '?')}")
    concepts = concept_counts(data)
    if concepts["plain"] <= 0 and concepts["path_plain"] <= 0:
        warnings.append("missing required concept terrain: plain/field")
    if concepts["forest_ground"] <= 0 and concepts["forest_props"] < 3:
        warnings.append("missing required concept terrain: forest")
    if concepts["valley_edge"] <= 0 and concepts["valley_props"] < 2:
        warnings.append("missing required concept terrain: valley/cliff/rocks")
    if concepts["water"] <= 0 or concepts["shore"] + concepts["shore_props"] <= 0:
        warnings.append("missing required concept terrain: water/shoreline")
    if concepts["fishing_hotspots"] <= 0:
        warnings.append("missing required fishing hotspot")
    return warnings


def inspect_map(path: Path) -> MapInventory:
    data = load_json(path)
    data["__path"] = str(path)
    props = data.get("props", {})
    prop_items = props.get("items", []) if isinstance(props, dict) else []
    hotspots = data.get("hotspot_zones", [])
    collision = data.get("collision", {})
    solid = collision.get("solid_props", []) if isinstance(collision, dict) else []
    water_tiles = collision.get("water_tiles", []) if isinstance(collision, dict) else []
    concepts = concept_counts(data)
    key = active_map_key(path)
    warnings = issue_warnings(data)
    if key:
        expected = EXPECTED_ACTIVE_SIZES[key]
        if (int(data.get("width", 0)), int(data.get("height", 0))) != expected:
            warnings.append(f"active map size should be 4x area target {expected[0]}x{expected[1]}")
    return MapInventory(
        path=path,
        name=str(data.get("name", path.stem)),
        width=int(data.get("width", 0)),
        height=int(data.get("height", 0)),
        tile_size=int(data.get("tile_size", 32)),
        tileset=str(data.get("tileset", "")),
        layer_count=len(data.get("layers", [])),
        layer_names=[str(layer.get("name", f"layer_{i}")) for i, layer in enumerate(data.get("layers", [])) if isinstance(layer, dict)],
        props_count=len(prop_items) if isinstance(prop_items, list) else 0,
        prop_kinds=sorted({str(item.get("kind", "")) for item in prop_items if isinstance(item, dict)}),
        hotspot_count=len(hotspots) if isinstance(hotspots, list) else 0,
        hotspot_ids=[str(zone.get("id", "")) for zone in hotspots if isinstance(zone, dict)],
        collision_summary=f"water_tiles={len(water_tiles)}, solid_props={len(solid)}",
        concept_summary=(
            f"plain={concepts['plain'] + concepts['path_plain']}, "
            f"forest={concepts['forest_ground'] + concepts['forest_props']}, "
            f"valley={concepts['valley_edge'] + concepts['valley_props']}, "
            f"shore={concepts['shore'] + concepts['shore_props']}, "
            f"fishing={concepts['fishing_hotspots']}"
        ),
        warnings=warnings,
    )


def write_inventory(inventories: list[MapInventory]) -> Path:
    path = REPORT_DIR / "map_inventory.md"
    lines = [
        "# Map Inventory",
        "",
        f"- Generated: {datetime.now().isoformat(timespec='seconds')}",
        f"- Map JSON files: {len(inventories)}",
        f"- Runtime map: `{RUNTIME_MAP.relative_to(ROOT)}`",
        "",
        "| Map | Size | Layers | Props | Hotspots | Collision | Concepts | Warnings |",
        "|---|---:|---:|---:|---:|---|---|---:|",
    ]
    for item in inventories:
        rel = item.path.relative_to(ROOT).as_posix()
        lines.append(
            f"| `{rel}` | {item.width}x{item.height} @ {item.tile_size}px | "
            f"{item.layer_count} | {item.props_count} | {item.hotspot_count} | "
            f"{item.collision_summary} | {item.concept_summary} | {len(item.warnings)} |"
        )
    lines.extend(["", "## Runtime Map Detail", ""])
    runtime = next((item for item in inventories if item.path == RUNTIME_MAP), None)
    if runtime:
        lines.extend(
            [
                f"- Name: `{runtime.name}`",
                f"- Tileset: `{runtime.tileset}`",
                f"- Layers: {', '.join(runtime.layer_names)}",
                f"- Prop kinds: {', '.join(runtime.prop_kinds)}",
                f"- Hotspots: {', '.join(runtime.hotspot_ids)}",
            ]
        )
    path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return path


def classify_warning(text: str) -> str:
    lower = text.lower()
    if "tile" in lower or "shore" in lower or "water" in lower:
        return "visual/tile"
    if "prop" in lower or "y_sort" in lower:
        return "props/y_sort"
    if "hotspot" in lower:
        return "hotspot"
    if "collision" in lower:
        return "movement/collision"
    return "schema"


def write_issue_matrix(inventories: list[MapInventory]) -> Path:
    path = REPORT_DIR / "map_issue_matrix.md"
    lines = [
        "# Map Issue Matrix",
        "",
        f"- Generated: {datetime.now().isoformat(timespec='seconds')}",
        "",
        "| Priority | Map | Category | Issue |",
        "|---|---|---|---|",
    ]
    for item in inventories:
        rel = item.path.relative_to(ROOT).as_posix()
        priority = "P0" if item.path == RUNTIME_MAP else "P2"
        if not item.warnings:
            lines.append(f"| {priority} | `{rel}` | baseline | No automatic inventory warnings |")
            continue
        for warning in item.warnings[:24]:
            lines.append(f"| {priority} | `{rel}` | {classify_warning(warning)} | {warning} |")
    path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return path


def write_baseline_manifest() -> Path:
    path = REPORT_DIR / "map_baseline_screenshots" / "README.md"
    lines = [
        "# Map Baseline Screenshots",
        "",
        f"- Generated: {datetime.now().isoformat(timespec='seconds')}",
        "- Source command for visible capture:",
        "",
        "```powershell",
        "$exe = Get-ChildItem -Path \"$env:LOCALAPPDATA\\Microsoft\\WinGet\\Packages\\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\" -Recurse -File -Filter \"Godot_v4.6.2-stable_win64_console.exe\" | Select-Object -First 1 -ExpandProperty FullName",
        "& $exe --path \"C:\\Users\\심보승\\Desktop\\Projects\\fishing game\\godot_fishing_aquarium\" -- --tilemap-region-snapshot-smoke --snapshot-dir=\"C:/Users/심보승/Desktop/Projects/fishing game/reports/map_baseline_screenshots\"",
        "```",
    ]
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return path


def main() -> int:
    REPORT_DIR.mkdir(parents=True, exist_ok=True)
    maps = sorted(MAP_DIR.glob("*.json"))
    inventories = [inspect_map(path) for path in maps]
    inventory = write_inventory(inventories)
    matrix = write_issue_matrix(inventories)
    manifest = write_baseline_manifest()
    print(f"inventory={inventory}")
    print(f"issue_matrix={matrix}")
    print(f"baseline_manifest={manifest}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
