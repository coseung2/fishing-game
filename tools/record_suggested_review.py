#!/usr/bin/env python
"""Record the current suggested manual review with fewer copy/paste mistakes."""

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
DEFAULT_SUGGESTION = REPORTS / "manual_review_command_suggestion.json"
DEFAULT_OUTPUT = REPORTS / "record_suggested_review.json"
TELEMETRY_SUMMARY_NAME = "playtest_telemetry_summary.json"
PLACEHOLDER_NOTES = {
    "<플레이 후 관찰>",
    "플레이 후 관찰",
    "<play observation>",
    "play observation",
    "<실제 관찰 노트로 교체>",
    "실제 관찰 노트로 교체",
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


def score_arg(scores: dict) -> str:
    return ",".join(f"{key}={int(value)}" for key, value in scores.items())


def check_arg(checks: dict) -> str:
    return ",".join(f"{key}={value}" for key, value in checks.items())


def note_is_placeholder(note: str) -> bool:
    normalized = note.strip().lower()
    return normalized in {item.lower() for item in PLACEHOLDER_NOTES}


def suggestion_freshness(suggestion: dict, suggestion_path: Path) -> dict:
    summary_path = suggestion_path.parent / TELEMETRY_SUMMARY_NAME
    telemetry_summary = load_json(summary_path)
    suggestion_sessions = int(suggestion.get("real_input_sessions", 0) or 0)
    telemetry_sessions = int(telemetry_summary.get("sessions", 0) or 0)
    fresh = bool(telemetry_summary) and suggestion_sessions == telemetry_sessions
    return {
        "summary": str(summary_path),
        "suggestion_real_input_sessions": suggestion_sessions,
        "telemetry_real_input_sessions": telemetry_sessions,
        "suggestion_fresh": fresh,
    }


def build_review_command(
    suggestion: dict,
    note: str,
    score_override: str = "",
    check_override: str = "",
    replace_review: bool = False,
    allow_duplicate_review: bool = False,
) -> list[str]:
    action = str(suggestion.get("action", ""))
    if action != "review_unreviewed_real_input_session":
        return []
    session_index = int(suggestion.get("target_real_input_index", 0) or 0)
    scores = score_override or score_arg(dict(suggestion.get("suggested_scores", {})))
    checks = check_override or check_arg(dict(suggestion.get("suggested_checks", {})))
    command = [
        sys.executable,
        str(ROOT / "tools" / "run_manual_playtest.py"),
        "--no-launch",
        "--score",
        scores,
        "--check",
        checks,
        "--review-session-index",
        str(session_index),
        "--review-note",
        note,
    ]
    if replace_review:
        command.append("--replace-review")
    if allow_duplicate_review:
        command.append("--allow-duplicate-review")
    return command


def build_report(
    suggestion: dict,
    command: list[str],
    step: dict | None,
    output: Path,
    note_source: str,
    resolved_note: str,
    dry_run: bool,
    freshness: dict | None = None,
) -> dict:
    freshness = freshness or {}
    action = str(suggestion.get("action", ""))
    stale_suggestion = action == "review_unreviewed_real_input_session" and freshness.get("suggestion_fresh", True) is False
    if stale_suggestion:
        status = "STALE_SUGGESTION"
        next_action = "Refresh reports/manual_review_command_suggestion.json before recording this linked review."
    elif action == "review_unreviewed_real_input_session":
        invalid_request = bool(step and not step.get("passed") and int(step.get("returncode", 0) or 0) == 2)
        status = "FAILED" if invalid_request else ("DRY_RUN" if dry_run else ("RECORDED" if step and step.get("passed") else "FAILED"))
        if invalid_request:
            next_action = "Replace the placeholder --note text with a real observation from the played session, then rerun the command."
        elif dry_run:
            next_action = "Run without --dry-run to record this linked review."
        elif step and step.get("passed"):
            next_action = "Continue with python tools\\playtest_cycle.py --clean-instances --watch --review-note \"<플레이 후 관찰>\" for the next real-input session."
        else:
            next_action = "Open reports/record_suggested_review.md and fix the failed review command."
    else:
        status = "NO_REVIEW_TARGET"
        next_action = str(suggestion.get("required_action", suggestion.get("next_gate_action", "")))
    return {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "status": status,
        "passed": bool(
            not stale_suggestion
            and not (step and not step.get("passed") and int(step.get("returncode", 0) or 0) == 2)
            and ((action != "review_unreviewed_real_input_session") or dry_run or (step and step.get("passed")))
        ),
        "dry_run": dry_run,
        "note_source": note_source,
        "resolved_note": resolved_note,
        "suggestion_action": action,
        "target_real_input_index": int(suggestion.get("target_real_input_index", 0) or 0),
        "latest_real_input_index": int(suggestion.get("latest_real_input_index", 0) or 0),
        "review_debt": int(suggestion.get("review_debt", 0) or 0),
        "remaining_real_input_sessions": int(suggestion.get("remaining_real_input_sessions", 0) or 0),
        "remaining_linked_reviews": int(suggestion.get("remaining_linked_reviews", 0) or 0),
        "suggestion_real_input_sessions": int(freshness.get("suggestion_real_input_sessions", suggestion.get("real_input_sessions", 0)) or 0),
        "telemetry_real_input_sessions": int(freshness.get("telemetry_real_input_sessions", 0) or 0),
        "suggestion_fresh": bool(freshness.get("suggestion_fresh", True)),
        "telemetry_summary": str(freshness.get("summary", "")),
        "command": command,
        "step": step or {},
        "next_action": next_action,
        "suggestion": str(DEFAULT_SUGGESTION),
        "output": str(output),
    }


def write_reports(report: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    command = " ".join(str(part) for part in report.get("command", []))
    lines = [
        "# Record Suggested Review",
        "",
        f"- Generated: {report['generated_at']}",
        f"- Status: {report['status']}",
        f"- Passed: {'YES' if report['passed'] else 'NO'}",
        f"- Dry run: {'YES' if report['dry_run'] else 'NO'}",
        f"- Note source: {report.get('note_source', '')}",
        f"- Target real-input index: {report['target_real_input_index']}",
        f"- Latest real-input index: {report['latest_real_input_index']}",
        f"- Review debt: {report['review_debt']}",
        f"- Remaining real-input sessions: {report['remaining_real_input_sessions']}",
        f"- Remaining linked reviews: {report['remaining_linked_reviews']}",
        f"- Suggestion fresh: {'YES' if report.get('suggestion_fresh', True) else 'NO'}",
        f"- Suggestion sessions: {report.get('suggestion_real_input_sessions', 0)}",
        f"- Telemetry sessions: {report.get('telemetry_real_input_sessions', 0)}",
        f"- Next action: {report['next_action']}",
    ]
    if command:
        lines.extend(["", "## Command", "", "```powershell", command, "```"])
    if report.get("resolved_note"):
        lines.extend(["", "## Resolved Note", "", str(report.get("resolved_note", ""))])
    if report.get("step"):
        step = report["step"]
        lines.extend(["", "## Step", "", f"- Result: {'PASS' if step.get('passed') else 'FAIL'}"])
        if step.get("stderr"):
            lines.extend(["", "```text", str(step.get("stderr", "")), "```"])
        elif step.get("stdout"):
            lines.extend(["", "```text", str(step.get("stdout", "")), "```"])
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def record_suggested_review(
    suggestion_path: Path,
    output: Path,
    note: str,
    accept_suggested_note: bool,
    score_override: str,
    check_override: str,
    replace_review: bool,
    allow_duplicate_review: bool,
    dry_run: bool,
    run_step: RunStep = run_subprocess,
) -> dict:
    suggestion = load_json(suggestion_path)
    if not suggestion:
        step = run_step([sys.executable, str(ROOT / "tools" / "suggest_manual_review_command.py")])
        suggestion = load_json(suggestion_path)
        if not suggestion:
            report = build_report({}, [], step, output, "missing", "", dry_run)
            write_reports(report, output)
            return report
    freshness = suggestion_freshness(suggestion, suggestion_path)
    if str(suggestion.get("action", "")) == "review_unreviewed_real_input_session" and not freshness["suggestion_fresh"]:
        report = build_report(suggestion, [], None, output, "stale", "", dry_run, freshness=freshness)
        write_reports(report, output)
        return report
    final_note = note.strip()
    note_source = "user"
    if note_is_placeholder(final_note):
        if accept_suggested_note:
            final_note = str(suggestion.get("suggested_note", "")).strip()
            note_source = "suggested"
        else:
            final_note = ""
            note_source = "placeholder_rejected"
    if not final_note and accept_suggested_note:
        final_note = str(suggestion.get("suggested_note", "")).strip()
        note_source = "suggested"
    if str(suggestion.get("action", "")) == "review_unreviewed_real_input_session" and not final_note:
        report = build_report(suggestion, [], {"command": [], "returncode": 2, "passed": False, "stdout": "", "stderr": "A real review note is required. Replace the placeholder --note text with what you actually observed, or pass --accept-suggested-note explicitly."}, output, note_source if note_source != "user" else "missing", "", dry_run, freshness=freshness)
        write_reports(report, output)
        return report
    command = build_review_command(
        suggestion,
        final_note,
        score_override=score_override,
        check_override=check_override,
        replace_review=replace_review,
        allow_duplicate_review=allow_duplicate_review,
    )
    step = None
    if command and not dry_run:
        step = run_step(command)
    report = build_report(suggestion, command, step, output, note_source, final_note, dry_run, freshness=freshness)
    write_reports(report, output)
    return report


def main() -> int:
    parser = argparse.ArgumentParser(description="Record the current suggested linked manual review safely.")
    parser.add_argument("--suggestion", default=str(DEFAULT_SUGGESTION))
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT))
    parser.add_argument("--note", default="", help="Human qualitative note for this real-input session.")
    parser.add_argument("--accept-suggested-note", action="store_true", help="Use the machine-suggested note when no --note is provided.")
    parser.add_argument("--score", default="", help="Optional score override, same format as run_manual_playtest.py --score.")
    parser.add_argument("--check", default="", help="Optional check override, same format as run_manual_playtest.py --check.")
    parser.add_argument("--replace-review", action="store_true")
    parser.add_argument("--allow-duplicate-review", action="store_true")
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()

    report = record_suggested_review(
        suggestion_path=Path(args.suggestion),
        output=Path(args.output),
        note=args.note,
        accept_suggested_note=bool(args.accept_suggested_note),
        score_override=args.score,
        check_override=args.check,
        replace_review=bool(args.replace_review),
        allow_duplicate_review=bool(args.allow_duplicate_review),
        dry_run=bool(args.dry_run),
    )
    print(f"record_suggested_review_json={Path(args.output)}")
    print(f"record_suggested_review_md={Path(args.output).with_suffix('.md')}")
    print(f"status={report['status']}")
    print(f"next_action={report['next_action']}")
    return 0 if report["passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
