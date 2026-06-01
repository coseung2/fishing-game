#!/usr/bin/env python
"""Validate that goal, RunPod, and playtest handoff reports describe the same next steps."""

from __future__ import annotations

import argparse
import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
REPORTS = ROOT / "reports"
DEFAULT_OUTPUT = REPORTS / "goal_handoff_validation.json"


def load_json(path: Path) -> dict:
    if not path.exists():
        return {}
    try:
        parsed = json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError:
        return {}
    return parsed if isinstance(parsed, dict) else {}


def text_contains(value: object, needle: str) -> bool:
    if isinstance(value, str):
        return needle in value
    if isinstance(value, list):
        return any(text_contains(item, needle) for item in value)
    if isinstance(value, dict):
        return any(text_contains(item, needle) for item in value.values())
    return False


def text_find(value: object, needle: str) -> int:
    text = json.dumps(value, ensure_ascii=False) if not isinstance(value, str) else value
    return text.find(needle)


def has_review_followup_command(command: str) -> bool:
    return (
        "suggest_manual_review_command.py" in command
        or "record_suggested_review.py" in command
        or (
            "run_manual_playtest.py" in command
            and "--no-launch" in command
            and "--score" in command
            and "--review-note" in command
        )
    )


def has_safe_real_input_launch_command(command: str) -> bool:
    return (
        "run_manual_playtest.py" in command
        and "--require-review-before-launch" in command
        and "--assert-new" in command
    ) or ("playtest_cycle.py" in command and "--watch" in command)


def add_check(checks: list[dict], name: str, passed: bool, evidence: str, detail: str = "") -> None:
    checks.append(
        {
            "name": name,
            "passed": bool(passed),
            "evidence": evidence,
            "detail": detail,
        }
    )


def is_safe_manual_command(command: str, action: str) -> bool:
    if action in {"run_real_input_playtest", "all_real_input_sessions_reviewed"}:
        return has_safe_real_input_launch_command(command)
    if action == "review_unreviewed_real_input_session":
        return "run_manual_playtest.py" in command and "--no-launch" in command and "--score" in command and "--review-note" in command
    return False


def is_safe_review_queue_command(command: str, session_index: int) -> bool:
    return (
        "run_manual_playtest.py" in command
        and "--no-launch" in command
        and "--score" in command
        and "--check" in command
        and "--review-note" in command
        and f"--review-session-index {session_index}" in command
    )


def required_asset_keys(report: dict, key: str) -> set[str]:
    return {str(item.get("asset_key", "")) for item in report.get(key, []) if str(item.get("asset_key", ""))}


def practice_drill_key(item: dict) -> str:
    return str(item.get("id") or item.get("action") or "")


def base_verification_passed(summary: dict) -> bool:
    """Treat base verification as runnable smoke/tool health, not external completion gates."""
    if not summary:
        return False
    if bool(summary.get("passed", False)):
        return True
    ignored_goal_gate_steps = {
        "completion_audit",
        "manual_playtest_preflight",
        "goal_handoff_validation",
    }
    steps = summary.get("steps", [])
    if not isinstance(steps, list) or not steps:
        return False
    required_steps = [item for item in steps if isinstance(item, dict) and bool(item.get("required", False))]
    if not required_steps:
        return False
    return all(
        bool(item.get("passed", False)) or str(item.get("name", "")) in ignored_goal_gate_steps
        for item in required_steps
    )


def build_validation(reports_dir: Path) -> dict:
    completion = load_json(reports_dir / "completion_audit.json")
    dashboard = load_json(reports_dir / "goal_dashboard.json")
    operator = load_json(reports_dir / "runpod_operator_checklist.json")
    next_action = load_json(reports_dir / "next_goal_action.json")
    manual_run = load_json(reports_dir / "manual_playtest_run.json")
    manual_preflight = load_json(reports_dir / "manual_playtest_preflight.json")
    next_manual_packet = load_json(reports_dir / "next_manual_playtest_packet.json")
    review_suggestion = load_json(reports_dir / "manual_review_command_suggestion.json")
    telemetry = load_json(reports_dir / "playtest_telemetry_summary.json")
    manual_reviews = load_json(reports_dir / "manual_playtest_review_summary.json")
    manual_practice = load_json(reports_dir / "manual_practice_plan.json")
    goal_state = load_json(reports_dir / "goal_state_card.json")
    receiver = load_json(reports_dir / "runpod_asset_receiver.json")
    approval_packet = load_json(reports_dir / "runpod_start_approval_packet.json")
    verification_summary = load_json(reports_dir / "verification_summary.json")

    checks: list[dict] = []
    goal_complete = bool(completion.get("complete", False))
    sequence = list(completion.get("next_completion_sequence", []))
    sequence_steps = [str(item.get("step", "")) for item in sequence]
    environment_ready = any(
        item.get("mode") == "RunPod environment" and item.get("status") == "READY"
        for item in dashboard.get("execution_brief", [])
        if isinstance(item, dict)
    )
    receiver_required = receiver.get("pipeline", {}).get("import_summary", {}).get("required_assets", [])
    receiver_required_ready = bool(receiver_required) and all(
        isinstance(item, dict)
        and str(item.get("status", "")) == "ready"
        and str(item.get("quality_status", "")) == "pass"
        for item in receiver_required
    )
    assets_ready = (
        bool(receiver.get("passed", False) or receiver.get("pipeline", {}).get("passed", False))
        and receiver_required_ready
        and not completion.get("placeholder_assets")
        and not completion.get("missing_assets")
        and not completion.get("runpod_frame_blockers")
    )
    manual_review_ready = bool(manual_reviews.get("review_gate", {}).get("ready", False))
    telemetry_ready = source_filter = str(telemetry.get("source_filter", ""))
    telemetry_ready = (
        source_filter == "real_input"
        and int(telemetry.get("sessions", 0) or telemetry.get("real_input_sessions", 0) or 0) >= 5
        and bool(telemetry.get("target_check", {}).get("passed", False))
    )
    expected_prefix = (
        ["Run strict completion gate"]
        if goal_complete
        else (
        [
            "Record linked qualitative reviews",
            "Run strict completion gate",
        ]
        if assets_ready and telemetry_ready and not manual_review_ready
        else (
        [
            "Collect and tune real-input playtests",
            "Run strict completion gate",
        ]
        if assets_ready and manual_review_ready
        else (
        [
            "Collect and tune real-input playtests",
            "Record linked qualitative reviews",
            "Run strict completion gate",
        ]
        if assets_ready
        else (
        [
            "Run required v03 workflows on RunPod",
            "Replace required RunPod assets",
            "Collect and tune real-input playtests",
        ]
        if environment_ready
        else [
            "Start and repair RunPod environment",
            "Run required v03 workflows on RunPod",
            "Replace required RunPod assets",
        ]
        )
        )
        )
        )
    )
    add_check(
        checks,
        "completion_sequence_starts_with_environment_generate_receive",
        sequence_steps[:3] == expected_prefix,
        "reports/completion_audit.json next_completion_sequence",
        " -> ".join(sequence_steps[:4]),
    )
    add_check(
        checks,
        "completion_billable_step_has_approval",
        bool(sequence)
        and (
            (
                goal_complete
                and sequence_steps[:1] == ["Run strict completion gate"]
            )
            or
            (
                (environment_ready or assets_ready)
                and sequence_steps[:1] == ["Run required v03 workflows on RunPod"]
            )
            or (
                assets_ready
                and sequence_steps[:1] in [
                    ["Collect and tune real-input playtests"],
                    ["Record linked qualitative reviews"],
                ]
            )
            or (
                "--confirm-cost" in str(sequence[0].get("command", ""))
                and "approval" in sequence[0]
                and "billable RunPod" in str(sequence[0].get("approval", ""))
            )
        ),
        "reports/completion_audit.json next_completion_sequence[0]",
        "goal complete" if goal_complete else ("assets ready; non-billable polish remains" if assets_ready else ("environment already ready" if environment_ready else (str(sequence[0].get("approval", "")) if sequence else "missing sequence"))),
    )

    brief = list(dashboard.get("execution_brief", []))
    brief_modes = [str(item.get("mode", "")) for item in brief]
    expected_modes = [
        "RunPod environment",
        "RunPod asset generation",
        "RunPod asset receive",
        "Real-input playtest",
        "Qualitative polish review",
        "Completion gate",
    ]
    add_check(
        checks,
        "dashboard_execution_brief_splits_generation_and_receive",
        brief_modes == expected_modes,
        "reports/goal_dashboard.json execution_brief",
        " -> ".join(brief_modes),
    )
    generation = brief[1] if len(brief) > 1 else {}
    receive = brief[2] if len(brief) > 2 else {}
    add_check(
        checks,
        "dashboard_generation_points_to_operator_checklist",
        (
            assets_ready
            and str(generation.get("status", "")) == "DONE"
            and "No action needed" in str(generation.get("primary_command", ""))
        )
        or (
            not assets_ready
            and "runpod_operator_checklist.md" in str(generation.get("primary_command", ""))
            and "Copy/Paste Run Sequence" in str(generation.get("primary_command", ""))
        ),
        "reports/goal_dashboard.json execution_brief[1]",
        str(generation.get("primary_command", "")),
    )
    add_check(
        checks,
        "dashboard_receive_points_to_receiver",
        (
            assets_ready
            and str(receive.get("status", "")) == "DONE"
            and "No action needed" in str(receive.get("primary_command", ""))
        )
        or (
            not assets_ready
            and "receive_runpod_assets.py" in str(receive.get("primary_command", ""))
        ),
        "reports/goal_dashboard.json execution_brief[2]",
        str(receive.get("primary_command", "")),
    )
    card_record = str(dashboard.get("playtest_card", {}).get("record", ""))
    add_check(
        checks,
        "dashboard_playtest_card_uses_safe_real_input_command",
        has_safe_real_input_launch_command(card_record)
        or ("run_manual_playtest.py" in card_record and "--no-launch --score" in card_record),
        "reports/goal_dashboard.json playtest_card.record",
        card_record,
    )
    manual_record = str(manual_run.get("playtest_card", {}).get("record", ""))
    add_check(
        checks,
        "manual_playtest_card_uses_safe_real_input_command",
        has_safe_real_input_launch_command(manual_record)
        or ("run_manual_playtest.py" in manual_record and "--no-launch --score" in manual_record),
        "reports/manual_playtest_run.json playtest_card.record",
        manual_record,
    )
    manual_after_play = str(manual_run.get("playtest_card", {}).get("after_play_record", ""))
    next_after_play = str(next_manual_packet.get("after_play_command", ""))
    packet_points = list(next_manual_packet.get("observation_points", []))
    packet_scores = dict(next_manual_packet.get("suggested_scores", {}))
    packet_checks = dict(next_manual_packet.get("suggested_checks", {}))
    review_required = str(manual_preflight.get("status", "")) == "REVIEW_REQUIRED" or str(next_manual_packet.get("required_action", "")).startswith("Record ")
    add_check(
        checks,
        "manual_playtest_card_separates_launch_and_after_play_review",
        goal_complete
        or (
            review_required
            and has_review_followup_command(manual_record)
            and has_review_followup_command(manual_after_play)
        )
        or (
            has_safe_real_input_launch_command(manual_record)
            and has_review_followup_command(manual_after_play)
            and manual_after_play != manual_record
        ),
        "reports/manual_playtest_run.json playtest_card",
        f"record={manual_record} after_play={manual_after_play}",
    )
    add_check(
        checks,
        "next_manual_packet_has_after_session_review_flow",
        goal_complete
        or (
            review_required
            and has_review_followup_command(next_after_play)
            and set(packet_scores) >= {"input", "readability", "fight", "reward", "aquarium", "visual"}
            and set(packet_checks) >= {"cast", "hud", "tackle", "cue", "pattern", "result", "aquarium", "reward"}
        )
        or (
            has_review_followup_command(next_after_play)
            and bool(packet_points)
            and any(
                "After the run" in str(point)
                or "After the session" in str(point)
                or "Replay the session" in str(point)
                or "feedback text" in str(point)
                for point in packet_points
            )
            and set(packet_scores) >= {"input", "readability", "fight", "reward", "aquarium", "visual"}
            and set(packet_checks) >= {"cast", "hud", "tackle", "cue", "pattern", "result", "aquarium", "reward"}
        ),
        "reports/next_manual_playtest_packet.json",
        f"after_play={next_after_play} points={len(packet_points)} scores={sorted(packet_scores)} checks={sorted(packet_checks)}",
    )
    dashboard_review_flow = dict(dashboard.get("playtest", {}).get("after_session_review_flow", {}))
    dashboard_flow_scores = dict(dashboard_review_flow.get("suggested_scores", {}))
    dashboard_flow_checks = dict(dashboard_review_flow.get("suggested_checks", {}))
    dashboard_flow_points = list(dashboard_review_flow.get("observation_points", []))
    add_check(
        checks,
        "dashboard_has_after_session_review_flow",
        goal_complete
        or (
            has_review_followup_command(str(dashboard_review_flow.get("after_play_command", "")))
            and str(dashboard_review_flow.get("required_action", "")) == str(next_manual_packet.get("required_action", ""))
            and dashboard_flow_scores == packet_scores
            and dashboard_flow_checks == packet_checks
            and dashboard_flow_points == packet_points
            and set(dashboard_flow_scores) >= {"input", "readability", "fight", "reward", "aquarium", "visual"}
            and set(dashboard_flow_checks) >= {"cast", "hud", "tackle", "cue", "pattern", "result", "aquarium", "reward"}
        ),
        "reports/goal_dashboard.json playtest.after_session_review_flow + reports/next_manual_playtest_packet.json",
        f"scores={sorted(dashboard_flow_scores)} checks={sorted(dashboard_flow_checks)} points={len(dashboard_flow_points)}",
    )
    dashboard_playtest = dashboard.get("playtest", {})
    placeholder_assets = list(dashboard.get("asset_progress", {}).get("placeholder_assets", []))
    receiver_waiting = bool(dashboard.get("runpod", {}).get("receiver_waiting_for_source", False))
    expect_visuals_pending = bool(placeholder_assets or receiver_waiting)
    add_check(
        checks,
        "manual_preflight_visual_pending_matches_dashboard_assets",
        bool(manual_preflight.get("final_asset_visuals_pending", False)) == expect_visuals_pending
        and bool(dashboard_playtest.get("final_asset_visuals_pending", False)) == expect_visuals_pending
        and (
            not expect_visuals_pending
            or (
                "fallback/input feel" in str(manual_preflight.get("asset_visual_note", ""))
                and "fallback/input feel" in str(dashboard_playtest.get("asset_visual_note", ""))
            )
        ),
        "reports/manual_playtest_preflight.json + reports/goal_dashboard.json",
        f"expected={expect_visuals_pending} preflight={manual_preflight.get('final_asset_visuals_pending')} dashboard={dashboard_playtest.get('final_asset_visuals_pending')}",
    )
    required_action = str(review_suggestion.get("required_action", ""))
    suggestion_action = str(review_suggestion.get("action", ""))
    add_check(
        checks,
        "manual_review_suggestion_names_required_action",
        bool(required_action)
        and suggestion_action
        in {
            "run_real_input_playtest",
            "review_unreviewed_real_input_session",
            "all_real_input_sessions_reviewed",
        },
        "reports/manual_review_command_suggestion.json required_action",
        required_action,
    )
    suggested_command = str(review_suggestion.get("suggested_command", ""))
    add_check(
        checks,
        "manual_review_suggestion_uses_safe_suggested_command",
        is_safe_manual_command(suggested_command, suggestion_action),
        "reports/manual_review_command_suggestion.json suggested_command",
        suggested_command,
    )
    telemetry_sessions = int(telemetry.get("sessions", 0) or 0)
    suggestion_sessions = int(review_suggestion.get("real_input_sessions", 0) or 0)
    add_check(
        checks,
        "manual_review_suggestion_matches_telemetry_summary",
        suggestion_sessions == telemetry_sessions
        and str(review_suggestion.get("reviews", "")).endswith("reports\\manual_playtest_reviews.jsonl"),
        "reports/manual_review_command_suggestion.json + reports/playtest_telemetry_summary.json",
        f"suggestion_sessions={suggestion_sessions} telemetry_sessions={telemetry_sessions} reviews={review_suggestion.get('reviews', '')}",
    )
    add_check(
        checks,
        "manual_review_queue_is_fresh_for_current_telemetry",
        suggestion_sessions == telemetry_sessions,
        "reports/manual_review_command_suggestion.json real_input_sessions + reports/playtest_telemetry_summary.json sessions",
        f"suggestion_sessions={suggestion_sessions} telemetry_sessions={telemetry_sessions}",
    )
    unreviewed_indices = [
        int(item)
        for item in review_suggestion.get("unreviewed_session_indices", [])
        if str(item).isdigit()
    ]
    review_queue = [
        item
        for item in review_suggestion.get("review_queue", [])
        if isinstance(item, dict)
    ]
    queue_indices = [
        int(item.get("session_index", 0) or 0)
        for item in review_queue
    ]
    add_check(
        checks,
        "manual_review_queue_matches_unreviewed_sessions",
        queue_indices == unreviewed_indices[: len(queue_indices)]
        and len(review_queue) == min(len(unreviewed_indices), 6)
        and (
            not unreviewed_indices
            or (
                bool(review_queue)
                and all(
                    is_safe_review_queue_command(str(item.get("command", "")), int(item.get("session_index", 0) or 0))
                    for item in review_queue
                )
            )
        ),
        "reports/manual_review_command_suggestion.json review_queue",
        f"unreviewed={unreviewed_indices} queue={queue_indices}",
    )
    add_check(
        checks,
        "manual_review_summary_matches_dashboard",
        int(manual_reviews.get("reviews", 0) or 0)
        == int(dashboard.get("playtest", {}).get("manual_reviews", 0) or 0),
        "reports/manual_playtest_review_summary.json + reports/goal_dashboard.json",
        f"summary_reviews={manual_reviews.get('reviews', 0)} dashboard_reviews={dashboard.get('playtest', {}).get('manual_reviews', 0)}",
    )

    state_phases = {str(item.get("phase", "")): item for item in goal_state.get("phase_cards", [])}
    state_readiness = {str(item.get("name", "")): item for item in goal_state.get("readiness", [])}
    state_assets = {str(item.get("asset_key", "")) for item in goal_state.get("required_runpod_assets", []) if str(item.get("asset_key", ""))}
    add_check(
        checks,
        "goal_state_card_has_vertical_and_polish_phases",
        "1차 vertical slice" in state_phases
        and "2차 polish loop" in state_phases
        and int(state_phases.get("1차 vertical slice", {}).get("total", 0) or 0) >= 5
        and int(state_phases.get("2차 polish loop", {}).get("total", 0) or 0) >= 4,
        "reports/goal_state_card.json phase_cards",
        " -> ".join(state_phases.keys()),
    )
    add_check(
        checks,
        "goal_state_card_readiness_matches_current_gates",
        str(state_readiness.get("base verification", {}).get("state", "")) == ("PASS" if base_verification_passed(verification_summary) else "WAITING")
        and str(state_readiness.get("RunPod start approval packet", {}).get("state", "")) == ("PASS" if bool(load_json(reports_dir / "runpod_start_approval_packet.json").get("ready_for_user_approval", False)) else "WAITING")
        and str(state_readiness.get("RunPod receiver raw PNG source", {}).get("state", "")) == ("WAITING" if bool(dashboard.get("runpod", {}).get("receiver_waiting_for_source", False)) else "PASS"),
        "reports/goal_state_card.json readiness + dashboard/preflight reports",
        str(goal_state.get("readiness", [])),
    )
    state_handoff = dict(goal_state.get("immediate_handoff", {}))
    state_runpod_handoff = dict(state_handoff.get("runpod", {}))
    state_playtest_handoff = dict(state_handoff.get("playtest", {}))
    dashboard_watch_command = str(dashboard_playtest.get("watch_command", ""))
    dashboard_record_command = str(dashboard.get("playtest_card", {}).get("record", ""))
    expected_playtest_launch = dashboard_watch_command or dashboard_record_command
    dashboard_after_session_command = str(dashboard_review_flow.get("after_play_command", ""))
    dashboard_after_play_record = str(dashboard.get("playtest_card", {}).get("after_play_record", ""))
    expected_after_session = dashboard_after_play_record
    if not expected_after_session and str(state_playtest_handoff.get("after_session", "")):
        expected_after_session = dashboard_after_session_command
    add_check(
        checks,
        "goal_state_card_immediate_runpod_handoff_matches_approval",
        bool(state_runpod_handoff.get("approval_ready", False)) == bool(approval_packet.get("ready_for_user_approval", False))
        and str(state_runpod_handoff.get("billable_command", "")) == str(approval_packet.get("billable_command", ""))
        and bool(state_runpod_handoff.get("download_rules_match", False)) == bool(approval_packet.get("download_rules_match_required_assets", False))
        and bool(state_runpod_handoff.get("download_rules_are_raw_frames", False)) == bool(approval_packet.get("download_rules_have_frame_outputs", False))
        and state_runpod_handoff.get("download_rules", []) == approval_packet.get("required_download_rules", [])
        and state_runpod_handoff.get("download_checks", []) == approval_packet.get("download_acceptance_checks", [])
        and str(state_runpod_handoff.get("receiver_next", "")) == str(receiver.get("next_action", "")),
        "reports/goal_state_card.json immediate_handoff.runpod + runpod_start_approval_packet/runpod_asset_receiver",
        str(state_runpod_handoff),
    )
    add_check(
        checks,
        "goal_state_card_immediate_playtest_handoff_matches_dashboard",
        str(state_playtest_handoff.get("record", "")) == expected_playtest_launch
        and str(state_playtest_handoff.get("after_session", "")) == expected_after_session
        and str(state_playtest_handoff.get("review_action", "")) == str(dashboard_review_flow.get("required_action", ""))
        and state_playtest_handoff.get("score_seed", {}) == dashboard_flow_scores
        and state_playtest_handoff.get("check_seed", {}) == dashboard_flow_checks
        and str(state_playtest_handoff.get("asset_visual_note", "")) == str(dashboard_playtest.get("asset_visual_note", "")),
        "reports/goal_state_card.json immediate_handoff.playtest + reports/goal_dashboard.json",
        str(state_playtest_handoff),
    )

    next_actions = list(next_action.get("actions", []))
    next_titles = [str(item.get("title", "")) for item in next_actions]
    generation_index = next_titles.index("Generate required RunPod raw PNG assets") if "Generate required RunPod raw PNG assets" in next_titles else -1
    receive_index = next_titles.index("Receive downloaded RunPod raw outputs") if "Receive downloaded RunPod raw outputs" in next_titles else -1
    generation_action = next_actions[generation_index] if generation_index >= 0 else {}
    receive_action = next_actions[receive_index] if receive_index >= 0 else {}
    next_action_runpod_blockers = list(next_action.get("runpod_required_blockers", []) or [])
    add_check(
        checks,
        "next_action_splits_runpod_generation_and_receive",
        (
            bool(next_action.get("completion_complete", False))
            and "Run strict completion gate" in sequence_steps[:1]
        )
        or (
            not next_action_runpod_blockers
            and (
                "Collect scored real-input playtest sessions" in next_titles
                or "Tune fight balance against real-input telemetry" in next_titles
            )
            and generation_index == -1
            and receive_index == -1
        )
        or (
            bool(next_action_runpod_blockers)
            and generation_index >= 0
            and receive_index >= 0
            and generation_index < receive_index
            and "runpod_operator_checklist.md" in str(generation_action.get("command", ""))
            and "receive_runpod_assets.py" in str(receive_action.get("command", ""))
        ),
        "reports/next_goal_action.json actions",
        " -> ".join(next_titles),
    )
    practice_drills = list(manual_practice.get("drills", []))
    next_practice_drills = list(next_action.get("practice_drills", []))
    real_input_remaining = max(0, 5 - telemetry_sessions)
    practice_action = next(
        (item for item in next_actions if str(item.get("title", "")) == "Practice handfeel drill before next scored run"),
        {},
    )
    practice_drill_ids = {practice_drill_key(item) for item in practice_drills if practice_drill_key(item)}
    next_practice_ids = {practice_drill_key(item) for item in next_practice_drills if practice_drill_key(item)}
    expected_practice_handoff = bool(practice_drills and real_input_remaining > 0)
    add_check(
        checks,
        "next_action_includes_manual_practice_drills_when_real_input_remains",
        (
            not expected_practice_handoff
            or (
                bool(next_practice_drills)
                and next_practice_ids == practice_drill_ids
                and "Practice handfeel drill before next scored run" in next_titles
            )
        ),
        "reports/manual_practice_plan.json + reports/next_goal_action.json",
        f"expected={expected_practice_handoff} practice={sorted(practice_drill_ids)} next={sorted(next_practice_ids)} titles={' -> '.join(next_titles)}",
    )
    add_check(
        checks,
        "next_action_keeps_manual_practice_out_of_completion_evidence",
        (
            not expected_practice_handoff
            or (
                next_action.get("practice_completion_evidence") is False
                and (
                    "not completion evidence" in str(next_action.get("practice_source_note", ""))
                    or "completion still requires real_input" in str(next_action.get("practice_source_note", ""))
                )
            )
        ),
        "reports/next_goal_action.json practice_completion_evidence",
        f"practice_completion_evidence={next_action.get('practice_completion_evidence')} note={next_action.get('practice_source_note', '')}",
    )
    add_check(
        checks,
        "next_action_practice_action_points_to_drills",
        (
            not expected_practice_handoff
            or (
                bool(practice_action)
                and (
                    text_contains(practice_action, "manual_practice_plan.md")
                    or text_contains(practice_action, "manual_practice_plan.json")
                    or text_contains(practice_action, "Practice")
                )
            )
        ),
        "reports/next_goal_action.json actions + reports/manual_practice_plan.json",
        str(practice_action) if practice_action else "missing practice action",
    )
    failure_drill_ids = {
        practice_drill_key(item)
        for item in practice_drills
        if str(item.get("source", "")) == "failure_diagnostics" and practice_drill_key(item)
    }
    add_check(
        checks,
        "next_action_references_failure_diagnostic_practice_drills",
        (
            not failure_drill_ids
            or (
                failure_drill_ids.issubset(next_practice_ids)
                and any(text_contains(practice_action, drill_id) for drill_id in failure_drill_ids)
            )
        ),
        "reports/manual_practice_plan.json failure drills + reports/next_goal_action.json",
        f"failure_drills={sorted(failure_drill_ids)} next={sorted(next_practice_ids)} action={practice_action}",
    )

    copy_sequence = list(operator.get("copy_paste_sequence", []))
    copy_labels = [str(item.get("label", "")) for item in copy_sequence]
    add_check(
        checks,
        "operator_copy_sequence_has_five_steps",
        len(copy_sequence) >= 5
        and copy_labels[0].startswith("1.")
        and copy_labels[3].startswith("4.")
        and copy_labels[4].startswith("5."),
        "reports/runpod_operator_checklist.json copy_paste_sequence",
        " | ".join(copy_labels),
    )
    add_check(
        checks,
        "operator_generation_step_lists_raw_png_targets",
        len(copy_sequence) >= 4
        and text_contains(copy_sequence[3], "frame*.png")
        and text_contains(copy_sequence[3], "Download raw PNG frames"),
        "reports/runpod_operator_checklist.json copy_paste_sequence[3]",
        str(copy_sequence[3].get("note", "")) if len(copy_sequence) >= 4 else "missing step",
    )
    add_check(
        checks,
        "operator_receive_step_uses_receiver",
        len(copy_sequence) >= 5 and text_contains(copy_sequence[4], "receive_runpod_assets.py"),
        "reports/runpod_operator_checklist.json copy_paste_sequence[4]",
        str(copy_sequence[4].get("commands", [])) if len(copy_sequence) >= 5 else "missing step",
    )
    receive_step = copy_sequence[4] if len(copy_sequence) >= 5 else {}
    preflight_index = text_find(receive_step, "manual_playtest_preflight.py --refresh")
    playtest_index = text_find(receive_step, "playtest_cycle.py --clean-instances --watch")
    if playtest_index < 0:
        playtest_index = text_find(receive_step, "run_manual_playtest.py --require-review-before-launch --assert-new")
    add_check(
        checks,
        "operator_receive_step_runs_preflight_before_manual_playtest",
        preflight_index >= 0 and playtest_index >= 0 and preflight_index < playtest_index,
        "reports/runpod_operator_checklist.json copy_paste_sequence[4]",
        str(receive_step.get("commands", [])) if isinstance(receive_step, dict) else str(receive_step),
    )

    completion_assets = required_asset_keys(completion, "runpod_required_assets")
    dashboard_assets = {str(item.get("asset_key", "")) for item in dashboard.get("required_assets", []) if str(item.get("asset_key", ""))}
    operator_assets = {str(item.get("asset_key", "")) for item in operator.get("jobs", []) if str(item.get("asset_key", ""))}
    next_assets = {str(item.get("asset_key", "")) for item in next_action.get("runpod_required_blockers", []) if str(item.get("asset_key", ""))}
    receiver_rule_assets = {str(item.get("asset_key", "")) for item in receiver.get("required_download_rules", []) if str(item.get("asset_key", ""))}
    add_check(
        checks,
        "required_assets_match_across_reports",
        bool(completion_assets)
        and completion_assets == dashboard_assets == operator_assets
        and (not next_assets or next_assets == completion_assets),
        "completion_audit + goal_dashboard + runpod_operator_checklist + next_goal_action",
        f"completion={sorted(completion_assets)} dashboard={sorted(dashboard_assets)} operator={sorted(operator_assets)} next={sorted(next_assets)}",
    )
    add_check(
        checks,
        "goal_state_card_assets_match_required_assets",
        bool(state_assets) and state_assets == completion_assets,
        "reports/goal_state_card.json + reports/completion_audit.json",
        f"state={sorted(state_assets)} completion={sorted(completion_assets)}",
    )
    add_check(
        checks,
        "receiver_download_rules_match_required_assets",
        bool(receiver_rule_assets)
        and receiver_rule_assets == completion_assets
        and all(
            item.get("keywords")
            and int(item.get("min_frames", 0) or 0) > 0
            and str(item.get("expected_output", "")).endswith("frame*.png")
            for item in receiver.get("required_download_rules", [])
        ),
        "reports/runpod_asset_receiver.json required_download_rules + reports/completion_audit.json",
        f"receiver={sorted(receiver_rule_assets)} completion={sorted(completion_assets)}",
    )
    approval_rule_assets = {
        str(item.get("asset_key", ""))
        for item in approval_packet.get("required_download_rules", [])
        if str(item.get("asset_key", ""))
    }
    approval_rules_by_asset = {
        str(item.get("asset_key", "")): item
        for item in approval_packet.get("required_download_rules", [])
        if str(item.get("asset_key", ""))
    }
    receiver_rules_by_asset = {
        str(item.get("asset_key", "")): item
        for item in receiver.get("required_download_rules", [])
        if str(item.get("asset_key", ""))
    }
    add_check(
        checks,
        "approval_packet_download_rules_match_receiver",
        bool(approval_rule_assets)
        and approval_rule_assets == receiver_rule_assets == completion_assets
        and bool(approval_packet.get("download_rules_match_required_assets", False))
        and bool(approval_packet.get("download_rules_have_frame_outputs", False))
        and all(
            approval_rules_by_asset[key].get("keywords") == receiver_rules_by_asset[key].get("keywords")
            and approval_rules_by_asset[key].get("min_frames") == receiver_rules_by_asset[key].get("min_frames")
            and approval_rules_by_asset[key].get("expected_output") == receiver_rules_by_asset[key].get("expected_output")
            and approval_rules_by_asset[key].get("workflow") == receiver_rules_by_asset[key].get("workflow")
            for key in approval_rule_assets
        ),
        "reports/runpod_start_approval_packet.json + reports/runpod_asset_receiver.json",
        f"approval={sorted(approval_rule_assets)} receiver={sorted(receiver_rule_assets)}",
    )
    add_check(
        checks,
        "approval_packet_is_nonexecuting_billable_handoff",
        bool(approval_packet.get("ready_for_user_approval", False))
        and not bool(approval_packet.get("did_start_runpod", True))
        and bool(approval_packet.get("billable_command_has_cost_flags", False))
        and "--apply-start" in str(approval_packet.get("billable_command", ""))
        and "--confirm-cost" in str(approval_packet.get("billable_command", ""))
        and "Explicit user approval" in str(approval_packet.get("approval_required", "")),
        "reports/runpod_start_approval_packet.json",
        str(approval_packet.get("billable_command", "")),
    )
    add_check(
        checks,
        "required_workflows_are_v03_runpod_safe",
        all(str(item.get("workflow", "")).endswith("_v03_runpod_safe.json") for item in operator.get("jobs", []))
        and all("_v03_runpod_safe_v03_runpod_safe" not in str(item.get("workflow", "")) for item in operator.get("jobs", []))
        and bool(operator.get("jobs", [])),
        "reports/runpod_operator_checklist.json jobs",
        ", ".join(str(item.get("workflow", "")) for item in operator.get("jobs", [])),
    )

    passed = all(item["passed"] for item in checks)
    return {
        "passed": passed,
        "checks": checks,
        "failed_checks": [item for item in checks if not item["passed"]],
    }


def write_reports(report: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    lines = [
        "# Goal Handoff Validation",
        "",
        f"- Overall: {'PASS' if report['passed'] else 'FAIL'}",
        "",
        "| Check | Result | Evidence | Detail |",
        "|---|---|---|---|",
    ]
    for item in report["checks"]:
        lines.append(
            f"| {item['name']} | {'PASS' if item['passed'] else 'FAIL'} | {item['evidence']} | {item.get('detail', '') or '-'} |"
        )
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Validate active-goal RunPod/playtest handoff report consistency.")
    parser.add_argument("--reports", default=str(REPORTS))
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT))
    args = parser.parse_args()

    report = build_validation(Path(args.reports))
    json_path, md_path = write_reports(report, Path(args.output))
    print(f"goal_handoff_validation_json={json_path}")
    print(f"goal_handoff_validation_md={md_path}")
    return 0 if report["passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
