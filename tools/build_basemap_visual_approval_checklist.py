#!/usr/bin/env python
"""Build a concise human visual-approval checklist for the current basemap."""

from __future__ import annotations

import json
from datetime import datetime
from pathlib import Path
from typing import Any


ROOT = Path(__file__).resolve().parents[1]
REPORTS = ROOT / "reports"
MANIFEST = REPORTS / "basemap_release_manifest.json"
VISUAL_REVIEW = REPORTS / "basemap_visual_review.json"
OUTPUT_JSON = REPORTS / "basemap_visual_approval_checklist.json"
OUTPUT_MD = REPORTS / "basemap_visual_approval_checklist.md"


CHECKLIST = [
    {
        "key": "overall_read",
        "label": "Does the full view read as a usable first in-game map?",
        "look_at": "reports/basemap_windowed_snapshots/02_basemap_full.png",
    },
    {
        "key": "water_and_shore",
        "label": "Do water and shore read as terrain before they read as a 16px grid?",
        "look_at": "reports/basemap_windowed_snapshots/02_basemap_lake.png",
    },
    {
        "key": "fishing_points",
        "label": "Are the sign, dock, and reed landmarks readable at all three fishing points?",
        "look_at": "reports/basemap_windowed_snapshots/02_basemap_lake.png",
    },
    {
        "key": "fish_zone_hint",
        "label": "Do lake, river, and pond areas show water-life hints without confusing catch pools?",
        "look_at": "reports/basemap_windowed_snapshots/02_basemap_pond.png",
    },
    {
        "key": "spawn_route",
        "label": "From spawn, can the player understand path, water, and fishing direction?",
        "look_at": "reports/basemap_windowed_snapshots/02_basemap_spawn_path.png",
    },
    {
        "key": "hud_not_blocking",
        "label": "Does the HUD avoid blocking map reading and fishing-point recognition?",
        "look_at": "reports/basemap_visual_review_contact.png",
    },
]


def load_json(path: Path) -> dict[str, Any]:
    if not path.exists():
        return {}
    parsed = json.loads(path.read_text(encoding="utf-8"))
    return parsed if isinstance(parsed, dict) else {}


def main() -> int:
    manifest = load_json(MANIFEST)
    visual = load_json(VISUAL_REVIEW)
    missing = [item["look_at"] for item in CHECKLIST if not (ROOT / item["look_at"]).exists()]
    status = "READY" if manifest.get("status") == "REVIEW_READY" and visual.get("result") == "VISUAL_REVIEW_READY" and not missing else "INCOMPLETE"
    payload = {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "status": status,
        "manifest": str(MANIFEST.relative_to(ROOT)).replace("\\", "/"),
        "contact_sheet": visual.get("contact_sheet", "reports/basemap_visual_review_contact.png"),
        "checklist": CHECKLIST,
        "missing": missing,
        "approve_command": manifest.get(
            "approval_command",
            'python tools\\record_basemap_visual_approval.py --approve --reviewer "user" --note "base map v1 approved"',
        ),
        "reject_command": 'python tools\\record_basemap_visual_approval.py --reject --reviewer "user" --note "describe what needs another art pass"',
    }
    OUTPUT_JSON.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    lines = [
        "# Basemap Visual Approval Checklist",
        "",
        f"- Generated: {payload['generated_at']}",
        f"- Status: `{payload['status']}`",
        f"- Contact sheet: `{payload['contact_sheet']}`",
        "",
        "## Checklist",
        "",
    ]
    for item in CHECKLIST:
        lines.append(f"- [ ] `{item['key']}` {item['label']}  ")
        lines.append(f"  Look at: `{item['look_at']}`")
    lines.extend(
        [
            "",
            "## Approve",
            "",
            "```powershell",
            payload["approve_command"],
            "```",
            "",
            "## Reject",
            "",
            "```powershell",
            payload["reject_command"],
            "```",
        ]
    )
    if missing:
        lines.extend(["", "## Missing Evidence", ""])
        lines.extend(f"- `{path}`" for path in missing)
    OUTPUT_MD.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"basemap_visual_approval_checklist_json={OUTPUT_JSON}")
    print(f"basemap_visual_approval_checklist_md={OUTPUT_MD}")
    print(f"status={status}")
    return 0 if status == "READY" else 1


if __name__ == "__main__":
    raise SystemExit(main())
