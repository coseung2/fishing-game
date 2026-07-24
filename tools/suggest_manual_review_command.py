#!/usr/bin/env python
"""Suggest a structured manual review command from the latest real-input telemetry."""

from __future__ import annotations

import argparse
import json
import os
import sys
from datetime import datetime
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from tools.analyze_playtest_telemetry import build_failure_diagnostics, read_sessions
from tools.analyze_manual_reviews import read_reviews

DEFAULT_TELEMETRY = Path(os.environ.get("APPDATA", "")) / "Godot" / "app_userdata" / "Fishing Aquarium Tycoon" / "playtest_sessions.jsonl"
DEFAULT_REVIEWS = ROOT / "reports" / "manual_playtest_reviews.jsonl"
DEFAULT_OUTPUT = ROOT / "reports" / "manual_review_command_suggestion.json"
DEFAULT_PREFLIGHT = ROOT / "reports" / "manual_playtest_preflight.json"
CHECK_KEYS = ["cast", "hud", "tackle", "cue", "pattern", "result", "aquarium", "reward"]
WATCH_PLAY_COMMAND = 'python tools\\playtest_cycle.py --clean-instances --watch --review-note "<플레이 후 관찰>"'
SAFE_PLAY_COMMAND = WATCH_PLAY_COMMAND
RECORD_SUGGESTED_REVIEW_COMMAND = "python tools\\record_suggested_review.py --note \"<실제 관찰 노트로 교체>\""
PACKET_CHECKLIST = {
    "cast": "Cast starts cleanly with left hold/release or F, and phase changes are readable.",
    "hud": "Active fishing hides management UI and keeps water/bobber as the primary workspace.",
    "tackle": "Bait, float depth, line, hook, rod tier, drag, tension, and line-out are glanceable.",
    "cue": "Bite, buffered hookset, danger, slack, line-out, landing, and failure cues say the next hand action in time, with separate action chips.",
    "pattern": "Dash/dive/erratic behavior changes the player's hand action, helped by action chips, side arrows, line-out rings, and rod-pressure labels.",
    "result": "Catch or failure reason is clear before the next attempt.",
    "aquarium": "Caught fish can move to bag/aquarium/exhibit without losing context; mark na if no catch.",
    "reward": "Exhibit income delta, sale value, appeal, bonus, and next goal are understandable; mark na if no catch.",
}
SCREEN_CONTEXTS = [
    {
        "surface": "Primary activity",
        "main_actions": "Cast, hookset, reel/release, rod lift/side response, landing confirm.",
        "review_focus": "Do fishing controls and HUD stay close to the water action without turning into a management screen?",
    },
    {
        "surface": "Management",
        "main_actions": "Exhibit with V or sell with G after catch.",
        "review_focus": "Does reward comparison belong with the caught fish outcome and make the next choice clear?",
    },
    {
        "surface": "Review",
        "main_actions": "Record linked qualitative review before launching another session.",
        "review_focus": "Is the score/check/note tied to the session just played, not an unlinked impression?",
    },
]
REVIEW_RUBRIC = {
    "cast": "pass if a real cast starts cleanly and aim/power/release timing is understandable; fail if the first action or cast result is unclear.",
    "hud": "pass if the fishing workspace stays primary and management UI does not compete with bobber/line reading; fail if panels block or distract from fishing.",
    "tackle": "pass if bait, float depth, line, hook, rod tier, drag, tension, and line-out are readable at a glance; fail if the player cannot choose reel/release/drag from the HUD.",
    "cue": "pass if bite, buffered hookset, danger, slack, line-out, landing, and failure cues tell the next hand action in time, including compact risk timers/countdowns; fail if the cue arrives late or only explains after failure.",
    "pattern": "pass if fish behavior changes hand action, such as dash side-match, dive rod-lift, line-out ring response, or erratic A/D tracking; fail if all fish feel like hold-to-win.",
    "result": "pass if catch/fail state and fail reason are clear before the next attempt; fail if the player cannot explain why the attempt ended.",
    "aquarium": "pass if a caught fish can flow to bag/aquarium/exhibit without losing context; use na when no catch occurred.",
    "reward": "pass if income, appeal, set bonus, exhibit income delta versus immediate bag sale value, and next goal are understandable; use na when no catch/aquarium review occurred.",
}


def real_input_sessions(path: Path) -> list[dict]:
    return [
        item
        for item in read_sessions(path)
        if str(item.get("source", "unknown")) == "real_input" and str(item.get("input_actor", "")) != "codex_agent"
    ]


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


def read_visual_context(path: Path = DEFAULT_PREFLIGHT) -> dict:
    if not path.exists():
        return {}
    try:
        parsed = json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError:
        return {}
    if not isinstance(parsed, dict):
        return {}
    pending = bool(parsed.get("final_asset_visuals_pending", False))
    placeholders = [str(item) for item in parsed.get("placeholder_assets", []) or [] if str(item)]
    return {
        "asset_visual_review_state": "final_visual_blocked" if pending else "",
        "asset_placeholder_keys": placeholders if pending else [],
        "visual_review_note": (
            "Final visual polish is blocked by placeholder assets; score visual as temporary fallback only."
            if pending
            else ""
        ),
    }


def select_review_target(sessions: list[dict], reviewed_indices: set[int]) -> tuple[int, dict | None]:
    for index, session in enumerate(sessions, start=1):
        if index not in reviewed_indices:
            return index, session
    return (len(sessions), sessions[-1]) if sessions else (0, None)


def review_queue_items(sessions: list[dict], reviewed_indices: set[int], limit: int = 6) -> list[dict]:
    items: list[dict] = []
    for index, session in enumerate(sessions, start=1):
        if index in reviewed_indices:
            continue
        checks = infer_checks(session)
        scores = infer_scores(session)
        note = session_note(session)
        items.append(
            {
                "session_index": index,
                "fish_id": str(session.get("fish_id", "unknown")),
                "result": str(session.get("result", "unknown")),
                "fail_reason": str(session.get("fail_reason", "")),
                "fish_pattern": str(session.get("fish_pattern", "unknown")),
                "hookset_quality": str(session.get("hookset_quality", "")),
                "practice_focus": str(session.get("practice_focus", "")),
                "review_metric": str(session.get("review_metric", "")),
                "scores": scores,
                "checks": checks,
                "note": note,
                "command": command_from_parts(scores, checks, note, index),
            }
        )
        if len(items) >= limit:
            break
    return items


def infer_checks(session: dict | None) -> dict[str, str]:
    checks = {key: "pass" for key in CHECK_KEYS}
    checks["aquarium"] = "na"
    checks["reward"] = "na"
    if session is None:
        return {key: "na" for key in CHECK_KEYS}

    result = str(session.get("result", ""))
    fail_reason = str(session.get("fail_reason", ""))
    feedback = str(session.get("feedback", ""))
    slack_time = float(session.get("slack_time", 0.0) or 0.0)
    max_tension = float(session.get("max_tension", 0.0) or 0.0)
    max_line_out = float(session.get("max_line_out_ratio", 0.0) or 0.0)
    pattern = str(session.get("fish_pattern", "unknown"))
    max_side = float(session.get("max_abs_fish_side", 0.0) or 0.0)
    max_depth = float(session.get("max_fish_depth", 0.0) or 0.0)
    hookset_quality = str(session.get("hookset_quality", ""))

    if result == "caught":
        checks["aquarium"] = "pass" if "수족관" in feedback or "aquarium" in feedback.lower() else "fail"
        checks["reward"] = checks["aquarium"]
    elif result == "failed":
        checks["result"] = "pass" if fail_reason else "fail"

    if fail_reason in {"missed_hookset", "slack_lost"}:
        checks["cue"] = "fail"
    if hookset_quality == "late":
        checks["cue"] = "fail"
    if fail_reason in {"line_break", "overdrag"} or max_tension > 110.0:
        checks["tackle"] = "fail"
    if slack_time > 2.5 or max_line_out > 0.82:
        checks["cue"] = "fail"
    if pattern in {"dash", "dive", "erratic"} and (max_side > 0.35 or max_depth > 2.5 or fail_reason):
        checks["pattern"] = "fail" if result == "failed" else "pass"
    return checks


def infer_scores(session: dict | None) -> dict[str, int]:
    if session is None:
        return {
            "input": 3,
            "readability": 3,
            "fight": 3,
            "reward": 3,
            "aquarium": 3,
            "visual": 2,
        }
    result = str(session.get("result", ""))
    fail_reason = str(session.get("fail_reason", ""))
    hookset_quality = str(session.get("hookset_quality", ""))
    max_tension = float(session.get("max_tension", 0.0) or 0.0)
    slack_time = float(session.get("slack_time", 0.0) or 0.0)
    feedback = str(session.get("feedback", ""))
    visual_blocked = str(session.get("asset_visual_review_state", "")) == "final_visual_blocked"
    return {
        "input": 3,
        "readability": 2 if fail_reason in {"missed_hookset", "slack_lost"} or hookset_quality == "late" else 4,
        "fight": 2 if max_tension > 110.0 or slack_time > 2.5 else 4,
        "reward": 4 if result == "caught" and feedback else 3,
        "aquarium": 4 if "수족관" in feedback or "aquarium" in feedback.lower() else 3,
        "visual": 2 if visual_blocked else 3,
    }


def command_from_parts(scores: dict[str, int], checks: dict[str, str], note: str, session_index: int = 0) -> str:
    score_text = ",".join(f"{key}={value}" for key, value in scores.items())
    check_text = ",".join(f"{key}={checks[key]}" for key in CHECK_KEYS)
    escaped_note = note.replace('"', "'")
    session_arg = "" if session_index <= 0 else f" --review-session-index {session_index}"
    return f'python tools\\run_manual_playtest.py --no-launch --score {score_text} --check {check_text}{session_arg} --review-note "{escaped_note}"'


def review_cycle_commands(suggested_command: str, action: str) -> dict[str, str]:
    play_command = SAFE_PLAY_COMMAND
    watch_command = WATCH_PLAY_COMMAND
    refresh_command = "python tools\\suggest_manual_review_command.py"
    if action == "review_unreviewed_real_input_session":
        return {
            "play_next": "",
            "watch_next": "",
            "record_review": suggested_command,
            "record_suggested_review": RECORD_SUGGESTED_REVIEW_COMMAND,
            "refresh_suggestion": refresh_command,
            "safe_cycle": f"{RECORD_SUGGESTED_REVIEW_COMMAND} && {play_command}",
            "safe_watch_cycle": f"{RECORD_SUGGESTED_REVIEW_COMMAND} && {watch_command}",
        }
    return {
        "play_next": play_command,
        "watch_next": watch_command,
        "record_review": "",
        "record_suggested_review": "",
        "refresh_suggestion": refresh_command,
        "safe_cycle": f"{play_command} && {refresh_command} && {RECORD_SUGGESTED_REVIEW_COMMAND}",
        "safe_watch_cycle": f"{watch_command} && {RECORD_SUGGESTED_REVIEW_COMMAND}",
    }


def session_note(session: dict | None) -> str:
    if session is None:
        return "first real-input session; record full loop and unclear cues"
    review_hint = str(session.get("review_hint", "")).strip()
    result = str(session.get("result", "unknown"))
    fail_reason = str(session.get("fail_reason", ""))
    fish = str(session.get("fish_id", "unknown"))
    pattern = str(session.get("fish_pattern", "unknown"))
    hookset_quality = str(session.get("hookset_quality", ""))
    hook_part = f" hook:{hookset_quality}" if hookset_quality else ""
    hint_part = f"; review {review_hint}" if review_hint else ""
    if fail_reason:
        return f"{fish} {pattern}{hook_part} {result}:{fail_reason}; mark unclear cues and next-action feedback{hint_part}"
    return f"{fish} {pattern}{hook_part} {result}; judge aquarium handoff and reward clarity{hint_part}"


def observation_points(session: dict | None) -> list[str]:
    if session is None:
        return [
            "Play one real-input loop from cast to catch/fail result.",
            "Try one near-bite F/Space/left-click hookset and judge whether the buffered input feels accepted instead of dropped.",
            "Check whether the compact tackle HUD keeps bait/float/line/hook/rod/drag readable without covering the bobber.",
            "Check whether the response line labels risk clearly: 위험, 느슨, 풀림, or 타격.",
            "Check whether compact risk timing and visual aids are readable without clutter: 위험 n초, 느슨 n/4초, 한계 n%, separate hand-action chips, 줄풀림 rings, 방향 arrow.",
            "If the run catches a fish, check whether aquarium `V 전시 +xG/s` versus `G 판매 yG` makes the reward choice clear.",
            "After the run, record score/check values with the suggested command instead of writing an unlinked review.",
        ]

    points: list[str] = []
    review_hint = str(session.get("review_hint", "")).strip()
    result = str(session.get("result", "unknown"))
    fail_reason = str(session.get("fail_reason", ""))
    pattern = str(session.get("fish_pattern", "unknown"))
    max_tension = float(session.get("max_tension", 0.0) or 0.0)
    danger_time = float(session.get("tension_danger_time", 0.0) or 0.0)
    risk_cue_time = float(session.get("risk_cue_time", 0.0) or 0.0)
    line_out_warning_time = float(session.get("line_out_warning_time", 0.0) or 0.0)
    strike_window_time = float(session.get("strike_window_time", 0.0) or 0.0)
    slack_time = float(session.get("slack_time", 0.0) or 0.0)
    max_line_out = float(session.get("max_line_out_ratio", 0.0) or 0.0)
    strike_attempts = int(session.get("strike_attempts", 0) or 0)
    perfect_hits = int(session.get("perfect_hits", 0) or 0)
    feedback = str(session.get("feedback", ""))
    hookset_quality = str(session.get("hookset_quality", ""))
    hook_remaining = float(session.get("hookset_window_remaining", 0.0) or 0.0)
    asset_visual_state = str(session.get("asset_visual_review_state", ""))
    placeholder_keys = list(session.get("asset_placeholder_keys", []) or [])

    points.append("Replay the session result in memory and score only what was actually observed.")
    if review_hint:
        points.append(f"Use the in-game review hint as the checklist anchor: {review_hint}")
    if asset_visual_state == "final_visual_blocked":
        points.append(
            "Visual polish is blocked by placeholder assets; judge input feel, cue readability, and reward flow separately from final sprite quality."
        )
        if placeholder_keys:
            points.append("Placeholder assets in this session: " + ", ".join(str(item) for item in placeholder_keys))
    if fail_reason:
        points.append(f"Confirm the fail reason `{fail_reason}` was visible and explained a next action.")
    elif result == "caught":
        points.append("Confirm the catch result led clearly to bag, aquarium tab, exhibit, or sell.")
        points.append("In the aquarium, check whether `V 전시 +xG/s` versus `G 판매 yG` makes the exhibit/sell choice clear.")
    else:
        points.append("Confirm the result state was unambiguous before recording review scores.")

    if pattern in {"dash", "dive", "erratic"}:
        points.append(f"Judge whether the `{pattern}` behavior cue changed your hand action during FIGHT.")
    else:
        points.append("Judge whether steady pressure and reel/release timing were readable during FIGHT.")
    if hookset_quality:
        points.append(f"Review hookset timing quality `{hookset_quality}` with {hook_remaining * 100.0:.0f}% window remaining.")
        points.append("If you pressed F/Space/left-click just before the bite, judge whether the hookset buffer made the input feel responsive.")
    if hookset_quality == "late":
        points.append("Check whether the hookset ring made the late timing feel avoidable before FIGHT started.")

    if max_tension > 95.0:
        points.append("Review high-tension readability: did `위험 n초` make you stop reeling or lift the rod before line break?")
    if danger_time > 0.4:
        points.append(f"Check whether accumulated danger time `{danger_time:.1f}s` felt like useful pressure rather than noise.")
    if risk_cue_time > 0.0:
        points.append(f"Check whether total risk-cue exposure `{risk_cue_time:.1f}s` stayed readable and action-focused.")
    if slack_time > 0.5:
        points.append("Review slack readability: did `느슨 n/4초` make short reeling feel obvious before escape?")
    if max_line_out > 0.65:
        points.append("Review line-out readability: did `풀림/한계 n%`, the line-out rings, and the `줄풀림` label make drag/pressure adjustment obvious?")
    if line_out_warning_time > 0.0:
        points.append(f"Check whether line-out warning exposure `{line_out_warning_time:.1f}s` gave enough time to react.")
    if strike_attempts > 0:
        points.append(f"Review strike-window readability: did `타격 n초` support the F/Space hit timing ({perfect_hits}/{strike_attempts} perfect)?")
    if strike_window_time > 0.0:
        points.append(f"Check whether strike-window exposure `{strike_window_time:.1f}s` matched the felt timing window.")
    if feedback:
        points.append(f"Check whether feedback text was actionable: {feedback}")
    if result == "caught":
        points.append("After catch, check whether the larger Tab/V/G reward chips are readable without covering the fishing result.")
    return points


def review_rubric(session: dict | None) -> dict[str, str]:
    rubric = dict(REVIEW_RUBRIC)
    if session is None:
        rubric["result"] += " First session target: complete at least one catch or clear fail."
        rubric["aquarium"] += " This should usually be na until a fish is caught."
        rubric["reward"] += " This should usually be na until a fish is caught."
        return rubric

    result = str(session.get("result", ""))
    fail_reason = str(session.get("fail_reason", ""))
    pattern = str(session.get("fish_pattern", "unknown"))
    hookset_quality = str(session.get("hookset_quality", ""))
    asset_visual_state = str(session.get("asset_visual_review_state", ""))
    placeholder_keys = list(session.get("asset_placeholder_keys", []) or [])
    if fail_reason:
        rubric["result"] += f" For this session, specifically verify `{fail_reason}` was visible."
    if hookset_quality:
        rubric["cue"] += f" For this session, verify the hookset quality `{hookset_quality}` matched the bobber ring timing."
    if pattern in {"dash", "dive", "erratic"}:
        rubric["pattern"] += f" For this session, judge the `{pattern}` cue against what your hands actually did."
    if result == "failed":
        rubric["aquarium"] += " This review can be na because the run failed before exhibition."
        rubric["reward"] += " This review can be na because the run failed before reward comparison."
    elif result == "caught":
        rubric["aquarium"] += " For this session, verify the result text led to the aquarium tab or exhibit/sell action."
        rubric["reward"] += " For this session, verify `V 전시 +xG/s` and `G 판매 yG` made the next economic choice clearer."
    if asset_visual_state == "final_visual_blocked":
        suffix = ""
        if placeholder_keys:
            suffix = " Placeholder assets: " + ", ".join(str(item) for item in placeholder_keys) + "."
        rubric["visual"] = (
            "final visual polish is blocked until RunPod raw PNG assets replace placeholders; use this score only as a temporary fallback visual/readability note."
            + suffix
        )
    return rubric


def matching_failure_diagnostic(session: dict | None, sessions: list[dict]) -> dict:
    if session is None:
        return {}
    fail_reason = str(session.get("fail_reason", ""))
    if not fail_reason:
        return {}
    diagnostics = build_failure_diagnostics(sessions)
    for item in diagnostics:
        if str(item.get("fail_reason", "")) == fail_reason:
            return item
    return {}


def build_suggestion(telemetry: Path, reviews: Path = DEFAULT_REVIEWS, visual_context: dict | None = None) -> dict:
    sessions = real_input_sessions(telemetry)
    reviewed_indices = reviewed_session_indices(reviews)
    unreviewed_indices = [
        index
        for index, _session in enumerate(sessions, start=1)
        if index not in reviewed_indices
    ]
    session_index, target = select_review_target(sessions, reviewed_indices)
    checks = infer_checks(target)
    scores = infer_scores(target)
    note = session_note(target)
    observations = observation_points(target)
    rubric = review_rubric(target)
    failure_diagnostic = matching_failure_diagnostic(target, sessions)
    review_queue = review_queue_items(sessions, reviewed_indices)
    if failure_diagnostic:
        observations.append(
            "Failure diagnostic: "
            f"{failure_diagnostic.get('fail_reason')} x{failure_diagnostic.get('count')} · "
            f"top action `{failure_diagnostic.get('top_feedback_action') or '-'}` · "
            f"{failure_diagnostic.get('tuning_action', '')}"
        )
    if target is None:
        suggested_command = SAFE_PLAY_COMMAND
        action = "run_real_input_playtest"
        required_action = "Play one real-input session before recording score/check review data."
    elif session_index in reviewed_indices:
        suggested_command = SAFE_PLAY_COMMAND
        action = "all_real_input_sessions_reviewed"
        required_action = "All current real-input sessions have reviews; play the next real-input session."
    else:
        suggested_command = command_from_parts(scores, checks, note, session_index)
        action = "review_unreviewed_real_input_session"
        required_action = f"Record the linked qualitative review for real-input session {session_index} before launching another run."
    cycle_commands = review_cycle_commands(suggested_command, action)
    target_sessions = 5
    remaining_sessions = max(0, target_sessions - len(sessions))
    linked_reviews = len([index for index in reviewed_indices if 1 <= index <= len(sessions)])
    remaining_reviews = max(0, target_sessions - linked_reviews)
    review_debt = len(unreviewed_indices)
    if review_debt:
        next_gate_action = "Record the oldest unreviewed session before launching another playtest."
    elif remaining_sessions:
        next_gate_action = "Launch one more real-input session, then refresh this suggestion."
    else:
        next_gate_action = "Run review summary and strict completion checks after confirming score/check coverage."
    practice_focus = str((target or {}).get("practice_focus", ""))
    review_metric = str((target or {}).get("review_metric", ""))
    context = visual_context or {}
    asset_visual_state = str((target or {}).get("asset_visual_review_state", "") or context.get("asset_visual_review_state", ""))
    placeholder_keys = list((target or {}).get("asset_placeholder_keys", []) or context.get("asset_placeholder_keys", []) or [])
    visual_review_note = str(context.get("visual_review_note", ""))
    if asset_visual_state == "final_visual_blocked" and not visual_review_note:
        visual_review_note = "Final visual polish is blocked by placeholder assets; score visual as temporary fallback only."
    return {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "telemetry": str(telemetry),
        "reviews": str(reviews),
        "real_input_sessions": len(sessions),
        "target_real_input_sessions": target_sessions,
        "remaining_real_input_sessions": remaining_sessions,
        "reviewed_session_indices": sorted(reviewed_indices),
        "unreviewed_session_indices": unreviewed_indices,
        "linked_review_count": linked_reviews,
        "remaining_linked_reviews": remaining_reviews,
        "review_debt": review_debt,
        "review_queue": review_queue,
        "next_gate_action": next_gate_action,
        "target_real_input_index": session_index,
        "latest_real_input_index": len(sessions),
        "action": action,
        "required_action": required_action,
        "has_recent_session": bool(sessions),
        "target_session": target or {},
        "latest_session": sessions[-1] if sessions else {},
        "suggested_scores": scores,
        "suggested_checks": checks,
        "suggested_note": note,
        "observation_points": observations,
        "review_rubric": rubric,
        "packet_checklist": PACKET_CHECKLIST,
        "screen_contexts": SCREEN_CONTEXTS,
        "practice_focus": practice_focus,
        "review_metric": review_metric,
        "failure_diagnostic": failure_diagnostic,
        "asset_visual_review_state": asset_visual_state,
        "asset_placeholder_keys": placeholder_keys,
        "visual_review_note": visual_review_note if asset_visual_state == "final_visual_blocked" else "",
        "suggested_command": suggested_command,
        "cycle_commands": cycle_commands,
        "next_play_command": cycle_commands["play_next"],
        "next_watch_command": cycle_commands["watch_next"],
        "record_review_command": cycle_commands["record_review"],
        "record_suggested_review_command": cycle_commands["record_suggested_review"],
    }


def write_reports(report: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    lines = [
        "# Manual Review Command Suggestion",
        "",
        f"- Generated: {report['generated_at']}",
        f"- Real-input sessions: {report['real_input_sessions']}/{report.get('target_real_input_sessions', 5)}",
        f"- Remaining real-input sessions: {report.get('remaining_real_input_sessions', 0)}",
        f"- Reviewed session indices: {', '.join(str(item) for item in report.get('reviewed_session_indices', [])) or 'none'}",
        f"- Unreviewed session indices: {', '.join(str(item) for item in report.get('unreviewed_session_indices', [])) or 'none'}",
        f"- Linked reviews: {report.get('linked_review_count', 0)}/{report.get('target_real_input_sessions', 5)}",
        f"- Remaining linked reviews: {report.get('remaining_linked_reviews', 0)}",
        f"- Review debt: {report.get('review_debt', 0)}",
        f"- Target real-input index: {report.get('target_real_input_index', 0)}",
        f"- Latest real-input index: {report.get('latest_real_input_index', 0)}",
        f"- Action: {report.get('action', 'review_latest_real_input_session')}",
        f"- Required action: {report.get('required_action', '')}",
        f"- Next gate action: {report.get('next_gate_action', '')}",
        f"- Has recent session: {'YES' if report['has_recent_session'] else 'NO'}",
        "",
        "## Suggested Command",
        "",
        "```powershell",
        report["suggested_command"],
        "```",
        "",
    ]
    if report.get("record_suggested_review_command"):
        lines.extend(
            [
                "## Short Review Command",
                "",
                "```powershell",
                report["record_suggested_review_command"],
                "```",
                "",
            ]
        )
    if report.get("review_queue"):
        lines.extend(["## Unreviewed Review Queue", ""])
        for item in report["review_queue"]:
            label = f"session {item.get('session_index')} · {item.get('fish_id')} · {item.get('result')}"
            fail_reason = str(item.get("fail_reason", ""))
            if fail_reason:
                label += f":{fail_reason}"
            lines.extend(
                [
                    f"### {label}",
                    "",
                    f"- pattern: {item.get('fish_pattern', 'unknown')}",
                    f"- hook: {item.get('hookset_quality', '') or '-'}",
                    f"- focus: {item.get('practice_focus', '') or '-'}",
                    f"- metric: {item.get('review_metric', '') or '-'}",
                    "```powershell",
                    str(item.get("command", "")),
                    "```",
                    "",
                ]
            )
    lines.extend(["## Review Cycle Commands", ""])
    cycle = report.get("cycle_commands", {})
    if cycle.get("record_review"):
        lines.extend(["### Record Current Session Review", "", "```powershell", cycle["record_review"], "```", ""])
    if cycle.get("play_next"):
        lines.extend(["### Play Next Real-Input Session", "", "```powershell", cycle["play_next"], "```", ""])
    if cycle.get("watch_next"):
        lines.extend(["### Launch/Watch Next Real-Input Session", "", "```powershell", cycle["watch_next"], "```", ""])
    if cycle.get("refresh_suggestion"):
        lines.extend(["### Refresh Suggestion", "", "```powershell", cycle["refresh_suggestion"], "```", ""])
    if cycle.get("safe_cycle"):
        lines.extend(["### Safe Cycle", "", "```powershell", cycle["safe_cycle"], "```", ""])
    if cycle.get("safe_watch_cycle"):
        lines.extend(["### Safe Watch Cycle", "", "```powershell", cycle["safe_watch_cycle"], "```", ""])
        lines.append("- The review command succeeds only after the watcher detects a new real-input session.")
        lines.append("- If no session was recorded, run the watch command again instead of forcing a review.")
        lines.append("")
    lines.extend([
        "## Suggested Checks",
        "",
    ])
    for key in CHECK_KEYS:
        lines.append(f"- {key}: {report['suggested_checks'][key]}")
    lines.extend(["", "## Suggested Scores", ""])
    for key, value in report["suggested_scores"].items():
        lines.append(f"- {key}: {value}/5")
    lines.extend(["", "## Note", "", f"- {report['suggested_note']}"])
    if report.get("visual_review_note") or report.get("asset_visual_review_state"):
        lines.extend(["", "## Visual Review Context", ""])
        lines.append(f"- state: {report.get('asset_visual_review_state', '') or 'unknown'}")
        if report.get("asset_placeholder_keys"):
            lines.append("- placeholder assets: " + ", ".join(str(item) for item in report.get("asset_placeholder_keys", [])))
        if report.get("visual_review_note"):
            lines.append(f"- note: {report['visual_review_note']}")
    lines.extend(["", "## Packet Checklist Alignment", "", "| check | observe before scoring |", "|---|---|"])
    packet_checklist = report.get("packet_checklist", PACKET_CHECKLIST)
    for key in CHECK_KEYS:
        lines.append(f"| {key} | {packet_checklist.get(key, PACKET_CHECKLIST[key])} |")
    lines.extend(["", "## Screen Context Review", ""])
    for context in report.get("screen_contexts", SCREEN_CONTEXTS):
        lines.append(f"- {context.get('surface', '')}: {context.get('review_focus', '')} Main actions: {context.get('main_actions', '')}")
    if report.get("practice_focus") or report.get("review_metric"):
        lines.extend(["", "## Session Coaching", ""])
        if report.get("practice_focus"):
            lines.append(f"- Practice: {report['practice_focus']}")
        if report.get("review_metric"):
            lines.append(f"- Observe: {report['review_metric']}")
    failure_diagnostic = report.get("failure_diagnostic", {})
    if failure_diagnostic:
        metrics = failure_diagnostic.get("metrics", {})
        lines.extend(["", "## Failure Diagnostic", ""])
        lines.append(f"- reason: {failure_diagnostic.get('fail_reason', '')}")
        lines.append(f"- similar failures: {failure_diagnostic.get('count', 0)}")
        lines.append(
            f"- top action: {failure_diagnostic.get('top_feedback_action', '') or '-'} "
            f"({failure_diagnostic.get('top_feedback_action_count', 0)})"
        )
        lines.append(f"- controls: {failure_diagnostic.get('top_feedback_controls', '') or '-'}")
        lines.append(
            f"- metrics: tension {float(metrics.get('avg_max_tension', 0.0)):.1f}, "
            f"slack {float(metrics.get('avg_slack_time', 0.0)):.2f}s, "
            f"danger reel {float(metrics.get('avg_danger_reel_time', 0.0)):.2f}s, "
            f"risk cue {float(metrics.get('avg_risk_cue_time', 0.0)):.2f}s"
        )
        lines.append(f"- next tuning action: {failure_diagnostic.get('tuning_action', '')}")
    lines.extend(["", "## Observation Points", ""])
    for item in report.get("observation_points", []):
        lines.append(f"- {item}")
    lines.extend(["", "## Review Rubric", ""])
    for key in CHECK_KEYS:
        lines.append(f"- {key}: {report.get('review_rubric', {}).get(key, REVIEW_RUBRIC[key])}")
    if report.get("review_rubric", {}).get("visual"):
        lines.append(f"- visual: {report['review_rubric']['visual']}")
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Suggest a structured manual review command from recent telemetry.")
    parser.add_argument("--telemetry", default=str(DEFAULT_TELEMETRY))
    parser.add_argument("--reviews", default=str(DEFAULT_REVIEWS))
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT))
    parser.add_argument("--preflight", default=str(DEFAULT_PREFLIGHT), help="Manual playtest preflight JSON used to mark provisional visual review context before the first session.")
    args = parser.parse_args()

    report = build_suggestion(Path(args.telemetry), Path(args.reviews), read_visual_context(Path(args.preflight)))
    json_path, md_path = write_reports(report, Path(args.output))
    print(f"manual_review_command_suggestion_json={json_path}")
    print(f"manual_review_command_suggestion_md={md_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
