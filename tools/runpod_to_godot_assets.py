#!/usr/bin/env python
"""Import RunPod outputs, build Godot sprite sheets, and refresh completion reports."""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
import tempfile
import zipfile
from datetime import datetime
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
DEFAULT_OUTPUT = ROOT / "reports" / "runpod_to_godot_assets.json"
DEFAULT_IMPORT_REPORT = ROOT / "reports" / "runpod_output_import.json"


def run_command(command: list[str], required: bool = True) -> dict:
    completed = subprocess.run(command, cwd=ROOT, text=True, capture_output=True)
    return {
        "command": command,
        "returncode": completed.returncode,
        "passed": completed.returncode == 0,
        "required": required,
        "stdout": completed.stdout.strip(),
        "stderr": completed.stderr.strip(),
    }


def skipped_step(name: str, reason: str, required: bool = True) -> dict:
    return {
        "name": name,
        "command": [],
        "returncode": None,
        "passed": False,
        "required": required,
        "skipped": True,
        "stdout": "",
        "stderr": reason,
    }


def command_line(command: list[str]) -> str:
    return " ".join(f'"{part}"' if " " in str(part) else str(part) for part in command)


def load_json(path: Path) -> dict:
    if not path.exists():
        return {}
    try:
        parsed = json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError:
        return {}
    return parsed if isinstance(parsed, dict) else {}


def summarize_import_report(report: dict) -> dict:
    items = report.get("items", [])
    required_items = [item for item in items if item.get("required", True)]
    optional_items = [item for item in items if not item.get("required", True)]
    return {
        "ready_count": int(report.get("ready_count", 0) or 0),
        "missing_required": int(report.get("missing_count", 0) or 0),
        "insufficient_required": int(report.get("insufficient_count", 0) or 0),
        "quality_review_required": int(report.get("quality_review_count", 0) or 0),
        "quality_failed_required": int(report.get("quality_failed_count", 0) or 0),
        "missing_optional": int(report.get("optional_missing_count", 0) or 0),
        "source_diagnosis": report.get("source_diagnosis", {}),
        "required_assets": [
            {
                "asset_key": str(item.get("asset_key", "")),
                "status": str(item.get("status", "unknown")),
                "matched": int(item.get("matched", 0) or 0),
                "min_frames": int(item.get("min_frames", 1) or 1),
                "workflow": str(item.get("workflow", "")),
                "quality_status": str(item.get("quality_status", "unknown")),
                "next_action": str(item.get("next_action", "")),
            }
            for item in required_items
        ],
        "optional_assets": [
            {
                "asset_key": str(item.get("asset_key", "")),
                "status": str(item.get("status", "unknown")),
                "matched": int(item.get("matched", 0) or 0),
                "min_frames": int(item.get("min_frames", 1) or 1),
                "workflow": str(item.get("workflow", "")),
                "quality_status": str(item.get("quality_status", "unknown")),
                "next_action": str(item.get("next_action", "")),
            }
            for item in optional_items
        ],
    }


def source_for_followup(source: Path) -> tuple[Path, tempfile.TemporaryDirectory | None]:
    if source.is_file() and source.suffix.lower() == ".zip":
        temp = tempfile.TemporaryDirectory(prefix="runpod_to_godot_")
        extract_dir = Path(temp.name) / "extracted"
        with zipfile.ZipFile(source) as archive:
            archive.extractall(extract_dir)
        return extract_dir, temp
    return source, None


def run_pipeline(source: Path, apply: bool = False, only: str = "", strict: bool = False) -> dict:
    steps: list[dict] = []
    working_source, temp_source = source_for_followup(source)
    import_command = [
        sys.executable,
        str(ROOT / "tools" / "import_runpod_outputs.py"),
        "--source",
        str(source),
    ]
    if apply:
        import_command.append("--apply")
    if only:
        import_command.extend(["--only", only])
    if strict:
        import_command.append("--strict")
    import_step = {"name": "import_runpod_outputs", **run_command(import_command, required=strict)}
    steps.append(import_step)
    import_summary = summarize_import_report(load_json(DEFAULT_IMPORT_REPORT))

    if strict and not import_step["passed"]:
        reason = "Skipped because strict RunPod import failed; refusing to finalize stale or incomplete raw frames."
        for name in ["finalize_runpod_assets", "audit_godot_assets", "inspect_sprite_quality", "goal_report_refresh"]:
            steps.append(skipped_step(name, reason, required=True))
        passed = False
        if temp_source is not None:
            temp_source.cleanup()
        return {
            "generated_at": datetime.now().isoformat(timespec="seconds"),
            "source": str(source),
            "source_type": "zip" if source.is_file() and source.suffix.lower() == ".zip" else "folder",
            "working_source": str(working_source),
            "applied": apply,
            "only": only,
            "strict": strict,
            "passed": passed,
            "import_summary": import_summary,
            "steps": steps,
        }

    finalize_command = [
        sys.executable,
        str(ROOT / "tools" / "finalize_runpod_assets.py"),
    ]
    if apply:
        finalize_command.append("--apply")
    if only:
        finalize_command.extend(["--only", only])
    if strict:
        finalize_command.append("--strict")
    steps.append({"name": "finalize_runpod_assets", **run_command(finalize_command, required=strict)})

    audit_command = [
        sys.executable,
        str(ROOT / "tools" / "audit_godot_assets.py"),
    ]
    if strict:
        audit_command.append("--fail-on-placeholder")
    steps.append({"name": "audit_godot_assets", **run_command(audit_command, required=strict)})

    quality_command = [
        sys.executable,
        str(ROOT / "tools" / "inspect_sprite_quality.py"),
    ]
    if strict:
        quality_command.append("--strict")
    steps.append({"name": "inspect_sprite_quality", **run_command(quality_command, required=strict)})

    refresh_command = [
        sys.executable,
        str(ROOT / "tools" / "refresh_goal_reports.py"),
    ]
    steps.append({"name": "goal_report_refresh", **run_command(refresh_command, required=False)})

    passed = all(step["passed"] or not step["required"] for step in steps)
    if temp_source is not None:
        temp_source.cleanup()
    return {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "source": str(source),
        "source_type": "zip" if source.is_file() and source.suffix.lower() == ".zip" else "folder",
        "working_source": str(working_source),
        "applied": apply,
        "only": only,
        "strict": strict,
        "passed": passed,
        "import_summary": import_summary,
        "steps": steps,
    }


def write_reports(report: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    lines = [
        "# RunPod To Godot Assets",
        "",
        f"- Generated: {report['generated_at']}",
        f"- Source: {report['source']}",
        f"- Source type: {report.get('source_type', 'folder')}",
        f"- Applied: {'YES' if report['applied'] else 'NO'}",
        f"- Strict: {'YES' if report['strict'] else 'NO'}",
        f"- Overall: {'PASS' if report['passed'] else 'FAIL'}",
        f"- Required import missing: {report.get('import_summary', {}).get('missing_required', 0)}",
        f"- Required import insufficient: {report.get('import_summary', {}).get('insufficient_required', 0)}",
        f"- Required quality review: {report.get('import_summary', {}).get('quality_review_required', 0)}",
        f"- Required quality failed: {report.get('import_summary', {}).get('quality_failed_required', 0)}",
        f"- Optional import missing: {report.get('import_summary', {}).get('missing_optional', 0)}",
        f"- Source diagnosis: {report.get('import_summary', {}).get('source_diagnosis', {}).get('status', 'unknown')}",
        f"- Diagnosis detail: {report.get('import_summary', {}).get('source_diagnosis', {}).get('message', '')}",
        "",
        "## Import Summary",
        "",
        "| asset | scope | status | quality | matched/min | workflow | next |",
        "|---|---|---|---|---:|---|---|",
    ]
    for item in report.get("import_summary", {}).get("required_assets", []):
        lines.append(f"| {item['asset_key']} | required | {item['status']} | {item.get('quality_status', 'unknown')} | {item['matched']}/{item['min_frames']} | `{item.get('workflow', '')}` | {item.get('next_action', '')} |")
    for item in report.get("import_summary", {}).get("optional_assets", []):
        lines.append(f"| {item['asset_key']} | optional | {item['status']} | {item.get('quality_status', 'unknown')} | {item['matched']}/{item['min_frames']} | `{item.get('workflow', '')}` | {item.get('next_action', '')} |")
    lines.extend([
        "",
        "| Step | Result | Required |",
        "|---|---|---|",
    ])
    for step in report["steps"]:
        result = "SKIP" if step.get("skipped") else ("PASS" if step["passed"] else "FAIL")
        lines.append(f"| {step['name']} | {result} | {'YES' if step['required'] else 'NO'} |")
    lines.extend(["", "## Commands", ""])
    for step in report["steps"]:
        lines.append(f"### {step['name']}")
        if step.get("command"):
            lines.append("```powershell")
            lines.append(command_line(step["command"]))
            lines.append("```")
        elif step.get("skipped"):
            lines.append("```text")
            lines.append("skipped")
            lines.append("```")
        if step["stdout"]:
            lines.append("```text")
            lines.append(step["stdout"][-2000:])
            lines.append("```")
        if step["stderr"]:
            lines.append("```text")
            lines.append(step["stderr"][-2000:])
            lines.append("```")
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    parser = argparse.ArgumentParser(
        description="One-command handoff from downloaded RunPod PNG outputs to Godot sprite assets."
    )
    parser.add_argument("--source", required=True, help="Downloaded RunPod/ComfyUI output folder.")
    parser.add_argument("--apply", action="store_true", help="Copy and process assets. Without this, dry-run only.")
    parser.add_argument("--only", default="", help="Comma-separated asset keys/job names to import and process.")
    parser.add_argument("--strict", action="store_true", help="Fail if import/finalize/audit/completion still has blockers.")
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT))
    args = parser.parse_args()

    report = run_pipeline(Path(args.source), args.apply, args.only, args.strict)
    json_path, md_path = write_reports(report, Path(args.output))
    print(f"runpod_to_godot_assets_json={json_path}")
    print(f"runpod_to_godot_assets_md={md_path}")
    return 0 if report["passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
