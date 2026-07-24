#!/usr/bin/env python
"""Summarize Godot playtest JSONL telemetry for fishing balance checks."""

from __future__ import annotations

import argparse
import json
from collections import Counter, defaultdict
from pathlib import Path
from statistics import mean, median

DEFAULT_TARGETS = {
    "min_sessions": 5,
    "catch_rate_min": 0.45,
    "catch_rate_max": 0.70,
    "avg_fight_duration_min": 8.0,
    "avg_fight_duration_max": 35.0,
    "avg_max_tension_min": 45.0,
    "avg_max_tension_max": 105.0,
    "avg_slack_time_max": 2.5,
}


def read_sessions(path: Path) -> list[dict]:
    if not path.exists():
        return []
    sessions = []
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


def pct(value: float) -> str:
    return f"{value * 100.0:.1f}%"


def avg(items: list[float]) -> float:
    return mean(items) if items else 0.0


def min_value(items: list[float]) -> float:
    return min(items) if items else 0.0


def max_value(items: list[float]) -> float:
    return max(items) if items else 0.0


def median_value(items: list[float]) -> float:
    return median(items) if items else 0.0


def session_brief(item: dict) -> dict:
    return {
        "fish_id": str(item.get("fish_id", "unknown")),
        "fish_pattern": str(item.get("fish_pattern", "unknown")),
        "result": str(item.get("result", "unknown")),
        "fail_reason": str(item.get("fail_reason", "")),
        "fight_duration": float(item.get("fight_duration", 0.0)),
        "max_tension": float(item.get("max_tension", 0.0)),
        "min_tension": float(item.get("min_tension", 0.0)),
        "slack_time": float(item.get("slack_time", 0.0)),
        "tension_danger_time": float(item.get("tension_danger_time", 0.0)),
        "line_out_warning_time": float(item.get("line_out_warning_time", 0.0)),
        "strike_window_time": float(item.get("strike_window_time", 0.0)),
        "risk_cue_time": float(item.get("risk_cue_time", 0.0)),
        "slack_events": int(item.get("slack_events", 0) or 0),
        "max_line_out_ratio": float(item.get("max_line_out_ratio", 0.0)),
        "hookset_quality": str(item.get("hookset_quality", "")),
        "hookset_window_remaining": float(item.get("hookset_window_remaining", 0.0)),
        "max_fish_depth": float(item.get("max_fish_depth", 0.0)),
        "min_fish_depth": float(item.get("min_fish_depth", 0.0)),
        "max_abs_fish_side": float(item.get("max_abs_fish_side", 0.0)),
        "max_abs_rod_aim": float(item.get("max_abs_rod_aim", 0.0)),
        "max_rod_pitch": float(item.get("max_rod_pitch", 0.0)),
        "min_rod_pitch": float(item.get("min_rod_pitch", 0.0)),
        "avg_depth_match": float(item.get("avg_depth_match", 0.0)),
        "reel_time": float(item.get("reel_time", 0.0)),
        "reel_release_time": float(item.get("reel_release_time", 0.0)),
        "danger_reel_time": float(item.get("danger_reel_time", 0.0)),
        "rod_lift_time": float(item.get("rod_lift_time", 0.0)),
        "side_match_time": float(item.get("side_match_time", 0.0)),
        "depth_match_time": float(item.get("depth_match_time", 0.0)),
        "reel_start_count": int(item.get("reel_start_count", 0) or 0),
        "reel_release_count": int(item.get("reel_release_count", 0) or 0),
        "drag_adjustments": int(item.get("drag_adjustments", 0) or 0),
        "strike_attempts": int(item.get("strike_attempts", 0) or 0),
        "perfect_hits": int(item.get("perfect_hits", 0) or 0),
        "feedback": str(item.get("feedback", "")),
        "feedback_action_key": str(item.get("feedback_action_key", "")),
        "feedback_controls": str(item.get("feedback_controls", "")),
        "practice_focus": str(item.get("practice_focus", "")),
        "review_metric": str(item.get("review_metric", "")),
        "review_hint": str(item.get("review_hint", "")),
        "asset_visual_review_state": str(item.get("asset_visual_review_state", "")),
        "asset_placeholder_keys": list(item.get("asset_placeholder_keys", []) or []),
        "bait": str(item.get("bait", "")),
        "rod_tier": int(item.get("rod_tier", 0) or 0),
    }


def build_risk_flags(summary: dict) -> list[dict]:
    flags = []
    total = int(summary.get("sessions", 0))
    if total == 0:
        flags.append({"severity": "S1", "name": "no_real_input", "message": "No real-input sessions are available for feel tuning."})
        return flags
    if total < int(DEFAULT_TARGETS["min_sessions"]):
        flags.append({"severity": "S1", "name": "small_sample", "message": "Collect at least 5 real-input sessions before final tuning."})
    catch_rate = float(summary.get("catch_rate", 0.0))
    if catch_rate < float(DEFAULT_TARGETS["catch_rate_min"]):
        flags.append({"severity": "S2", "name": "catch_rate_low", "message": "Catch rate is below target; first check readability, then soften fish pressure."})
    elif catch_rate > float(DEFAULT_TARGETS["catch_rate_max"]):
        flags.append({"severity": "S2", "name": "catch_rate_high", "message": "Catch rate is above target; add burst pressure or shorten easy windows."})
    if float(summary.get("avg_slack_time", 0.0)) > float(DEFAULT_TARGETS["avg_slack_time_max"]):
        flags.append({"severity": "S2", "name": "slack_high", "message": "Slack time is above target; reel feedback or slack recovery needs attention."})
    if float(summary.get("max_observed_tension", 0.0)) > 115.0:
        flags.append({"severity": "S2", "name": "tension_spike", "message": "Observed tension spikes can feel unfair; soften burst or drag scaling."})
    if float(summary.get("avg_tension_danger_time", 0.0)) > 5.0:
        flags.append({"severity": "S2", "name": "danger_time_high", "message": "Players spend too long near line-break danger; pressure may feel constant instead of tactical."})
    if float(summary.get("avg_risk_cue_time", 0.0)) > 8.0:
        flags.append({"severity": "S2", "name": "risk_cue_clutter", "message": "Risk cues are visible for long stretches; HUD warning may become background noise instead of action guidance."})
    if float(summary.get("avg_max_line_out_ratio", 0.0)) > 0.82:
        flags.append({"severity": "S2", "name": "line_out_pressure", "message": "Fish frequently reaches high line-out; drag and line-out cues need review."})
    if total >= int(DEFAULT_TARGETS["min_sessions"]) and float(summary.get("avg_danger_reel_time", 0.0)) > 0.8:
        flags.append({"severity": "S2", "name": "reeling_through_danger", "message": "Players keep reeling during high tension; danger cue or release timing needs review."})
    if total >= int(DEFAULT_TARGETS["min_sessions"]) and float(summary.get("avg_reel_release_ratio", 0.0)) < 0.18:
        flags.append({"severity": "S2", "name": "low_release_rhythm", "message": "Reel release time is low; fight may be drifting toward hold-to-win or players may not trust release cues."})
    if total >= int(DEFAULT_TARGETS["min_sessions"]) and float(summary.get("avg_rod_lift_ratio", 0.0)) < 0.08:
        flags.append({"severity": "S2", "name": "rod_lift_underused", "message": "Rod lift is rarely used; dive/depth control cues may not be clear enough."})
    if total >= int(DEFAULT_TARGETS["min_sessions"]) and float(summary.get("avg_depth_match", 1.0)) < 0.45:
        flags.append({"severity": "S2", "name": "depth_control_low", "message": "Rod pitch rarely matches fish depth; mouse-up/W/S depth response may be unclear or underused."})
    if int(summary.get("total_strike_attempts", 0)) == 0 and total >= int(DEFAULT_TARGETS["min_sessions"]):
        flags.append({"severity": "S2", "name": "strike_not_used", "message": "No strike attempts recorded; timing opportunities may be unclear or unnecessary."})
    if summary.get("fail_counts", {}).get("missed_hookset", 0) >= max(2, total // 2):
        flags.append({"severity": "S2", "name": "hookset_readability", "message": "Missed hooksets dominate; make bite timing cue clearer before changing difficulty."})
    hookset_quality_counts = summary.get("hookset_quality_counts", {})
    late_hooksets = int(hookset_quality_counts.get("late", 0) or 0)
    if total >= int(DEFAULT_TARGETS["min_sessions"]) and late_hooksets >= max(2, total // 3):
        flags.append({"severity": "S2", "name": "late_hookset_high", "message": "Late hooksets are common; timing ring or bite rhythm may need stronger anticipation cues."})
    action_counts = summary.get("feedback_action_counts", {})
    if action_counts:
        top_action, top_count = max(action_counts.items(), key=lambda item: int(item[1]))
        if int(top_count) >= 2 and float(top_count) / max(1, total) >= 0.45:
            flags.append(
                {
                    "severity": "S3",
                    "name": "repeated_feedback_action",
                    "message": f"Feedback action `{top_action}` appears in {top_count}/{total} sessions; verify players notice and act on that hint.",
                }
            )
    visual_counts = summary.get("asset_visual_state_counts", {})
    blocked_visuals = int(visual_counts.get("final_visual_blocked", 0) or 0)
    if blocked_visuals > 0:
        flags.append(
            {
                "severity": "S3",
                "name": "visual_review_blocked",
                "message": f"{blocked_visuals}/{total} session(s) used placeholder visual assets; score input feel separately from final visual polish.",
            }
        )
    return flags


def build_tuning_notes(summary: dict) -> list[str]:
    notes = []
    for flag in summary.get("risk_flags", []):
        name = flag.get("name")
        if name == "no_real_input":
            notes.append("Run visible manual playtests; automated smoke logs are intentionally excluded.")
        elif name == "small_sample":
            notes.append("Do not lock balance yet; use the next sessions to include at least one catch and one fail.")
        elif name == "catch_rate_low":
            notes.append("If failures feel readable, reduce fish burst tension by 5-10%; if not, improve cues first.")
        elif name == "catch_rate_high":
            notes.append("Increase stamina or dash recovery for target fish before raising line-break punishment.")
        elif name == "slack_high":
            notes.append("Show stronger slack warning and reduce slack escape acceleration slightly.")
        elif name == "tension_spike":
            notes.append("Lower burst tension spikes or drag multiplier for high-difficulty fish.")
        elif name == "danger_time_high":
            notes.append("Create clearer short danger peaks: lower sustained pull but keep readable burst moments.")
        elif name == "risk_cue_clutter":
            notes.append("If risk labels stay visible too long, tune pressure transitions or shorten HUD wording so warnings keep urgency.")
        elif name == "line_out_pressure":
            notes.append("Check drag wheel feedback and reduce low-drag line-out gain if players cannot react in time.")
        elif name == "reeling_through_danger":
            notes.append("Review high-tension sessions: if players keep holding reel, strengthen release cue or soften instant line-break spikes.")
        elif name == "low_release_rhythm":
            notes.append("Check whether releasing the reel visibly lowers tension without causing unfair slack loss.")
        elif name == "rod_lift_underused":
            notes.append("Make rod lift/depth response more visible in dive moments before adding harder fish.")
        elif name == "depth_control_low":
            notes.append("Review dive sessions: if players miss mouse-up/W/S depth control, strengthen the cue; if they use it, soften required pitch precision.")
        elif name == "strike_not_used":
            notes.append("Make strike windows more visible and rewarding before requiring them for advanced fish.")
        elif name == "hookset_readability":
            notes.append("Increase bobber scale/ripple cue and hook window feedback before making hookset stricter.")
        elif name == "late_hookset_high":
            notes.append("Review hookset timing: if players understand the ring but still hit late, lengthen hook window slightly; if not, strengthen early bite animation.")
        elif name == "repeated_feedback_action":
            action_counts = summary.get("feedback_action_counts", {})
            top_action = max(action_counts.items(), key=lambda item: int(item[1]))[0] if action_counts else "unknown"
            notes.append(f"Repeated next-action hint `{top_action}` needs qualitative review: if players missed it, improve cue placement; if they understood it, tune the underlying pressure.")
        elif name == "visual_review_blocked":
            notes.append("RunPod replacement assets are still required before judging final visual polish; current sessions are useful for fallback feel and cue readability.")
    if not notes and int(summary.get("sessions", 0)) > 0:
        notes.append("Telemetry is inside first-pass targets; next tuning should come from qualitative feel notes.")
    return notes


def build_next_playtest_focus(summary: dict) -> list[str]:
    focuses = []
    total = int(summary.get("sessions", 0))
    min_sessions = int(DEFAULT_TARGETS["min_sessions"])
    remaining = max(0, min_sessions - total)
    if total == 0:
        return [
            "Record one real-input full loop first: cast, bite, hookset, fight, result, and aquarium/sell follow-up.",
            "While playing, watch whether the compact HUD and bottom cue explain why tension, slack, hookset, or fish behavior responses failed.",
            "Check whether dash/dive/erratic cues lead to clear actions: side match, short reel, rod lift, depth control, or A/D tracking.",
        ]
    if remaining > 0:
        focuses.append(f"Record {remaining} more real-input session(s) before locking balance values.")
    if int(summary.get("caught", 0)) == 0:
        focuses.append("Try to land at least one fish so reward clarity and aquarium handoff can be judged.")
    if int(summary.get("failed", 0)) == 0:
        focuses.append("Allow at least one failure so the fail reason and next-action feedback can be judged.")
    flag_names = {str(item.get("name", "")) for item in summary.get("risk_flags", [])}
    if "hookset_readability" in flag_names or "strike_not_used" in flag_names:
        focuses.append("Focus on bite/strike readability before increasing fish difficulty.")
    if "late_hookset_high" in flag_names:
        focuses.append("Focus on whether the shrinking hookset ring makes players strike before the `늦음` phase.")
    if "slack_high" in flag_names:
        focuses.append("Focus on whether reeling and slack warnings arrive early enough to correct mistakes.")
    if "tension_spike" in flag_names or "danger_time_high" in flag_names:
        focuses.append("Focus on whether tension danger feels like readable bursts instead of constant punishment.")
    if "risk_cue_clutter" in flag_names:
        focuses.append("Focus on whether compact risk timing still feels actionable or has become persistent HUD noise.")
    if "line_out_pressure" in flag_names:
        focuses.append("Focus on drag-wheel feedback and whether line-out pressure is visible before escape.")
    if "reeling_through_danger" in flag_names:
        focuses.append("Focus on whether danger cues make players release the reel before line-break pressure peaks.")
    if "low_release_rhythm" in flag_names:
        focuses.append("Focus on whether reel release visibly lowers tension without immediately feeling like slack punishment.")
    if "rod_lift_underused" in flag_names:
        focuses.append("Focus on whether right-click/mouse-up/W rod lift is understood during dive and depth changes.")
    if "depth_control_low" in flag_names:
        focuses.append("Focus on whether dive/depth cues make players raise the rod with mouse-up, right-click, or W/S in time.")
    if "repeated_feedback_action" in flag_names:
        action_counts = summary.get("feedback_action_counts", {})
        top_action = max(action_counts.items(), key=lambda item: int(item[1]))[0] if action_counts else "unknown"
        focuses.append(f"Focus on whether repeated next-action hint `{top_action}` is noticed before the same failure repeats.")
    if not focuses:
        focuses.append("Use the next pass for qualitative feel: input response, bite clarity, fish-behavior cue clarity, fight rhythm, and reward motivation.")
    return focuses


def failure_tuning_action(reason: str, metrics: dict) -> str:
    if reason == "line_break":
        if float(metrics.get("avg_danger_reel_time", 0.0)) > 0.8:
            return "Strengthen high-tension release/drag-down cue before lowering fish pressure."
        return "Check whether tension spikes are readable; soften burst or drag scaling only after cue review."
    if reason == "slack_lost":
        if float(metrics.get("avg_slack_time", 0.0)) > 2.5:
            return "Make short-reel recovery clearer and slow slack escape slightly if the cue is already readable."
        return "Review whether players understand that releasing lowers tension but over-release creates slack."
    if reason == "missed_hookset":
        return "Improve bite anticipation: bobber motion, timing ring, and early hookset phase readability."
    if reason == "overdrag":
        return "Make drag limit feedback more explicit and delay harsh overdrag punishment until the warning is visible."
    return "Review the linked session note before changing balance values."


def build_failure_diagnostics(sessions: list[dict]) -> list[dict]:
    failed_by_reason: dict[str, list[dict]] = defaultdict(list)
    for item in sessions:
        reason = str(item.get("fail_reason", ""))
        if str(item.get("result", "")) == "failed" and reason:
            failed_by_reason[reason].append(item)
    diagnostics = []
    for reason, items in sorted(failed_by_reason.items(), key=lambda pair: (-len(pair[1]), pair[0])):
        action_counts = Counter(str(item.get("feedback_action_key", "")) for item in items if str(item.get("feedback_action_key", "")))
        control_counts = Counter(str(item.get("feedback_controls", "")) for item in items if str(item.get("feedback_controls", "")))
        metrics = {
            "avg_fight_duration": avg([float(item.get("fight_duration", 0.0)) for item in items]),
            "avg_max_tension": avg([float(item.get("max_tension", 0.0)) for item in items]),
            "avg_slack_time": avg([float(item.get("slack_time", 0.0)) for item in items]),
            "avg_danger_reel_time": avg([float(item.get("danger_reel_time", 0.0)) for item in items]),
            "avg_risk_cue_time": avg([float(item.get("risk_cue_time", 0.0)) for item in items]),
            "avg_line_out_ratio": avg([float(item.get("max_line_out_ratio", 0.0)) for item in items]),
            "avg_depth_match": avg([float(item.get("avg_depth_match", 0.0)) for item in items]),
        }
        diagnostics.append(
            {
                "fail_reason": reason,
                "count": len(items),
                "top_feedback_action": action_counts.most_common(1)[0][0] if action_counts else "",
                "top_feedback_action_count": action_counts.most_common(1)[0][1] if action_counts else 0,
                "top_feedback_controls": control_counts.most_common(1)[0][0] if control_counts else "",
                "top_feedback_controls_count": control_counts.most_common(1)[0][1] if control_counts else 0,
                "metrics": metrics,
                "tuning_action": failure_tuning_action(reason, metrics),
            }
        )
    return diagnostics


def summarize(sessions: list[dict], source_filter: str = "real_input") -> dict:
    raw_sessions = sessions
    if source_filter != "all":
        sessions = [item for item in raw_sessions if str(item.get("source", "unknown")) == source_filter]
    assisted_sessions: list[dict] = []
    if source_filter == "real_input":
        assisted_sessions = [item for item in sessions if str(item.get("input_actor", "")) == "codex_agent"]
        sessions = [item for item in sessions if str(item.get("input_actor", "")) != "codex_agent"]
    result_counts = Counter(str(item.get("result", "unknown")) for item in sessions)
    fail_counts = Counter(str(item.get("fail_reason", "")) for item in sessions if str(item.get("fail_reason", "")))
    fish_counts = Counter(str(item.get("fish_id", "unknown")) for item in sessions)
    pattern_counts = Counter(str(item.get("fish_pattern", "unknown")) for item in sessions)
    source_counts = Counter(str(item.get("source", "unknown")) for item in raw_sessions)
    input_actor_counts = Counter(str(item.get("input_actor", "") or "<manual>") for item in raw_sessions if str(item.get("source", "unknown")) == "real_input")
    feedback_action_counts = Counter(str(item.get("feedback_action_key", "")) for item in sessions if str(item.get("feedback_action_key", "")))
    feedback_control_counts = Counter(str(item.get("feedback_controls", "")) for item in sessions if str(item.get("feedback_controls", "")))
    hookset_quality_counts = Counter(str(item.get("hookset_quality", "")) for item in sessions if str(item.get("hookset_quality", "")))
    asset_visual_state_counts = Counter(str(item.get("asset_visual_review_state", "")) for item in sessions if str(item.get("asset_visual_review_state", "")))
    asset_placeholder_key_counts = Counter(
        str(key)
        for item in sessions
        for key in (item.get("asset_placeholder_keys", []) or [])
        if str(key)
    )
    fight_durations = [float(item.get("fight_duration", 0.0)) for item in sessions]
    max_tensions = [float(item.get("max_tension", 0.0)) for item in sessions]
    min_tensions = [float(item.get("min_tension", 0.0)) for item in sessions]
    slack_times = [float(item.get("slack_time", 0.0)) for item in sessions]
    tension_danger_times = [float(item.get("tension_danger_time", 0.0)) for item in sessions]
    line_out_warning_times = [float(item.get("line_out_warning_time", 0.0)) for item in sessions]
    strike_window_times = [float(item.get("strike_window_time", 0.0)) for item in sessions]
    risk_cue_times = [float(item.get("risk_cue_time", 0.0)) for item in sessions]
    slack_events = [float(item.get("slack_events", 0.0)) for item in sessions]
    line_out_ratios = [float(item.get("max_line_out_ratio", 0.0)) for item in sessions]
    max_fish_depths = [float(item.get("max_fish_depth", 0.0)) for item in sessions]
    min_fish_depths = [float(item.get("min_fish_depth", 0.0)) for item in sessions]
    max_abs_fish_sides = [float(item.get("max_abs_fish_side", 0.0)) for item in sessions]
    max_abs_rod_aims = [float(item.get("max_abs_rod_aim", 0.0)) for item in sessions]
    max_rod_pitches = [float(item.get("max_rod_pitch", 0.0)) for item in sessions]
    min_rod_pitches = [float(item.get("min_rod_pitch", 0.0)) for item in sessions]
    avg_depth_matches = [float(item.get("avg_depth_match", 0.0)) for item in sessions]
    reel_times = [float(item.get("reel_time", 0.0)) for item in sessions]
    reel_release_times = [float(item.get("reel_release_time", 0.0)) for item in sessions]
    danger_reel_times = [float(item.get("danger_reel_time", 0.0)) for item in sessions]
    rod_lift_times = [float(item.get("rod_lift_time", 0.0)) for item in sessions]
    side_match_times = [float(item.get("side_match_time", 0.0)) for item in sessions]
    depth_match_times = [float(item.get("depth_match_time", 0.0)) for item in sessions]
    reel_start_counts = [int(item.get("reel_start_count", 0) or 0) for item in sessions]
    reel_release_counts = [int(item.get("reel_release_count", 0) or 0) for item in sessions]
    drag_adjustments = [int(item.get("drag_adjustments", 0) or 0) for item in sessions]
    strike_attempts = [int(item.get("strike_attempts", 0) or 0) for item in sessions]
    perfect_hits = [int(item.get("perfect_hits", 0) or 0) for item in sessions]
    by_fish: dict[str, list[dict]] = defaultdict(list)
    by_pattern: dict[str, list[dict]] = defaultdict(list)
    for item in sessions:
        by_fish[str(item.get("fish_id", "unknown"))].append(item)
        by_pattern[str(item.get("fish_pattern", "unknown"))].append(item)

    total = len(sessions)
    caught = result_counts.get("caught", 0)
    failed = result_counts.get("failed", 0)
    summary = {
        "sessions": total,
        "raw_sessions": len(raw_sessions),
        "source_filter": source_filter,
        "excluded_assisted_sessions": len(assisted_sessions),
        "input_actor_counts": dict(input_actor_counts),
        "caught": caught,
        "failed": failed,
        "catch_rate": caught / total if total else 0.0,
        "avg_fight_duration": avg(fight_durations),
        "median_fight_duration": median_value(fight_durations),
        "min_fight_duration": min_value(fight_durations),
        "max_fight_duration": max_value(fight_durations),
        "avg_max_tension": avg(max_tensions),
        "avg_min_tension": avg(min_tensions),
        "max_observed_tension": max_value(max_tensions),
        "min_observed_tension": min_value(min_tensions),
        "avg_slack_time": avg(slack_times),
        "max_slack_time": max_value(slack_times),
        "avg_tension_danger_time": avg(tension_danger_times),
        "max_tension_danger_time": max_value(tension_danger_times),
        "avg_line_out_warning_time": avg(line_out_warning_times),
        "max_line_out_warning_time": max_value(line_out_warning_times),
        "avg_strike_window_time": avg(strike_window_times),
        "max_strike_window_time": max_value(strike_window_times),
        "avg_risk_cue_time": avg(risk_cue_times),
        "max_risk_cue_time": max_value(risk_cue_times),
        "avg_slack_events": avg(slack_events),
        "avg_max_line_out_ratio": avg(line_out_ratios),
        "max_line_out_ratio": max_value(line_out_ratios),
        "avg_max_fish_depth": avg(max_fish_depths),
        "avg_min_fish_depth": avg(min_fish_depths),
        "avg_max_abs_fish_side": avg(max_abs_fish_sides),
        "avg_max_abs_rod_aim": avg(max_abs_rod_aims),
        "avg_max_rod_pitch": avg(max_rod_pitches),
        "avg_min_rod_pitch": avg(min_rod_pitches),
        "avg_depth_match": avg(avg_depth_matches),
        "avg_reel_time": avg(reel_times),
        "avg_reel_release_time": avg(reel_release_times),
        "avg_danger_reel_time": avg(danger_reel_times),
        "avg_rod_lift_time": avg(rod_lift_times),
        "avg_side_match_time": avg(side_match_times),
        "avg_depth_match_time": avg(depth_match_times),
        "avg_reel_release_ratio": avg([
            float(item.get("reel_release_time", 0.0)) / max(0.001, float(item.get("fight_duration", 0.0)))
            for item in sessions
        ]),
        "avg_rod_lift_ratio": avg([
            float(item.get("rod_lift_time", 0.0)) / max(0.001, float(item.get("fight_duration", 0.0)))
            for item in sessions
        ]),
        "total_reel_starts": sum(reel_start_counts),
        "total_reel_releases": sum(reel_release_counts),
        "total_drag_adjustments": sum(drag_adjustments),
        "total_strike_attempts": sum(strike_attempts),
        "total_perfect_hits": sum(perfect_hits),
        "perfect_hit_rate": (sum(perfect_hits) / sum(strike_attempts)) if sum(strike_attempts) else 0.0,
        "result_counts": dict(result_counts),
        "fail_counts": dict(fail_counts),
        "fish_counts": dict(fish_counts),
        "pattern_counts": dict(pattern_counts),
        "source_counts": dict(source_counts),
        "feedback_action_counts": dict(feedback_action_counts),
        "feedback_control_counts": dict(feedback_control_counts),
        "hookset_quality_counts": dict(hookset_quality_counts),
        "asset_visual_state_counts": dict(asset_visual_state_counts),
        "asset_placeholder_key_counts": dict(asset_placeholder_key_counts),
        "fish": {},
        "patterns": {},
        "recent_sessions": [session_brief(item) for item in sessions[-5:]],
        "risk_flags": [],
        "tuning_notes": [],
        "recommendations": [],
        "target_check": {},
        "target_progress": {},
        "next_playtest_focus": [],
        "failure_diagnostics": [],
    }

    for fish_id, items in by_fish.items():
        fish_total = len(items)
        fish_caught = sum(1 for item in items if str(item.get("result", "")) == "caught")
        fish_fail_counts = Counter(str(item.get("fail_reason", "")) for item in items if str(item.get("fail_reason", "")))
        summary["fish"][fish_id] = {
            "sessions": fish_total,
            "catch_rate": fish_caught / fish_total if fish_total else 0.0,
            "avg_fight_duration": avg([float(item.get("fight_duration", 0.0)) for item in items]),
            "median_fight_duration": median_value([float(item.get("fight_duration", 0.0)) for item in items]),
            "avg_max_tension": avg([float(item.get("max_tension", 0.0)) for item in items]),
            "max_observed_tension": max_value([float(item.get("max_tension", 0.0)) for item in items]),
            "avg_slack_time": avg([float(item.get("slack_time", 0.0)) for item in items]),
            "avg_tension_danger_time": avg([float(item.get("tension_danger_time", 0.0)) for item in items]),
            "avg_line_out_warning_time": avg([float(item.get("line_out_warning_time", 0.0)) for item in items]),
            "avg_strike_window_time": avg([float(item.get("strike_window_time", 0.0)) for item in items]),
            "avg_risk_cue_time": avg([float(item.get("risk_cue_time", 0.0)) for item in items]),
            "avg_max_line_out_ratio": avg([float(item.get("max_line_out_ratio", 0.0)) for item in items]),
            "avg_max_fish_depth": avg([float(item.get("max_fish_depth", 0.0)) for item in items]),
            "avg_max_abs_fish_side": avg([float(item.get("max_abs_fish_side", 0.0)) for item in items]),
            "avg_max_abs_rod_aim": avg([float(item.get("max_abs_rod_aim", 0.0)) for item in items]),
            "avg_depth_match": avg([float(item.get("avg_depth_match", 0.0)) for item in items]),
            "avg_reel_release_ratio": avg([
                float(item.get("reel_release_time", 0.0)) / max(0.001, float(item.get("fight_duration", 0.0)))
                for item in items
            ]),
            "avg_danger_reel_time": avg([float(item.get("danger_reel_time", 0.0)) for item in items]),
            "avg_rod_lift_time": avg([float(item.get("rod_lift_time", 0.0)) for item in items]),
            "total_strike_attempts": sum(int(item.get("strike_attempts", 0) or 0) for item in items),
            "total_perfect_hits": sum(int(item.get("perfect_hits", 0) or 0) for item in items),
            "fail_counts": dict(fish_fail_counts),
        }

    for pattern, items in by_pattern.items():
        pattern_total = len(items)
        pattern_caught = sum(1 for item in items if str(item.get("result", "")) == "caught")
        summary["patterns"][pattern] = {
            "sessions": pattern_total,
            "catch_rate": pattern_caught / pattern_total if pattern_total else 0.0,
            "avg_fight_duration": avg([float(item.get("fight_duration", 0.0)) for item in items]),
            "avg_max_tension": avg([float(item.get("max_tension", 0.0)) for item in items]),
            "avg_tension_danger_time": avg([float(item.get("tension_danger_time", 0.0)) for item in items]),
            "avg_line_out_warning_time": avg([float(item.get("line_out_warning_time", 0.0)) for item in items]),
            "avg_strike_window_time": avg([float(item.get("strike_window_time", 0.0)) for item in items]),
            "avg_risk_cue_time": avg([float(item.get("risk_cue_time", 0.0)) for item in items]),
            "avg_max_line_out_ratio": avg([float(item.get("max_line_out_ratio", 0.0)) for item in items]),
            "avg_max_fish_depth": avg([float(item.get("max_fish_depth", 0.0)) for item in items]),
            "avg_max_abs_fish_side": avg([float(item.get("max_abs_fish_side", 0.0)) for item in items]),
            "avg_max_abs_rod_aim": avg([float(item.get("max_abs_rod_aim", 0.0)) for item in items]),
            "avg_depth_match": avg([float(item.get("avg_depth_match", 0.0)) for item in items]),
            "avg_reel_release_ratio": avg([
                float(item.get("reel_release_time", 0.0)) / max(0.001, float(item.get("fight_duration", 0.0)))
                for item in items
            ]),
            "avg_danger_reel_time": avg([float(item.get("danger_reel_time", 0.0)) for item in items]),
            "avg_rod_lift_time": avg([float(item.get("rod_lift_time", 0.0)) for item in items]),
            "total_strike_attempts": sum(int(item.get("strike_attempts", 0) or 0) for item in items),
            "total_perfect_hits": sum(int(item.get("perfect_hits", 0) or 0) for item in items),
        }

    if total == 0:
        if source_filter == "real_input":
            summary["recommendations"].append("No real-input telemetry yet. Run manual playtests; smoke sessions are excluded from balance targets.")
        else:
            summary["recommendations"].append("No telemetry yet. Run a manual playtest or --vertical-slice-smoke first.")
    elif summary["catch_rate"] > 0.82:
        summary["recommendations"].append("Catch rate is high; increase fish burst pressure or reduce hook window for target fish.")
    elif summary["catch_rate"] < 0.35:
        summary["recommendations"].append("Catch rate is low; lower burst pressure, raise line strength, or make failure cues clearer.")
    if summary["avg_slack_time"] > 2.0:
        summary["recommendations"].append("Slack time is high; improve reel/line feedback or lower slack escape speed.")
    if summary["avg_max_tension"] > 105.0:
        summary["recommendations"].append("Max tension is high; tune drag default down or soften burst tension spikes.")
    summary["target_check"] = check_targets(summary, DEFAULT_TARGETS)
    summary["target_progress"] = {
        "required_sessions": int(DEFAULT_TARGETS["min_sessions"]),
        "current_sessions": total,
        "remaining_sessions": max(0, int(DEFAULT_TARGETS["min_sessions"]) - total),
        "sample_ready": total >= int(DEFAULT_TARGETS["min_sessions"]),
    }
    summary["risk_flags"] = build_risk_flags(summary)
    summary["tuning_notes"] = build_tuning_notes(summary)
    summary["next_playtest_focus"] = build_next_playtest_focus(summary)
    summary["failure_diagnostics"] = build_failure_diagnostics(sessions)
    return summary


def in_range(value: float, lower: float, upper: float) -> bool:
    return lower <= value <= upper


def check_targets(summary: dict, targets: dict) -> dict:
    checks = []

    def add_check(name: str, value: float, passed: bool, target: str) -> None:
        checks.append({"name": name, "value": value, "target": target, "passed": passed})

    add_check(
        "sessions",
        float(summary["sessions"]),
        int(summary["sessions"]) >= int(targets["min_sessions"]),
        f">= {targets['min_sessions']}",
    )
    add_check(
        "catch_rate",
        float(summary["catch_rate"]),
        in_range(float(summary["catch_rate"]), float(targets["catch_rate_min"]), float(targets["catch_rate_max"])),
        f"{pct(float(targets['catch_rate_min']))}..{pct(float(targets['catch_rate_max']))}",
    )
    add_check(
        "avg_fight_duration",
        float(summary["avg_fight_duration"]),
        in_range(float(summary["avg_fight_duration"]), float(targets["avg_fight_duration_min"]), float(targets["avg_fight_duration_max"])),
        f"{targets['avg_fight_duration_min']}..{targets['avg_fight_duration_max']}s",
    )
    add_check(
        "avg_max_tension",
        float(summary["avg_max_tension"]),
        in_range(float(summary["avg_max_tension"]), float(targets["avg_max_tension_min"]), float(targets["avg_max_tension_max"])),
        f"{targets['avg_max_tension_min']}..{targets['avg_max_tension_max']}",
    )
    add_check(
        "avg_slack_time",
        float(summary["avg_slack_time"]),
        float(summary["avg_slack_time"]) <= float(targets["avg_slack_time_max"]),
        f"<= {targets['avg_slack_time_max']}s",
    )
    return {
        "passed": all(item["passed"] for item in checks),
        "targets": targets,
        "checks": checks,
    }


def write_reports(summary: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(summary, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    lines = [
        "# Playtest Telemetry Summary",
        "",
        f"- Sessions: {summary['sessions']}",
        f"- Raw sessions: {summary.get('raw_sessions', summary['sessions'])}",
        f"- Source filter: {summary.get('source_filter', 'real_input')}",
        f"- Excluded assisted sessions: {summary.get('excluded_assisted_sessions', 0)}",
        f"- Catch rate: {pct(float(summary['catch_rate']))}",
        f"- Avg fight duration: {float(summary['avg_fight_duration']):.2f}s",
        f"- Median fight duration: {float(summary.get('median_fight_duration', 0.0)):.2f}s",
        f"- Avg max tension: {float(summary['avg_max_tension']):.1f}",
        f"- Max observed tension: {float(summary.get('max_observed_tension', 0.0)):.1f}",
        f"- Avg slack time: {float(summary['avg_slack_time']):.2f}s",
        f"- Max slack time: {float(summary.get('max_slack_time', 0.0)):.2f}s",
        f"- Avg danger time: {float(summary.get('avg_tension_danger_time', 0.0)):.2f}s",
        f"- Avg line-out warning time: {float(summary.get('avg_line_out_warning_time', 0.0)):.2f}s",
        f"- Avg strike-window time: {float(summary.get('avg_strike_window_time', 0.0)):.2f}s",
        f"- Avg risk-cue time: {float(summary.get('avg_risk_cue_time', 0.0)):.2f}s",
        f"- Avg max line-out: {pct(float(summary.get('avg_max_line_out_ratio', 0.0)))}",
        f"- Avg max fish depth: {float(summary.get('avg_max_fish_depth', 0.0)):.2f}m",
        f"- Avg max fish side: {float(summary.get('avg_max_abs_fish_side', 0.0)):.2f}",
        f"- Avg max rod aim: {float(summary.get('avg_max_abs_rod_aim', 0.0)):.2f}",
        f"- Avg rod pitch range: {float(summary.get('avg_min_rod_pitch', 0.0)):.2f}..{float(summary.get('avg_max_rod_pitch', 0.0)):.2f}",
        f"- Avg depth match: {float(summary.get('avg_depth_match', 0.0)):.2f}",
        f"- Avg reel/release: {float(summary.get('avg_reel_time', 0.0)):.2f}s / {float(summary.get('avg_reel_release_time', 0.0)):.2f}s",
        f"- Avg danger reel time: {float(summary.get('avg_danger_reel_time', 0.0)):.2f}s",
        f"- Avg rod lift time: {float(summary.get('avg_rod_lift_time', 0.0)):.2f}s",
        f"- Avg release ratio: {float(summary.get('avg_reel_release_ratio', 0.0)):.2f}",
        f"- Reel starts/releases: {int(summary.get('total_reel_starts', 0))}/{int(summary.get('total_reel_releases', 0))}",
        f"- Drag adjustments: {int(summary.get('total_drag_adjustments', 0))}",
        f"- Strike attempts: {int(summary.get('total_strike_attempts', 0))}",
        f"- Perfect hit rate: {pct(float(summary.get('perfect_hit_rate', 0.0)))}",
        f"- Sample progress: {int(summary.get('target_progress', {}).get('current_sessions', summary['sessions']))}/{int(summary.get('target_progress', {}).get('required_sessions', DEFAULT_TARGETS['min_sessions']))}",
        "",
        "## Fail Reasons",
    ]
    if summary["fail_counts"]:
        for reason, count in summary["fail_counts"].items():
            lines.append(f"- {reason}: {count}")
    else:
        lines.append("- none")
    lines.extend(["", "## Sources"])
    for source, count in sorted(summary.get("source_counts", {}).items()):
        lines.append(f"- {source}: {count}")
    lines.extend(["", "## Feedback Actions"])
    if summary.get("feedback_action_counts"):
        for action, count in sorted(summary["feedback_action_counts"].items()):
            lines.append(f"- {action}: {count}")
    else:
        lines.append("- none")
    lines.extend(["", "## Feedback Controls"])
    if summary.get("feedback_control_counts"):
        for controls, count in sorted(summary["feedback_control_counts"].items()):
            lines.append(f"- {controls}: {count}")
    else:
        lines.append("- none")
    lines.extend(["", "## Hookset Quality"])
    if summary.get("hookset_quality_counts"):
        for quality, count in sorted(summary["hookset_quality_counts"].items()):
            lines.append(f"- {quality}: {count}")
    else:
        lines.append("- none")
    lines.extend(["", "## Asset Visual State"])
    if summary.get("asset_visual_state_counts"):
        for state, count in sorted(summary["asset_visual_state_counts"].items()):
            lines.append(f"- {state}: {count}")
    else:
        lines.append("- none")
    if summary.get("asset_placeholder_key_counts"):
        lines.append("")
        lines.append("Placeholder keys:")
        for key, count in sorted(summary["asset_placeholder_key_counts"].items()):
            lines.append(f"- {key}: {count}")
    lines.extend(["", "## Fish Breakdown"])
    if summary.get("fish"):
        for fish_id, item in summary["fish"].items():
            lines.append(
                f"- {fish_id}: {item['sessions']} sessions, catch {pct(float(item['catch_rate']))}, "
                f"fight {float(item['avg_fight_duration']):.1f}s, max tension {float(item['max_observed_tension']):.1f}, "
                f"line-out {pct(float(item.get('avg_max_line_out_ratio', 0.0)))}, "
                f"rod {float(item.get('avg_max_abs_rod_aim', 0.0)):.2f}, depth-match {float(item.get('avg_depth_match', 0.0)):.2f}, "
                f"release-ratio {float(item.get('avg_reel_release_ratio', 0.0)):.2f}"
            )
    else:
        lines.append("- none")
    lines.extend(["", "## Pattern Breakdown"])
    if summary.get("patterns"):
        for pattern, item in summary["patterns"].items():
            lines.append(
                f"- {pattern}: {item['sessions']} sessions, catch {pct(float(item['catch_rate']))}, "
                f"fight {float(item['avg_fight_duration']):.1f}s, max tension {float(item['avg_max_tension']):.1f}, "
                f"depth {float(item.get('avg_max_fish_depth', 0.0)):.1f}m, side {float(item.get('avg_max_abs_fish_side', 0.0)):.2f}, "
                f"line-out {pct(float(item.get('avg_max_line_out_ratio', 0.0)))}, "
                f"rod {float(item.get('avg_max_abs_rod_aim', 0.0)):.2f}, depth-match {float(item.get('avg_depth_match', 0.0)):.2f}, "
                f"release-ratio {float(item.get('avg_reel_release_ratio', 0.0)):.2f}"
            )
    else:
        lines.append("- none")
    lines.extend(["", "## Recent Sessions"])
    if summary.get("recent_sessions"):
        for item in summary["recent_sessions"]:
            result = item["result"] if not item["fail_reason"] else f"{item['result']}:{item['fail_reason']}"
            lines.append(
                f"- {item['fish_id']} ({item.get('fish_pattern', 'unknown')}) · {result} · {float(item['fight_duration']):.1f}s · "
                f"tension {float(item['min_tension']):.0f}-{float(item['max_tension']):.0f} · slack {float(item['slack_time']):.1f}s · "
                f"danger {float(item.get('tension_danger_time', 0.0)):.1f}s · risk-cue {float(item.get('risk_cue_time', 0.0)):.1f}s · "
                f"line-cue {float(item.get('line_out_warning_time', 0.0)):.1f}s · strike-cue {float(item.get('strike_window_time', 0.0)):.1f}s · "
                f"depth {float(item.get('max_fish_depth', 0.0)):.1f}m · "
                f"side {float(item.get('max_abs_fish_side', 0.0)):.2f} · rod {float(item.get('max_abs_rod_aim', 0.0)):.2f} · "
                f"depth-match {float(item.get('avg_depth_match', 0.0)):.2f} · hook {item.get('hookset_quality', '-') or '-'} · "
                f"reel {float(item.get('reel_time', 0.0)):.1f}/{float(item.get('reel_release_time', 0.0)):.1f}s · "
                f"danger-reel {float(item.get('danger_reel_time', 0.0)):.1f}s · lift {float(item.get('rod_lift_time', 0.0)):.1f}s · "
                f"strikes {int(item.get('perfect_hits', 0))}/{int(item.get('strike_attempts', 0))}"
            )
            if item.get("feedback"):
                lines.append(f"  - feedback: {item['feedback']}")
            if item.get("feedback_action_key"):
                lines.append(f"  - action: {item['feedback_action_key']} · controls: {item.get('feedback_controls', '')}")
            if item.get("practice_focus"):
                lines.append(f"  - practice: {item['practice_focus']}")
            if item.get("review_metric"):
                lines.append(f"  - review metric: {item['review_metric']}")
            if item.get("review_hint"):
                lines.append(f"  - review hint: {item['review_hint']}")
            if item.get("asset_visual_review_state"):
                lines.append(f"  - asset visual: {item['asset_visual_review_state']}")
    else:
        lines.append("- none")
    lines.extend(["", "## Risk Flags"])
    if summary.get("risk_flags"):
        for item in summary["risk_flags"]:
            lines.append(f"- {item['severity']} {item['name']}: {item['message']}")
    else:
        lines.append("- none")
    lines.extend(["", "## Tuning Notes"])
    if summary.get("tuning_notes"):
        for item in summary["tuning_notes"]:
            lines.append(f"- {item}")
    else:
        lines.append("- none")
    lines.extend(["", "## Next Playtest Focus"])
    if summary.get("next_playtest_focus"):
        for item in summary["next_playtest_focus"]:
            lines.append(f"- {item}")
    else:
        lines.append("- none")
    lines.extend(["", "## Failure Diagnostics"])
    if summary.get("failure_diagnostics"):
        lines.append("| fail reason | count | top action | controls | tension | slack | danger reel | risk cue | next tuning action |")
        lines.append("|---|---:|---|---|---:|---:|---:|---:|---|")
        for item in summary["failure_diagnostics"]:
            metrics = item.get("metrics", {})
            action = item.get("top_feedback_action", "") or "-"
            if item.get("top_feedback_action_count"):
                action = f"{action} ({item.get('top_feedback_action_count')})"
            controls = item.get("top_feedback_controls", "") or "-"
            lines.append(
                f"| {item.get('fail_reason', '')} | {int(item.get('count', 0))} | {action} | {controls} | "
                f"{float(metrics.get('avg_max_tension', 0.0)):.1f} | {float(metrics.get('avg_slack_time', 0.0)):.2f}s | "
                f"{float(metrics.get('avg_danger_reel_time', 0.0)):.2f}s | {float(metrics.get('avg_risk_cue_time', 0.0)):.2f}s | "
                f"{item.get('tuning_action', '')} |"
            )
    else:
        lines.append("- none")
    lines.extend(["", "## Recommendations"])
    for item in summary["recommendations"]:
        lines.append(f"- {item}")
    lines.extend(["", "## Target Check"])
    target_check = summary.get("target_check", {})
    if target_check:
        lines.append(f"- Overall: {'PASS' if target_check.get('passed') else 'NEEDS TUNING'}")
        for check in target_check.get("checks", []):
            status = "PASS" if check["passed"] else "TUNE"
            value = check["value"]
            if check["name"] == "catch_rate":
                value_text = pct(float(value))
            else:
                value_text = f"{float(value):.2f}"
            lines.append(f"- {status} {check['name']}: {value_text} target {check['target']}")
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Analyze Godot fishing playtest telemetry JSONL.")
    parser.add_argument("--input", required=True, help="Path to playtest_sessions.jsonl.")
    parser.add_argument("--output", default="reports/playtest_telemetry_summary.json")
    parser.add_argument(
        "--source",
        default="real_input",
        choices=["real_input", "smoke", "input_smoke", "balance_sim", "unknown", "all"],
        help="Which telemetry source to analyze.",
    )
    parser.add_argument("--assert-targets", action="store_true", help="Exit non-zero when balance targets are not met.")
    args = parser.parse_args()

    sessions = read_sessions(Path(args.input))
    summary = summarize(sessions, args.source)
    json_path, md_path = write_reports(summary, Path(args.output))
    print(f"telemetry_summary_json={json_path}")
    print(f"telemetry_summary_md={md_path}")
    if args.assert_targets and not bool(summary.get("target_check", {}).get("passed", False)):
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
