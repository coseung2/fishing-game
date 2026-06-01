from __future__ import annotations

from pathlib import Path

from tools.build_polish_plan import build_plan, write_reports


def test_polish_plan_promotes_failure_diagnostics(tmp_path: Path) -> None:
    telemetry = {
        "sessions": 5,
        "target_progress": {"sample_ready": True, "remaining_sessions": 0},
        "risk_flags": [],
        "next_playtest_focus": ["Review line-break release timing."],
        "failure_diagnostics": [
            {
                "fail_reason": "line_break",
                "count": 2,
                "top_feedback_action": "release_reel_reduce_drag",
                "top_feedback_controls": "좌클릭 release,휠↓",
                "metrics": {
                    "avg_max_tension": 118.0,
                    "avg_slack_time": 0.1,
                    "avg_danger_reel_time": 1.2,
                },
                "tuning_action": "Strengthen high-tension release/drag-down cue before lowering fish pressure.",
            }
        ],
    }
    reviews = {"reviews": 0, "review_gate": {"ready": True}, "next_focus": []}
    completion = {"complete": False, "placeholder_assets": []}

    plan = build_plan(telemetry, reviews, completion)
    _, md_path = write_reports(plan, tmp_path / "polish_priority_plan.json")

    assert any(item["title"] == "Failure tuning: line_break" for item in plan["priorities"])
    priority = next(item for item in plan["priorities"] if item["title"] == "Failure tuning: line_break")
    assert priority["severity"] == "P1"
    assert "release_reel_reduce_drag" in priority["why"]
    assert "release/drag-down cue" in priority["action"]
    assert plan["failure_diagnostics"][0]["fail_reason"] == "line_break"
    text = md_path.read_text(encoding="utf-8")
    assert "Failure Diagnostics" in text
    assert "line_break" in text
    assert "좌클릭 release,휠↓" in text
