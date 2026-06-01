#!/usr/bin/env python
"""Process ready RunPod raw frames and verify Godot vertical-slice assets."""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
from datetime import datetime
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from tools.check_runpod_asset_readiness import build_report as build_readiness_report
from tools.process_vertical_slice_assets import ASSET_JOBS, build_command, existing_input
from tools.verify_vertical_slice_assets import verify_assets, write_reports as write_vertical_reports
from tools.audit_godot_assets import DEFAULT_MANIFEST


DEFAULT_OUTPUT = ROOT / "reports" / "runpod_asset_finalize.json"


def selected_jobs(only: str = "") -> list[dict]:
    requested = {item.strip() for item in only.split(",") if item.strip()}
    return [job for job in ASSET_JOBS if not requested or str(job["name"]) in requested]


def finalize_assets(apply: bool = False, only: str = "") -> dict:
    processed = []
    skipped = []
    failed = []
    commands = []
    for job in selected_jobs(only):
        input_path = existing_input(job)
        if input_path is None:
            skipped.append({"name": job["name"], "reason": "missing_raw_frames", "expected": job["input"]})
            continue
        command = build_command(job, input_path)
        commands.append({"name": job["name"], "command": command})
        if apply:
            completed = subprocess.run(command, cwd=ROOT, text=True, capture_output=True)
            item = {
                "name": job["name"],
                "returncode": completed.returncode,
                "stdout": completed.stdout.strip(),
                "stderr": completed.stderr.strip(),
            }
            if completed.returncode == 0:
                processed.append(item)
            else:
                failed.append(item)
        else:
            processed.append({"name": job["name"], "returncode": None, "stdout": "dry-run", "stderr": ""})

    readiness = build_readiness_report()
    vertical = verify_assets(DEFAULT_MANIFEST)
    write_vertical_reports(vertical, ROOT / "reports" / "vertical_slice_asset_verification.json")
    strict_ready = not failed and not skipped and bool(vertical["passed"])
    if strict_ready:
        next_action = "Run python tools\\inspect_sprite_quality.py --strict, then run python tools\\run_verification.py --strict-assets --assert-targets --strict-completion after real-input sessions and reviews are ready."
    elif skipped:
        skipped_names = ", ".join(str(item["name"]) for item in skipped)
        next_action = f"Download/import missing raw PNG frames for: {skipped_names}. Then rerun python tools\\receive_runpod_assets.py --source <downloaded_runpod_zip_or_folder> --apply --strict."
    elif failed:
        failed_names = ", ".join(str(item["name"]) for item in failed)
        next_action = f"Fix failed sprite processing jobs: {failed_names}. Inspect command stderr above, then rerun finalize or receive with --strict."
    else:
        next_action = "Inspect reports/vertical_slice_asset_verification.md and reports/godot_asset_audit.md before continuing."
    return {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "applied": apply,
        "strict_ready": strict_ready,
        "next_action": next_action,
        "processed": processed,
        "skipped": skipped,
        "failed": failed,
        "commands": commands,
        "readiness": readiness,
        "vertical_asset_verification_passed": vertical["passed"],
        "vertical_asset_checks": vertical["checks"],
    }


def write_reports(report: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    lines = [
        "# RunPod Asset Finalize",
        "",
        f"- Generated: {report['generated_at']}",
        f"- Applied: {'YES' if report['applied'] else 'NO'}",
        f"- Processed: {len(report['processed'])}",
        f"- Skipped: {len(report['skipped'])}",
        f"- Failed: {len(report['failed'])}",
        f"- Vertical asset verification: {'PASS' if report['vertical_asset_verification_passed'] else 'FAIL'}",
        f"- Strict ready: {'YES' if report.get('strict_ready') else 'NO'}",
        f"- Next action: {report.get('next_action', '')}",
        "",
        "## Processed",
    ]
    if report["processed"]:
        for item in report["processed"]:
            lines.append(f"- {item['name']} returncode={item['returncode']}")
    else:
        lines.append("- none")
    lines.extend(["", "## Skipped"])
    if report["skipped"]:
        for item in report["skipped"]:
            lines.append(f"- {item['name']}: {item['reason']} ({item['expected']})")
    else:
        lines.append("- none")
    lines.extend(["", "## Failed"])
    if report["failed"]:
        for item in report["failed"]:
            lines.append(f"- {item['name']}: returncode={item['returncode']}")
    else:
        lines.append("- none")
    lines.extend(["", "## Commands", ""])
    for item in report["commands"]:
        lines.append("```powershell")
        lines.append(" ".join(f'"{part}"' if " " in str(part) else str(part) for part in item["command"]))
        lines.append("```")
    lines.extend(["", "## Vertical Asset Checks", "", "| asset | result | status | source |", "|---|---|---|---|"])
    for item in report["vertical_asset_checks"]:
        lines.append(f"| {item['asset_key']} | {'PASS' if item['passed'] else 'FAIL'} | {item.get('status')} | {item.get('source_type')} |")
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Process ready RunPod raw frames and verify vertical-slice assets.")
    parser.add_argument("--apply", action="store_true", help="Actually process ready assets. Without this, dry-run only.")
    parser.add_argument("--only", default="", help="Comma-separated asset names.")
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT))
    parser.add_argument("--strict", action="store_true", help="Fail if processing fails, assets are skipped, or required assets are still placeholders.")
    args = parser.parse_args()

    report = finalize_assets(args.apply, args.only)
    json_path, md_path = write_reports(report, Path(args.output))
    print(f"runpod_finalize_json={json_path}")
    print(f"runpod_finalize_md={md_path}")
    if args.strict and (report["failed"] or report["skipped"] or not report["vertical_asset_verification_passed"]):
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
