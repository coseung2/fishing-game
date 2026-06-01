#!/usr/bin/env python
"""Run the next manual playtest cycle with preflight, launch/watch, and reports."""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
from datetime import datetime
from pathlib import Path
from typing import Callable


ROOT = Path(__file__).resolve().parents[1]
REPORTS = ROOT / "reports"
DEFAULT_OUTPUT = REPORTS / "playtest_cycle.json"
PLACEHOLDER_NOTES = {
    "<플레이 후 관찰>",
    "플레이 후 관찰",
    "<실제 관찰 노트로 교체>",
    "실제 관찰 노트로 교체",
    "<play observation>",
    "play observation",
    "...",
}


RunStep = Callable[[list[str]], dict]


def load_json(path: Path) -> dict:
    if not path.exists():
        return {}
    try:
        parsed = json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError:
        return {}
    return parsed if isinstance(parsed, dict) else {}


def run_subprocess(command: list[str]) -> dict:
    completed = subprocess.run(command, cwd=ROOT, capture_output=True, text=True)
    return {
        "command": command,
        "returncode": completed.returncode,
        "passed": completed.returncode == 0,
        "stdout": completed.stdout[-3000:].strip(),
        "stderr": completed.stderr[-3000:].strip(),
    }


def command_text(command: list[str]) -> str:
    return " ".join(command)


def with_auto_review_note(command: str) -> str:
    if "playtest_cycle.py" in command and "--watch" in command and "--review-note" not in command:
        return f'{command} --review-note "<플레이 후 관찰>"'
    return command


def note_is_placeholder(note: str) -> bool:
    normalized = note.strip().lower()
    return normalized in {item.lower() for item in PLACEHOLDER_NOTES}


def build_cycle_report(
    steps: list[dict],
    mode: str,
    timeout: int,
    interval: float,
    reports_dir: Path | None = None,
) -> dict:
    reports_dir = reports_dir or REPORTS
    preflight = load_json(reports_dir / "manual_playtest_preflight.json")
    watch = load_json(reports_dir / "manual_playtest_watch.json")
    suggestion = load_json(reports_dir / "manual_review_command_suggestion.json")
    packet = load_json(reports_dir / "next_manual_playtest_packet.json")
    instance_guard = load_json(reports_dir / "godot_instance_guard.json")

    new_sessions = 0 if mode == "preflight" else int(watch.get("new_real_input_sessions", 0) or 0)
    review_debt = int(suggestion.get("review_debt", watch.get("review_debt", 0)) or 0)
    short_review_command = str(suggestion.get("record_suggested_review_command", ""))
    attempted_record = any("record_suggested_review.py" in command_text(step.get("command", [])) for step in steps)
    recorded_review = load_json(reports_dir / "record_suggested_review.json") if attempted_record else {}
    auto_review_skipped = any("record_suggested_review.py" in command_text(step.get("command", [])) and step.get("skipped") for step in steps)
    ready_to_launch = bool(preflight.get("ready_to_launch", False))
    review_required = str(preflight.get("status", "")) == "REVIEW_REQUIRED" or review_debt > 0
    expected_preflight_review_gate = str(preflight.get("status", "")) == "REVIEW_REQUIRED"
    failed_steps = [
        step
        for step in steps
        if not step.get("passed", False)
        and not (
            expected_preflight_review_gate
            and "manual_playtest_preflight.py" in command_text(step.get("command", []))
        )
    ]
    watcher_skipped = any(command_text(step.get("command", [])) == "skip watch_manual_playtest.py" for step in steps)
    timed_out = False if mode == "preflight" or watcher_skipped else (bool(watch.get("timed_out", False)) if watch else False)

    if failed_steps:
        status = "FAILED"
        next_action = "Open reports/playtest_cycle.md and fix the first failed command."
    elif mode == "preflight":
        status = "READY_TO_WATCH" if ready_to_launch else str(preflight.get("status", "REVIEW"))
        next_action = (
            "Run python tools\\playtest_cycle.py --clean-instances --watch --review-note \"<플레이 후 관찰>\" to launch/watch one real-input session and auto-record the linked review after detection."
            if ready_to_launch
            else str(preflight.get("next_command", "Resolve the preflight action."))
        )
    elif new_sessions > 0:
        status = "REVIEW_REQUIRED"
        next_action = short_review_command or str(suggestion.get("suggested_command", watch.get("suggested_command", "")))
    elif review_required:
        status = "REVIEW_REQUIRED"
        next_action = short_review_command or str(preflight.get("next_command", "Record the pending review before launching another session."))
    elif timed_out:
        status = "WAITING_FOR_REAL_INPUT"
        next_action = "Use the Godot window to complete one real-input fishing loop, then rerun the cycle."
    else:
        status = str(packet.get("status", preflight.get("status", "UNKNOWN")))
        next_action = str(packet.get("next_command", preflight.get("next_command", "")))

    return {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "mode": mode,
        "passed": not failed_steps,
        "status": status,
        "timeout_seconds": timeout,
        "interval_seconds": interval,
        "steps": steps,
        "failed_steps": failed_steps,
        "ready_to_launch": ready_to_launch,
        "preflight_status": str(preflight.get("status", "")),
        "new_real_input_sessions": new_sessions,
        "review_debt": review_debt,
        "remaining_real_input_sessions": int(
            suggestion.get("remaining_real_input_sessions", watch.get("remaining_real_input_sessions", 0)) or 0
        ),
        "remaining_linked_reviews": int(
            suggestion.get("remaining_linked_reviews", watch.get("remaining_linked_reviews", 0)) or 0
        ),
        "review_required": review_required,
        "timed_out": timed_out,
        "next_action": next_action,
        "watch_command": str(preflight.get("watch_command", packet.get("watch_command", ""))),
        "auto_review_watch_command": with_auto_review_note(
            str(preflight.get("watch_command", packet.get("watch_command", "")))
            or 'python tools\\playtest_cycle.py --clean-instances --watch --review-note "<플레이 후 관찰>"'
        ),
        "review_command": str(suggestion.get("suggested_command", "")),
        "short_review_command": short_review_command,
        "recorded_review_status": str(recorded_review.get("status", "")),
        "recorded_review_passed": bool(recorded_review.get("passed", False)) if recorded_review else False,
        "auto_review_skipped": auto_review_skipped,
        "instance_guard_passed": bool(instance_guard.get("passed", True)),
        "duplicate_godot_instances": int(instance_guard.get("duplicate_count", 0) or 0),
        "reports": {
            "cycle": str(DEFAULT_OUTPUT),
            "preflight": str(reports_dir / "manual_playtest_preflight.json"),
            "watch": str(reports_dir / "manual_playtest_watch.json"),
            "suggestion": str(reports_dir / "manual_review_command_suggestion.json"),
            "packet": str(reports_dir / "next_manual_playtest_packet.json"),
        },
    }


def write_reports(report: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    lines = [
        "# Playtest Cycle",
        "",
        f"- Generated: {report['generated_at']}",
        f"- Mode: {report['mode']}",
        f"- Status: {report['status']}",
        f"- Passed: {'YES' if report['passed'] else 'NO'}",
        f"- Ready to launch: {'YES' if report['ready_to_launch'] else 'NO'}",
        f"- New real-input sessions: {report['new_real_input_sessions']}",
        f"- Review debt: {report['review_debt']}",
        f"- Remaining real-input sessions: {report['remaining_real_input_sessions']}",
        f"- Remaining linked reviews: {report['remaining_linked_reviews']}",
        f"- Timed out: {'YES' if report['timed_out'] else 'NO'}",
        f"- Duplicate Godot instances: {report['duplicate_godot_instances']}",
        f"- Next action: `{report['next_action']}`" if report["next_action"] else "- Next action: -",
        "",
        "## Steps",
        "",
        "| command | result |",
        "|---|---|",
    ]
    for step in report["steps"]:
        step_command = command_text(step.get("command", []))
        step_result = "PASS" if step.get("passed") else "FAIL"
        if report.get("status") == "REVIEW_REQUIRED" and "manual_playtest_preflight.py" in step_command:
            step_result = "REVIEW"
        lines.append(f"| `{step_command}` | {step_result} |")
    if report.get("review_command"):
        lines.extend(["", "## Review Command", "", "```powershell", report["review_command"], "```"])
    if report.get("short_review_command"):
        lines.extend(["", "## Short Review Command", "", "```powershell", report["short_review_command"], "```"])
    if report.get("recorded_review_status"):
        lines.extend(
            [
                "",
                "## Recorded Review",
                "",
                f"- Status: {report.get('recorded_review_status')}",
                f"- Passed: {'YES' if report.get('recorded_review_passed') else 'NO'}",
            ]
        )
    if report.get("auto_review_skipped"):
        lines.extend(
            [
                "",
                "## Auto Review Skipped",
                "",
                "- Replace the placeholder review note with a real observation from the played session, then run the short review command.",
            ]
        )
    if report.get("watch_command"):
        lines.extend(["", "## Watch Command", "", "```powershell", report["watch_command"], "```"])
    if report.get("auto_review_watch_command"):
        lines.extend(
            [
                "",
                "## Auto Review Watch Command",
                "",
                "```powershell",
                report["auto_review_watch_command"],
                "```",
            ]
        )
    if report["failed_steps"]:
        lines.extend(["", "## Failed Step Detail", ""])
        for step in report["failed_steps"]:
            lines.append(f"### `{command_text(step.get('command', []))}`")
            if step.get("stderr"):
                lines.extend(["", "```text", str(step.get("stderr", "")), "```"])
            elif step.get("stdout"):
                lines.extend(["", "```text", str(step.get("stdout", "")), "```"])
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def run_cycle(
    mode: str,
    timeout: int,
    interval: float,
    clean_instances: bool,
    strict_watch: bool,
    output: Path,
    review_note: str = "",
    run_step: RunStep = run_subprocess,
) -> dict:
    steps: list[dict] = []
    if clean_instances:
        steps.append(
            run_step(
                [
                    sys.executable,
                    str(ROOT / "tools" / "ensure_single_godot_instance.py"),
                    "--apply",
                    "--keep",
                    "newest",
                ]
            )
        )

    steps.append(run_step([sys.executable, str(ROOT / "tools" / "manual_playtest_preflight.py"), "--refresh"]))
    preflight = load_json(REPORTS / "manual_playtest_preflight.json")
    can_watch = bool(preflight.get("ready_to_launch", False)) and not any(not step.get("passed", False) for step in steps)

    if mode == "watch" and can_watch:
        command = [
            sys.executable,
            str(ROOT / "tools" / "watch_manual_playtest.py"),
            "--launch",
            "--timeout",
            str(timeout),
            "--interval",
            str(interval),
        ]
        if strict_watch:
            command.append("--strict")
        steps.append(run_step(command))
        watch = load_json(REPORTS / "manual_playtest_watch.json")
        new_sessions = int(watch.get("new_real_input_sessions", 0) or 0)
        if new_sessions > 0 and review_note.strip() and not note_is_placeholder(review_note):
            steps.append(
                run_step(
                    [
                        sys.executable,
                        str(ROOT / "tools" / "record_suggested_review.py"),
                        "--note",
                        review_note.strip(),
                    ]
                )
            )
            steps.append(run_step([sys.executable, str(ROOT / "tools" / "refresh_goal_reports.py")]))
        elif new_sessions > 0 and review_note.strip() and note_is_placeholder(review_note):
            steps.append(
                {
                    "command": ["skip", "record_suggested_review.py", "--note", review_note.strip()],
                    "returncode": 0,
                    "passed": True,
                    "skipped": True,
                    "stdout": "Placeholder review note ignored; replace it with a real observation before recording.",
                    "stderr": "",
                }
            )
    elif mode == "watch" and not can_watch:
        steps.append(
            {
                "command": ["skip", "watch_manual_playtest.py"],
                "returncode": 0,
                "passed": True,
                "stdout": "Preflight is not ready to launch; watcher skipped.",
                "stderr": "",
            }
        )

    report = build_cycle_report(steps, mode=mode, timeout=timeout, interval=interval, reports_dir=REPORTS)
    write_reports(report, output)
    return report


def main() -> int:
    parser = argparse.ArgumentParser(description="Run preflight and optionally launch/watch the next real-input playtest.")
    parser.add_argument("--watch", action="store_true", help="Launch Godot if needed and watch for one new real-input session.")
    parser.add_argument("--timeout", type=int, default=900)
    parser.add_argument("--interval", type=float, default=2.0)
    parser.add_argument("--clean-instances", action="store_true", help="Close duplicate visible Godot project windows first.")
    parser.add_argument("--strict-watch", action="store_true", help="Fail if the watcher times out without a new session.")
    parser.add_argument("--review-note", default="", help="If a new real-input session is detected, record the suggested linked review with this note.")
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT))
    args = parser.parse_args()

    mode = "watch" if args.watch else "preflight"
    report = run_cycle(
        mode=mode,
        timeout=args.timeout,
        interval=args.interval,
        clean_instances=bool(args.clean_instances),
        strict_watch=bool(args.strict_watch),
        review_note=args.review_note,
        output=Path(args.output),
    )
    print(f"playtest_cycle_json={Path(args.output)}")
    print(f"playtest_cycle_md={Path(args.output).with_suffix('.md')}")
    print(f"status={report['status']}")
    print(f"next_action={report['next_action']}")
    return 0 if report["passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
