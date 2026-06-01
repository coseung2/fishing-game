from __future__ import annotations

import json
from pathlib import Path

from tools.run_manual_playtest import build_playtest_card, parse_check_results, write_manual_report


def test_parse_check_results_accepts_known_keys() -> None:
    result = parse_check_results("cast=pass,hud=pass,tackle=fail,aquarium=na")

    assert result == {
        "cast": "pass",
        "hud": "pass",
        "tackle": "fail",
        "aquarium": "na",
    }


def test_parse_check_results_rejects_unknown_values() -> None:
    try:
        parse_check_results("cast=maybe")
    except ValueError as exc:
        assert "pass, fail, or na" in str(exc)
    else:
        raise AssertionError("expected ValueError")


def test_manual_report_renders_structured_check_results(tmp_path: Path) -> None:
    report = {
        "generated_at": "2026-05-26T00:00:00",
        "launched": False,
        "real_input_before": 0,
        "real_input_after": 0,
        "new_real_input_sessions": 0,
        "target_real_input_sessions": 5,
        "remaining_real_input_sessions": 5,
        "target_check_passed": False,
        "review_summary_md": "",
        "polish_plan_md": "",
        "csv_output": "",
        "review_command_suggestion": "python tools\\run_manual_playtest.py --no-launch --check cast=pass",
        "goal_report_refresh": {
            "passed": True,
            "command": "python tools\\refresh_goal_reports.py",
            "stdout": "goal_report_refresh_json=reports/goal_report_refresh.json",
        },
        "review_action_needed": False,
        "next_action": "play",
        "next_playtest_focus": [],
        "manual_checklist": {
            "cast": "Cast once.",
            "tackle": "Read tackle HUD.",
        },
        "asset_review": {},
        "new_session_briefs": [],
        "recent_session_briefs": [],
        "qualitative_review": {
            "scores": {},
            "checks": {"cast": "pass", "tackle": "fail"},
            "note": "tackle text crowded",
        },
    }

    json_path, md_path = write_manual_report(report, tmp_path / "manual.json")

    assert json.loads(json_path.read_text(encoding="utf-8"))["qualitative_review"]["checks"]["tackle"] == "fail"
    text = md_path.read_text(encoding="utf-8")
    assert "`cast` Cast once. `pass`" in text
    assert "`tackle` Read tackle HUD. `fail`" in text
    assert "tackle text crowded" in text
    assert "Goal report refresh: PASS" in text
    assert "goal_report_refresh_json" in text


def test_playtest_card_prefers_safe_cycle_play_command() -> None:
    card = build_playtest_card(
        {
            "remaining_real_input_sessions": 5,
            "review_action_needed": False,
            "new_real_input_sessions": 0,
            "next_playtest_focus": [],
            "review_observation_points": [],
            "review_command_suggestion": "python tools\\run_manual_playtest.py --assert-new",
            "review_cycle_commands": {
                "play_next": "python tools\\run_manual_playtest.py --require-review-before-launch --assert-new",
                "record_review": "",
            },
        }
    )

    assert card["record"] == "python tools\\run_manual_playtest.py --require-review-before-launch --assert-new"
    assert card["after_play_record"] == "python tools\\record_suggested_review.py --note \"<실제 관찰 노트로 교체>\""


def test_playtest_card_prefers_pending_review_command() -> None:
    card = build_playtest_card(
        {
            "remaining_real_input_sessions": 4,
            "review_action_needed": True,
            "new_real_input_sessions": 1,
            "next_playtest_focus": [],
            "review_observation_points": [],
            "review_command_suggestion": "python tools\\run_manual_playtest.py --assert-new",
            "review_cycle_commands": {
                "play_next": "",
                "record_review": "python tools\\run_manual_playtest.py --no-launch --score input=3",
            },
        }
    )

    assert card["record"] == "python tools\\run_manual_playtest.py --no-launch --score input=3"
    assert card["after_play_record"] == "python tools\\run_manual_playtest.py --no-launch --score input=3"


def test_manual_report_renders_after_session_review_command(tmp_path: Path) -> None:
    report = {
        "generated_at": "2026-05-26T00:00:00",
        "launched": False,
        "real_input_before": 0,
        "real_input_after": 0,
        "new_real_input_sessions": 0,
        "target_real_input_sessions": 5,
        "remaining_real_input_sessions": 5,
        "target_check_passed": False,
        "review_summary_md": "",
        "polish_plan_md": "",
        "csv_output": "",
        "review_command_suggestion": "python tools\\run_manual_playtest.py --assert-new",
        "goal_report_refresh": {},
        "review_action_needed": False,
        "next_action": "play",
        "next_playtest_focus": [],
        "manual_checklist": {"cast": "Cast once."},
        "asset_review": {},
        "new_session_briefs": [],
        "recent_session_briefs": [],
        "qualitative_review": {"scores": {}, "checks": {}, "note": ""},
        "playtest_card": {
            "objective": "Play one real-input loop.",
            "watch": ["cue timing"],
            "controls": ["Left hold/release"],
            "stop_after": "one result",
            "record": "python tools\\run_manual_playtest.py --require-review-before-launch --assert-new",
            "after_play_record": "python tools\\suggest_manual_review_command.py",
        },
    }

    _json_path, md_path = write_manual_report(report, tmp_path / "manual.json")

    text = md_path.read_text(encoding="utf-8")
    assert "After the session, refresh/record review" in text
    assert "python tools\\suggest_manual_review_command.py" in text
