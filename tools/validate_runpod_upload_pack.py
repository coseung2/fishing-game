#!/usr/bin/env python
"""Validate the single RunPod upload pack before handing it to RunPod."""

from __future__ import annotations

import argparse
import hashlib
import json
import zipfile
from datetime import datetime
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
DEFAULT_PACK = ROOT / "runpod_jobs" / "upload_pack" / "runpod_upload_pack.zip"
DEFAULT_REPORT = ROOT / "reports" / "runpod_upload_pack_validation.json"

REQUIRED_ENTRIES = {
    "START_HERE.md",
    "RUNPOD_OPERATOR_CHECKLIST.md",
    "RUNPOD_TERMINAL_COMMANDS.md",
    "vertical_slice_assets.zip",
    "runpod_custom_nodes.zip",
}


def display_path(path: Path) -> str:
    try:
        return str(path.relative_to(ROOT))
    except ValueError:
        return str(path)


def read_zip_text(archive: zipfile.ZipFile, name: str) -> str:
    if name not in archive.namelist():
        return ""
    return archive.read(name).decode("utf-8", errors="ignore")


def nested_entries(archive: zipfile.ZipFile, name: str) -> list[str]:
    if name not in archive.namelist():
        return []
    with archive.open(name) as nested_file:
        with zipfile.ZipFile(nested_file) as nested:
            return sorted(nested.namelist())


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def file_info(path: Path) -> dict:
    if not path.exists() or not path.is_file():
        return {"exists": False, "size_bytes": 0, "sha256": ""}
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return {"exists": True, "size_bytes": path.stat().st_size, "sha256": digest.hexdigest()}


def validate_pack(pack_path: Path = DEFAULT_PACK) -> dict:
    report = {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "pack": str(pack_path),
        "pack_exists": pack_path.exists(),
        "entries": [],
        "missing_entries": sorted(REQUIRED_ENTRIES),
        "checks": {},
        "nested": {},
        "passed": False,
    }
    if not pack_path.exists():
        report["checks"] = {"pack_exists": False}
        return report

    with zipfile.ZipFile(pack_path) as archive:
        entries = sorted(archive.namelist())
        entry_set = set(entries)
        start_here = read_zip_text(archive, "START_HERE.md")
        checklist = read_zip_text(archive, "RUNPOD_OPERATOR_CHECKLIST.md")
        terminal_commands = read_zip_text(archive, "RUNPOD_TERMINAL_COMMANDS.md")
        asset_zip_bytes = archive.read("vertical_slice_assets.zip") if "vertical_slice_assets.zip" in entry_set else b""
        custom_nodes_zip_bytes = archive.read("runpod_custom_nodes.zip") if "runpod_custom_nodes.zip" in entry_set else b""
        asset_entries = nested_entries(archive, "vertical_slice_assets.zip")
        custom_node_entries = nested_entries(archive, "runpod_custom_nodes.zip")

    missing = sorted(REQUIRED_ENTRIES - entry_set)
    nested_asset_set = set(asset_entries)
    report.update(
        {
            "entries": entries,
            "missing_entries": missing,
            "pack_info": file_info(pack_path),
            "nested_zip_info": {
                "vertical_slice_assets.zip": {
                    "size_bytes": len(asset_zip_bytes),
                    "sha256": sha256_bytes(asset_zip_bytes) if asset_zip_bytes else "",
                },
                "runpod_custom_nodes.zip": {
                    "size_bytes": len(custom_nodes_zip_bytes),
                    "sha256": sha256_bytes(custom_nodes_zip_bytes) if custom_nodes_zip_bytes else "",
                },
            },
            "nested": {
                "vertical_slice_assets.zip": asset_entries[:20],
                "runpod_custom_nodes.zip": custom_node_entries[:20],
            },
            "checks": {
                "pack_exists": True,
                "required_entries_present": not missing,
                "start_here_mentions_v03_safe": "v03_runpod_safe" in start_here,
                "start_here_warns_raw_png": "raw PNG" in start_here and "MP4" in start_here,
                "start_here_installs_custom_nodes_before_workflows": (
                    "runpod_custom_nodes.zip" in start_here
                    and "custom_nodes/" in start_here
                    and start_here.find("runpod_custom_nodes.zip") < start_here.find("workflows/*_v03_runpod_safe.json")
                ),
                "start_here_has_receiver_command": (
                    "receive_runpod_assets.py" in start_here
                    and "runpod_to_godot_assets.py" not in start_here
                ),
                "start_here_runs_preflight_after_receive": (
                    "receive_runpod_assets.py" in start_here
                    and "manual_playtest_preflight.py --refresh" in start_here
                    and start_here.find("receive_runpod_assets.py") < start_here.find("manual_playtest_preflight.py --refresh")
                ),
                "start_here_lists_required_workflow_checklist": (
                    "Required Workflow Checklist" in start_here
                    and "- [ ]" in start_here
                    and "Preview MP4" in start_here
                ),
                "start_here_lists_file_fingerprints": (
                    "File Fingerprints" in start_here
                    and "sha256" in start_here
                    and "vertical_slice_assets.zip" in start_here
                    and "runpod_custom_nodes.zip" in start_here
                ),
                "start_here_mentions_terminal_commands": "RUNPOD_TERMINAL_COMMANDS.md" in start_here,
                "start_here_lists_required_raw_outputs": (
                    "Required Raw Outputs" in start_here
                    and "frame*.png" in start_here
                    and "need at least" in start_here
                ),
                "operator_checklist_present": "RunPod Operator Checklist" in checklist,
                "operator_checklist_has_copy_sequence": (
                    "Copy/Paste Run Sequence" in checklist
                    and "Local: start or discover RunPod ComfyUI" in checklist
                    and "RunPod ComfyUI: execute required v03 workflows" in checklist
                    and "receive_runpod_assets.py" in checklist
                ),
                "operator_checklist_runs_preflight_before_manual_playtest": (
                    "manual_playtest_preflight.py --refresh" in checklist
                    and (
                        "playtest_cycle.py --clean-instances --watch" in checklist
                        or "run_manual_playtest.py --require-review-before-launch --assert-new" in checklist
                    )
                    and checklist.find("manual_playtest_preflight.py --refresh")
                    < (
                        checklist.find("playtest_cycle.py --clean-instances --watch")
                        if "playtest_cycle.py --clean-instances --watch" in checklist
                        else checklist.find("run_manual_playtest.py --require-review-before-launch --assert-new")
                    )
                ),
                "terminal_commands_install_custom_nodes": (
                    "mkdir -p /workspace/ComfyUI/custom_nodes" in terminal_commands
                    and "unzip -o runpod_custom_nodes.zip" in terminal_commands
                    and "fetch_runpod_object_info.py" in terminal_commands
                ),
                "terminal_commands_list_v03_workflows": (
                    "vertical_slice_assets/workflows" in terminal_commands
                    and "*_v03_runpod_safe.json" in terminal_commands
                ),
                "asset_zip_has_manifest": "RUNPOD_JOB_MANIFEST.json" in nested_asset_set,
                "asset_zip_has_readme": "README.md" in nested_asset_set,
                "asset_zip_has_workflows": any(item.startswith("workflows/") and item.endswith(".json") for item in nested_asset_set),
                "asset_zip_has_no_doubled_runpod_safe_workflows": not any(
                    "_v03_runpod_safe_v03_runpod_safe" in item for item in nested_asset_set
                ),
                "asset_zip_has_source_images": any(item.startswith("source_images/") and item.endswith(".png") for item in nested_asset_set),
                "custom_nodes_zip_not_empty": bool(custom_node_entries),
            },
        }
    )
    report["passed"] = all(report["checks"].values())
    return report


def write_reports(report: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    lines = [
        "# RunPod Upload Pack Validation",
        "",
        f"- Generated: {report['generated_at']}",
        f"- Pack: `{report['pack']}`",
        f"- Exists: {'YES' if report.get('pack_exists') else 'NO'}",
        f"- Pack size/sha256: {report.get('pack_info', {}).get('size_bytes', 0)} / `{report.get('pack_info', {}).get('sha256', '')}`",
        f"- Overall: {'PASS' if report.get('passed') else 'FAIL'}",
        "",
        "## Checks",
        "",
    ]
    for name, passed in report.get("checks", {}).items():
        lines.append(f"- {'PASS' if passed else 'FAIL'} {name}")
    if report.get("missing_entries"):
        lines.extend(["", "## Missing Entries", ""])
        for entry in report["missing_entries"]:
            lines.append(f"- `{entry}`")
    lines.extend(["", "## Entries", ""])
    for entry in report.get("entries", []):
        lines.append(f"- `{entry}`")
    lines.extend(["", "## Nested Preview", ""])
    for name, entries in report.get("nested", {}).items():
        lines.append(f"### {name}")
        info = report.get("nested_zip_info", {}).get(name, {})
        if info:
            lines.append(f"- size/sha256: {info.get('size_bytes', 0)} / `{info.get('sha256', '')}`")
        for entry in entries:
            lines.append(f"- `{entry}`")
        if not entries:
            lines.append("- none")
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Validate the single RunPod upload pack zip.")
    parser.add_argument("--pack", default=str(DEFAULT_PACK))
    parser.add_argument("--output", default=str(DEFAULT_REPORT))
    args = parser.parse_args()

    report = validate_pack(Path(args.pack))
    json_path, md_path = write_reports(report, Path(args.output))
    print(f"runpod_upload_pack_validation_json={json_path}")
    print(f"runpod_upload_pack_validation_md={md_path}")
    return 0 if report["passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
