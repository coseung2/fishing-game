#!/usr/bin/env python
"""Build a compact source-of-truth manifest for the current basemap release candidate."""

from __future__ import annotations

import json
from datetime import datetime
from pathlib import Path
from typing import Any


ROOT = Path(__file__).resolve().parents[1]
REPORTS = ROOT / "reports"
MAP = ROOT / "godot_fishing_aquarium" / "assets" / "maps" / "basemap_mid_lake_v01.json"
REVIEW_PACKET = REPORTS / "basemap_review_packet.json"
COMPLETION_AUDIT = REPORTS / "basemap_completion_audit.json"
VERIFICATION = REPORTS / "basemap_verification_summary.json"
VISUAL_REVIEW = REPORTS / "basemap_visual_review.json"
FISHING_LANDMARKS = REPORTS / "basemap_fishing_landmarks_report.json"
OUTPUT_JSON = REPORTS / "basemap_release_manifest.json"
OUTPUT_MD = REPORTS / "basemap_release_manifest.md"


def load_json(path: Path) -> dict[str, Any]:
    if not path.exists():
        return {}
    parsed = json.loads(path.read_text(encoding="utf-8"))
    return parsed if isinstance(parsed, dict) else {}


def rel(path: Path) -> str:
    return str(path.relative_to(ROOT)).replace("\\", "/")


def main() -> int:
    data = load_json(MAP)
    review = load_json(REVIEW_PACKET)
    audit = load_json(COMPLETION_AUDIT)
    verification = load_json(VERIFICATION)
    visual = load_json(VISUAL_REVIEW)
    landmarks = load_json(FISHING_LANDMARKS)
    props = data.get("props", {}).get("items", [])
    solid_props = data.get("collision", {}).get("solid_props", [])

    manifest = {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "name": data.get("name", "basemap_mid_lake_v01"),
        "status": "REVIEW_READY" if audit.get("result") == "REVIEW_READY" and verification.get("passed") is True else "INCOMPLETE",
        "map": rel(MAP),
        "tile_size": data.get("tile_size"),
        "size_tiles": [data.get("width"), data.get("height")],
        "size_px": [int(data.get("width", 0)) * int(data.get("tile_size", 0)), int(data.get("height", 0)) * int(data.get("tile_size", 0))],
        "spawn": data.get("spawn"),
        "assets": {
            "terrain_atlas": data.get("tileset"),
            "terrain_atlas_file": "godot_fishing_aquarium/assets/tilesets/basemap_raw_atlas_v12_16px.png",
            "ground_overlay": "godot_fishing_aquarium/assets/tilesets/basemap_ground_overlay_v01.png",
            "water_overlay": "godot_fishing_aquarium/assets/tilesets/basemap_water_overlay_v03.png",
            "prop_atlas": data.get("props", {}).get("atlas", ""),
            "fish_pools": "godot_fishing_aquarium/assets/data/fish_pools_basemap_v01.json",
        },
        "layers": review.get("layers", []),
        "water_zones": review.get("water_zones", []),
        "fishing_edges": review.get("fishing_edges", []),
        "counts": {
            "props": len(props),
            "solid_props": len(solid_props),
            "shore_detail": next((layer.get("painted_cells", 0) for layer in review.get("layers", []) if layer.get("name") == "shore_detail_overlay"), 0),
            "water_life": next((layer.get("painted_cells", 0) for layer in review.get("layers", []) if layer.get("name") == "water_life_overlay"), 0),
            "fishing_landmarks": landmarks.get("added_props", 0),
        },
        "quality": {
            "verification_passed": verification.get("passed") is True,
            "completion_result": audit.get("result", ""),
            "visual_review_result": visual.get("result", ""),
            "hard_failures": audit.get("hard_failures", []),
            "visual_approval": next((item.get("status") for item in audit.get("items", []) if item.get("key") == "visual_approval"), ""),
        },
        "reports": {
            "review_packet": rel(REVIEW_PACKET),
            "completion_audit": rel(COMPLETION_AUDIT),
            "verification_summary": rel(VERIFICATION),
            "visual_review": rel(VISUAL_REVIEW),
            "visual_contact_sheet": visual.get("contact_sheet", "reports/basemap_visual_review_contact.png"),
            "visual_approval_checklist": "reports/basemap_visual_approval_checklist.md",
            "visual_approval_board": "reports/basemap_visual_approval_board.html",
            "visual_approval_board_validation": "reports/basemap_visual_approval_board_validation.md",
            "fishing_access": "reports/basemap_fishing_access_report.json",
            "fishing_landmarks": rel(FISHING_LANDMARKS),
        },
        "approval_command": 'python tools\\record_basemap_visual_approval.py --approve --reviewer "user" --note "base map v1 approved"',
    }
    OUTPUT_JSON.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    lines = [
        "# Basemap Release Manifest",
        "",
        f"- Generated: {manifest['generated_at']}",
        f"- Status: `{manifest['status']}`",
        f"- Map: `{manifest['map']}`",
        f"- Size: `{manifest['size_tiles'][0]}x{manifest['size_tiles'][1]}` tiles / `{manifest['size_px'][0]}x{manifest['size_px'][1]}` px",
        f"- Terrain atlas: `{manifest['assets']['terrain_atlas_file']}`",
        f"- Water overlay: `{manifest['assets']['water_overlay']}`",
        f"- Props: `{manifest['counts']['props']}` placed / `{manifest['counts']['solid_props']}` solid",
        f"- Water zones: `{len(manifest['water_zones'])}`",
        f"- Fishing edges: `{len(manifest['fishing_edges'])}`",
        f"- Visual approval: `{manifest['quality']['visual_approval']}`",
        "",
        "## Reports",
        "",
    ]
    for label, path in manifest["reports"].items():
        lines.append(f"- `{label}`: `{path}`")
    lines.extend(["", "## Approval Command", "", "```powershell", manifest["approval_command"], "```"])
    OUTPUT_MD.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"basemap_release_manifest_json={OUTPUT_JSON}")
    print(f"basemap_release_manifest_md={OUTPUT_MD}")
    print(f"status={manifest['status']}")
    return 0 if manifest["status"] == "REVIEW_READY" else 1


if __name__ == "__main__":
    raise SystemExit(main())
