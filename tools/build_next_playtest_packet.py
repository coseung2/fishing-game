#!/usr/bin/env python
"""Build a one-session playtest packet from the current goal reports."""

from __future__ import annotations

import argparse
import json
import sys
from datetime import datetime
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
REPORTS = ROOT / "reports"
DEFAULT_OUTPUT = REPORTS / "next_manual_playtest_packet.json"
SAFE_WATCH_COMMAND = 'python tools\\playtest_cycle.py --clean-instances --watch --review-note "<플레이 후 관찰>"'
SAFE_PLAY_COMMAND = SAFE_WATCH_COMMAND
DEFAULT_RECORD_REVIEW_COMMAND = "python tools\\record_suggested_review.py --note \"<실제 관찰 노트로 교체>\""


def load_json(path: Path) -> dict:
    if not path.exists():
        return {}
    try:
        parsed = json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError:
        return {}
    return parsed if isinstance(parsed, dict) else {}


def safe_command(command: str) -> bool:
    if "record_suggested_review.py" in command:
        return True
    if "watch_manual_playtest.py" in command:
        return "--launch" in command
    if "playtest_cycle.py" in command:
        return "--watch" in command
    if "run_manual_playtest.py" not in command:
        return False
    if "--no-launch" in command:
        return "--score" in command and "--review-note" in command
    return "--require-review-before-launch" in command and "--assert-new" in command


def with_auto_review_note(command: str) -> str:
    if "playtest_cycle.py" in command and "--watch" in command and "--review-note" not in command:
        return f'{command} --review-note "<플레이 후 관찰>"'
    return command


def first_action(actions: list[dict], title_part: str) -> dict:
    for action in actions:
        if title_part.lower() in str(action.get("title", "")).lower():
            return action
    return {}


def build_packet(reports_dir: Path = REPORTS) -> dict:
    dashboard = load_json(reports_dir / "goal_dashboard.json")
    preflight = load_json(reports_dir / "manual_playtest_preflight.json")
    suggestion = load_json(reports_dir / "manual_review_command_suggestion.json")
    manual_review_waiver = load_json(reports_dir / "manual_review_waiver.json")
    polish = load_json(reports_dir / "polish_priority_plan.json")
    next_action = load_json(reports_dir / "next_goal_action.json")
    completion = load_json(reports_dir / "completion_audit.json")
    receiver = load_json(reports_dir / "runpod_asset_receiver.json")
    telemetry = load_json(reports_dir / "playtest_telemetry_summary.json")
    reviews = load_json(reports_dir / "manual_playtest_review_summary.json")
    practice = load_json(reports_dir / "manual_practice_plan.json")

    preflight_status = str(preflight.get("status", "UNKNOWN"))
    review_waived = bool(manual_review_waiver.get("waived", False)) and bool(manual_review_waiver.get("requested_by_user", False))
    review_required = (preflight_status == "REVIEW_REQUIRED" or str(suggestion.get("action", "")) == "review_unreviewed_real_input_session") and not review_waived
    record_review_command = (
        str(suggestion.get("record_suggested_review_command", "")).strip()
        or str(suggestion.get("record_review_command", "")).strip()
        or DEFAULT_RECORD_REVIEW_COMMAND
    )
    raw_watch_command = with_auto_review_note(
        str(suggestion.get("next_watch_command", ""))
        or str(suggestion.get("cycle_commands", {}).get("watch_next", ""))
        or str(preflight.get("watch_command", ""))
        or SAFE_WATCH_COMMAND
    )
    raw_next_command = with_auto_review_note(
        record_review_command
        if review_required
        else raw_watch_command or str(preflight.get("next_command", "")) or str(suggestion.get("suggested_command", "")) or SAFE_PLAY_COMMAND
    )
    if not raw_next_command and not review_required:
        raw_next_command = with_auto_review_note(raw_watch_command or SAFE_WATCH_COMMAND)

    runpod_assets = completion.get("runpod_required_frame_status", [])
    if not isinstance(runpod_assets, list):
        runpod_assets = []
    if not runpod_assets:
        runpod_assets = completion.get("runpod_required_assets", [])
    if not isinstance(runpod_assets, list):
        runpod_assets = []

    actions = next_action.get("actions", [])
    if not isinstance(actions, list):
        actions = []
    runpod_generation = first_action(actions, "Generate required RunPod raw PNG assets")
    runpod_receive = first_action(actions, "Receive downloaded RunPod raw outputs")

    dashboard_card = dashboard.get("playtest_card", {})
    focus = list(dashboard_card.get("watch", []) or telemetry.get("next_playtest_focus", []) or polish.get("telemetry_focus", []))
    if not focus:
        focus = [
            "Play one real-input loop from cast to catch or a clear fail reason.",
            "Watch whether compact HUD/context cues explain tension, slack, buffered hookset, line-out rings, and reward decisions.",
        ]
    else:
        focus.append("Specifically re-check new polish: near-bite hookset buffer, separated hand-action chips, 줄풀림 rings/label, side arrow, 로드 압력 label, `A/D 맞춤=줄회복`, `우클릭/마우스↑=압력↓`, and larger Tab/V/G reward chips.")

    checklist = [
        {"key": "cast", "observe": "Cast starts cleanly with left hold/release or F, and phase changes are readable."},
        {"key": "hud", "observe": "Active fishing hides management UI and keeps water/bobber as the primary workspace."},
        {"key": "tackle", "observe": "Bait, float depth, line, hook, rod tier, drag, tension, line-out, and the pattern-control result text are glanceable."},
        {"key": "cue", "observe": "Bite, buffered hookset, danger, slack, line-out, landing, and failure cues say the next hand action in time, with separate action chips."},
        {"key": "pattern", "observe": "Dash/dive/erratic behavior changes the player's hand action, helped by action chips, side arrows, line-out rings, rod-pressure labels, `A/D 맞춤=줄회복`, and `우클릭/마우스↑=압력↓`."},
        {"key": "result", "observe": "Catch or failure reason is clear before the next attempt."},
        {"key": "aquarium", "observe": "Caught fish can move to bag/aquarium/exhibit without losing context; mark na if no catch."},
        {"key": "reward", "observe": "Exhibit income delta, sale value, appeal, bonus, and next goal are understandable; mark na if no catch."},
    ]

    contexts = [
        {
            "surface": "Primary activity",
            "shows": "Water, bobber, line, rod response, compact tackle HUD, context cue, result feedback.",
            "main_actions": "Cast, hookset, reel/release, rod lift/side response, landing confirm.",
            "kept_nearby": "Bait/float/line/hook/rod/drag/tension/line-out because they directly modify the current fishing action.",
            "deferred": "Aquarium management, long-term review, RunPod asset operations.",
        },
        {
            "surface": "Management",
            "shows": "Caught fish, exhibition slots, income, appeal, set bonus, exhibit/sell choice.",
            "main_actions": "Exhibit with V or sell with G after catch.",
            "kept_nearby": "Reward comparison because it affects the caught fish outcome.",
            "deferred": "Active fight controls and telemetry review.",
        },
        {
            "surface": "Review",
            "shows": "One-session telemetry, score/check command, focus points, pending blockers.",
            "main_actions": "Record linked qualitative review before launching another session.",
            "kept_nearby": "Score/check/note fields because they describe the just-played session.",
            "deferred": "Asset generation and gameplay controls.",
        },
    ]

    visual_pending = bool(preflight.get("final_asset_visuals_pending", dashboard.get("playtest", {}).get("final_asset_visuals_pending", False)))
    command_is_safe = safe_command(raw_next_command)
    packet = {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "status": "REVIEW_REQUIRED" if review_required else str(preflight.get("status", "READY_TO_LAUNCH")),
        "safe_to_launch": bool(preflight.get("ready_to_launch", False)) and not review_required and command_is_safe,
        "next_command": raw_next_command,
        "watch_command": raw_watch_command,
        "next_command_safe": command_is_safe,
        "after_play_command": record_review_command,
        "record_review_command": record_review_command,
        "required_action": str(suggestion.get("required_action", "")),
        "review_debt": int(suggestion.get("review_debt", 0) or 0),
        "review_waived": review_waived,
        "review_waiver_reason": str(manual_review_waiver.get("reason", "")),
        "remaining_real_input_sessions": int(suggestion.get("remaining_real_input_sessions", 5) or 0),
        "remaining_linked_reviews": int(suggestion.get("remaining_linked_reviews", 5) or 0),
        "next_review_gate_action": str(suggestion.get("next_gate_action", "")),
        "observation_points": list(suggestion.get("observation_points", []) or []),
        "suggested_scores": dict(suggestion.get("suggested_scores", {}) or {}),
        "suggested_checks": dict(suggestion.get("suggested_checks", {}) or {}),
        "review_rubric": dict(suggestion.get("review_rubric", {}) or {}),
        "real_input_sessions": int(dashboard.get("playtest", {}).get("real_input_sessions", telemetry.get("sessions", 0)) or 0),
        "manual_reviews": int(dashboard.get("playtest", {}).get("manual_reviews", reviews.get("reviews", 0)) or 0),
        "asset_visuals_pending": visual_pending,
        "asset_visual_note": str(preflight.get("asset_visual_note", dashboard.get("playtest", {}).get("asset_visual_note", ""))),
        "runpod_receiver_status": str(receiver.get("status", "unknown")),
        "runpod_billable_note": "Do not start the billable RunPod Pod without explicit user approval.",
        "runpod_generation_command": str(runpod_generation.get("command", "Open reports\\runpod_operator_checklist.md and follow the Copy/Paste Run Sequence.")),
        "runpod_receive_command": str(runpod_receive.get("command", "python tools\\receive_runpod_assets.py --source <downloaded_runpod_zip_or_folder> --apply --strict")),
        "required_runpod_assets": runpod_assets,
        "focus": focus,
        "practice_drills": list(practice.get("drills", [])),
        "handfeel_metrics": dict(practice.get("handfeel_metrics", {})),
        "checklist": checklist,
        "contexts": contexts,
        "source_reports": {
            "dashboard": str(reports_dir / "goal_dashboard.json"),
            "preflight": str(reports_dir / "manual_playtest_preflight.json"),
            "suggestion": str(reports_dir / "manual_review_command_suggestion.json"),
            "polish": str(reports_dir / "polish_priority_plan.json"),
            "next_action": str(reports_dir / "next_goal_action.json"),
            "completion": str(reports_dir / "completion_audit.json"),
            "practice": str(reports_dir / "manual_practice_plan.json"),
        },
    }
    return packet


def asset_line(asset: dict) -> str:
    key = str(asset.get("asset_key", asset.get("id", "-")))
    status = str(asset.get("status", asset.get("result", "missing")))
    matched = asset.get("matched")
    minimum = asset.get("min")
    if matched is None and "matched_frames" in asset:
        matched = asset.get("matched_frames")
    if minimum is None and "minimum_frames" in asset:
        minimum = asset.get("minimum_frames")
    if minimum is None and "min_frames" in asset:
        minimum = asset.get("min_frames")
    suffix = ""
    if matched is not None or minimum is not None:
        suffix = f" ({matched or 0}/{minimum or 0})"
    return f"- {key}: {status}{suffix}"


def write_reports(packet: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(packet, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")

    lines = [
        "# Next Manual Playtest Packet",
        "",
        f"- Generated: {packet['generated_at']}",
        f"- Status: {packet['status']}",
        f"- Safe to launch: {'YES' if packet['safe_to_launch'] else 'NO'}",
        f"- Next command: `{packet['next_command']}`",
        f"- Watch command: `{packet.get('watch_command', SAFE_WATCH_COMMAND)}`",
        f"- Command safety: {'PASS' if packet['next_command_safe'] else 'FAIL'}",
        f"- After play: `{packet['after_play_command']}`",
        f"- Required action: {packet['required_action']}",
        f"- Real-input sessions: {packet['real_input_sessions']}/5",
        f"- Manual reviews: {packet['manual_reviews']}/5",
        f"- Review debt: {packet.get('review_debt', 0)}",
        f"- Remaining real-input sessions: {packet.get('remaining_real_input_sessions', 5)}",
        f"- Remaining linked reviews: {packet.get('remaining_linked_reviews', 5)}",
        f"- Next review gate action: {packet.get('next_review_gate_action', '') or 'n/a'}",
        f"- Asset visuals pending: {'YES' if packet['asset_visuals_pending'] else 'NO'}",
        f"- Asset visual note: {packet['asset_visual_note']}",
        f"- RunPod receiver: {packet['runpod_receiver_status']}",
        f"- RunPod cost note: {packet['runpod_billable_note']}",
        "",
        "## Session Focus",
    ]
    for item in packet["focus"]:
        lines.append(f"- {item}")

    lines.extend(["", "## After-Session Review Flow"])
    if "record_suggested_review.py" in str(packet.get("record_review_command", "")):
        lines.append(f"- Record review: `{packet['record_review_command']}`")
        lines.append('- Optional one-command loop: replace `--review-note "<플레이 후 관찰>"` with an actual observation note before watching.')
        lines.append("- Refresh suggestion first only if the watcher did not detect the finished session.")
    elif packet.get("record_review_command"):
        lines.append(f"- Record review: `{packet['record_review_command']}`")
    else:
        lines.append(f"- Record review: run `{packet['after_play_command']}` after the session to get the linked review command.")
    lines.append(f"- Gate action: {packet.get('next_review_gate_action', '') or packet.get('required_action', '')}")
    observation_points = packet.get("observation_points", [])
    if observation_points:
        lines.append("- Observe:")
        for item in observation_points[:6]:
            lines.append(f"  - {item}")
    suggested_scores = packet.get("suggested_scores", {})
    if suggested_scores:
        score_text = ", ".join(f"{key}={value}" for key, value in suggested_scores.items())
        lines.append(f"- Suggested scores seed: `{score_text}`")
    suggested_checks = packet.get("suggested_checks", {})
    if suggested_checks:
        check_text = ", ".join(f"{key}={value}" for key, value in suggested_checks.items())
        lines.append(f"- Suggested checks seed: `{check_text}`")

    lines.extend(["", "## Practice Drills"])
    drills = packet.get("practice_drills", [])
    if drills:
        lines.extend(["", "| action | drill | observe | check | evidence |", "|---|---|---|---|---:|"])
        for item in drills:
            lines.append(
                f"| {item.get('action', '')} | {item.get('drill', '')} | {item.get('observe', '')} | {item.get('check', '')} | {item.get('evidence_count', 0)} |"
            )
    else:
        lines.append("- No practice drills found. Refresh reports with `python tools\\refresh_goal_reports.py`.")

    metrics = packet.get("handfeel_metrics", {})
    if metrics:
        lines.extend(
            [
                "",
                "## Handfeel Evidence",
                f"- avg danger reel time: {float(metrics.get('avg_danger_reel_time', 0.0)):.2f}s",
                f"- avg reel release ratio: {float(metrics.get('avg_reel_release_ratio', 0.0)):.2f}",
                f"- avg rod lift time: {float(metrics.get('avg_rod_lift_time', 0.0)):.2f}s",
                f"- drag adjustments: {int(metrics.get('total_drag_adjustments', 0) or 0)}",
            ]
        )

    lines.extend(["", "## Screen Responsibilities"])
    for context in packet["contexts"]:
        lines.extend(
            [
                f"### {context['surface']}",
                f"- Shows: {context['shows']}",
                f"- Main actions: {context['main_actions']}",
                f"- Kept nearby: {context['kept_nearby']}",
                f"- Deferred: {context['deferred']}",
            ]
        )

    lines.extend(["", "## Review Checklist", "", "| key | observe |", "|---|---|"])
    for item in packet["checklist"]:
        lines.append(f"| {item['key']} | {item['observe']} |")

    lines.extend(["", "## RunPod Asset Handoff"])
    if packet["required_runpod_assets"]:
        for item in packet["required_runpod_assets"]:
            lines.append(asset_line(item))
    else:
        lines.append("- No required RunPod asset rows found in completion audit.")
    lines.extend(
        [
            f"- Generate: `{packet['runpod_generation_command']}`",
            f"- Receive: `{packet['runpod_receive_command']}`",
        ]
    )

    lines.extend(["", "## Source Reports"])
    for label, path in packet["source_reports"].items():
        lines.append(f"- {label}: `{path}`")

    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Build the next one-session manual playtest packet.")
    parser.add_argument("--reports", default=str(REPORTS))
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT))
    args = parser.parse_args()

    packet = build_packet(Path(args.reports))
    json_path, md_path = write_reports(packet, Path(args.output))
    print(f"next_manual_playtest_packet_json={json_path}")
    print(f"next_manual_playtest_packet_md={md_path}")
    return 0 if packet["next_command_safe"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
