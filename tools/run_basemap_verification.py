#!/usr/bin/env python
"""Run the current basemap-only verification gate."""

from __future__ import annotations

import argparse
import shutil
import sys
from pathlib import Path

from run_verification import DEFAULT_GODOT, GODOT_ROOT, ROOT, run_step, write_reports


def build_steps(godot: Path) -> list[list]:
    snapshot_dir = str((ROOT / "reports" / "basemap_windowed_snapshots")).replace("\\", "/")
    return [
        ["basemap_preview_render", [sys.executable, str(ROOT / "tools" / "render_dual_grid_map_preview.py")]],
        ["basemap_shoreline_quality", [sys.executable, str(ROOT / "tools" / "measure_shoreline_quality.py")]],
        ["basemap_fishing_access", [sys.executable, str(ROOT / "tools" / "build_basemap_fishing_access_report.py")]],
        ["godot_tilemap_smoke", [str(godot), "--headless", "--path", str(GODOT_ROOT), "--", "--tilemap-smoke"]],
        [
            "godot_walkability_rule_smoke",
            [str(godot), "--headless", "--path", str(GODOT_ROOT), "--", "--walkability-rule-smoke"],
        ],
        [
            "godot_fishing_hotspot_smoke",
            [str(godot), "--headless", "--path", str(GODOT_ROOT), "--", "--fishing-hotspot-smoke"],
        ],
        [
            "godot_tilemap_region_snapshot_smoke",
            [str(godot), "--path", str(GODOT_ROOT), "--", "--tilemap-region-snapshot-smoke", f"--snapshot-dir={snapshot_dir}"],
        ],
        ["basemap_visual_review", [sys.executable, str(ROOT / "tools" / "build_basemap_visual_review.py")]],
        ["basemap_completion_audit", [sys.executable, str(ROOT / "tools" / "build_basemap_completion_audit.py")]],
        ["basemap_review_packet", [sys.executable, str(ROOT / "tools" / "build_basemap_review_packet.py")]],
        ["basemap_release_manifest", [sys.executable, str(ROOT / "tools" / "build_basemap_release_manifest.py")]],
        ["basemap_visual_approval_checklist", [sys.executable, str(ROOT / "tools" / "build_basemap_visual_approval_checklist.py")]],
        ["basemap_visual_approval_board", [sys.executable, str(ROOT / "tools" / "build_basemap_visual_approval_board.py")]],
        ["basemap_visual_approval_board_validation", [sys.executable, str(ROOT / "tools" / "validate_basemap_visual_approval_board.py")]],
        ["basemap_contract", [sys.executable, "-m", "pytest", "tests/test_basemap_mid_lake_v01.py", "-q"]],
        [
            "godot_dual_grid_prototype_smoke",
            [
                str(godot),
                "--headless",
                "--path",
                str(GODOT_ROOT),
                "--script",
                "res://scripts/tools/VerifyDualGridPrototype.gd",
            ],
        ],
    ]


def main() -> int:
    parser = argparse.ArgumentParser(description="Run only the generated raster basemap verification gate.")
    parser.add_argument("--godot", default=str(DEFAULT_GODOT))
    parser.add_argument("--reports", default=str(ROOT / "reports"))
    args = parser.parse_args()

    steps = []
    for step in build_steps(Path(args.godot)):
        name, command = step
        result = run_step(name, command)
        steps.append(result)
        print(f"{name}: {'PASS' if result['passed'] else 'FAIL'}")

    reports_dir = Path(args.reports)
    temp_reports_dir = reports_dir / "_basemap_verification_tmp"
    if temp_reports_dir.exists():
        shutil.rmtree(temp_reports_dir)
    json_path, md_path = write_reports(steps, temp_reports_dir)
    basemap_json = reports_dir / "basemap_verification_summary.json"
    basemap_md = reports_dir / "basemap_verification_summary.md"
    json_path.replace(basemap_json)
    md_path.replace(basemap_md)
    shutil.rmtree(temp_reports_dir)

    passed = all(step["passed"] for step in steps)
    print(f"basemap_verification_summary: {basemap_json}")
    print(f"basemap_verification_summary_md: {basemap_md}")
    return 0 if passed else 1


if __name__ == "__main__":
    raise SystemExit(main())
