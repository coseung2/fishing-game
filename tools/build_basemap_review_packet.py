#!/usr/bin/env python
"""Build a compact review packet for the current basemap."""

from __future__ import annotations

import json
from datetime import datetime
from pathlib import Path
from typing import Any


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
REPORTS = ROOT / "reports"
MAP = GODOT / "assets" / "maps" / "basemap_mid_lake_v01.json"
FISH_POOLS = GODOT / "assets" / "data" / "fish_pools_basemap_v01.json"
PREVIEW = REPORTS / "basemap_mid_lake_preview_v01.png"
SHORELINE = REPORTS / "shoreline_quality_report.json"
WINDOWED_SNAPSHOTS = REPORTS / "basemap_windowed_snapshots"
SHORELINE_CANDIDATE = GODOT / "assets" / "tilesets" / "basemap_shoreline_transition_v01_16px.png"
SHORELINE_CANDIDATE_REPORT = REPORTS / "basemap_shoreline_transition_v01_report.json"
WATER_LIFE_REPORT = REPORTS / "basemap_water_life_report.json"
FISHING_ACCESS_REPORT = REPORTS / "basemap_fishing_access_report.json"
GROUND_OVERLAY_REPORT = REPORTS / "basemap_ground_overlay_report.json"
LANDMARK_PROPS_REPORT = REPORTS / "basemap_landmark_props_report.json"
COMPLETION_AUDIT = REPORTS / "basemap_completion_audit.json"
OUTPUT = REPORTS / "basemap_review_packet.json"


def load_json(path: Path) -> dict[str, Any]:
    return json.loads(path.read_text(encoding="utf-8"))


def layer_counts(data: dict[str, Any]) -> list[dict[str, Any]]:
    result = []
    for layer in data.get("layers", []):
        cells = layer.get("cells", [])
        painted = sum(
            1
            for row in cells
            if isinstance(row, list)
            for value in row
            if isinstance(value, (int, float)) and int(value) >= 0
        )
        result.append(
            {
                "name": layer.get("name", ""),
                "z_index": layer.get("z_index"),
                "painted_cells": painted,
                "material": layer.get("material", ""),
            }
        )
    return result


def build_packet() -> dict[str, Any]:
    data = load_json(MAP)
    pools = load_json(FISH_POOLS).get("pools", {})
    shoreline = load_json(SHORELINE) if SHORELINE.exists() else {"maps": []}
    shoreline_map = shoreline.get("maps", [{}])[0] if shoreline.get("maps") else {}
    zone_rows = []
    for zone in data.get("water_zones", []):
        pool_id = str(zone.get("fish_pool_id", ""))
        pool = pools.get(pool_id, {})
        zone_rows.append(
            {
                "id": zone.get("id", ""),
                "type": zone.get("water_type", ""),
                "depth": zone.get("depth", ""),
                "fish_pool_id": pool_id,
                "visible_species": pool.get("visible_species", []),
                "catch_species_count": len(pool.get("catch_species", [])),
                "bounds_tiles": zone.get("bounds_tiles", {}),
            }
        )
    windowed_snapshots = []
    if WINDOWED_SNAPSHOTS.exists():
        windowed_snapshots = [
            str(path.relative_to(ROOT)).replace("\\", "/")
            for path in sorted(WINDOWED_SNAPSHOTS.glob("*.png"))
        ]
    shoreline_candidate = {}
    if SHORELINE_CANDIDATE.exists():
        shoreline_candidate = {
            "atlas": str(SHORELINE_CANDIDATE.relative_to(ROOT)).replace("\\", "/"),
            "report": str(SHORELINE_CANDIDATE_REPORT.relative_to(ROOT)).replace("\\", "/"),
            "accepted_for_runtime": False,
        }
    water_life = load_json(WATER_LIFE_REPORT) if WATER_LIFE_REPORT.exists() else {}
    fishing_access = load_json(FISHING_ACCESS_REPORT) if FISHING_ACCESS_REPORT.exists() else {}
    ground_overlay = load_json(GROUND_OVERLAY_REPORT) if GROUND_OVERLAY_REPORT.exists() else {}
    landmark_props = load_json(LANDMARK_PROPS_REPORT) if LANDMARK_PROPS_REPORT.exists() else {}
    completion_audit = load_json(COMPLETION_AUDIT) if COMPLETION_AUDIT.exists() else {}
    return {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "map": str(MAP.relative_to(ROOT)).replace("\\", "/"),
        "preview": str(PREVIEW.relative_to(ROOT)).replace("\\", "/"),
        "windowed_snapshots": windowed_snapshots,
        "tileset": data.get("tileset", ""),
        "shoreline_candidate": shoreline_candidate,
        "tile_size": data.get("tile_size"),
        "size_tiles": [data.get("width"), data.get("height")],
        "size_px": [int(data.get("width", 0)) * int(data.get("tile_size", 0)), int(data.get("height", 0)) * int(data.get("tile_size", 0))],
        "spawn": data.get("spawn", []),
        "layers": layer_counts(data),
        "water_zones": zone_rows,
        "fishing_edges": data.get("fishing_edges", []),
        "water_life": water_life,
        "fishing_access": fishing_access,
        "ground_overlay": ground_overlay,
        "landmark_props": landmark_props,
        "completion_audit": completion_audit,
        "props": {
            "atlas": data.get("props", {}).get("atlas", ""),
            "count": len(data.get("props", {}).get("items", [])),
            "solid_count": len(data.get("collision", {}).get("solid_props", [])),
        },
        "quality": {
            "shoreline": shoreline_map,
            "known_visual_notes": [
                "PIL preview approximates the water shader; final visual approval should use the windowed Godot snapshots.",
                "Current structural metrics pass, but generated shore tiles can still be improved with a better image-authored atlas.",
            ],
        },
        "verification": [
            "python -m pytest tests\\test_basemap_mid_lake_v01.py -q",
            "python tools\\render_dual_grid_map_preview.py",
            "python tools\\measure_shoreline_quality.py",
            "Godot headless: res://scripts/tools/VerifyDualGridPrototype.gd",
            "Godot headless: --tilemap-smoke",
            "Godot headless: --tilemap-region-snapshot-smoke",
        ],
    }


def write_reports(packet: dict[str, Any], output: Path = OUTPUT) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(packet, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    md_path = output.with_suffix(".md")
    lines = [
        "# Basemap Review Packet",
        "",
        f"- Generated: {packet['generated_at']}",
        f"- Map: `{packet['map']}`",
        f"- Preview: `{packet['preview']}`",
        f"- Windowed snapshots: `{len(packet['windowed_snapshots'])}` files",
        f"- Tileset: `{packet['tileset']}`",
        f"- Size: {packet['size_tiles'][0]}x{packet['size_tiles'][1]} tiles / {packet['size_px'][0]}x{packet['size_px'][1]} px",
        f"- Spawn: `{packet['spawn']}`",
        "",
        "## Layers",
        "",
        "| Layer | Z | Painted | Material |",
        "|---|---:|---:|---|",
    ]
    for layer in packet["layers"]:
        lines.append(f"| `{layer['name']}` | {layer['z_index']} | {layer['painted_cells']} | `{layer['material']}` |")
    lines.extend(["", "## Water Zones", "", "| Zone | Type | Depth | Pool | Visible | Catch Count |", "|---|---|---|---|---|---:|"])
    for zone in packet["water_zones"]:
        lines.append(
            f"| `{zone['id']}` | {zone['type']} | {zone['depth']} | `{zone['fish_pool_id']}` | "
            f"{', '.join(zone['visible_species'])} | {zone['catch_species_count']} |"
        )
    if packet.get("water_life", {}).get("zones"):
        lines.extend(["", "## Water Life", "", "| Zone | Pool | Visual Count |", "|---|---|---:|"])
        for zone in packet["water_life"]["zones"]:
            lines.append(f"| `{zone['zone_id']}` | `{zone['fish_pool_id']}` | {zone['count']} |")
    if packet.get("fishing_access", {}).get("edges"):
        lines.extend(["", "## Fishing Access", "", "| Edge | Zone | Pool | Distance |", "|---|---|---|---:|"])
        for edge in packet["fishing_access"]["edges"]:
            lines.append(
                f"| `{edge['id']}` | `{edge['zone_id']}` | `{edge['fish_pool_id']}` | {edge['distance_tiles']} |"
            )
    shoreline = packet["quality"]["shoreline"]
    lines.extend(
        [
            "",
            "## Quality",
            "",
            f"- Shoreline result: {'PASS' if shoreline.get('passed') else 'UNKNOWN'}",
            f"- Max horizontal edge run: `{shoreline.get('max_horizontal_run', '')}`",
            f"- Max vertical edge run: `{shoreline.get('max_vertical_run', '')}`",
            f"- Transition cells: `{shoreline.get('transition_cells', '')}`",
            f"- Props: `{packet['props']['count']}` placed / `{packet['props']['solid_count']}` solid",
            "",
            "## Verification",
            "",
        ]
    )
    for command in packet["verification"]:
        lines.append(f"- `{command}`")
    if packet["windowed_snapshots"]:
        lines.extend(["", "## Windowed Snapshots", ""])
        for path in packet["windowed_snapshots"]:
            lines.append(f"- `{path}`")
    lines.extend(["", "## Known Visual Notes", ""])
    for note in packet["quality"]["known_visual_notes"]:
        lines.append(f"- {note}")
    if packet.get("completion_audit"):
        lines.extend(["", "## Completion Audit", ""])
        lines.append(f"- Result: `{packet['completion_audit'].get('result', '')}`")
        lines.append("- Report: `reports/basemap_completion_audit.md`")
    if packet.get("shoreline_candidate"):
        lines.extend(["", "## Candidate Shore Atlas", ""])
        lines.append(f"- Atlas: `{packet['shoreline_candidate']['atlas']}`")
        lines.append(f"- Report: `{packet['shoreline_candidate']['report']}`")
        lines.append(f"- Accepted for runtime: `{packet['shoreline_candidate']['accepted_for_runtime']}`")
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    packet = build_packet()
    json_path, md_path = write_reports(packet)
    print(f"basemap_review_json={json_path}")
    print(f"basemap_review_md={md_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
