#!/usr/bin/env python
"""Export Godot playtest telemetry JSONL into a spreadsheet-friendly CSV."""

from __future__ import annotations

import argparse
import csv
import json
import os
from datetime import datetime
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
DEFAULT_INPUT = Path(os.environ.get("APPDATA", "")) / "Godot" / "app_userdata" / "Fishing Aquarium Tycoon" / "playtest_sessions.jsonl"
DEFAULT_OUTPUT = ROOT / "reports" / "playtest_sessions_real_input.csv"
DEFAULT_REPORT = ROOT / "reports" / "playtest_sessions_csv_export.json"

CSV_FIELDS = [
    "source",
    "fish_id",
    "fish_pattern",
    "result",
    "fail_reason",
    "bait",
    "line",
    "hook",
    "float_depth",
    "rod_tier",
    "cast_power",
    "cast_distance",
    "bite_wait_time",
    "hook_success",
    "hookset_quality",
    "hookset_window_remaining",
    "fight_duration",
    "max_tension",
    "min_tension",
    "slack_time",
    "tension_danger_time",
    "line_out_warning_time",
    "strike_window_time",
    "risk_cue_time",
    "slack_events",
    "max_line_out_ratio",
    "max_fish_depth",
    "min_fish_depth",
    "max_abs_fish_side",
    "max_abs_rod_aim",
    "max_rod_pitch",
    "min_rod_pitch",
    "avg_depth_match",
    "strike_attempts",
    "perfect_hits",
    "feedback",
    "feedback_action_key",
    "feedback_controls",
    "practice_focus",
    "review_metric",
    "review_hint",
]


def read_sessions(path: Path) -> list[dict]:
    if not path.exists():
        return []
    sessions: list[dict] = []
    for line_number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), start=1):
        line = line.strip()
        if not line:
            continue
        try:
            parsed = json.loads(line)
        except json.JSONDecodeError as exc:
            raise ValueError(f"Invalid JSON on line {line_number}: {exc}") from exc
        if isinstance(parsed, dict):
            sessions.append(parsed)
    return sessions


def filtered_sessions(sessions: list[dict], source: str) -> list[dict]:
    if source == "all":
        return sessions
    return [item for item in sessions if str(item.get("source", "unknown")) == source]


def csv_row(session: dict) -> dict:
    return {field: session.get(field, "") for field in CSV_FIELDS}


def export_csv(input_path: Path, output_path: Path, source: str = "real_input") -> dict:
    sessions = read_sessions(input_path)
    rows = filtered_sessions(sessions, source)
    output_path.parent.mkdir(parents=True, exist_ok=True)
    with output_path.open("w", encoding="utf-8-sig", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=CSV_FIELDS)
        writer.writeheader()
        for session in rows:
            writer.writerow(csv_row(session))
    return {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "input": str(input_path),
        "output": str(output_path),
        "source_filter": source,
        "raw_sessions": len(sessions),
        "exported_sessions": len(rows),
        "fields": CSV_FIELDS,
    }


def write_reports(report: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    lines = [
        "# Playtest CSV Export",
        "",
        f"- Generated: {report['generated_at']}",
        f"- Input: `{report['input']}`",
        f"- Output: `{report['output']}`",
        f"- Source filter: {report['source_filter']}",
        f"- Raw sessions: {report['raw_sessions']}",
        f"- Exported sessions: {report['exported_sessions']}",
        "",
        "## Fields",
        "",
    ]
    for field in report["fields"]:
        lines.append(f"- `{field}`")
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Export playtest JSONL telemetry to CSV.")
    parser.add_argument("--input", default=str(DEFAULT_INPUT))
    parser.add_argument("--output-csv", default=str(DEFAULT_OUTPUT))
    parser.add_argument("--report", default=str(DEFAULT_REPORT))
    parser.add_argument("--source", default="real_input", choices=["real_input", "smoke", "input_smoke", "balance_sim", "all"])
    args = parser.parse_args()

    report = export_csv(Path(args.input), Path(args.output_csv), args.source)
    json_path, md_path = write_reports(report, Path(args.report))
    print(f"playtest_csv={report['output']}")
    print(f"playtest_csv_export_json={json_path}")
    print(f"playtest_csv_export_md={md_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
