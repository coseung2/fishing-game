#!/usr/bin/env python
"""Launch or analyze a manual Godot playtest and summarize new real-input telemetry."""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
from datetime import datetime
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from tools.analyze_playtest_telemetry import read_sessions, summarize, write_reports
from tools.analyze_manual_reviews import read_reviews, summarize_reviews, write_reports as write_review_reports
from tools.build_polish_plan import build_plan, load_json, write_reports as write_polish_reports
from tools.export_playtest_csv import export_csv, write_reports as write_csv_reports
from tools.suggest_manual_review_command import build_suggestion, write_reports as write_suggestion_reports

GODOT_ROOT = ROOT / "godot_fishing_aquarium"
DEFAULT_GODOT = Path(
    r"C:\Users\심보승\AppData\Local\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.6.2-stable_win64.exe"
)
DEFAULT_TELEMETRY = Path(os.environ.get("APPDATA", "")) / "Godot" / "app_userdata" / "Fishing Aquarium Tycoon" / "playtest_sessions.jsonl"
DEFAULT_TARGET_SESSIONS = 5
MANUAL_CHECKLIST = [
    "Start near a fishing point and cast with left-click hold/release or F.",
    "Confirm active fishing hides the management side panel.",
    "Confirm the compact tackle HUD shows bait, float depth, line, hook, rod tier, drag, tension, and line-out without covering the bobber.",
    "Confirm the bottom context cue changes for bite, tension danger, slack, line-out, strike, and landing, with separate hand-action chips.",
    "Confirm compact fight risk timing is readable in the active HUD: danger seconds, slack countdown, line-out limit, strike window, and action chips.",
    "Confirm fish-behavior cues are actionable: dash -> side match/short reel, dive -> rod lift/depth control, erratic -> A/D tracking, helped by action chips.",
    "Complete at least one full result: catch to bag/aquarium or a clear fail reason with a next-action feedback line.",
    "After a catch, visit the aquarium and exhibit a fish with V.",
    "Confirm the aquarium reward summary shows income, appeal, bonus multiplier, next bonus goal, and the V exhibit income delta versus G bag sale value.",
]
CHECKLIST_KEYS = {
    "cast": "Start near a fishing point and cast with left-click hold/release or F.",
    "hud": "Confirm active fishing hides the management side panel.",
    "tackle": "Confirm the compact tackle HUD shows bait, float depth, line, hook, rod tier, drag, tension, and line-out without covering the bobber.",
    "cue": "Confirm the bottom context cue and active HUD risk timing change for bite, tension danger, slack countdown, line-out limit, strike window, landing, and separate hand-action chips.",
    "pattern": "Confirm fish-behavior cues are actionable: dash -> side match/short reel, dive -> rod lift/depth control, erratic -> A/D tracking, helped by action chips.",
    "result": "Complete at least one full result: catch to bag/aquarium or a clear fail reason with a next-action feedback line.",
    "aquarium": "After a catch, visit the aquarium and exhibit a fish with V.",
    "reward": "Confirm the aquarium reward summary shows income, appeal, bonus multiplier, next bonus goal, and the V exhibit income delta versus G bag sale value.",
}
CHECK_RESULT_VALUES = {"pass", "fail", "na"}
FEEL_SCORE_KEYS = [
    "input_responsiveness",
    "fishing_readability",
    "fight_tension",
    "reward_clarity",
    "aquarium_motivation",
    "visual_polish",
]


def parse_scores(raw: str) -> dict[str, int]:
    scores: dict[str, int] = {}
    if not raw.strip():
        return scores
    aliases = {
        "input": "input_responsiveness",
        "readability": "fishing_readability",
        "fight": "fight_tension",
        "reward": "reward_clarity",
        "aquarium": "aquarium_motivation",
        "visual": "visual_polish",
    }
    for part in raw.split(","):
        if not part.strip():
            continue
        if "=" not in part:
            raise ValueError(f"Score entry must use key=value: {part}")
        key, value = [item.strip() for item in part.split("=", 1)]
        key = aliases.get(key, key)
        if key not in FEEL_SCORE_KEYS:
            raise ValueError(f"Unknown score key: {key}")
        score = int(value)
        if score < 1 or score > 5:
            raise ValueError(f"Score must be 1..5 for {key}: {score}")
        scores[key] = score
    return scores


def parse_check_results(raw: str) -> dict[str, str]:
    results: dict[str, str] = {}
    if not raw.strip():
        return results
    for part in raw.split(","):
        if not part.strip():
            continue
        if "=" not in part:
            raise ValueError(f"Check entry must use key=value: {part}")
        key, value = [item.strip().lower() for item in part.split("=", 1)]
        if key not in CHECKLIST_KEYS:
            raise ValueError(f"Unknown check key: {key}")
        if value not in CHECK_RESULT_VALUES:
            raise ValueError(f"Check value must be pass, fail, or na for {key}: {value}")
        results[key] = value
    return results


def append_review(output: Path, review: dict) -> None:
    output.parent.mkdir(parents=True, exist_ok=True)
    with output.open("a", encoding="utf-8") as handle:
        handle.write(json.dumps(review, ensure_ascii=False) + "\n")


def replace_review(output: Path, review_session_index: int, review: dict) -> None:
    output.parent.mkdir(parents=True, exist_ok=True)
    rows = [
        item
        for item in read_reviews(output)
        if int(item.get("review_session_index", 0) or 0) != int(review_session_index)
    ]
    rows.append(review)
    output.write_text(
        "\n".join(json.dumps(item, ensure_ascii=False) for item in rows) + "\n",
        encoding="utf-8",
    )


def resolve_review_session_index(real_input_total: int, requested_index: int, has_review_input: bool) -> int:
    if not has_review_input:
        return int(requested_index or real_input_total)
    if real_input_total <= 0:
        raise ValueError("Cannot record a qualitative review before a real-input session exists.")
    resolved = int(requested_index or real_input_total)
    if resolved < 1:
        raise ValueError(f"Review session index must be >= 1: {resolved}")
    if resolved > real_input_total:
        raise ValueError(
            f"Review session index {resolved} is out of range for {real_input_total} real-input session(s)."
        )
    return resolved


def reviewed_session_indices(path: Path) -> set[int]:
    indices = set()
    for review in read_reviews(path):
        value = review.get("review_session_index")
        try:
            parsed = int(value)
        except (TypeError, ValueError):
            continue
        if parsed > 0:
            indices.add(parsed)
    return indices


def unreviewed_real_input_indices(telemetry: Path, review_output: Path) -> list[int]:
    real_sessions = real_input_sessions(telemetry)
    reviewed = reviewed_session_indices(review_output)
    return [
        index
        for index, _session in enumerate(real_sessions, start=1)
        if index not in reviewed
    ]


def validate_review_not_duplicate(review_output: Path, review_session_index: int, has_review_input: bool, allow_duplicate: bool = False, replace: bool = False) -> None:
    if not has_review_input or allow_duplicate or replace:
        return
    if review_session_index in reviewed_session_indices(review_output):
        raise ValueError(
            f"Review for real-input session {review_session_index} already exists. "
            "Use --allow-duplicate-review only when intentionally recording a second review."
        )


def real_input_count(path: Path) -> int:
    return len(real_input_sessions(path))


def real_input_sessions(path: Path) -> list[dict]:
    return [
        item
        for item in read_sessions(path)
        if str(item.get("source", "unknown")) == "real_input" and str(item.get("input_actor", "")) != "codex_agent"
    ]


def session_brief(session: dict) -> str:
    reason = str(session.get("fail_reason", ""))
    result = str(session.get("result", "unknown"))
    result_text = result if not reason else f"{result}:{reason}"
    feedback = str(session.get("feedback", ""))
    action_key = str(session.get("feedback_action_key", ""))
    controls = str(session.get("feedback_controls", ""))
    practice = str(session.get("practice_focus", ""))
    review_metric = str(session.get("review_metric", ""))
    review_hint = str(session.get("review_hint", ""))
    line_ratio = float(session.get("max_line_out_ratio", 0.0)) * 100.0
    risk_cue_time = float(session.get("risk_cue_time", 0.0) or 0.0)
    strikes = f"{int(session.get('perfect_hits', 0) or 0)}/{int(session.get('strike_attempts', 0) or 0)}"
    rod = float(session.get("max_abs_rod_aim", 0.0) or 0.0)
    depth_match = float(session.get("avg_depth_match", 0.0) or 0.0)
    hookset_quality = str(session.get("hookset_quality", "") or "-")
    suffix = "" if not feedback else f" | feedback {feedback}"
    if action_key:
        suffix += f" | action {action_key}"
    if controls:
        suffix += f" | controls {controls}"
    if practice:
        suffix += f" | practice {practice}"
    if review_metric:
        suffix += f" | observe {review_metric}"
    if review_hint:
        suffix += f" | review {review_hint}"
    return (
        f"{session.get('fish_id', '-')}"
        f" | {result_text}"
        f" | fight {float(session.get('fight_duration', 0.0)):.1f}s"
        f" | tension {float(session.get('min_tension', 0.0)):.0f}-{float(session.get('max_tension', 0.0)):.0f}"
        f" | slack {float(session.get('slack_time', 0.0)):.1f}s"
        f" | line {line_ratio:.0f}%"
        f" | risk-cue {risk_cue_time:.1f}s"
        f" | hook {hookset_quality}"
        f" | rod {rod:.2f}"
        f" | depth-match {depth_match:.2f}"
        f" | strikes {strikes}"
        f"{suffix}"
    )


def asset_review_summary(audit: dict, quality: dict) -> dict:
    audit_assets = {str(item.get("asset_key", "")): item for item in audit.get("assets", [])}
    quality_assets = {str(item.get("asset_key", "")): item for item in quality.get("assets", [])}
    rows = []
    for asset_key in sorted(set(audit_assets) | set(quality_assets)):
        audit_item = audit_assets.get(asset_key, {})
        quality_item = quality_assets.get(asset_key, {})
        rows.append(
            {
                "asset_key": asset_key,
                "source_type": str(quality_item.get("source_type", audit_item.get("source_type", "unknown"))),
                "status": str(audit_item.get("status", "unknown")),
                "quality": "PASS" if quality_item.get("passed") else "REVIEW",
                "warnings": list(audit_item.get("warnings", [])) + list(quality_item.get("warnings", [])),
            }
        )
    return {
        "contact_sheet": str(quality.get("contact_sheet", "")),
        "overall_quality": "PASS" if quality.get("passed") else "NEEDS REVIEW",
        "assets": rows,
    }


def build_playtest_card(report: dict) -> dict:
    remaining_sessions = int(report.get("remaining_real_input_sessions", 0) or 0)
    review_action_needed = bool(report.get("review_action_needed", False))
    focus = list(report.get("next_playtest_focus", []))
    observations = list(report.get("review_observation_points", []))
    if review_action_needed:
        objective = "Record the qualitative review for the latest real-input session before launching another run."
    elif int(report.get("new_real_input_sessions", 0) or 0) <= 0:
        objective = "Play one real-input loop from cast to catch or clear failure."
    elif remaining_sessions > 0:
        objective = f"Collect the next real-input loop; {remaining_sessions} more session(s) remain for the balance sample."
    else:
        objective = "Use this pass to confirm target balance and record any remaining polish issues."
    cycle_commands = dict(report.get("review_cycle_commands", {}))
    record_command = str(report.get("review_command_suggestion", "python tools\\record_suggested_review.py --note \"<실제 관찰 노트로 교체>\""))
    if cycle_commands.get("record_review"):
        record_command = str(cycle_commands["record_review"])
    elif cycle_commands.get("play_next"):
        record_command = str(cycle_commands["play_next"])
    after_play_record = str(report.get("review_command_suggestion", "python tools\\record_suggested_review.py --note \"<실제 관찰 노트로 교체>\""))
    if cycle_commands.get("record_review"):
        after_play_record = str(cycle_commands["record_review"])
    elif cycle_commands.get("record_suggested_review"):
        after_play_record = str(cycle_commands["record_suggested_review"])
    elif not review_action_needed:
        after_play_record = "python tools\\record_suggested_review.py --note \"<실제 관찰 노트로 교체>\""
    return {
        "objective": objective,
        "watch": (focus[:2] or observations[:2] or ["Bite cue readability", "Fight tension and slack response"]),
        "controls": [
            "Left hold/release: cast power, reel, or loosen depending on phase",
            "Right hold / mouse up: rod lift and depth response",
            "Wheel: drag adjustment",
            "F / Space: hookset or landing confirm",
            "Tab -> Aquarium, V exhibit, G sell after catch",
        ],
        "stop_after": "Stop after one catch/fail result and aquarium/sell follow-up if a fish was caught.",
        "record": record_command,
        "after_play_record": after_play_record,
    }


def write_manual_report(report: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    lines = [
        "# Manual Playtest Run",
        "",
        f"- Generated: {report['generated_at']}",
        f"- Launched Godot: {'YES' if report['launched'] else 'NO'}",
        f"- Real-input sessions before: {report['real_input_before']}",
        f"- Real-input sessions after: {report['real_input_after']}",
        f"- New real-input sessions: {report['new_real_input_sessions']}",
        f"- Target real-input sessions: {report['target_real_input_sessions']}",
        f"- Remaining real-input sessions: {report['remaining_real_input_sessions']}",
        f"- Review debt: {report.get('review_debt', 0)}",
        f"- Remaining linked reviews: {report.get('remaining_linked_reviews', 0)}",
        f"- Next review gate action: {report.get('next_review_gate_action', '')}",
        f"- Target check: {'PASS' if report['target_check_passed'] else 'NEEDS TUNING'}",
        f"- Review summary: {report.get('review_summary_md', '')}",
        f"- Polish plan: {report.get('polish_plan_md', '')}",
        f"- CSV export: {report.get('csv_output', '')}",
        f"- Review command suggestion: {report.get('review_command_suggestion_md', '')}",
        f"- Goal report refresh: {'PASS' if report.get('goal_report_refresh', {}).get('passed') else 'SKIPPED/REVIEW'}",
        "",
        "## Next Action",
        "",
        f"- {report['next_action']}",
        "",
        "## One-Session Playtest Card",
        "",
    ]
    card = report.get("playtest_card", {})
    if card:
        lines.append(f"- Objective: {card.get('objective', '')}")
        lines.append("- Watch:")
        for item in card.get("watch", []):
            lines.append(f"  - {item}")
        lines.append("- Controls:")
        for item in card.get("controls", []):
            lines.append(f"  - {item}")
        lines.append(f"- Stop after: {card.get('stop_after', '')}")
        lines.append("- Record:")
        lines.append("```powershell")
        lines.append(str(card.get("record", "")))
        lines.append("```")
        if card.get("after_play_record") and card.get("after_play_record") != card.get("record"):
            lines.append("- After the session, refresh/record review:")
            lines.append("```powershell")
            lines.append(str(card.get("after_play_record", "")))
            lines.append("```")
    else:
        lines.append("- Run one full real-input loop and record a linked qualitative review.")
    lines.extend([
        "",
        "## Next Playtest Focus",
        "",
    ])
    if report.get("next_playtest_focus"):
        for item in report["next_playtest_focus"]:
            lines.append(f"- {item}")
    else:
        lines.append("- Use the next pass for input response, bite clarity, fight rhythm, and reward motivation.")
    lines.extend(["", "## Session Coaching", ""])
    if report.get("practice_focus") or report.get("review_metric"):
        if report.get("practice_focus"):
            lines.append(f"- Practice: {report['practice_focus']}")
        if report.get("review_metric"):
            lines.append(f"- Observe: {report['review_metric']}")
    else:
        lines.append("- No session-specific coaching yet. Complete one real-input session to generate practice and observation targets.")
    lines.extend(["", "## Review Observation Points", ""])
    if report.get("review_observation_points"):
        for item in report["review_observation_points"]:
            lines.append(f"- {item}")
    else:
        lines.append("- Run one real-input session, then use the suggested review command to score only observed behavior.")
    lines.extend(["", "## Review Rubric", ""])
    if report.get("review_rubric"):
        for key, item in report["review_rubric"].items():
            lines.append(f"- {key}: {item}")
    else:
        lines.append("- Use pass only for behavior directly observed during this real-input session; use fail for unclear or mistimed feedback, and na for unreachable aquarium/reward checks.")
    review_gate = report.get("review_gate", {})
    lines.extend(["", "## Review Coverage Gate", ""])
    if review_gate:
        lines.append(f"- ready: {'YES' if review_gate.get('ready') else 'NO'}")
        lines.append(f"- reviews: {review_gate.get('reviews', 0)}/{review_gate.get('reviews_required', 5)}")
        lines.append(f"- unique linked sessions: {review_gate.get('unique_reviewed_sessions', 0)}/{review_gate.get('unique_reviewed_sessions_required', 5)}")
        lines.append(f"- review debt: {report.get('review_debt', 0)}")
        lines.append(f"- remaining linked reviews: {report.get('remaining_linked_reviews', 0)}")
        if report.get("next_review_gate_action"):
            lines.append(f"- next gate action: {report.get('next_review_gate_action')}")
        lines.append(f"- score samples: {'READY' if review_gate.get('score_sample_ready') else 'INCOMPLETE'}")
        lines.append(f"- notes: {review_gate.get('notes', 0)}/{review_gate.get('notes_required', 5)}")
        lines.append(f"- checklist samples: {'READY' if review_gate.get('checklist_sample_ready') else 'INCOMPLETE'}")
    else:
        lines.append("- no review gate data yet")
    if report.get("missing_check_coverage"):
        lines.append("- missing checklist coverage:")
        for item in report["missing_check_coverage"]:
            lines.append(f"  - {item.get('key', '')}: {item.get('total', 0)}/5, missing {item.get('missing', 0)}")
    if report.get("next_review_actions"):
        lines.append("- next review actions:")
        for item in report["next_review_actions"]:
            lines.append(f"  - {item}")
    refresh = report.get("goal_report_refresh", {})
    if refresh:
        lines.extend(["", "## Goal Report Refresh", ""])
        lines.append(f"- result: {'PASS' if refresh.get('passed') else 'FAIL'}")
        lines.append(f"- command: `{refresh.get('command', '')}`")
        if refresh.get("stdout"):
            lines.append("- output:")
            lines.append("```text")
            lines.append(str(refresh.get("stdout", ""))[-1200:])
            lines.append("```")
    lines.extend([
        "",
        "## Manual Checklist",
        "",
    ])
    check_results = report.get("qualitative_review", {}).get("checks", {})
    checklist = report.get("manual_checklist", {})
    if isinstance(checklist, list):
        checklist = {f"check_{index + 1}": item for index, item in enumerate(checklist)}
    for key, item in checklist.items():
        status = str(check_results.get(key, "todo"))
        mark = {"pass": "x", "fail": "!", "na": "-", "todo": " "}.get(status, " ")
        suffix = "" if status == "todo" else f" `{status}`"
        lines.append(f"- [{mark}] `{key}` {item}{suffix}")
    asset_review = report.get("asset_review", {})
    lines.extend(["", "## Asset Visual Review", ""])
    lines.append(f"- quality: {asset_review.get('overall_quality', 'unknown')}")
    lines.append(f"- contact sheet: {asset_review.get('contact_sheet', '')}")
    if asset_review.get("assets"):
        for item in asset_review["assets"]:
            warnings = ", ".join(item.get("warnings", [])) if item.get("warnings") else "-"
            lines.append(f"- {item['asset_key']}: {item['source_type']} · {item['quality']} · {warnings}")
    else:
        lines.append("- none")
    lines.extend(["", "## New Real-Input Sessions", ""])
    if report.get("new_session_briefs"):
        for item in report["new_session_briefs"]:
            lines.append(f"- {item}")
    else:
        lines.append("- none")
    lines.extend(["", "## Recent Real-Input Sessions", ""])
    if report.get("recent_session_briefs"):
        for item in report["recent_session_briefs"]:
            lines.append(f"- {item}")
    else:
        lines.append("- none")
    lines.extend(["", "## Qualitative Review", ""])
    review = report.get("qualitative_review", {})
    lines.append(f"- review_session_index: {review.get('review_session_index', 0)}")
    if review.get("scores"):
        for key in FEEL_SCORE_KEYS:
            if key in review["scores"]:
                lines.append(f"- {key}: {review['scores'][key]}/5")
    else:
        lines.append("- scores: not recorded")
    if review.get("note"):
        lines.append(f"- note: {review['note']}")
    else:
        lines.append("- note: not recorded")
    if review.get("checks"):
        lines.append("- checks:")
        for key, value in review["checks"].items():
            lines.append(f"  - {key}: {value}")
    else:
        lines.append("- checks: not recorded")
    lines.extend(
        [
            "",
            "## Suggested Review Command",
            "",
        ]
    )
    if report.get("review_action_needed"):
        lines.append("- Record the qualitative review for the latest real-input session before starting another run.")
        lines.append("")
    lines.extend(
        [
            "```powershell",
            report.get("review_command_suggestion", ""),
            "```",
        ]
    )
    lines.extend(
        [
            "",
            "## Score Template",
            "",
            "```powershell",
            "python tools\\run_manual_playtest.py --require-review-before-launch --assert-new",
            "python tools\\suggest_manual_review_command.py",
            "python tools\\run_manual_playtest.py --no-launch --score input=3,readability=4,fight=3,reward=4,aquarium=3,visual=2 --check cast=pass,hud=pass,tackle=fail,cue=pass,pattern=fail,result=pass,aquarium=na,reward=na --review-session-index 1 --review-note \"bite cue readable, slack warning late\"",
            "python tools\\run_manual_playtest.py --no-launch --replace-review --review-session-index 1 --score input=4,readability=4,fight=3,reward=4,aquarium=3,visual=3 --review-note \"corrected review\"",
            "```",
        ]
    )
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Run or analyze a visible Godot manual playtest session.")
    parser.add_argument("--godot", default=str(DEFAULT_GODOT))
    parser.add_argument("--project", default=str(GODOT_ROOT))
    parser.add_argument("--telemetry", default=str(DEFAULT_TELEMETRY))
    parser.add_argument("--summary-output", default=str(ROOT / "reports" / "playtest_telemetry_summary.json"))
    parser.add_argument("--run-output", default=str(ROOT / "reports" / "manual_playtest_run.json"))
    parser.add_argument("--review-summary-output", default=str(ROOT / "reports" / "manual_playtest_review_summary.json"))
    parser.add_argument("--polish-output", default=str(ROOT / "reports" / "polish_priority_plan.json"))
    parser.add_argument("--csv-output", default=str(ROOT / "reports" / "playtest_sessions_real_input.csv"))
    parser.add_argument("--csv-report", default=str(ROOT / "reports" / "playtest_sessions_csv_export.json"))
    parser.add_argument("--suggestion-output", default=str(ROOT / "reports" / "manual_review_command_suggestion.json"))
    parser.add_argument("--no-launch", action="store_true", help="Only analyze telemetry; do not open Godot.")
    parser.add_argument("--assert-new", action="store_true", help="Fail if fewer than --min-new-sessions real-input sessions were added.")
    parser.add_argument("--min-new-sessions", type=int, default=1)
    parser.add_argument("--target-sessions", type=int, default=DEFAULT_TARGET_SESSIONS, help="Real-input sessions needed before balance targets can be trusted.")
    parser.add_argument("--score", default="", help="Comma-separated feel scores, e.g. input=3,readability=4,fight=3,reward=4,aquarium=3,visual=2.")
    parser.add_argument("--check", default="", help="Comma-separated checklist results, e.g. cast=pass,hud=pass,tackle=fail,cue=pass,pattern=fail,result=pass,aquarium=na,reward=na.")
    parser.add_argument("--review-note", default="", help="Short qualitative note from the manual playtest.")
    parser.add_argument("--review-session-index", type=int, default=0, help="1-based real-input session index this qualitative review describes. Defaults to the latest available session.")
    parser.add_argument("--allow-duplicate-review", action="store_true", help="Allow appending a second review for the same real-input session index.")
    parser.add_argument("--replace-review", action="store_true", help="Replace the existing review for the same real-input session index instead of appending.")
    parser.add_argument("--require-review-before-launch", action="store_true", help="Refuse to launch Godot when existing real-input sessions still need linked qualitative reviews.")
    parser.add_argument("--no-refresh-goal-reports", action="store_true", help="Do not refresh goal dashboard/handoff reports after writing this manual playtest report.")
    parser.add_argument("--review-output", default=str(ROOT / "reports" / "manual_playtest_reviews.jsonl"))
    args = parser.parse_args()

    telemetry = Path(args.telemetry)
    review_output = Path(args.review_output)
    launched = not args.no_launch
    if launched and args.require_review_before_launch:
        unreviewed = unreviewed_real_input_indices(telemetry, review_output)
        if unreviewed:
            suggestion = build_suggestion(telemetry, review_output)
            suggestion_json, suggestion_md = write_suggestion_reports(
                suggestion,
                ROOT / "reports" / "manual_review_command_suggestion.json",
            )
            print(
                "unreviewed_real_input_sessions="
                + ",".join(str(item) for item in unreviewed),
                file=sys.stderr,
            )
            print(f"review_command_suggestion_md={suggestion_md}", file=sys.stderr)
            print(f"suggested_review_command={suggestion.get('suggested_command', '')}", file=sys.stderr)
            return 3
    before_sessions = real_input_sessions(telemetry)
    before = len(before_sessions)
    returncode = 0
    if launched:
        completed = subprocess.run([str(Path(args.godot)), "--path", str(Path(args.project))], cwd=ROOT)
        returncode = completed.returncode
        if returncode != 0:
            print(f"godot_returncode={returncode}", file=sys.stderr)

    sessions = read_sessions(telemetry)
    after_sessions = [
        item
        for item in sessions
        if str(item.get("source", "unknown")) == "real_input" and str(item.get("input_actor", "")) != "codex_agent"
    ]
    after = len(after_sessions)
    summary = summarize(sessions, "real_input")
    summary_json, summary_md = write_reports(summary, Path(args.summary_output))
    added = after - before
    target_sessions = max(1, int(args.target_sessions))
    remaining_sessions = max(0, target_sessions - after)
    target_passed = bool(summary.get("target_check", {}).get("passed", False))

    try:
        if args.allow_duplicate_review and args.replace_review:
            raise ValueError("--allow-duplicate-review and --replace-review cannot be used together.")
        scores = parse_scores(args.score)
        check_results = parse_check_results(args.check)
        has_review_input = bool(scores or check_results or args.review_note)
        if (scores or check_results) and not args.review_note.strip():
            raise ValueError("A non-empty --review-note is required when recording --score or --check review data.")
        review_session_index = resolve_review_session_index(after, args.review_session_index, has_review_input)
        validate_review_not_duplicate(review_output, review_session_index, has_review_input, args.allow_duplicate_review, args.replace_review)
    except ValueError as exc:
        print(f"invalid_review_input={exc}", file=sys.stderr)
        return 2
    qualitative_review = {
        "scores": scores,
        "checks": check_results,
        "note": str(args.review_note),
        "review_session_index": review_session_index,
        "review_output": str(Path(args.review_output)),
    }
    review_summary = {}
    if has_review_input:
        target_session = after_sessions[review_session_index - 1] if 0 < review_session_index <= len(after_sessions) else {}
        review_record = {
            "generated_at": datetime.now().isoformat(timespec="seconds"),
            "real_input_before": before,
            "real_input_after": after,
            "new_real_input_sessions": added,
            "review_session_index": review_session_index,
            "scores": scores,
            "checks": check_results,
            "note": str(args.review_note),
            "practice_focus": str(target_session.get("practice_focus", "")),
            "review_metric": str(target_session.get("review_metric", "")),
            "review_hint": str(target_session.get("review_hint", "")),
            "feedback_action_key": str(target_session.get("feedback_action_key", "")),
            "feedback_controls": str(target_session.get("feedback_controls", "")),
            "asset_visual_review_state": str(target_session.get("asset_visual_review_state", "")),
            "asset_placeholder_keys": list(target_session.get("asset_placeholder_keys", []) or []),
            "recent_session_briefs": [session_brief(item) for item in after_sessions[-5:]],
        }
        if args.replace_review:
            replace_review(review_output, review_session_index, review_record)
        else:
            append_review(review_output, review_record)
        review_summary = summarize_reviews(read_reviews(review_output))
        review_summary_json, review_summary_md = write_review_reports(
            review_summary,
            Path(args.review_summary_output),
        )
    else:
        review_summary = summarize_reviews(read_reviews(Path(args.review_output)))
        review_summary_json, review_summary_md = write_review_reports(
            review_summary,
            Path(args.review_summary_output),
        )
    polish_json, polish_md = write_polish_reports(
        build_plan(
            load_json(Path(args.summary_output)),
            load_json(Path(review_summary_json)),
            load_json(ROOT / "reports" / "completion_audit.json"),
        ),
        Path(args.polish_output),
    )
    csv_report = export_csv(telemetry, Path(args.csv_output), "real_input")
    csv_json, csv_md = write_csv_reports(csv_report, Path(args.csv_report))
    suggestion = build_suggestion(telemetry, Path(args.review_output))
    suggestion_json, suggestion_md = write_suggestion_reports(
        suggestion,
        Path(args.suggestion_output),
    )
    review_action_needed = added > 0 and not has_review_input
    if added <= 0:
        next_action = "Run one full manual catch/fail loop; smoke sessions do not count toward balance."
    elif review_action_needed:
        next_action = "Record the suggested score/check/review note for the latest real-input session before starting another run."
    elif remaining_sessions > 0:
        next_action = f"Collect {remaining_sessions} more real-input session(s), then tune fight values against the target check."
    elif not target_passed:
        next_action = "Tune fight values until the real-input target check passes."
    else:
        next_action = "Run strict verification with --strict-assets --assert-targets."

    report = {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "launched": launched,
        "godot_returncode": returncode,
        "telemetry": str(telemetry),
        "summary_json": str(summary_json),
        "summary_md": str(summary_md),
        "review_summary_json": str(review_summary_json),
        "review_summary_md": str(review_summary_md),
        "polish_plan_json": str(polish_json),
        "polish_plan_md": str(polish_md),
        "csv_output": str(csv_report["output"]),
        "csv_export_json": str(csv_json),
        "csv_export_md": str(csv_md),
        "review_command_suggestion_json": str(suggestion_json),
        "review_command_suggestion_md": str(suggestion_md),
        "review_command_suggestion": str(suggestion.get("suggested_command", "")),
        "review_suggestion_action": str(suggestion.get("action", "")),
        "review_required_action": str(suggestion.get("required_action", "")),
        "review_debt": int(suggestion.get("review_debt", 0) or 0),
        "remaining_linked_reviews": int(suggestion.get("remaining_linked_reviews", 0) or 0),
        "next_review_gate_action": str(suggestion.get("next_gate_action", "")),
        "review_cycle_commands": dict(suggestion.get("cycle_commands", {})),
        "review_observation_points": list(suggestion.get("observation_points", [])),
        "review_rubric": dict(suggestion.get("review_rubric", {})),
        "practice_focus": str(suggestion.get("practice_focus", "")),
        "review_metric": str(suggestion.get("review_metric", "")),
        "review_action_needed": review_action_needed,
        "review_gate": dict(review_summary.get("review_gate", {})),
        "missing_check_coverage": list(review_summary.get("missing_check_coverage", [])),
        "next_review_actions": list(review_summary.get("next_review_actions", [])),
        "real_input_before": before,
        "real_input_after": after,
        "new_real_input_sessions": added,
        "target_real_input_sessions": target_sessions,
        "remaining_real_input_sessions": remaining_sessions,
        "manual_checklist": CHECKLIST_KEYS,
        "asset_review": asset_review_summary(
            load_json(ROOT / "reports" / "godot_asset_audit.json"),
            load_json(ROOT / "reports" / "sprite_quality_report.json"),
        ),
        "next_playtest_focus": summary.get("next_playtest_focus", []),
        "new_session_briefs": [session_brief(item) for item in after_sessions[before:]],
        "recent_session_briefs": [session_brief(item) for item in after_sessions[-5:]],
        "target_check_passed": target_passed,
        "qualitative_review": qualitative_review,
        "next_action": next_action,
        "goal_report_refresh": {},
    }
    report["playtest_card"] = build_playtest_card(report)
    run_json, run_md = write_manual_report(report, Path(args.run_output))
    if not args.no_refresh_goal_reports:
        refresh_command = [sys.executable, str(ROOT / "tools" / "refresh_goal_reports.py")]
        refresh_completed = subprocess.run(refresh_command, cwd=ROOT, text=True, capture_output=True)
        report["goal_report_refresh"] = {
            "command": " ".join(refresh_command),
            "returncode": refresh_completed.returncode,
            "passed": refresh_completed.returncode == 0,
            "stdout": refresh_completed.stdout.strip(),
            "stderr": refresh_completed.stderr.strip(),
        }
        run_json, run_md = write_manual_report(report, Path(args.run_output))
    print(f"manual_playtest_run_json={run_json}")
    print(f"manual_playtest_run_md={run_md}")
    print(f"playtest_csv={csv_report['output']}")
    print(f"real_input_sessions_added={added}")
    print(f"real_input_sessions_remaining={remaining_sessions}")
    print(f"review_action_needed={'YES' if review_action_needed else 'NO'}")
    if review_action_needed:
        print(f"suggested_review_command={suggestion.get('suggested_command', '')}")

    if returncode != 0:
        return returncode
    if args.assert_new and added < int(args.min_new_sessions):
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
