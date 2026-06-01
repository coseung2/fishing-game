#!/usr/bin/env python
"""Verify that vertical-slice Godot sprite assets are real raw-frame outputs."""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from tools.audit_godot_assets import DEFAULT_MANIFEST, audit_asset, write_reports as write_asset_audit_reports


REQUIRED_ASSETS = [
    "fish_golden_carp_swim",
    "bobber_basic_bite",
    "aquarium_plant_idle",
    "char_player_cast",
]
OPTIONAL_ASSETS = [
    "fish_carp_swim",
]


def verify_assets(manifest_path: Path, required_assets: list[str] | None = None) -> dict:
    required = required_assets or REQUIRED_ASSETS
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    audited = {key: audit_asset(key, value) for key, value in manifest.items()}
    checks = []
    for key in required:
        item = audited.get(key)
        if item is None:
            checks.append({"asset_key": key, "passed": False, "status": "missing_manifest_entry", "source_type": "missing"})
            continue
        passed = (
            item.get("status") == "ok"
            and item.get("png_exists") is True
            and item.get("source_type") in {"runpod_raw", "raw_frames"}
        )
        checks.append(
            {
                "asset_key": key,
                "passed": passed,
                "status": item.get("status"),
                "source_type": item.get("source_type"),
                "frames": item.get("frames"),
                "warnings": item.get("warnings", []),
            }
        )
    return {
        "passed": all(item["passed"] for item in checks),
        "required_assets": required,
        "optional_assets": OPTIONAL_ASSETS,
        "checks": checks,
        "audited_assets": list(audited.values()),
    }


def write_reports(report: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    lines = [
        "# Vertical Slice Asset Verification",
        "",
        f"- Overall: {'PASS' if report['passed'] else 'FAIL'}",
        "",
        "| asset | result | status | source | frames | warnings |",
        "|---|---|---|---|---:|---|",
    ]
    for item in report["checks"]:
        warnings = "<br>".join(item.get("warnings", [])) if item.get("warnings") else "-"
        lines.append(
            f"| {item['asset_key']} | {'PASS' if item['passed'] else 'FAIL'} | {item.get('status')} | {item.get('source_type')} | {item.get('frames', 0)} | {warnings} |"
        )
    if not report["passed"]:
        lines.extend(
            [
                "",
                "## Next Action",
                "",
                "Run missing RunPod jobs, copy raw PNG frames into `outputs/ltx/raw/*`, then run:",
                "",
                "```powershell",
                "python tools\\process_vertical_slice_assets.py --apply",
                "python tools\\verify_vertical_slice_assets.py --strict",
                "```",
            ]
        )
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Verify vertical-slice sprite assets are non-placeholder raw-frame outputs.")
    parser.add_argument("--manifest", default=str(DEFAULT_MANIFEST))
    parser.add_argument("--output", default=str(ROOT / "reports" / "vertical_slice_asset_verification.json"))
    parser.add_argument("--reports", default=str(ROOT / "reports"), help="Also refresh the general Godot asset audit in this report dir.")
    parser.add_argument("--strict", action="store_true", help="Exit non-zero if required assets are not real raw-frame outputs.")
    args = parser.parse_args()

    report = verify_assets(Path(args.manifest))
    json_path, md_path = write_reports(report, Path(args.output))
    manifest = json.loads(Path(args.manifest).read_text(encoding="utf-8"))
    write_asset_audit_reports([audit_asset(key, value) for key, value in manifest.items()], Path(args.reports))
    print(f"vertical_asset_verification_json={json_path}")
    print(f"vertical_asset_verification_md={md_path}")
    if args.strict and not report["passed"]:
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
