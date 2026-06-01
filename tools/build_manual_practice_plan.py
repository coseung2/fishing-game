#!/usr/bin/env python
"""Build a practice plan for the next real-input playtest from telemetry evidence."""

from __future__ import annotations

import argparse
import json
from collections import Counter
from datetime import datetime
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
REPORTS = ROOT / "reports"
DEFAULT_OUTPUT = REPORTS / "manual_practice_plan.json"
DEFAULT_NEXT_COMMAND = "python tools\\playtest_cycle.py --clean-instances --watch --review-note \"<플레이 후 관찰>\""
DEFAULT_AFTER_PLAY_COMMAND = "python tools\\record_suggested_review.py --note \"<실제 관찰 노트로 교체>\""
DEFAULT_FOCUS = [
    "Record one real-input full loop first: cast, bite, hookset, fight, result, and aquarium/sell follow-up.",
    "While playing, watch whether the compact HUD and bottom cue explain why tension, slack, hookset, or fish behavior responses failed.",
    "Check whether dash/dive/erratic cues lead to clear actions: side match, short reel, rod lift, depth control, or A/D tracking.",
]
DEFAULT_REVIEW_CHECKS = [
    "cast",
    "hud",
    "tackle",
    "cue",
    "pattern",
    "result",
    "aquarium",
    "reward",
]


def load_json(path: Path) -> dict:
    if not path.exists():
        return {}
    try:
        parsed = json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError:
        return {}
    return parsed if isinstance(parsed, dict) else {}


ACTION_DRILLS = {
    "first_full_loop": {
        "drill": "캐스팅부터 결과까지 한 세션을 끝까지 플레이하고, 실패하면 실패 원인을 말로 설명한다.",
        "observe": "cast, bite, hookset, fight, result, aquarium/sell follow-up",
        "check": "result",
    },
    "release_reel_reduce_drag": {
        "drill": "위험 라벨이 뜨면 좌클릭을 즉시 떼고 휠↓로 드래그를 낮춘다.",
        "observe": "max_tension, 위험 cue 인지 시점, line_break 재발 여부",
        "check": "cue",
    },
    "raise_drag_match_side": {
        "drill": "줄풀림/한계 라벨이 뜨면 휠↑로 드래그를 올리고 A/D로 물고기 방향을 맞춘다.",
        "observe": "max_line_out_ratio, A/D 대응, overdrag 재발 여부",
        "check": "pattern",
    },
    "short_reel_recover_slack": {
        "drill": "느슨 라벨이 뜨면 길게 홀드하지 말고 짧게 릴을 감아 slack을 회복한다.",
        "observe": "slack_time, slack_lost 재발 여부",
        "check": "cue",
    },
    "aquarium_or_sell": {
        "drill": "포획 후 Tab으로 수족관에 들어가 V 전시 수익과 G 판매 금액을 비교한다.",
        "observe": "보상 선택을 5초 안에 이해하는지",
        "check": "reward",
    },
    "release_rhythm": {
        "drill": "장력 75% 이상에서 좌클릭을 떼고, 장력이 실제로 내려가는지 본 뒤 짧게 다시 릴을 감는다.",
        "observe": "reel_release_time, avg_reel_release_ratio, danger_reel_time",
        "check": "tackle",
    },
    "rod_lift_depth_control": {
        "drill": "잠수/깊어짐 cue가 보이면 우클릭 또는 마우스↑/W로 로드를 들어 수심 대응을 한다.",
        "observe": "rod_lift_time, avg_depth_match, max_fish_depth",
        "check": "pattern",
    },
    "drag_adjustment": {
        "drill": "위험 또는 줄풀림 cue가 뜨면 휠↓/휠↑를 한 번씩 써서 드래그 반응과 장력 변화를 확인한다.",
        "observe": "drag_adjustments, max_tension, max_line_out_ratio",
        "check": "tackle",
    },
}


def action_drill(action: str) -> dict:
    base = ACTION_DRILLS.get(
        action,
        {
            "drill": f"`{action}` 피드백이 보이면 화면 cue와 손 행동이 연결되는지 확인한다.",
            "observe": "feedback text, next hand action, repeat failure",
            "check": "cue",
        },
    )
    result = dict(base)
    result["action"] = action
    return result


def failure_drill(diagnostic: dict) -> dict:
    reason = str(diagnostic.get("fail_reason", "unknown"))
    top_action = str(diagnostic.get("top_feedback_action", ""))
    top_controls = str(diagnostic.get("top_feedback_controls", ""))
    action = top_action or f"failure_{reason}"
    drill = action_drill(action)
    drill["source"] = "failure_diagnostic"
    drill["evidence_count"] = int(diagnostic.get("count", 0) or 0)
    drill["failure_reason"] = reason
    tuning_action = str(diagnostic.get("tuning_action", ""))
    if tuning_action:
        drill["observe"] = f"{drill['observe']} · {tuning_action}"
    if top_controls:
        drill["drill"] = f"{drill['drill']} (대표 조작: {top_controls})"
    return drill


def build_plan(reports_dir: Path = REPORTS) -> dict:
    real = load_json(reports_dir / "playtest_telemetry_summary.json")
    balance = load_json(reports_dir / "balance_sim_summary.json")
    review = load_json(reports_dir / "manual_review_command_suggestion.json")

    real_sessions = int(real.get("sessions", 0) or 0)
    balance_sessions = int(balance.get("sessions", 0) or 0)
    action_counts = Counter()
    for key, count in balance.get("feedback_action_counts", {}).items():
        action_counts[str(key)] += int(count or 0)
    for key, count in real.get("feedback_action_counts", {}).items():
        action_counts[str(key)] += int(count or 0)

    drills = [
        {
            **action_drill("first_full_loop"),
            "evidence_count": 0,
            "source": "required_first_real_input_session",
        }
    ]
    for action, count in action_counts.most_common():
        if action == "first_full_loop":
            continue
        drill = action_drill(action)
        drill["evidence_count"] = count
        drill["source"] = "balance_sim_or_real_input"
        drills.append(drill)

    for diagnostic in real.get("failure_diagnostics", []):
        if int(diagnostic.get("count", 0) or 0) <= 0:
            continue
        drill = failure_drill(diagnostic)
        if not any(existing.get("action") == drill.get("action") and existing.get("source") == "failure_diagnostic" for existing in drills):
            drills.append(drill)

    avg_danger_reel = max(float(balance.get("avg_danger_reel_time", 0.0) or 0.0), float(real.get("avg_danger_reel_time", 0.0) or 0.0))
    avg_release_ratio = max(float(balance.get("avg_reel_release_ratio", 0.0) or 0.0), float(real.get("avg_reel_release_ratio", 0.0) or 0.0))
    avg_rod_lift = max(float(balance.get("avg_rod_lift_time", 0.0) or 0.0), float(real.get("avg_rod_lift_time", 0.0) or 0.0))
    drag_adjustments = int(balance.get("total_drag_adjustments", 0) or 0) + int(real.get("total_drag_adjustments", 0) or 0)
    if avg_danger_reel > 0.5 or avg_release_ratio < 0.2:
        drill = action_drill("release_rhythm")
        drill["evidence_count"] = round(avg_danger_reel if avg_danger_reel > 0.5 else avg_release_ratio, 3)
        drill["source"] = "handfeel_telemetry"
        drills.append(drill)
    if avg_rod_lift < 0.25:
        drill = action_drill("rod_lift_depth_control")
        drill["evidence_count"] = round(avg_rod_lift, 3)
        drill["source"] = "handfeel_telemetry"
        drills.append(drill)
    if drag_adjustments == 0 and (balance.get("fail_counts") or real.get("fail_counts")):
        drill = action_drill("drag_adjustment")
        drill["evidence_count"] = drag_adjustments
        drill["source"] = "handfeel_telemetry"
        drills.append(drill)

    focus = list(real.get("next_playtest_focus", [])) or list(DEFAULT_FOCUS)
    next_command = str(review.get("next_play_command", DEFAULT_NEXT_COMMAND) or DEFAULT_NEXT_COMMAND)
    if "playtest_cycle.py" in next_command and "--watch" in next_command and "--review-note" not in next_command:
        next_command = f'{next_command} --review-note "<플레이 후 관찰>"'
    plan = {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "real_input_sessions": real_sessions,
        "real_input_target": 5,
        "balance_sim_sessions": balance_sessions,
        "completion_evidence": False,
        "completion_note": "This plan does not count as completion evidence. It only prepares the next real-input playtest.",
        "source_note": "balance_sim is for practice planning only; completion still requires real_input sessions and linked qualitative reviews.",
        "next_command": next_command,
        "after_play_command": DEFAULT_AFTER_PLAY_COMMAND,
        "suggested_review_action": str(review.get("required_action", "")),
        "focus": focus,
        "drills": drills[:5],
        "review_checks": list(DEFAULT_REVIEW_CHECKS),
        "risk_flags": list(balance.get("risk_flags", [])),
        "fail_counts": dict(balance.get("fail_counts", {})),
        "feedback_action_counts": dict(action_counts),
        "failure_diagnostics": list(real.get("failure_diagnostics", [])),
        "handfeel_metrics": {
            "avg_danger_reel_time": avg_danger_reel,
            "avg_reel_release_ratio": avg_release_ratio,
            "avg_rod_lift_time": avg_rod_lift,
            "total_drag_adjustments": drag_adjustments,
        },
    }
    return plan


def write_reports(plan: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(plan, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    lines = [
        "# Manual Practice Plan",
        "",
        f"- Generated: {plan['generated_at']}",
        f"- Real-input sessions: {plan['real_input_sessions']}/{plan['real_input_target']}",
        f"- Balance-sim sessions available: {plan['balance_sim_sessions']}",
        f"- Completion evidence: {'YES' if plan['completion_evidence'] else 'NO'}",
        f"- Completion note: {plan['completion_note']}",
        f"- Source note: {plan['source_note']}",
        f"- Next command: `{plan['next_command']}`",
        f"- After play: `{plan['after_play_command']}`",
        f"- Review action: {plan['suggested_review_action']}",
        "",
        "## Focus",
    ]
    for item in plan["focus"]:
        lines.append(f"- {item}")
    lines.extend(["", "## Drills", "", "| action | drill | observe | review check | evidence |", "|---|---|---|---|---:|"])
    for item in plan["drills"]:
        lines.append(
            f"| {item['action']} | {item['drill']} | {item['observe']} | {item['check']} | {item['evidence_count']} |"
        )
    lines.extend(
        [
            "",
            "## Do Not Count As Completion",
            "",
            "이 문서는 실플레이 전에 손 행동과 관찰 포인트를 맞추기 위한 연습 계획입니다. 완료 판정에는 새 `real_input` 세션과 연결된 정성 리뷰가 필요합니다.",
            "",
            "## Risk Evidence",
            "",
        ]
    )
    if plan["fail_counts"]:
        for key, value in plan["fail_counts"].items():
            lines.append(f"- fail `{key}`: {value}")
    if plan["feedback_action_counts"]:
        for key, value in plan["feedback_action_counts"].items():
            lines.append(f"- feedback `{key}`: {value}")
    if plan.get("failure_diagnostics"):
        lines.extend(["", "## Failure Diagnostics", ""])
        for item in plan["failure_diagnostics"]:
            lines.append(
                f"- {item.get('fail_reason', '')}: {int(item.get('count', 0) or 0)} · "
                f"{item.get('top_feedback_action', '') or '-'} · {item.get('tuning_action', '')}"
            )
    metrics = plan.get("handfeel_metrics", {})
    if metrics:
        lines.extend(["", "## Handfeel Evidence", ""])
        lines.append(f"- avg danger reel time: {float(metrics.get('avg_danger_reel_time', 0.0)):.2f}s")
        lines.append(f"- avg reel release ratio: {float(metrics.get('avg_reel_release_ratio', 0.0)):.2f}")
        lines.append(f"- avg rod lift time: {float(metrics.get('avg_rod_lift_time', 0.0)):.2f}s")
        lines.append(f"- drag adjustments: {int(metrics.get('total_drag_adjustments', 0) or 0)}")
    lines.extend(["", "## Review Checks To Fill"])
    for item in plan["review_checks"]:
        lines.append(f"- {item}")
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Build a manual practice plan from current telemetry reports.")
    parser.add_argument("--reports", default=str(REPORTS))
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT))
    args = parser.parse_args()

    plan = build_plan(Path(args.reports))
    json_path, md_path = write_reports(plan, Path(args.output))
    print(f"manual_practice_plan_json={json_path}")
    print(f"manual_practice_plan_md={md_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
