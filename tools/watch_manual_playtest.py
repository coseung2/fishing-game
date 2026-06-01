#!/usr/bin/env python
"""Wait for a new real-input playtest session and refresh review guidance."""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
import time
from collections import Counter
from datetime import datetime
from pathlib import Path

try:
    from tools.analyze_playtest_telemetry import read_sessions
except ModuleNotFoundError:
    from analyze_playtest_telemetry import read_sessions


ROOT = Path(__file__).resolve().parents[1]
GODOT_ROOT = ROOT / "godot_fishing_aquarium"
DEFAULT_GODOT = Path(
    r"C:\Users\심보승\AppData\Local\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.6.2-stable_win64.exe"
)
DEFAULT_TELEMETRY = Path(os.environ.get("APPDATA", "")) / "Godot" / "app_userdata" / "Fishing Aquarium Tycoon" / "playtest_sessions.jsonl"
DEFAULT_OUTPUT = ROOT / "reports" / "manual_playtest_watch.json"


def real_input_count(path: Path) -> int:
    return len([item for item in read_sessions(path) if str(item.get("source", "unknown")) == "real_input"])


def telemetry_snapshot(path: Path) -> dict:
    sessions = read_sessions(path)
    source_counts = Counter(str(item.get("source", "unknown")) for item in sessions)
    stat = path.stat() if path.exists() else None
    recent = sessions[-3:]
    return {
        "exists": path.exists(),
        "size_bytes": int(stat.st_size) if stat else 0,
        "modified_at": datetime.fromtimestamp(stat.st_mtime).isoformat(timespec="seconds") if stat else "",
        "raw_sessions": len(sessions),
        "real_input_sessions": len([item for item in sessions if str(item.get("source", "unknown")) == "real_input"]),
        "source_counts": dict(sorted(source_counts.items())),
        "recent_sessions": [
            {
                "source": str(item.get("source", "unknown")),
                "result": str(item.get("result", "")),
                "fish_id": str(item.get("fish_id", "")),
                "fail_reason": str(item.get("fail_reason", "")),
                "review_hint": str(item.get("review_hint", "")),
                "generated_at": str(item.get("generated_at", item.get("timestamp", ""))),
            }
            for item in recent
        ],
    }


def timeout_diagnostics(before_snapshot: dict, after_snapshot: dict, launch_report: dict | None) -> list[str]:
    tips: list[str] = []
    if not after_snapshot.get("exists", False):
        tips.append("Telemetry file does not exist yet; finish one catch/fail loop in the launched Godot game.")
    elif int(after_snapshot.get("raw_sessions", 0) or 0) == int(before_snapshot.get("raw_sessions", 0) or 0):
        tips.append("Telemetry file did not receive any new row during the watch window.")
    elif int(after_snapshot.get("real_input_sessions", 0) or 0) == int(before_snapshot.get("real_input_sessions", 0) or 0):
        tips.append("Telemetry changed, but no new row had source=real_input; make sure the visible game was launched through the manual playtest flow.")
    if launch_report and launch_report.get("error"):
        tips.append(f"Godot launch error: {launch_report.get('error')}")
    if launch_report and not launch_report.get("already_running") and not launch_report.get("launched"):
        tips.append("Watcher did not find or launch a visible Godot project window.")
    if not tips:
        tips.append("Complete one full real-input loop, then rerun the watcher with a longer timeout.")
    return tips


def run_command(command: list[str]) -> dict:
    completed = subprocess.run(command, cwd=ROOT, text=True, capture_output=True)
    return {
        "command": command,
        "returncode": completed.returncode,
        "passed": completed.returncode == 0,
        "stdout": completed.stdout.strip(),
        "stderr": completed.stderr.strip(),
    }


def godot_is_running(project: Path) -> bool:
    try:
        completed = subprocess.run(
            [
                "powershell",
                "-NoProfile",
                "-Command",
                (
                    "Get-CimInstance Win32_Process | "
                    "Where-Object { $_.Name -like 'Godot*' -and $_.CommandLine -notmatch '--headless' } | "
                    "Select-Object -ExpandProperty CommandLine"
                ),
            ],
            cwd=ROOT,
            text=True,
            encoding="utf-8",
            errors="ignore",
            capture_output=True,
            timeout=10,
        )
    except (subprocess.SubprocessError, OSError):
        return False
    needle = str(project).lower()
    return any(needle in line.lower() for line in (completed.stdout or "").splitlines())


def launch_godot(godot: Path, project: Path, force: bool) -> dict:
    report = {
        "requested": bool(force),
        "already_running": godot_is_running(project),
        "launched": False,
        "godot": str(godot),
        "project": str(project),
        "error": "",
    }
    if report["already_running"] and not force:
        return report
    if not godot.exists():
        report["error"] = "Godot executable does not exist."
        return report
    if not (project / "project.godot").exists():
        report["error"] = "Godot project.godot does not exist."
        return report
    try:
        subprocess.Popen([str(godot), "--path", str(project)], cwd=ROOT)
        report["launched"] = True
    except OSError as exc:
        report["error"] = str(exc)
    return report


def watch_for_session(
    telemetry: Path,
    output: Path,
    timeout: int,
    interval: float,
    refresh: bool,
    launch_report: dict | None = None,
) -> dict:
    before_snapshot = telemetry_snapshot(telemetry)
    before = real_input_count(telemetry)
    deadline = time.monotonic() + max(0, timeout)
    observed = before
    timed_out = False
    while True:
        observed = real_input_count(telemetry)
        if observed > before:
            break
        if timeout >= 0 and time.monotonic() >= deadline:
            timed_out = True
            break
        time.sleep(max(0.25, interval))
    after_snapshot = telemetry_snapshot(telemetry)

    steps: list[dict] = []
    suggestion = {}
    if observed > before and refresh:
        steps.append(run_command([sys.executable, str(ROOT / "tools" / "run_manual_playtest.py"), "--no-launch"]))
        steps.append(run_command([sys.executable, str(ROOT / "tools" / "suggest_manual_review_command.py")]))
        steps.append(run_command([sys.executable, str(ROOT / "tools" / "manual_playtest_preflight.py"), "--refresh"]))
        steps.append(run_command([sys.executable, str(ROOT / "tools" / "build_next_playtest_packet.py")]))
        steps.append(run_command([sys.executable, str(ROOT / "tools" / "goal_dashboard.py")]))
        suggestion_path = ROOT / "reports" / "manual_review_command_suggestion.json"
        if suggestion_path.exists():
            try:
                suggestion = json.loads(suggestion_path.read_text(encoding="utf-8"))
            except json.JSONDecodeError:
                suggestion = {}
    packet = {}
    packet_path = ROOT / "reports" / "next_manual_playtest_packet.json"
    if packet_path.exists():
        try:
            packet = json.loads(packet_path.read_text(encoding="utf-8"))
        except json.JSONDecodeError:
            packet = {}

    report = {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "telemetry": str(telemetry),
        "before_real_input_sessions": before,
        "after_real_input_sessions": observed,
        "new_real_input_sessions": max(0, observed - before),
        "timed_out": timed_out,
        "timeout_seconds": timeout,
        "interval_seconds": interval,
        "launch": launch_report or {},
        "telemetry_before": before_snapshot,
        "telemetry_after": after_snapshot,
        "timeout_diagnostics": timeout_diagnostics(before_snapshot, after_snapshot, launch_report) if timed_out else [],
        "refreshed": bool(steps),
        "steps": steps,
        "next_action": (
            "Record the suggested linked qualitative review for the new real-input session."
            if observed > before
            else "Play one real-input catch/fail loop, then rerun this watcher or suggest_manual_review_command.py."
        ),
        "suggested_command": str(suggestion.get("suggested_command", "")),
        "required_action": str(suggestion.get("required_action", "")),
        "review_session_index": int(suggestion.get("target_real_input_index", 0) or 0),
        "review_debt": int(suggestion.get("review_debt", packet.get("review_debt", 0)) or 0),
        "remaining_real_input_sessions": int(suggestion.get("remaining_real_input_sessions", packet.get("remaining_real_input_sessions", 0)) or 0),
        "remaining_linked_reviews": int(suggestion.get("remaining_linked_reviews", packet.get("remaining_linked_reviews", 0)) or 0),
        "next_review_gate_action": str(suggestion.get("next_gate_action", packet.get("next_review_gate_action", ""))),
        "packet_status": str(packet.get("status", "")),
        "packet_safe_to_launch": bool(packet.get("safe_to_launch", False)),
    }
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    lines = [
        "# Manual Playtest Watch",
        "",
        f"- Generated: {report['generated_at']}",
        f"- Telemetry: `{report['telemetry']}`",
        f"- Real-input sessions: {before} -> {observed}",
        f"- New sessions: {report['new_real_input_sessions']}",
        f"- Timed out: {'YES' if timed_out else 'NO'}",
        f"- Refreshed reports: {'YES' if steps else 'NO'}",
        f"- Next action: {report['next_action']}",
        f"- Review debt: {report['review_debt']}",
        f"- Remaining real-input sessions: {report['remaining_real_input_sessions']}",
        f"- Remaining linked reviews: {report['remaining_linked_reviews']}",
        f"- Next review gate action: {report['next_review_gate_action'] or '-'}",
        f"- Next packet: {report['packet_status'] or 'unknown'} / safe launch {'YES' if report['packet_safe_to_launch'] else 'NO'}",
        f"- Telemetry raw rows: {after_snapshot.get('raw_sessions', 0)}",
        f"- Telemetry source counts: {json.dumps(after_snapshot.get('source_counts', {}), ensure_ascii=False)}",
    ]
    if report["suggested_command"]:
        lines.extend(["", "## Suggested Review Command", "", "```powershell", report["suggested_command"], "```"])
    if report.get("timeout_diagnostics"):
        lines.extend(["", "## Timeout Diagnostics", ""])
        for item in report["timeout_diagnostics"]:
            lines.append(f"- {item}")
    if after_snapshot.get("recent_sessions"):
        lines.extend(["", "## Recent Telemetry Rows", "", "| source | result | fish | fail | review hint | time |", "|---|---|---|---|---|---|"])
        for item in after_snapshot["recent_sessions"]:
            lines.append(
                f"| {item.get('source', '')} | {item.get('result', '')} | {item.get('fish_id', '')} | {item.get('fail_reason', '')} | {item.get('review_hint', '')} | {item.get('generated_at', '')} |"
            )
    if report.get("launch"):
        launch = report["launch"]
        lines.extend(["", "## Launch", ""])
        lines.append(f"- already running: {'YES' if launch.get('already_running') else 'NO'}")
        lines.append(f"- launched: {'YES' if launch.get('launched') else 'NO'}")
        if launch.get("error"):
            lines.append(f"- error: {launch.get('error')}")
    if steps:
        lines.extend(["", "## Refresh Steps", "", "| command | result |", "|---|---|"])
        for step in steps:
            lines.append(f"| `{' '.join(step['command'])}` | {'PASS' if step['passed'] else 'FAIL'} |")
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return report


def main() -> int:
    parser = argparse.ArgumentParser(description="Watch telemetry until a new real-input playtest session appears.")
    parser.add_argument("--telemetry", default=str(DEFAULT_TELEMETRY))
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT))
    parser.add_argument("--timeout", type=int, default=900, help="Seconds to wait. Use -1 to wait indefinitely.")
    parser.add_argument("--interval", type=float, default=2.0)
    parser.add_argument("--launch", action="store_true", help="Launch Godot before watching if it is not already running.")
    parser.add_argument("--force-launch", action="store_true", help="Launch a new Godot window even if one appears to be running.")
    parser.add_argument("--godot", default=str(DEFAULT_GODOT))
    parser.add_argument("--project", default=str(GODOT_ROOT))
    parser.add_argument("--no-refresh", action="store_true")
    parser.add_argument("--strict", action="store_true", help="Exit non-zero if no new session appears before timeout.")
    args = parser.parse_args()

    launch_report = {}
    if args.launch or args.force_launch:
        launch_report = launch_godot(Path(args.godot), Path(args.project), args.force_launch)
    report = watch_for_session(Path(args.telemetry), Path(args.output), args.timeout, args.interval, not args.no_refresh, launch_report)
    print(f"manual_playtest_watch_json={Path(args.output)}")
    print(f"manual_playtest_watch_md={Path(args.output).with_suffix('.md')}")
    print(f"new_real_input_sessions={report['new_real_input_sessions']}")
    if report.get("suggested_command"):
        print(f"suggested_command={report['suggested_command']}")
    if args.strict and int(report["new_real_input_sessions"]) <= 0:
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
