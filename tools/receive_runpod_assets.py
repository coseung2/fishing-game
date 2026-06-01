#!/usr/bin/env python
"""Discover or receive RunPod raw outputs, then hand them into Godot assets."""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
from datetime import datetime
from pathlib import Path

try:
    from discover_runpod_outputs import default_roots, discover
    from import_runpod_outputs import VARIANTS
    from runpod_to_godot_assets import command_line, run_pipeline
except ModuleNotFoundError:
    from tools.discover_runpod_outputs import default_roots, discover
    from tools.import_runpod_outputs import VARIANTS
    from tools.runpod_to_godot_assets import command_line, run_pipeline


ROOT = Path(__file__).resolve().parents[1]
DEFAULT_OUTPUT = ROOT / "reports" / "runpod_asset_receiver.json"


def required_download_rules() -> list[dict]:
    rules = []
    for asset_key, config in VARIANTS.items():
        if not bool(config.get("required", True)):
            continue
        rules.append(
            {
                "asset_key": asset_key,
                "keywords": list(config.get("keywords", [])),
                "min_frames": int(config.get("min_frames", 1) or 1),
                "expected_output": str(config.get("expected_output", "")),
                "workflow": str(config.get("workflow", "")),
            }
        )
    return rules


def run_step(command: list[str], required: bool = False) -> dict:
    completed = subprocess.run(command, cwd=ROOT, text=True, capture_output=True)
    return {
        "command": command,
        "returncode": completed.returncode,
        "passed": completed.returncode == 0,
        "required": required,
        "stdout": completed.stdout.strip(),
        "stderr": completed.stderr.strip(),
    }


def choose_source(explicit_source: str = "", roots: list[Path] | None = None) -> tuple[Path | None, dict]:
    if explicit_source:
        return Path(explicit_source), {
            "generated_at": datetime.now().isoformat(timespec="seconds"),
            "explicit_source": explicit_source,
            "found_any_required": True,
            "best_source": explicit_source,
            "sources": [],
        }
    discovery = discover(roots or default_roots())
    best_source = str(discovery.get("best_source", ""))
    return (Path(best_source) if best_source else None), discovery


def receive_assets(
    source: str = "",
    roots: list[Path] | None = None,
    apply: bool = False,
    strict: bool = False,
    strict_source: bool = False,
    only: str = "",
    refresh: bool = True,
) -> dict:
    selected_source, discovery = choose_source(source, roots)
    refresh_steps: list[dict] = []
    if selected_source is None:
        passed = not strict_source
        if refresh:
            refresh_steps.append(run_step([sys.executable, str(ROOT / "tools" / "refresh_goal_reports.py")], required=False))
        return {
            "generated_at": datetime.now().isoformat(timespec="seconds"),
            "status": "no_source",
            "passed": passed,
            "applied": apply,
            "strict": strict,
            "strict_source": strict_source,
            "source": "",
            "discovery": discovery,
            "required_download_rules": required_download_rules(),
            "pipeline": None,
            "refresh_steps": refresh_steps,
            "next_action": "Run the RunPod upload pack, download raw PNG outputs, then rerun this script with --source <downloaded_zip_or_folder> --apply --strict.",
        }

    pipeline = run_pipeline(selected_source, apply=apply, only=only, strict=strict)
    source_diagnosis = pipeline.get("import_summary", {}).get("source_diagnosis", {})
    if refresh:
        refresh_steps.extend(
            [
                run_step([sys.executable, str(ROOT / "tools" / "build_runpod_operator_checklist.py")], required=False),
                run_step([sys.executable, str(ROOT / "tools" / "refresh_goal_reports.py")], required=False),
            ]
        )
    refresh_passed = all(step["passed"] or not step["required"] for step in refresh_steps)
    passed = bool(pipeline.get("passed", False)) and refresh_passed
    return {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "status": "processed" if passed else "failed",
        "passed": passed,
        "applied": apply,
        "strict": strict,
        "strict_source": strict_source,
        "source": str(selected_source),
        "source_diagnosis": source_diagnosis,
        "discovery": discovery,
        "required_download_rules": required_download_rules(),
        "pipeline": pipeline,
        "refresh_steps": refresh_steps,
        "next_action": str(source_diagnosis.get("action", "")) if not bool(pipeline.get("passed", False)) and source_diagnosis else "Run python tools\\run_verification.py --strict-assets --assert-targets --strict-completion after assets and real-input sessions are ready.",
    }


def write_reports(report: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    lines = [
        "# RunPod Asset Receiver",
        "",
        f"- Generated: {report['generated_at']}",
        f"- Status: {report['status']}",
        f"- Overall: {'WAITING' if report['status'] == 'no_source' and report['passed'] else ('PASS' if report['passed'] else 'FAIL')}",
        f"- Source: `{report.get('source') or 'none'}`",
        f"- Source diagnosis: {report.get('source_diagnosis', {}).get('status', 'unknown')}",
        f"- Diagnosis detail: {report.get('source_diagnosis', {}).get('message', '-')}",
        f"- Preview video files: {report.get('source_diagnosis', {}).get('preview_file_count', 0)}",
        f"- Applied: {'YES' if report.get('applied') else 'NO'}",
        f"- Strict import/finalize: {'YES' if report.get('strict') else 'NO'}",
        f"- Strict source required: {'YES' if report.get('strict_source') else 'NO'}",
        f"- Next: {report.get('next_action', '')}",
        "",
        "## Required Download Naming Rules",
        "",
        "| asset | required keywords | min frames | expected raw output | workflow |",
        "|---|---|---:|---|---|",
    ]
    for item in report.get("required_download_rules", []):
        lines.append(
            f"| {item.get('asset_key', '')} | `{', '.join(item.get('keywords', []))}` | "
            f"{item.get('min_frames', 0)} | `{item.get('expected_output', '')}` | `{item.get('workflow', '')}` |"
        )
    lines.extend(
        [
        "",
        "## Discovery",
        "",
        f"- Found required candidates: {'YES' if report.get('discovery', {}).get('found_any_required') else 'NO'}",
        f"- Best source: `{report.get('discovery', {}).get('best_source') or 'none'}`",
        ]
    )
    sources = report.get("discovery", {}).get("sources", [])
    if sources:
        lines.extend(["", "| root | ready required | matched required | pngs |", "|---|---:|---:|---:|"])
        for item in sources[:8]:
            lines.append(
                f"| `{item.get('root', '')}` | {item.get('ready_required', 0)} | {item.get('matched_required', 0)} | {item.get('total_pngs', 0)} |"
            )
    near_misses = [
        source
        for source in report.get("discovery", {}).get("sources", [])
        if not source.get("recommended") and source.get("top_png_directories")
    ]
    if near_misses:
        lines.extend(["", "## PNG Folders Found But Not Usable Yet", ""])
        lines.append(
            "These folders contain PNGs, but their paths/files do not match the required asset keywords above, so they are not treated as vertical-slice replacements."
        )
        for source in near_misses[:4]:
            lines.append(f"### {source.get('root', '')}")
            lines.append("| png folder | pngs | sample |")
            lines.append("|---|---:|---|")
            for item in source.get("top_png_directories", [])[:6]:
                lines.append(f"| `{item.get('directory', '')}` | {item.get('count', 0)} | `{item.get('sample', '')}` |")
    nearest_sources = [
        source
        for source in report.get("discovery", {}).get("sources", [])
        if any(bool(items) for items in source.get("nearest_asset_candidates", {}).values())
    ]
    if nearest_sources:
        lines.extend(["", "## Nearest Required-Asset Candidates", ""])
        lines.append(
            "These are only hints for diagnosis. A candidate is accepted only when the required keywords and frame counts match."
        )
        for source in nearest_sources[:6]:
            lines.append(f"### {source.get('root', '')}")
            lines.append("| required asset | candidate folder | pngs | score | missing keywords |")
            lines.append("|---|---|---:|---:|---|")
            for asset_key, items in source.get("nearest_asset_candidates", {}).items():
                for item in items[:3]:
                    missing = ", ".join(item.get("missing_keywords", [])) or "-"
                    lines.append(
                        f"| {asset_key} | `{item.get('directory', '')}` | {item.get('count', 0)} | "
                        f"{item.get('score', 0)} | {missing} |"
                    )
    else:
        lines.extend(["", "## Nearest Required-Asset Candidates", ""])
        lines.append(
            "- No plausible near-miss candidates were found. Existing PNG folders do not resemble the required asset names."
        )
    pipeline = report.get("pipeline")
    if pipeline:
        summary = pipeline.get("import_summary", {})
        lines.extend(
            [
                "",
                "## Pipeline",
                "",
                f"- Pipeline overall: {'PASS' if pipeline.get('passed') else 'FAIL'}",
                f"- Required missing: {summary.get('missing_required', 0)}",
                f"- Required insufficient: {summary.get('insufficient_required', 0)}",
                f"- Required quality failed: {summary.get('quality_failed_required', 0)}",
                f"- Required quality review: {summary.get('quality_review_required', 0)}",
                "",
                "| Step | Result | Required |",
                "|---|---|---|",
            ]
        )
        required_assets = summary.get("required_assets", [])
        if required_assets:
            lines.extend(
                [
                    "",
                    "## Required Asset Status",
                    "",
                    "| asset | status | quality | matched/min | workflow | next |",
                    "|---|---|---|---:|---|---|",
                ]
            )
            for item in required_assets:
                lines.append(
                    f"| {item.get('asset_key', '')} | {item.get('status', 'unknown')} | "
                    f"{item.get('quality_status', 'unknown')} | {item.get('matched', 0)}/{item.get('min_frames', 0)} | "
                    f"`{item.get('workflow', '')}` | {item.get('next_action', '')} |"
                )
            lines.extend(["", "## Pipeline Steps", ""])
        for step in pipeline.get("steps", []):
            result = "SKIP" if step.get("skipped") else ("PASS" if step.get("passed") else "FAIL")
            lines.append(f"| {step.get('name', '')} | {result} | {'YES' if step.get('required') else 'NO'} |")
    if report.get("refresh_steps"):
        lines.extend(["", "## Refresh Steps", "", "| Command | Result |", "|---|---|"])
        for step in report["refresh_steps"]:
            lines.append(f"| `{command_line(step.get('command', []))}` | {'PASS' if step.get('passed') else 'FAIL'} |")
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Discover/downloaded RunPod raw outputs and hand them into Godot assets.")
    parser.add_argument("--source", default="", help="Downloaded RunPod output zip or folder. If omitted, known local roots are scanned.")
    parser.add_argument("--discover-root", action="append", default=[], help="Additional/override root to scan when --source is omitted.")
    parser.add_argument("--apply", action="store_true", help="Actually copy/process assets. Without this, dry-run only.")
    parser.add_argument("--strict", action="store_true", help="Fail if import/finalize/asset quality checks fail.")
    parser.add_argument("--strict-source", action="store_true", help="Fail when no candidate RunPod source is found.")
    parser.add_argument("--only", default="", help="Comma-separated asset keys to import/process.")
    parser.add_argument("--no-refresh", action="store_true", help="Do not refresh operator/next-action reports after receiving.")
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT))
    args = parser.parse_args()

    roots = [Path(item) for item in args.discover_root] if args.discover_root else None
    report = receive_assets(
        source=args.source,
        roots=roots,
        apply=args.apply,
        strict=args.strict,
        strict_source=args.strict_source,
        only=args.only,
        refresh=not args.no_refresh,
    )
    json_path, md_path = write_reports(report, Path(args.output))
    print(f"runpod_asset_receiver_json={json_path}")
    print(f"runpod_asset_receiver_md={md_path}")
    return 0 if report["passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
