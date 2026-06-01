#!/usr/bin/env python
"""Build a compact state card for the active vertical-slice and polish goal."""

from __future__ import annotations

import argparse
import json
from datetime import datetime
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
REPORTS = ROOT / "reports"
DEFAULT_OUTPUT = REPORTS / "goal_state_card.json"


def load_json(path: Path) -> dict:
    if not path.exists():
        return {}
    try:
        parsed = json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError:
        return {}
    return parsed if isinstance(parsed, dict) else {}


def check_state(passed: bool) -> str:
    return "PASS" if passed else "WAITING"


def count_pass(items: list[dict]) -> int:
    return sum(1 for item in items if item.get("passed"))


def unique_nonempty(values: list[str]) -> list[str]:
    seen: set[str] = set()
    result: list[str] = []
    for value in values:
        stripped = str(value).strip()
        if not stripped or stripped in seen:
            continue
        seen.add(stripped)
        result.append(stripped)
    return result


def base_verification_passed(summary: dict) -> bool:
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


def compact_review_queue(items: list[dict], limit: int = 6) -> list[dict]:
    queue: list[dict] = []
    for item in items:
        if not isinstance(item, dict):
            continue
        session_index = int(item.get("session_index", 0) or 0)
        if session_index <= 0:
            continue
        queue.append(
            {
                "session_index": session_index,
                "fish_id": str(item.get("fish_id", "unknown")),
                "result": str(item.get("result", "unknown")),
                "fail_reason": str(item.get("fail_reason", "")),
                "fish_pattern": str(item.get("fish_pattern", "unknown")),
                "hookset_quality": str(item.get("hookset_quality", "")),
                "command": str(item.get("command", "")),
            }
        )
        if len(queue) >= limit:
            break
    return queue


def build_card(reports_dir: Path = REPORTS) -> dict:
    completion = load_json(reports_dir / "completion_audit.json")
    dashboard = load_json(reports_dir / "goal_dashboard.json")
    verification = load_json(reports_dir / "verification_summary.json")
    preflight = load_json(reports_dir / "manual_playtest_preflight.json")
    playtest_packet = load_json(reports_dir / "next_manual_playtest_packet.json")
    runpod_approval = load_json(reports_dir / "runpod_start_approval_packet.json")
    receiver = load_json(reports_dir / "runpod_asset_receiver.json")
    review_suggestion = load_json(reports_dir / "manual_review_command_suggestion.json")
    polish = load_json(reports_dir / "polish_priority_plan.json")
    dashboard_playtest = dict(dashboard.get("playtest", {}))
    dashboard_card = dict(dashboard.get("playtest_card", {}))
    dashboard_runpod = dict(dashboard.get("runpod", {}))
    manual_review_queue = compact_review_queue(list(review_suggestion.get("review_queue", [])))
    dashboard_real_input_sessions = int(dashboard.get("playtest", {}).get("real_input_sessions", 0) or 0)
    queue_real_input_sessions = int(review_suggestion.get("real_input_sessions", 0) or 0)
    queue_fresh = queue_real_input_sessions == dashboard_real_input_sessions

    matrix = completion.get("evidence_matrix", [])
    if not isinstance(matrix, list):
        matrix = []
    phase_rows = {
        "1차 vertical slice": [item for item in matrix if item.get("phase") == "1차 vertical slice"],
        "2차 polish loop": [item for item in matrix if item.get("phase") == "2차 polish loop"],
    }
    phase_cards = []
    for phase, rows in phase_rows.items():
        total = len(rows)
        passed = count_pass(rows)
        phase_cards.append(
            {
                "phase": phase,
                "passed": passed,
                "total": total,
                "complete": total > 0 and passed == total,
                "waiting": [
                    {
                        "requirement": str(item.get("requirement", "")),
                        "missing": str(item.get("missing", "")),
                        "evidence": str(item.get("evidence", "")),
                    }
                    for item in rows
                    if not item.get("passed")
                ],
            }
        )

    required_assets = completion.get("runpod_required_assets", [])
    if not isinstance(required_assets, list):
        required_assets = []
    readiness = [
        {
            "name": "base verification",
            "state": check_state(base_verification_passed(verification)),
            "evidence": "reports/verification_summary.md",
        },
        {
            "name": "RunPod start approval packet",
            "state": check_state(bool(runpod_approval.get("ready_for_user_approval", False))),
            "evidence": "reports/runpod_start_approval_packet.md",
        },
        {
            "name": "RunPod receiver raw PNG source",
            "state": check_state(str(receiver.get("status", "")) == "processed"),
            "evidence": "reports/runpod_asset_receiver.md",
        },
        {
            "name": "manual playtest packet",
            "state": check_state(bool(playtest_packet.get("next_command_safe", False)) and len(playtest_packet.get("checklist", [])) >= 8),
            "evidence": "reports/next_manual_playtest_packet.md",
        },
        {
            "name": "manual playtest preflight",
            "state": check_state(bool(preflight.get("ready_to_launch", False))),
            "evidence": "reports/manual_playtest_preflight.md",
        },
        {
            "name": "manual review suggestion",
            "state": check_state(bool(review_suggestion.get("suggested_command", ""))),
            "evidence": "reports/manual_review_command_suggestion.md",
        },
    ]

    next_actions = []
    for item in completion.get("next_completion_sequence", []):
        next_actions.append(
            {
                "step": str(item.get("step", "")),
                "command": str(item.get("command", "")),
                "approval": str(item.get("approval", "")),
                "done_when": str(item.get("done_when", "")),
            }
        )

    card = {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "complete": bool(completion.get("complete", False)),
        "verification_passed": base_verification_passed(verification),
        "summary": {
            "required_assets_ready": f"{dashboard.get('asset_progress', {}).get('ready', 0)}/{dashboard.get('asset_progress', {}).get('total', len(required_assets))}",
            "real_input_sessions": f"{dashboard_real_input_sessions}/5",
            "manual_reviews": f"{dashboard.get('playtest', {}).get('manual_reviews', 0)}/5",
            "review_debt": int(review_suggestion.get("review_debt", 0) or 0),
            "manual_review_queue_generated_at": str(review_suggestion.get("generated_at", "")),
            "manual_review_queue_real_input_sessions": queue_real_input_sessions,
            "manual_review_queue_fresh": queue_fresh,
            "remaining_real_input_sessions": int(review_suggestion.get("remaining_real_input_sessions", 0) or 0),
            "remaining_linked_reviews": int(review_suggestion.get("remaining_linked_reviews", 0) or 0),
            "next_review_gate_action": str(review_suggestion.get("next_gate_action", "")),
            "runpod_receiver": str(receiver.get("status", "unknown")),
            "runpod_approval_ready": bool(runpod_approval.get("ready_for_user_approval", False)),
            "manual_ready_to_launch": bool(preflight.get("ready_to_launch", False)),
        },
        "top_polish_priorities": list(polish.get("priorities", []))[:4],
        "manual_review_queue": manual_review_queue,
        "phase_cards": phase_cards,
        "readiness": readiness,
        "required_runpod_assets": required_assets,
        "next_actions": next_actions,
        "immediate_handoff": {
            "runpod": {
                "approval_ready": bool(runpod_approval.get("ready_for_user_approval", False)),
                "billable_command": str(runpod_approval.get("billable_command", "")),
                "download_rules_match": bool(runpod_approval.get("download_rules_match_required_assets", False)),
                "download_rules_are_raw_frames": bool(runpod_approval.get("download_rules_have_frame_outputs", False)),
                "download_rules": list(runpod_approval.get("required_download_rules", [])),
                "download_checks": list(runpod_approval.get("download_acceptance_checks", [])),
                "receiver_next": str(receiver.get("next_action", "")),
            },
            "playtest": {
                "record": str(dashboard_playtest.get("watch_command", "") or dashboard_card.get("record", "")),
                "after_session": str(
                    dashboard_playtest.get("after_session_review_flow", {}).get("after_play_command", "")
                    or dashboard_card.get("after_play_record", "")
                ),
                "review_action": str(dashboard_playtest.get("after_session_review_flow", {}).get("required_action", "")),
                "score_seed": dict(dashboard_playtest.get("after_session_review_flow", {}).get("suggested_scores", {})),
                "check_seed": dict(dashboard_playtest.get("after_session_review_flow", {}).get("suggested_checks", {})),
                "asset_visual_note": str(dashboard_playtest.get("asset_visual_note", "")),
            },
        },
        "ux_contexts": [
            {
                "context": "Primary activity",
                "responsibility": "Fishing water view, bobber, line, rod response, compact HUD, and context cue.",
                "kept_nearby": "Immediate tackle and fight controls.",
            },
            {
                "context": "Management",
                "responsibility": "Bag, aquarium exhibition, income, appeal, and reward comparison after catch.",
                "kept_nearby": "Exhibit/sell decision for the caught fish.",
            },
            {
                "context": "Review",
                "responsibility": "One-session telemetry, score/check/note command, blocker evidence, and next action.",
                "kept_nearby": "The review for the session just played.",
            },
        ],
    }
    return card


def write_reports(card: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(card, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    lines = [
        "# Goal State Card",
        "",
        f"- Generated: {card['generated_at']}",
        f"- Complete: {'YES' if card['complete'] else 'NO'}",
        f"- Verification: {'PASS' if card['verification_passed'] else 'REVIEW'}",
        f"- Required assets: {card['summary']['required_assets_ready']}",
        f"- Real-input sessions: {card['summary']['real_input_sessions']}",
        f"- Manual reviews: {card['summary']['manual_reviews']}",
        f"- Review debt: {card['summary'].get('review_debt', 0)}",
        f"- Manual review queue generated: {card['summary'].get('manual_review_queue_generated_at', '') or 'unknown'}",
        f"- Manual review queue sessions: {card['summary'].get('manual_review_queue_real_input_sessions', 0)}",
        f"- Manual review queue freshness: {'FRESH' if card['summary'].get('manual_review_queue_fresh') else 'STALE'}",
        f"- Remaining real-input sessions: {card['summary'].get('remaining_real_input_sessions', 0)}",
        f"- Remaining linked reviews: {card['summary'].get('remaining_linked_reviews', 0)}",
        f"- Next review gate action: {card['summary'].get('next_review_gate_action', '')}",
        f"- RunPod receiver: {card['summary']['runpod_receiver']}",
        f"- RunPod approval packet ready: {'YES' if card['summary']['runpod_approval_ready'] else 'NO'}",
        f"- Manual ready to launch: {'YES' if card['summary']['manual_ready_to_launch'] else 'NO'}",
        "",
        "## Phase Status",
        "",
        "| phase | progress | state | waiting evidence |",
        "|---|---:|---|---|",
    ]
    for item in card["phase_cards"]:
        waiting = "; ".join(unique_nonempty([wait["missing"] for wait in item["waiting"] if wait.get("missing")])) or "-"
        lines.append(
            f"| {item['phase']} | {item['passed']}/{item['total']} | {'PASS' if item['complete'] else 'WAITING'} | {waiting} |"
        )

    lines.extend(["", "## Readiness", "", "| item | state | evidence |", "|---|---|---|"])
    for item in card["readiness"]:
        lines.append(f"| {item['name']} | {item['state']} | `{item['evidence']}` |")

    handoff = card.get("immediate_handoff", {})
    if handoff:
        runpod = handoff.get("runpod", {})
        playtest = handoff.get("playtest", {})
        lines.extend(["", "## Immediate Handoff", ""])
        if runpod:
            lines.append("- RunPod:")
            lines.append(f"  - approval ready: {'YES' if runpod.get('approval_ready') else 'NO'}")
            if runpod.get("billable_command"):
                lines.append(f"  - billable command: `{runpod.get('billable_command')}`")
            lines.append(f"  - download rules match assets: {'YES' if runpod.get('download_rules_match') else 'NO'}")
            lines.append(f"  - download rules are raw frames: {'YES' if runpod.get('download_rules_are_raw_frames') else 'NO'}")
            if runpod.get("receiver_next"):
                lines.append(f"  - receiver next: {runpod.get('receiver_next')}")
        if playtest:
            lines.append("- Real-input playtest:")
            if playtest.get("record"):
                lines.append(f"  - record: `{playtest.get('record')}`")
            if playtest.get("after_session"):
                lines.append(f"  - after session: `{playtest.get('after_session')}`")
            if playtest.get("review_action"):
                lines.append(f"  - review action: {playtest.get('review_action')}")
            if playtest.get("score_seed"):
                lines.append("  - score seed: `" + ", ".join(f"{key}={value}" for key, value in playtest.get("score_seed", {}).items()) + "`")
            if playtest.get("check_seed"):
                lines.append("  - check seed: `" + ", ".join(f"{key}={value}" for key, value in playtest.get("check_seed", {}).items()) + "`")
            if playtest.get("asset_visual_note"):
                lines.append(f"  - asset visual note: {playtest.get('asset_visual_note')}")

    if card.get("top_polish_priorities"):
        lines.extend(["", "## Top Polish Priorities", "", "| priority | why | action |", "|---|---|---|"])
        for item in card["top_polish_priorities"]:
            lines.append(f"| {item.get('severity', '')} {item.get('title', '')} | {item.get('why', '')} | {item.get('action', '')} |")

    if card.get("manual_review_queue"):
        lines.extend(["", "## Manual Review Queue", ""])
        for item in card["manual_review_queue"]:
            result = str(item.get("result", ""))
            fail_reason = str(item.get("fail_reason", ""))
            if fail_reason:
                result = f"{result}:{fail_reason}"
            lines.append(
                f"### Session {item.get('session_index', '')} · {item.get('fish_id', '')} · {result}"
            )
            lines.append("")
            lines.append(f"- pattern: {item.get('fish_pattern', '')}")
            lines.append(f"- hook: {item.get('hookset_quality', '') or '-'}")
            lines.append("```powershell")
            lines.append(str(item.get("command", "")))
            lines.append("```")
            lines.append("")

    lines.extend(["", "## Required RunPod Assets", "", "| asset | status | matched/min | workflow |", "|---|---|---:|---|"])
    for item in card["required_runpod_assets"]:
        lines.append(
            f"| {item.get('asset_key', '')} | {item.get('status', 'unknown')} | "
            f"{int(item.get('matched', 0) or 0)}/{int(item.get('min_frames', 0) or 0)} | `{item.get('workflow', '')}` |"
        )

    lines.extend(["", "## UX Contexts", "", "| context | responsibility | kept nearby |", "|---|---|---|"])
    for item in card["ux_contexts"]:
        lines.append(f"| {item['context']} | {item['responsibility']} | {item['kept_nearby']} |")

    lines.extend(["", "## Next Actions"])
    for index, item in enumerate(card["next_actions"], start=1):
        lines.append(f"{index}. {item['step']}")
        lines.append(f"   - command: `{item['command']}`")
        if item.get("done_when"):
            lines.append(f"   - done when: {item['done_when']}")
        if item.get("approval"):
            lines.append(f"   - approval: {item['approval']}")
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Build a compact active-goal state card.")
    parser.add_argument("--reports", default=str(REPORTS))
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT))
    args = parser.parse_args()

    card = build_card(Path(args.reports))
    json_path, md_path = write_reports(card, Path(args.output))
    print(f"goal_state_card_json={json_path}")
    print(f"goal_state_card_md={md_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
