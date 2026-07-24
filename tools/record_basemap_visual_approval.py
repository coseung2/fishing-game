#!/usr/bin/env python
"""Record explicit visual approval or rejection for the current basemap snapshots."""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
from datetime import datetime
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
MAP = ROOT / "godot_fishing_aquarium" / "assets" / "maps" / "basemap_mid_lake_v01.json"
VISUAL_REVIEW = ROOT / "reports" / "basemap_visual_review.json"
OUTPUT_JSON = ROOT / "reports" / "basemap_visual_approval.json"
OUTPUT_MD = ROOT / "reports" / "basemap_visual_approval.md"
REFRESH_STEPS = [
    "build_basemap_completion_audit.py",
    "build_basemap_review_packet.py",
    "build_basemap_release_manifest.py",
    "build_basemap_visual_approval_checklist.py",
    "build_basemap_visual_approval_board.py",
    "validate_basemap_visual_approval_board.py",
]


def load_json(path: Path) -> dict:
    if not path.exists():
        return {}
    parsed = json.loads(path.read_text(encoding="utf-8"))
    return parsed if isinstance(parsed, dict) else {}


def write_reports(payload: dict) -> None:
    OUTPUT_JSON.parent.mkdir(parents=True, exist_ok=True)
    OUTPUT_JSON.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    lines = [
        "# Basemap Visual Approval",
        "",
        f"- Generated: {payload['generated_at']}",
        f"- Decision: `{payload['decision']}`",
        f"- Approved: {'YES' if payload['approved'] else 'NO'}",
        f"- Reviewer: `{payload['reviewer']}`",
        f"- Fresh: {'YES' if payload['fresh'] else 'NO'}",
        f"- Map: `{payload['map']}`",
        f"- Contact sheet: `{payload['contact_sheet']}`",
        "",
        "## Note",
        "",
        payload["note"],
    ]
    if payload.get("warnings"):
        lines.extend(["", "## Warnings", ""])
        lines.extend(f"- {warning}" for warning in payload["warnings"])
    OUTPUT_MD.write_text("\n".join(lines) + "\n", encoding="utf-8")


def refresh_reports() -> list[dict]:
    results = []
    for script in REFRESH_STEPS:
        command = [sys.executable, str(ROOT / "tools" / script)]
        completed = subprocess.run(command, cwd=ROOT, capture_output=True, text=True)
        results.append(
            {
                "script": script,
                "command": command,
                "returncode": completed.returncode,
                "passed": completed.returncode == 0,
                "stdout": completed.stdout[-2000:].strip(),
                "stderr": completed.stderr[-2000:].strip(),
            }
        )
    return results


def main() -> int:
    parser = argparse.ArgumentParser(description="Record explicit approval/rejection for the current basemap visual packet.")
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--approve", action="store_true", help="Approve the current basemap visual review packet.")
    group.add_argument("--reject", action="store_true", help="Reject the current basemap visual review packet.")
    parser.add_argument("--reviewer", required=True, help="Who made the visual decision.")
    parser.add_argument("--note", required=True, help="Concrete visual review note. Do not leave this generic.")
    args = parser.parse_args()

    visual_review = load_json(VISUAL_REVIEW)
    if not visual_review:
        raise FileNotFoundError(f"missing visual review packet: {VISUAL_REVIEW}")
    map_mtime = MAP.stat().st_mtime
    stale = []
    for snapshot in visual_review.get("snapshots", []):
        if float(snapshot.get("mtime", 0.0) or 0.0) < map_mtime:
            stale.append(str(snapshot.get("name", "")))
    warnings = []
    if visual_review.get("result") != "VISUAL_REVIEW_READY":
        warnings.append("visual review packet is not ready")
    if stale:
        warnings.append(f"stale snapshots: {', '.join(stale)}")
    fresh = not warnings
    approved = bool(args.approve and fresh)
    decision = "APPROVED" if approved else ("STALE_APPROVAL" if args.approve else "REJECTED")
    payload = {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "decision": decision,
        "approved": approved,
        "fresh": fresh,
        "reviewer": args.reviewer.strip(),
        "note": args.note.strip(),
        "map": str(MAP.relative_to(ROOT)).replace("\\", "/"),
        "map_mtime": map_mtime,
        "visual_review": str(VISUAL_REVIEW.relative_to(ROOT)).replace("\\", "/"),
        "contact_sheet": str(visual_review.get("contact_sheet", "")),
        "snapshot_mtimes": {
            str(snapshot.get("name", "")): float(snapshot.get("mtime", 0.0) or 0.0)
            for snapshot in visual_review.get("snapshots", [])
        },
        "warnings": warnings,
        "refresh_steps": [],
    }
    write_reports(payload)
    refresh_results = refresh_reports()
    payload["refresh_steps"] = refresh_results
    payload["refresh_passed"] = all(step["passed"] for step in refresh_results)
    write_reports(payload)
    print(f"basemap_visual_approval_json={OUTPUT_JSON}")
    print(f"basemap_visual_approval_md={OUTPUT_MD}")
    print(f"decision={decision}")
    return 0 if ((not args.approve or approved) and payload["refresh_passed"]) else 1


if __name__ == "__main__":
    raise SystemExit(main())
