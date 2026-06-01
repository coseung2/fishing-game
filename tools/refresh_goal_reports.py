#!/usr/bin/env python
"""Refresh active-goal reports in the dependency order that avoids stale handoff state."""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
from datetime import datetime
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
REPORTS = ROOT / "reports"
DEFAULT_OUTPUT = REPORTS / "goal_report_refresh.json"


REPORT_STEPS = [
    ("godot_asset_integration", ["tools/verify_godot_asset_integration.py", "--strict"], [0]),
    ("manual_review_command_suggestion", ["tools/suggest_manual_review_command.py"], [0]),
    ("manual_review_summary", ["tools/analyze_manual_reviews.py"], [0]),
    ("polish_priority_plan", ["tools/build_polish_plan.py"], [0]),
    ("next_goal_action", ["tools/next_goal_action.py"], [0]),
    ("completion_audit", ["tools/completion_audit.py"], [0, 1]),
    ("runpod_start_approval_packet", ["tools/build_runpod_start_approval_packet.py"], [0]),
    ("goal_dashboard_preflight_input", ["tools/goal_dashboard.py"], [0]),
    ("manual_practice_plan", ["tools/build_manual_practice_plan.py"], [0]),
    ("manual_playtest_preflight", ["tools/manual_playtest_preflight.py"], [0, 1]),
    ("goal_dashboard", ["tools/goal_dashboard.py"], [0]),
    ("next_manual_playtest_packet", ["tools/build_next_playtest_packet.py"], [0]),
    ("goal_state_card", ["tools/build_goal_state_card.py"], [0]),
    ("goal_handoff_validation", ["tools/validate_goal_handoff.py"], [0]),
]


def run_step(name: str, script_args: list[str], allowed_exit_codes: list[int]) -> dict:
    command = [sys.executable, *script_args]
    completed = subprocess.run(command, cwd=ROOT, text=True, capture_output=True)
    return {
        "name": name,
        "command": command,
        "returncode": completed.returncode,
        "allowed_exit_codes": allowed_exit_codes,
        "passed": completed.returncode in allowed_exit_codes,
        "stdout": completed.stdout.strip(),
        "stderr": completed.stderr.strip(),
    }


def build_refresh_report() -> dict:
    steps = [
        run_step(name, script_args, allowed)
        for name, script_args, allowed in REPORT_STEPS
    ]
    return {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "passed": all(item["passed"] for item in steps),
        "steps": steps,
        "note": "completion_audit exit 1 is accepted here while the full goal is still incomplete.",
    }


def write_reports(report: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    lines = [
        "# Goal Report Refresh",
        "",
        f"- Generated: {report['generated_at']}",
        f"- Overall: {'PASS' if report['passed'] else 'FAIL'}",
        f"- Note: {report['note']}",
        "",
        "| step | result | exit | allowed |",
        "|---|---|---:|---|",
    ]
    for item in report["steps"]:
        allowed = ", ".join(str(value) for value in item["allowed_exit_codes"])
        lines.append(
            f"| {item['name']} | {'PASS' if item['passed'] else 'FAIL'} | {item['returncode']} | {allowed} |"
        )
    lines.extend(["", "## Outputs"])
    for item in report["steps"]:
        lines.append(f"### {item['name']}")
        if item["stdout"]:
            lines.append("```text")
            lines.append(item["stdout"][-1500:])
            lines.append("```")
        if item["stderr"]:
            lines.append("```text")
            lines.append(item["stderr"][-1500:])
            lines.append("```")
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Refresh active-goal reports in safe dependency order.")
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT))
    args = parser.parse_args()

    report = build_refresh_report()
    json_path, md_path = write_reports(report, Path(args.output))
    print(f"goal_report_refresh_json={json_path}")
    print(f"goal_report_refresh_md={md_path}")
    return 0 if report["passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
