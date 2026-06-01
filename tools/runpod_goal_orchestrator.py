#!/usr/bin/env python
"""Dry-run-first RunPod handoff orchestration for the active vertical-slice goal."""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
from datetime import datetime
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
DEFAULT_OUTPUT = ROOT / "reports" / "runpod_goal_orchestrator.json"
POD_START_REPORT = ROOT / "reports" / "runpod_pod_start.json"


def load_json(path: Path) -> dict:
    if not path.exists():
        return {}
    try:
        parsed = json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError:
        return {}
    return parsed if isinstance(parsed, dict) else {}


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


def command_line(command: list[str]) -> str:
    return " ".join(f'"{part}"' if " " in str(part) else str(part) for part in command)


def orchestrate(
    apply_start: bool = False,
    wait_attempts: int = 1,
    wait_interval: float = 0.0,
    strict_object_info: bool = False,
    pod_id: str = "",
    confirm_cost: bool = False,
) -> dict:
    steps: list[dict] = []
    start_command = [sys.executable, str(ROOT / "tools" / "start_runpod_pod.py")]
    if pod_id:
        start_command.extend(["--pod-id", pod_id])
    if apply_start:
        start_command.append("--apply")
        if confirm_cost:
            start_command.append("--confirm-cost")
    wait_command = [
        sys.executable,
        str(ROOT / "tools" / "wait_for_runpod_comfyui.py"),
        "--attempts",
        str(max(1, int(wait_attempts))),
        "--interval",
        str(max(0.0, float(wait_interval))),
        "--fetch-object-info",
    ]
    if strict_object_info:
        wait_command.append("--strict-object-info")
    pipeline = [
        ("build_runpod_operator_checklist_prepack", [sys.executable, str(ROOT / "tools" / "build_runpod_operator_checklist.py")], True),
        ("export_runpod_upload_pack", [sys.executable, str(ROOT / "tools" / "export_runpod_upload_pack.py")], True),
        ("validate_runpod_upload_pack", [sys.executable, str(ROOT / "tools" / "validate_runpod_upload_pack.py")], True),
        ("discover_runpod_pods", [sys.executable, str(ROOT / "tools" / "discover_runpod_pods.py")], False),
        ("start_runpod_pod", start_command, False),
        ("wait_for_runpod_comfyui", wait_command, False),
        ("build_runpod_operator_checklist", [sys.executable, str(ROOT / "tools" / "build_runpod_operator_checklist.py")], True),
        ("next_goal_action", [sys.executable, str(ROOT / "tools" / "next_goal_action.py")], True),
    ]
    for name, command, required in pipeline:
        steps.append({"name": name, **run_command(command, required)})
    pod_start = load_json(POD_START_REPORT)
    resolved_pod_id = pod_id or str(pod_start.get("selected_pod_id", ""))
    return {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "apply_start": apply_start,
        "wait_attempts": max(1, int(wait_attempts)),
        "wait_interval": max(0.0, float(wait_interval)),
        "strict_object_info": strict_object_info,
        "pod_id": pod_id,
        "confirm_cost": confirm_cost,
        "resolved_pod_id": resolved_pod_id,
        "passed": all(step["passed"] or not step["required"] for step in steps),
        "cost_guard": "Pod start is dry-run unless --apply-start and --confirm-cost are both explicitly provided.",
        "upload_pack": str(ROOT / "runpod_jobs" / "upload_pack" / "runpod_upload_pack.zip"),
        "steps": steps,
    }


def write_reports(report: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    lines = [
        "# RunPod Goal Orchestrator",
        "",
        f"- Generated: {report['generated_at']}",
        f"- Overall: {'PASS' if report['passed'] else 'FAIL'}",
        f"- Apply start: {'YES' if report['apply_start'] else 'NO'}",
        f"- Cost confirmed: {'YES' if report.get('confirm_cost') else 'NO'}",
        f"- Pod ID: `{report.get('resolved_pod_id') or report.get('pod_id', '')}`",
        f"- Cost guard: {report['cost_guard']}",
        f"- Upload pack: `{report['upload_pack']}`",
        f"- Wait attempts/interval: {report['wait_attempts']} / {report['wait_interval']}s",
        "",
        "## Steps",
        "",
        "| step | result | required |",
        "|---|---|---|",
    ]
    for step in report["steps"]:
        lines.append(
            f"| {step['name']} | {'PASS' if step['passed'] else 'FAIL'} | {'YES' if step['required'] else 'NO'} |"
        )
    lines.extend(["", "## Commands", ""])
    for step in report["steps"]:
        lines.append(f"### {step['name']}")
        lines.append("```powershell")
        lines.append(command_line(step["command"]))
        lines.append("```")
        if step["stdout"]:
            lines.append("```text")
            lines.append(step["stdout"][-1800:])
            lines.append("```")
        if step["stderr"]:
            lines.append("```text")
            lines.append(step["stderr"][-1800:])
            lines.append("```")
    lines.extend(
        [
            "",
            "## Next",
            "",
            "- Cost-free default mode only prepares and diagnoses the RunPod handoff.",
            "- To actually start the selected Pod, rerun with both `--apply-start` and `--confirm-cost`; that may incur RunPod cost.",
            "- After RunPod output download, use `python tools\\receive_runpod_assets.py --source <downloaded_runpod_zip_or_folder> --apply --strict`.",
            "- Then run `python tools\\manual_playtest_preflight.py --refresh` before launching `python tools\\playtest_cycle.py --clean-instances --watch --review-note \"<플레이 후 관찰>\"`.",
        ]
    )
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Run the RunPod handoff orchestration in dry-run mode by default.")
    parser.add_argument("--apply-start", action="store_true", help="Ask the Pod start helper to apply. Requires --confirm-cost to actually start.")
    parser.add_argument("--confirm-cost", action="store_true", help="Required with --apply-start to acknowledge RunPod billing may start.")
    parser.add_argument("--pod-id", default="", help="Specific RunPod Pod ID to start or preview.")
    parser.add_argument("--wait-attempts", type=int, default=1)
    parser.add_argument("--wait-interval", type=float, default=0.0)
    parser.add_argument("--strict-object-info", action="store_true")
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT))
    args = parser.parse_args()

    report = orchestrate(args.apply_start, args.wait_attempts, args.wait_interval, args.strict_object_info, args.pod_id, args.confirm_cost)
    json_path, md_path = write_reports(report, Path(args.output))
    print(f"runpod_goal_orchestrator_json={json_path}")
    print(f"runpod_goal_orchestrator_md={md_path}")
    return 0 if report["passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
