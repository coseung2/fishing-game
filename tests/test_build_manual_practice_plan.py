from __future__ import annotations

import json
from pathlib import Path

from tools.build_manual_practice_plan import build_plan, write_reports


def write_json(path: Path, data: dict) -> None:
    path.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")


def test_practice_plan_uses_balance_feedback_without_completion_credit(tmp_path: Path) -> None:
    write_json(
        tmp_path / "balance_sim_summary.json",
        {
            "sessions": 6,
            "fail_counts": {"line_break": 3},
            "feedback_action_counts": {"release_reel_reduce_drag": 3},
        },
    )
    write_json(tmp_path / "playtest_telemetry_summary.json", {"sessions": 0})
    write_json(
        tmp_path / "next_manual_playtest_packet.json",
        {
            "next_command": "python tools\\run_manual_playtest.py --require-review-before-launch --assert-new",
            "after_play_command": "python tools\\suggest_manual_review_command.py",
            "checklist": [{"key": "cue"}, {"key": "result"}],
        },
    )

    plan = build_plan(tmp_path)

    assert plan["completion_evidence"] is False
    assert plan["real_input_sessions"] == 0
    assert plan["real_input_target"] == 5
    assert plan["drills"][0]["action"] == "first_full_loop"
    tension_drill = next(item for item in plan["drills"] if item["action"] == "release_reel_reduce_drag")
    assert "좌클릭" in tension_drill["drill"]
    assert "휠↓" in tension_drill["drill"]
    assert tension_drill["evidence_count"] == 3
    assert plan["fail_counts"] == {"line_break": 3}


def test_practice_plan_includes_reward_drill_from_feedback(tmp_path: Path) -> None:
    write_json(
        tmp_path / "balance_sim_summary.json",
        {"sessions": 2, "feedback_action_counts": {"aquarium_or_sell": 2}},
    )

    plan = build_plan(tmp_path)

    reward_drill = next(item for item in plan["drills"] if item["action"] == "aquarium_or_sell")
    assert "Tab" in reward_drill["drill"]
    assert "5초" in reward_drill["observe"]
    assert reward_drill["check"] == "reward"


def test_practice_plan_adds_handfeel_drills(tmp_path: Path) -> None:
    write_json(
        tmp_path / "balance_sim_summary.json",
        {
            "sessions": 6,
            "fail_counts": {"line_break": 3},
            "avg_danger_reel_time": 0.7,
            "avg_reel_release_ratio": 0.12,
            "avg_rod_lift_time": 0.0,
            "total_drag_adjustments": 0,
        },
    )

    plan = build_plan(tmp_path)
    actions = [item["action"] for item in plan["drills"]]

    assert "release_rhythm" in actions
    assert "rod_lift_depth_control" in actions
    assert "drag_adjustment" in actions
    assert plan["handfeel_metrics"]["avg_danger_reel_time"] == 0.7
    assert plan["handfeel_metrics"]["total_drag_adjustments"] == 0


def test_practice_plan_adds_failure_diagnostic_drill(tmp_path: Path) -> None:
    write_json(
        tmp_path / "playtest_telemetry_summary.json",
        {
            "sessions": 5,
            "failure_diagnostics": [
                {
                    "fail_reason": "line_break",
                    "count": 2,
                    "top_feedback_action": "release_reel_reduce_drag",
                    "top_feedback_controls": "좌클릭 release,휠↓",
                    "tuning_action": "Strengthen high-tension release/drag-down cue before lowering fish pressure.",
                }
            ],
        },
    )

    plan = build_plan(tmp_path)

    diagnostic_drill = next(item for item in plan["drills"] if item.get("source") == "failure_diagnostic")
    assert diagnostic_drill["action"] == "release_reel_reduce_drag"
    assert diagnostic_drill["failure_reason"] == "line_break"
    assert diagnostic_drill["evidence_count"] == 2
    assert "좌클릭 release" in diagnostic_drill["drill"]
    assert "release/drag-down cue" in diagnostic_drill["observe"]
    assert plan["failure_diagnostics"][0]["fail_reason"] == "line_break"


def test_write_practice_plan_renders_commands_and_non_completion_note(tmp_path: Path) -> None:
    plan = {
        "generated_at": "2026-05-26T00:00:00",
        "real_input_sessions": 0,
        "real_input_target": 5,
        "balance_sim_sessions": 6,
        "completion_evidence": False,
        "completion_note": "This plan does not count as completion evidence.",
        "source_note": "balance_sim is for practice planning only.",
        "next_command": "python tools\\run_manual_playtest.py --require-review-before-launch --assert-new",
        "after_play_command": "python tools\\suggest_manual_review_command.py",
        "suggested_review_action": "Record review after play.",
        "focus": ["Record one full loop."],
        "drills": [
            {
                "action": "release_reel_reduce_drag",
                "drill": "위험 라벨이 뜨면 좌클릭을 즉시 뗀다.",
                "observe": "line_break 재발 여부",
                "check": "cue",
                "evidence_count": 3,
            }
        ],
        "review_checks": ["cue"],
        "risk_flags": [],
        "fail_counts": {"line_break": 3},
        "feedback_action_counts": {"release_reel_reduce_drag": 3},
        "failure_diagnostics": [
            {
                "fail_reason": "line_break",
                "count": 2,
                "top_feedback_action": "release_reel_reduce_drag",
                "tuning_action": "Strengthen high-tension release/drag-down cue before lowering fish pressure.",
            }
        ],
        "handfeel_metrics": {
            "avg_danger_reel_time": 0.7,
            "avg_reel_release_ratio": 0.12,
            "avg_rod_lift_time": 0.0,
            "total_drag_adjustments": 0,
        },
    }

    json_path, md_path = write_reports(plan, tmp_path / "manual_practice_plan.json")

    parsed = json.loads(json_path.read_text(encoding="utf-8"))
    text = md_path.read_text(encoding="utf-8")
    assert parsed["completion_evidence"] is False
    assert "Completion evidence: NO" in text
    assert "Do Not Count As Completion" in text
    assert "python tools\\run_manual_playtest.py --require-review-before-launch --assert-new" in text
    assert "release_reel_reduce_drag" in text
    assert "Failure Diagnostics" in text
    assert "line_break" in text
    assert "Handfeel Evidence" in text
    assert "avg danger reel time" in text
