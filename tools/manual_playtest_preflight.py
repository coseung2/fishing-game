#!/usr/bin/env python
"""Check whether the local project is ready for the next real-input playtest loop."""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
from datetime import datetime
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
REPORTS = ROOT / "reports"
DEFAULT_OUTPUT = REPORTS / "manual_playtest_preflight.json"
DEFAULT_GODOT = Path(
    r"C:\Users\심보승\AppData\Local\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.6.2-stable_win64.exe"
)
DEFAULT_TELEMETRY = Path(os.environ.get("APPDATA", "")) / "Godot" / "app_userdata" / "Fishing Aquarium Tycoon" / "playtest_sessions.jsonl"
DEFAULT_REVIEWS = REPORTS / "manual_playtest_reviews.jsonl"
DEFAULT_PROJECT = ROOT / "godot_fishing_aquarium"
WATCH_COMMAND = 'python tools\\playtest_cycle.py --clean-instances --watch --review-note "<플레이 후 관찰>"'


def is_safe_play_command(command: str) -> bool:
    return (
        ("run_manual_playtest.py" in command and "--require-review-before-launch" in command)
        or ("watch_manual_playtest.py" in command and "--launch" in command)
        or ("playtest_cycle.py" in command and "--watch" in command)
    )


def is_safe_review_command(command: str) -> bool:
    return (
        "record_suggested_review.py" in command
        or ("run_manual_playtest.py" in command and "--no-launch" in command and "--score" in command)
    )


def load_json(path: Path) -> dict:
    if not path.exists():
        return {}
    try:
        parsed = json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError:
        return {}
    return parsed if isinstance(parsed, dict) else {}


def add_check(checks: list[dict], name: str, passed: bool, severity: str, evidence: str, detail: str = "") -> None:
    checks.append(
        {
            "name": name,
            "passed": bool(passed),
            "severity": severity,
            "evidence": evidence,
            "detail": detail,
        }
    )


def run_refresh(reports_dir: Path) -> dict:
    if reports_dir != REPORTS:
        return {"skipped": True, "reason": "custom reports dir"}
    completed = subprocess.run(
        [sys.executable, str(ROOT / "tools" / "refresh_goal_reports.py")],
        cwd=ROOT,
        capture_output=True,
        text=True,
    )
    return {
        "skipped": False,
        "returncode": completed.returncode,
        "stdout": completed.stdout[-2000:],
        "stderr": completed.stderr[-2000:],
    }


def running_godot_processes(project: Path = DEFAULT_PROJECT) -> list[dict]:
    script = (
        "Get-CimInstance Win32_Process | "
        "Where-Object { $_.Name -like 'Godot*' -and $_.CommandLine -match '--path' } | "
        "Select-Object ProcessId,Name,CommandLine | ConvertTo-Json -Depth 2"
    )
    try:
        completed = subprocess.run(
            ["powershell", "-NoProfile", "-Command", script],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="ignore",
            timeout=8,
        )
    except (OSError, subprocess.TimeoutExpired):
        return []
    if completed.returncode != 0 or not completed.stdout.strip():
        return []
    try:
        parsed = json.loads(completed.stdout)
    except json.JSONDecodeError:
        return []
    rows = parsed if isinstance(parsed, list) else [parsed]
    project_text = str(project).lower()
    processes = []
    for row in rows:
        if not isinstance(row, dict):
            continue
        command_line = str(row.get("CommandLine", ""))
        if project_text and project_text not in command_line.lower():
            continue
        processes.append(
            {
                "pid": int(row.get("ProcessId", 0) or 0),
                "name": str(row.get("Name", "")),
                "command_line": command_line,
            }
        )
    return processes


def build_preflight(
    godot: Path = DEFAULT_GODOT,
    project: Path = DEFAULT_PROJECT,
    telemetry: Path = DEFAULT_TELEMETRY,
    reviews: Path = DEFAULT_REVIEWS,
    reports_dir: Path = REPORTS,
    refresh_reports: bool = False,
) -> dict:
    refresh_run = run_refresh(reports_dir) if refresh_reports else {"skipped": True, "reason": "disabled"}
    dashboard = load_json(reports_dir / "goal_dashboard.json")
    suggestion = load_json(reports_dir / "manual_review_command_suggestion.json")
    telemetry_summary = load_json(reports_dir / "playtest_telemetry_summary.json")
    refresh = load_json(reports_dir / "goal_report_refresh.json")
    asset_audit = load_json(reports_dir / "godot_asset_audit.json")
    handoff = load_json(reports_dir / "goal_handoff_validation.json")
    manual_run = load_json(reports_dir / "manual_playtest_run.json")
    manual_review_waiver = load_json(reports_dir / "manual_review_waiver.json")
    receiver = load_json(reports_dir / "runpod_asset_receiver.json")
    practice = load_json(reports_dir / "manual_practice_plan.json")
    polish = load_json(reports_dir / "polish_priority_plan.json")

    checks: list[dict] = []
    godot_processes = running_godot_processes(project)
    add_check(checks, "godot_executable_exists", godot.exists(), "S0", str(godot))
    add_check(checks, "project_file_exists", (project / "project.godot").exists(), "S0", str(project / "project.godot"))
    add_check(
        checks,
        "goal_refresh_passed",
        bool(refresh.get("passed", False)),
        "S1",
        "reports/goal_report_refresh.json",
        str(refresh.get("note", "")),
    )
    add_check(
        checks,
        "goal_handoff_passed",
        bool(handoff.get("passed", False)),
        "S1",
        "reports/goal_handoff_validation.json",
    )
    card_record = str(dashboard.get("playtest_card", {}).get("record", ""))
    add_check(
        checks,
        "dashboard_record_command_safe",
        is_safe_play_command(card_record) or is_safe_review_command(card_record),
        "S1",
        "reports/goal_dashboard.json playtest_card.record",
        card_record,
    )
    suggestion_reviews = Path(str(suggestion.get("reviews", ""))) if suggestion.get("reviews") else Path("")
    add_check(
        checks,
        "review_source_matches_default",
        suggestion_reviews == reviews,
        "S1",
        "reports/manual_review_command_suggestion.json reviews",
        str(suggestion_reviews),
    )
    add_check(
        checks,
        "suggestion_matches_telemetry_count",
        int(suggestion.get("real_input_sessions", 0) or 0) == int(telemetry_summary.get("sessions", 0) or 0),
        "S1",
        "manual review suggestion + telemetry summary",
        f"suggestion={suggestion.get('real_input_sessions', 0)} telemetry={telemetry_summary.get('sessions', 0)}",
    )
    add_check(
        checks,
        "manual_report_refresh_passed",
        bool(manual_run.get("goal_report_refresh", {}).get("passed", False))
        or bool(refresh.get("passed", False)),
        "S2",
        "reports/manual_playtest_run.json goal_report_refresh or reports/goal_report_refresh.json",
        (
            "manual report embedded refresh is missing/stale; current goal refresh is PASS"
            if not bool(manual_run.get("goal_report_refresh", {}).get("passed", False)) and bool(refresh.get("passed", False))
            else ""
        ),
    )
    action = str(suggestion.get("action", ""))
    direct_review_command = str(suggestion.get("record_review_command", ""))
    record_review_command = str(suggestion.get("record_suggested_review_command", "")).strip() or direct_review_command
    if action == "review_unreviewed_real_input_session":
        add_check(
            checks,
            "pending_review_command_safe",
            is_safe_review_command(record_review_command),
            "S1",
            "reports/manual_review_command_suggestion.json record_suggested_review_command",
            record_review_command,
        )
    else:
        add_check(
            checks,
            "next_play_command_safe",
            is_safe_play_command(str(suggestion.get("next_play_command", card_record))),
            "S1",
            "reports/manual_review_command_suggestion.json next_play_command",
            str(suggestion.get("next_play_command", card_record)),
        )
    placeholder_assets = [
        str(item.get("asset_key", ""))
        for item in asset_audit.get("assets", [])
        if item.get("source_type") == "placeholder"
    ]
    add_check(
        checks,
        "placeholder_assets_known",
        True,
        "INFO",
        "reports/godot_asset_audit.json",
        ", ".join(placeholder_assets) if placeholder_assets else "none",
    )
    receiver_waiting = bool(receiver) and str(receiver.get("status", "")) == "no_source"
    if receiver_waiting or placeholder_assets:
        detail_parts = []
        if receiver_waiting:
            detail_parts.append("RunPod receiver is WAITING/no_source")
        if placeholder_assets:
            detail_parts.append("placeholder assets: " + ", ".join(placeholder_assets))
        add_check(
            checks,
            "final_asset_visuals_pending",
            False,
            "INFO",
            "reports/runpod_asset_receiver.json + reports/godot_asset_audit.json",
            "; ".join(detail_parts),
        )
    add_check(
        checks,
        "telemetry_path_parent_exists",
        telemetry.parent.exists(),
        "S2",
        str(telemetry.parent),
    )
    add_check(
        checks,
        "single_godot_project_instance",
        len(godot_processes) <= 1,
        "S2",
        "Win32_Process Godot --path project scan",
        (
            f"{len(godot_processes)} running project instance(s): "
            + ", ".join(str(item.get("pid", "")) for item in godot_processes)
            + (
                "; run python tools\\ensure_single_godot_instance.py --apply --keep newest if input focus is confusing"
                if len(godot_processes) > 1
                else ""
            )
        )
        if godot_processes
        else "none",
    )

    blocking = [item for item in checks if not item["passed"] and item["severity"] in {"S0", "S1"}]
    warnings = [item for item in checks if not item["passed"] and item["severity"] not in {"S0", "S1"}]
    playtest = dashboard.get("playtest", {})
    review_waived = bool(manual_review_waiver.get("waived", False)) and bool(manual_review_waiver.get("requested_by_user", False))
    review_is_required = action == "review_unreviewed_real_input_session" and not review_waived
    watch_command = WATCH_COMMAND
    next_command = record_review_command if review_is_required and record_review_command else watch_command
    ready_to_launch = not blocking and not review_is_required
    suggestion_session_count = int(suggestion.get("real_input_sessions", 0) or 0)
    telemetry_session_count = int(telemetry_summary.get("sessions", 0) or 0)
    review_queue = [
        item
        for item in suggestion.get("review_queue", [])
        if isinstance(item, dict)
    ]
    next_review = review_queue[0] if review_queue else {}
    return {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "passed": not blocking,
        "ready_to_launch": ready_to_launch,
        "status": "READY_TO_LAUNCH" if ready_to_launch else ("REVIEW_REQUIRED" if review_is_required else "BLOCKED"),
        "blocking_checks": blocking,
        "warning_checks": warnings,
        "checks": checks,
        "next_command": next_command or watch_command,
        "next_real_input_command": watch_command,
        "watch_command": watch_command,
        "record_review_command": record_review_command,
        "direct_review_command": direct_review_command,
        "review_required_action": str(suggestion.get("required_action", "")),
        "review_waived": review_waived,
        "review_waiver_reason": str(manual_review_waiver.get("reason", "")),
        "review_debt": int(suggestion.get("review_debt", 0) or 0),
        "review_queue_generated_at": str(suggestion.get("generated_at", "")),
        "review_queue_real_input_sessions": suggestion_session_count,
        "review_queue_fresh": suggestion_session_count == telemetry_session_count,
        "next_review_session_index": int(next_review.get("session_index", 0) or 0),
        "next_review_fish_id": str(next_review.get("fish_id", "")),
        "next_review_result": str(next_review.get("result", "")),
        "next_review_fail_reason": str(next_review.get("fail_reason", "")),
        "remaining_real_input_sessions": int(suggestion.get("remaining_real_input_sessions", 0) or 0),
        "remaining_linked_reviews": int(suggestion.get("remaining_linked_reviews", 0) or 0),
        "next_review_gate_action": str(suggestion.get("next_gate_action", "")),
        "real_input_sessions": int(playtest.get("real_input_sessions", telemetry_summary.get("sessions", 0)) or 0),
        "manual_reviews": int(playtest.get("manual_reviews", 0) or 0),
        "placeholder_assets": placeholder_assets,
        "final_asset_visuals_pending": receiver_waiting or bool(placeholder_assets),
        "asset_visual_note": (
            "This launch is suitable for fallback/input feel validation; final visual review still needs downloaded RunPod raw PNG assets."
            if receiver_waiting or placeholder_assets
            else "RunPod asset receiver is no longer waiting and no placeholder assets were detected."
        ),
        "telemetry": str(telemetry),
        "reviews": str(reviews),
        "godot_processes": godot_processes,
        "practice_drills": list(practice.get("drills", [])),
        "handfeel_metrics": dict(practice.get("handfeel_metrics", {})),
        "practice_plan_source": str(reports_dir / "manual_practice_plan.json"),
        "top_polish_priorities": list(polish.get("priorities", []))[:4],
        "refresh_run": refresh_run,
    }


def write_reports(report: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    watch_command = report.get("watch_command", WATCH_COMMAND)
    lines = [
        "# Manual Playtest Preflight",
        "",
        f"- Generated: {report['generated_at']}",
        f"- Overall: {'PASS' if report['passed'] else 'REVIEW'}",
        f"- Ready to launch: {'YES' if report['ready_to_launch'] else 'NO'}",
        f"- Status: {report['status']}",
        f"- Real-input sessions: {report['real_input_sessions']}/5",
        f"- Manual reviews: {report['manual_reviews']}/5",
        f"- Review debt: {report.get('review_debt', 0)}",
        f"- Review queue generated: {report.get('review_queue_generated_at', '') or 'unknown'}",
        f"- Review queue freshness: {'FRESH' if report.get('review_queue_fresh') else 'STALE'}",
        f"- Next review session: {report.get('next_review_session_index', 0) or 'none'} {report.get('next_review_fish_id', '')} {report.get('next_review_result', '')}{(':' + report.get('next_review_fail_reason', '')) if report.get('next_review_fail_reason') else ''}",
        f"- Remaining real-input sessions: {report.get('remaining_real_input_sessions', 0)}",
        f"- Remaining linked reviews: {report.get('remaining_linked_reviews', 0)}",
        f"- Next review gate action: {report.get('next_review_gate_action', '')}",
        f"- Next command: `{report['next_command']}`",
        f"- Watch command: `{watch_command}`",
        f"- Required action: {report['review_required_action']}",
        f"- Placeholder assets: {', '.join(report['placeholder_assets']) if report['placeholder_assets'] else 'none'}",
        f"- Asset visual note: {report.get('asset_visual_note', '')}",
        f"- Running Godot project instances: {len(report.get('godot_processes', []))}",
        "",
        "| check | result | severity | detail |",
        "|---|---|---|---|",
    ]
    for item in report["checks"]:
        lines.append(
            f"| {item['name']} | {'PASS' if item['passed'] else 'REVIEW'} | {item['severity']} | {item.get('detail', '') or item.get('evidence', '')} |"
        )
    if report["blocking_checks"]:
        lines.extend(["", "## Blocking Checks", ""])
        for item in report["blocking_checks"]:
            lines.append(f"- {item['name']}: {item.get('detail', '') or item.get('evidence', '')}")
    if report["warning_checks"]:
        lines.extend(["", "## Warnings", ""])
        for item in report["warning_checks"]:
            lines.append(f"- {item['name']}: {item.get('detail', '') or item.get('evidence', '')}")
    if report.get("godot_processes"):
        lines.extend(["", "## Running Godot Instances", ""])
        for item in report["godot_processes"]:
            lines.append(f"- PID {item.get('pid')}: `{item.get('command_line', '')}`")
    if report.get("top_polish_priorities"):
        lines.extend(["", "## Top Polish Priorities", "", "| priority | why | action |", "|---|---|---|"])
        for item in report["top_polish_priorities"]:
            lines.append(f"| {item.get('severity', '')} {item.get('title', '')} | {item.get('why', '')} | {item.get('action', '')} |")
    if report.get("practice_drills"):
        lines.extend(
            [
                "",
                "## Practice Drills",
                "",
                "| action | drill | observe | check | evidence |",
                "|---|---|---|---|---|",
            ]
        )
        for drill in report["practice_drills"]:
            lines.append(
                "| {action} | {drill} | {observe} | {check} | {evidence} |".format(
                    action=drill.get("action", ""),
                    drill=drill.get("drill", ""),
                    observe=drill.get("observe", ""),
                    check=drill.get("check", ""),
                    evidence=drill.get("evidence", ""),
                )
            )
    if report.get("handfeel_metrics"):
        metrics = report["handfeel_metrics"]
        lines.extend(
            [
                "",
                "## Handfeel Evidence",
                "",
                f"- Avg danger reel time: {metrics.get('avg_danger_reel_time', 0)}",
                f"- Avg reel release ratio: {metrics.get('avg_reel_release_ratio', 0)}",
                f"- Avg rod lift time: {metrics.get('avg_rod_lift_time', 0)}",
                f"- Total drag adjustments: {metrics.get('total_drag_adjustments', 0)}",
            ]
        )
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Check readiness for the next real-input manual playtest.")
    parser.add_argument("--godot", default=str(DEFAULT_GODOT))
    parser.add_argument("--project", default=str(DEFAULT_PROJECT))
    parser.add_argument("--telemetry", default=str(DEFAULT_TELEMETRY))
    parser.add_argument("--reviews", default=str(DEFAULT_REVIEWS))
    parser.add_argument("--reports", default=str(REPORTS))
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT))
    parser.add_argument("--refresh", action="store_true", help="Refresh goal reports before checking the preflight state.")
    args = parser.parse_args()

    report = build_preflight(
        godot=Path(args.godot),
        project=Path(args.project),
        telemetry=Path(args.telemetry),
        reviews=Path(args.reviews),
        reports_dir=Path(args.reports),
        refresh_reports=args.refresh,
    )
    json_path, md_path = write_reports(report, Path(args.output))
    print(f"manual_playtest_preflight_json={json_path}")
    print(f"manual_playtest_preflight_md={md_path}")
    print(f"ready_to_launch={'YES' if report['ready_to_launch'] else 'NO'}")
    return 0 if report["ready_to_launch"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
