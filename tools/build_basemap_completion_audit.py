#!/usr/bin/env python
"""Build a requirement-level completion audit for the current basemap."""

from __future__ import annotations

import json
from pathlib import Path
from typing import Any


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
REPORTS = ROOT / "reports"
MAP = GODOT / "assets" / "maps" / "basemap_mid_lake_v01.json"
REVIEW = REPORTS / "basemap_review_packet.json"
SHORELINE = REPORTS / "shoreline_quality_report.json"
ACCESS = REPORTS / "basemap_fishing_access_report.json"
WATER_LIFE = REPORTS / "basemap_water_life_report.json"
ATLAS_V12_REPORT = REPORTS / "basemap_raw_atlas_v12_report.json"
GROUND_OVERLAY_REPORT = REPORTS / "basemap_ground_overlay_report.json"
LANDMARK_PROPS_REPORT = REPORTS / "basemap_landmark_props_report.json"
FISHING_LANDMARKS_REPORT = REPORTS / "basemap_fishing_landmarks_report.json"
VISUAL_REVIEW = REPORTS / "basemap_visual_review.json"
VISUAL_APPROVAL = REPORTS / "basemap_visual_approval.json"
OUTPUT_JSON = REPORTS / "basemap_completion_audit.json"
OUTPUT_MD = REPORTS / "basemap_completion_audit.md"


def load_json(path: Path) -> dict[str, Any]:
    return json.loads(path.read_text(encoding="utf-8"))


def status(passed: bool, review: bool = False) -> str:
    if review:
        return "REVIEW"
    return "PASS" if passed else "FAIL"


def item(key: str, label: str, state: str, evidence: list[str], note: str = "") -> dict[str, Any]:
    return {"key": key, "label": label, "status": state, "evidence": evidence, "note": note}


def main() -> int:
    data = load_json(MAP)
    review = load_json(REVIEW) if REVIEW.exists() else {}
    shoreline = load_json(SHORELINE) if SHORELINE.exists() else {}
    access = load_json(ACCESS) if ACCESS.exists() else {}
    water_life = load_json(WATER_LIFE) if WATER_LIFE.exists() else {}
    atlas_v12 = load_json(ATLAS_V12_REPORT) if ATLAS_V12_REPORT.exists() else {}
    ground_overlay = load_json(GROUND_OVERLAY_REPORT) if GROUND_OVERLAY_REPORT.exists() else {}
    landmark_props = load_json(LANDMARK_PROPS_REPORT) if LANDMARK_PROPS_REPORT.exists() else {}
    fishing_landmarks = load_json(FISHING_LANDMARKS_REPORT) if FISHING_LANDMARKS_REPORT.exists() else {}
    visual_review = load_json(VISUAL_REVIEW) if VISUAL_REVIEW.exists() else {}
    visual_approval = load_json(VISUAL_APPROVAL) if VISUAL_APPROVAL.exists() else {}
    layers = {layer["name"]: layer for layer in data["layers"]}
    props = data.get("props", {}).get("items", [])
    solid_props = data.get("collision", {}).get("solid_props", [])
    snapshots = review.get("windowed_snapshots", [])
    audit_items = [
        item(
            "runtime_map",
            "Runtime map is the promoted basemap",
            status(data.get("map_role") == "base_map" and data.get("name") == "basemap_mid_lake_v01"),
            [str(MAP.relative_to(ROOT)).replace("\\", "/")],
            f"tileset={data.get('tileset')}",
        ),
        item(
            "viewport_coverage",
            "Map covers the default 1366x768 viewport",
            status(int(data["width"]) * int(data["tile_size"]) >= 1366 and int(data["height"]) * int(data["tile_size"]) >= 768),
            [str(MAP.relative_to(ROOT)).replace("\\", "/"), "reports/basemap_windowed_snapshots/02_basemap_lake.png"],
            f"{data['width']}x{data['height']} tiles / {data['width'] * data['tile_size']}x{data['height'] * data['tile_size']} px",
        ),
        item(
            "layer_contract",
            "Four-layer tile contract is present",
            status(list(layers) == ["ground", "water_base", "shore_detail_overlay", "water_life_overlay"]),
            [str(MAP.relative_to(ROOT)).replace("\\", "/")],
            ", ".join(layers.keys()),
        ),
        item(
            "image_generated_atlas",
            "Runtime atlas uses image-generated raster v12",
            status(data.get("tileset") == "res://assets/tilesets/basemap_raw_atlas_v12_16px.png" and atlas_v12.get("accepted_for_runtime") is True),
            ["godot_fishing_aquarium/assets/tilesets/basemap_raw_atlas_v12_16px.png", "reports/basemap_raw_atlas_v12_report.json"],
            "v12 keeps generated raster semantics and flattens broad fill repetition for map-scale readability.",
        ),
        item(
            "water_overlay",
            "Water texture uses stable fill plus repeated overlay",
            status(layers["water_base"].get("material") == "repeated_water_overlay" and layers["water_base"].get("overlay_texture", "").endswith("basemap_water_overlay_v03.png")),
            [str(MAP.relative_to(ROOT)).replace("\\", "/"), "godot_fishing_aquarium/assets/tilesets/basemap_water_overlay_v03.png"],
            "Water fill remains stable; broad variation is overlay-driven with subtle shader drift.",
        ),
        item(
            "ground_overlay",
            "Ground texture uses a larger raster overlay to reduce broad repetition",
            status(
                layers["ground"].get("material") == "repeated_texture_overlay"
                and layers["ground"].get("overlay_texture", "").endswith("basemap_ground_overlay_v01.png")
                and ground_overlay.get("accepted_for_runtime") is True
            ),
            [str(MAP.relative_to(ROOT)).replace("\\", "/"), "godot_fishing_aquarium/assets/tilesets/basemap_ground_overlay_v01.png", "reports/basemap_ground_overlay_report.json"],
            "Ground overlay is visual-only and does not change collision, zones, or tile ids.",
        ),
        item(
            "shoreline_quality",
            "Structural shoreline quality gate passes",
            status(bool(shoreline.get("maps", [{}])[0].get("passed"))),
            ["reports/shoreline_quality_report.json", "reports/shoreline_quality_report.md"],
            f"transition_cells={shoreline.get('maps', [{}])[0].get('transition_cells')}",
        ),
        item(
            "fish_pool_zones",
            "Lake, river, and pond zones resolve to fish pools",
            status({zone.get("fish_pool_id") for zone in data.get("water_zones", [])} == {"base_lake_mixed", "base_river_shallow", "base_pond_shallow"}),
            [str(MAP.relative_to(ROOT)).replace("\\", "/"), "godot_fishing_aquarium/assets/data/fish_pools_basemap_v01.json"],
            f"zones={len(data.get('water_zones', []))}",
        ),
        item(
            "water_life",
            "Visual water-life overlay is distributed per water zone",
            status(sum(zone.get("count", 0) for zone in water_life.get("zones", [])) == 26 and len(water_life.get("zones", [])) == 3),
            ["reports/basemap_water_life_report.json"],
            "Visible water life is suggestive; catch species come from fish_pool_id.",
        ),
        item(
            "fishing_access",
            "Spawn can reach every fishing edge",
            status(access.get("passed") is True and len(access.get("edges", [])) == 3),
            ["reports/basemap_fishing_access_report.json", "reports/basemap_fishing_access_overlay.png"],
            f"max_distance={max([edge.get('distance_tiles', 0) for edge in access.get('edges', [])] or [0])}",
        ),
        item(
            "prop_dressing",
            "Generated prop atlas dressing, fishing landmarks, and solid props are present",
            status(
                len(props) >= 60
                and len(solid_props) >= 40
                and landmark_props.get("accepted_for_runtime") is True
                and fishing_landmarks.get("accepted_for_runtime") is True
            ),
            [
                str(MAP.relative_to(ROOT)).replace("\\", "/"),
                "reports/basemap_landmark_props_report.json",
                "reports/basemap_fishing_landmarks_report.json",
                "godot_fishing_aquarium/assets/props/basemap_props_v02.png",
            ],
            f"props={len(props)}, solid={len(solid_props)}",
        ),
        item(
            "windowed_snapshots",
            "Windowed Godot snapshot evidence exists",
            status(len(snapshots) >= 4 and all((ROOT / path).exists() for path in snapshots)),
            snapshots,
            "Use snapshots for visual review; headless checks are integration gates.",
        ),
        item(
            "visual_review_packet",
            "Windowed snapshot visual review packet is ready",
            status(visual_review.get("result") == "VISUAL_REVIEW_READY" and not visual_review.get("hard_failures")),
            ["reports/basemap_visual_review.json", "reports/basemap_visual_review_contact.png"],
            "Includes off-map void check across all review snapshots.",
        ),
        item(
            "visual_approval",
            "Explicit visual approval for final art polish",
            "PASS" if visual_approval.get("approved") is True and visual_approval.get("fresh") is True else "REVIEW",
            ["reports/basemap_visual_approval.json", "reports/basemap_windowed_snapshots/02_basemap_lake.png", "reports/basemap_mid_lake_preview_v01.png"],
            (
                "Approved by %s: %s" % (visual_approval.get("reviewer", ""), visual_approval.get("note", ""))
                if visual_approval.get("approved") is True and visual_approval.get("fresh") is True
                else "Remaining judgment item: run tools/record_basemap_visual_approval.py after human visual review."
            ),
        ),
    ]
    passed = all(row["status"] in {"PASS", "REVIEW"} for row in audit_items)
    hard_failures = [row for row in audit_items if row["status"] == "FAIL"]
    payload = {
        "map": str(MAP.relative_to(ROOT)).replace("\\", "/"),
        "result": "REVIEW_READY" if passed and not hard_failures else "FAIL",
        "hard_failures": [row["key"] for row in hard_failures],
        "items": audit_items,
    }
    OUTPUT_JSON.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    lines = ["# Basemap Completion Audit", "", f"- Map: `{payload['map']}`", f"- Result: `{payload['result']}`", ""]
    lines.extend(["| Key | Status | Evidence | Note |", "|---|---|---|---|"])
    for row in audit_items:
        evidence = "<br>".join(f"`{path}`" for path in row["evidence"][:3])
        lines.append(f"| `{row['key']}` | {row['status']} | {evidence} | {row['note']} |")
    OUTPUT_MD.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"basemap_completion_audit_json={OUTPUT_JSON}")
    print(f"basemap_completion_audit_md={OUTPUT_MD}")
    print(f"result={payload['result']}")
    return 0 if not hard_failures else 1


if __name__ == "__main__":
    raise SystemExit(main())
