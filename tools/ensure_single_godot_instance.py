#!/usr/bin/env python
"""Report or reduce duplicate visible Godot project instances."""

from __future__ import annotations

import argparse
import json
import subprocess
from datetime import datetime
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
DEFAULT_PROJECT = ROOT / "godot_fishing_aquarium"
DEFAULT_OUTPUT = ROOT / "reports" / "godot_instance_guard.json"


def running_godot_processes(project: Path) -> list[dict]:
    script = (
        "Get-CimInstance Win32_Process | "
        "Where-Object { $_.Name -like 'Godot*' -and $_.CommandLine -match '--path' -and $_.CommandLine -notmatch '--headless' } | "
        "Select-Object ProcessId,Name,CommandLine,CreationDate | ConvertTo-Json -Depth 3"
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
                "creation_date": str(row.get("CreationDate", "")),
            }
        )
    return sorted(processes, key=lambda item: (item.get("creation_date", ""), item.get("pid", 0)))


def choose_keep_pid(processes: list[dict], keep: str) -> int:
    if not processes:
        return 0
    if keep == "newest":
        return int(processes[-1]["pid"])
    return int(processes[0]["pid"])


def stop_process(pid: int) -> dict:
    try:
        completed = subprocess.run(
            ["powershell", "-NoProfile", "-Command", f"Stop-Process -Id {pid} -Force"],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="ignore",
            timeout=8,
        )
    except (OSError, subprocess.TimeoutExpired) as exc:
        return {"pid": pid, "stopped": False, "error": str(exc)}
    return {
        "pid": pid,
        "stopped": completed.returncode == 0,
        "stdout": completed.stdout.strip(),
        "stderr": completed.stderr.strip(),
    }


def build_report(project: Path, apply: bool, keep: str) -> dict:
    before = running_godot_processes(project)
    keep_pid = choose_keep_pid(before, keep)
    duplicate_pids = [int(item["pid"]) for item in before if int(item["pid"]) != keep_pid]
    stopped = []
    if apply and duplicate_pids:
        for pid in duplicate_pids:
            stopped.append(stop_process(pid))
    after = running_godot_processes(project) if apply else before
    return {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "project": str(project),
        "mode": "apply" if apply else "dry_run",
        "keep": keep,
        "keep_pid": keep_pid,
        "duplicate_count": max(0, len(before) - 1),
        "before": before,
        "duplicate_pids": duplicate_pids,
        "stopped": stopped,
        "after": after,
        "passed": len(after) <= 1 if apply else len(before) <= 1,
        "next_action": (
            "No duplicate visible Godot project instances."
            if len(before) <= 1
            else (
                "Duplicates stopped; use the remaining Godot window for real-input playtest."
                if apply
                else f"Run python tools\\ensure_single_godot_instance.py --apply --keep {keep} to close duplicate project windows."
            )
        ),
    }


def write_reports(report: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    lines = [
        "# Godot Instance Guard",
        "",
        f"- Generated: {report['generated_at']}",
        f"- Mode: {report['mode']}",
        f"- Project: `{report['project']}`",
        f"- Keep: {report['keep']} (PID {report['keep_pid'] or 'n/a'})",
        f"- Duplicate count: {report['duplicate_count']}",
        f"- Passed: {'YES' if report['passed'] else 'NO'}",
        f"- Next action: {report['next_action']}",
        "",
        "## Before",
    ]
    if report["before"]:
        for item in report["before"]:
            marker = " KEEP" if int(item.get("pid", 0)) == int(report.get("keep_pid", 0)) else ""
            lines.append(f"- PID {item.get('pid')}{marker}: `{item.get('command_line', '')}`")
    else:
        lines.append("- none")
    if report["stopped"]:
        lines.extend(["", "## Stopped", ""])
        for item in report["stopped"]:
            lines.append(f"- PID {item.get('pid')}: {'PASS' if item.get('stopped') else 'FAIL'} {item.get('stderr') or item.get('error') or ''}")
    if report["mode"] == "apply":
        lines.extend(["", "## After", ""])
        if report["after"]:
            for item in report["after"]:
                lines.append(f"- PID {item.get('pid')}: `{item.get('command_line', '')}`")
        else:
            lines.append("- none")
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Report or close duplicate visible Godot project instances.")
    parser.add_argument("--project", default=str(DEFAULT_PROJECT))
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT))
    parser.add_argument("--apply", action="store_true", help="Stop duplicate project instances.")
    parser.add_argument("--keep", choices=["oldest", "newest"], default="newest")
    args = parser.parse_args()

    report = build_report(Path(args.project), bool(args.apply), args.keep)
    json_path, md_path = write_reports(report, Path(args.output))
    print(f"godot_instance_guard_json={json_path}")
    print(f"godot_instance_guard_md={md_path}")
    print(f"duplicate_count={report['duplicate_count']}")
    return 0 if report["passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
