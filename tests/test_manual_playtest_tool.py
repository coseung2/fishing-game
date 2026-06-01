from __future__ import annotations

import json
from pathlib import Path

from tools.run_manual_playtest import MANUAL_CHECKLIST, append_review, asset_review_summary, build_playtest_card, parse_scores, real_input_count, real_input_sessions, replace_review, resolve_review_session_index, reviewed_session_indices, session_brief, validate_review_not_duplicate, write_manual_report


def test_real_input_count_filters_smoke_sessions(tmp_path: Path) -> None:
    telemetry = tmp_path / "playtest_sessions.jsonl"
    telemetry.write_text(
        "\n".join(
            [
                json.dumps({"source": "smoke", "result": "caught"}),
                json.dumps({"source": "input_smoke", "result": "caught"}),
                json.dumps({"source": "real_input", "result": "failed"}),
                json.dumps({"source": "real_input", "result": "caught"}),
            ]
        )
        + "\n",
        encoding="utf-8",
    )

    assert real_input_count(telemetry) == 2
    assert len(real_input_sessions(telemetry)) == 2
    brief = session_brief({"fish_id": "붕어", "result": "caught", "fight_duration": 9.2, "max_tension": 77, "max_line_out_ratio": 0.42, "risk_cue_time": 1.6, "strike_attempts": 2, "perfect_hits": 1, "feedback": "수족관 V 전시", "feedback_action_key": "aquarium_or_sell", "feedback_controls": "Tab,V,G", "practice_focus": "전시 선택", "review_metric": "보상 이해", "review_hint": "reward·aquarium·전시 선택 체크"})
    assert "fight" in brief
    assert "line 42%" in brief
    assert "risk-cue 1.6s" in brief
    assert "strikes 1/2" in brief
    assert "feedback" in brief
    assert "action aquarium_or_sell" in brief
    assert "controls Tab,V,G" in brief
    assert "practice 전시 선택" in brief
    assert "observe 보상 이해" in brief
    assert "review reward·aquarium·전시 선택 체크" in brief


def test_write_manual_report(tmp_path: Path) -> None:
    report = {
        "generated_at": "2026-05-25T23:00:00",
        "launched": False,
        "real_input_before": 1,
        "real_input_after": 2,
        "new_real_input_sessions": 1,
        "target_real_input_sessions": 5,
        "remaining_real_input_sessions": 3,
        "review_summary_md": "reports/manual_playtest_review_summary.md",
        "polish_plan_md": "reports/polish_priority_plan.md",
        "csv_output": "reports/playtest_sessions_real_input.csv",
        "review_command_suggestion_md": "reports/manual_review_command_suggestion.md",
        "review_command_suggestion": "python tools\\run_manual_playtest.py --no-launch --check cast=pass",
        "review_observation_points": [
            "Check whether the compact tackle HUD keeps bait/float/line/hook/rod/drag readable without covering the bobber.",
            "Check whether the response line labels risk clearly: 위험, 느슨, 풀림, or 타격.",
        ],
        "practice_focus": "느슨 라벨에서 짧게 릴 감기",
        "review_metric": "slack_time과 짧은 릴 반응",
        "review_rubric": {
            "cast": "pass if the first cast is understandable.",
            "cue": "pass if bite and risk cues change the next hand action.",
        },
        "review_gate": {
            "ready": False,
            "reviews": 2,
            "reviews_required": 5,
            "unique_reviewed_sessions": 2,
            "unique_reviewed_sessions_required": 5,
            "score_sample_ready": False,
            "checklist_sample_ready": False,
        },
        "missing_check_coverage": [{"key": "reward", "total": 1, "missing": 4}],
        "next_review_actions": ["Record 3 more scored qualitative review(s)."],
        "review_action_needed": True,
        "next_playtest_focus": ["Record 3 more real-input sessions.", "Check whether slack warning arrives early enough."],
        "manual_checklist": ["Cast once.", "Check aquarium reward summary."],
        "asset_review": {
            "overall_quality": "NEEDS REVIEW",
            "contact_sheet": "reports/sprite_contact_sheet.png",
            "assets": [
                {
                    "asset_key": "bobber_basic_bite",
                    "source_type": "placeholder",
                    "quality": "REVIEW",
                    "warnings": ["placeholder source"],
                }
            ],
        },
        "new_session_briefs": ["붕어 | caught | fight 9.0s | tension 30-80 | slack 0.1s | line 42% | strikes 1/2 | feedback 수족관 V 전시 | review reward·aquarium 체크"],
        "recent_session_briefs": ["붕어 | caught | fight 9.0s | tension 30-80 | slack 0.1s | line 42% | strikes 1/2 | feedback 수족관 V 전시 | review reward·aquarium 체크"],
        "qualitative_review": {
            "scores": {"input_responsiveness": 3, "fishing_readability": 4},
            "review_session_index": 2,
            "note": "bite readable, slack late",
        },
        "target_check_passed": False,
        "next_action": "Collect more sessions.",
    }
    report["playtest_card"] = build_playtest_card(report)

    json_path, md_path = write_manual_report(report, tmp_path / "manual_playtest_run.json")

    assert json_path.exists()
    assert md_path.exists()
    text = md_path.read_text(encoding="utf-8")
    assert "New real-input sessions: 1" in text
    assert "Target real-input sessions: 5" in text
    assert "Remaining real-input sessions: 3" in text
    assert "Review summary:" in text
    assert "Polish plan:" in text
    assert "CSV export:" in text
    assert "Review command suggestion:" in text
    assert "Suggested Review Command" in text
    assert "Record the qualitative review" in text
    assert "--check cast=pass" in text
    assert "playtest_sessions_real_input.csv" in text
    assert "Next Playtest Focus" in text
    assert "One-Session Playtest Card" in text
    assert "Objective:" in text
    assert "Left hold/release" in text
    assert "Tab -> Aquarium" in text
    assert "Record 3 more real-input sessions." in text
    assert "slack warning" in text
    assert "Session Coaching" in text
    assert "Practice: 느슨 라벨에서 짧게 릴 감기" in text
    assert "Observe: slack_time과 짧은 릴 반응" in text
    assert "Review Observation Points" in text
    assert "Review Rubric" in text
    assert "Review Coverage Gate" in text
    assert "reviews: 2/5" in text
    assert "unique linked sessions: 2/5" in text
    assert "reward: 1/5, missing 4" in text
    assert "Record 3 more scored qualitative review(s)." in text
    assert "pass if the first cast is understandable" in text
    assert "compact tackle HUD" in text
    assert "위험" in text
    assert "Manual Checklist" in text
    assert "Asset Visual Review" in text
    assert "sprite_contact_sheet.png" in text
    assert "bobber_basic_bite" in text
    assert "붕어 | caught" in text
    assert "Check aquarium reward summary." in text
    assert "feedback 수족관" in text
    assert "review reward·aquarium 체크" in text
    assert "Qualitative Review" in text
    assert "review_session_index: 2" in text
    assert "input_responsiveness: 3/5" in text
    assert "bite readable" in text
    assert "--assert-new" in text
    assert "--review-session-index 1" in text
    assert "--replace-review" in text


def test_build_playtest_card_prioritizes_review_before_next_launch() -> None:
    card = build_playtest_card(
        {
            "review_action_needed": True,
            "new_real_input_sessions": 1,
            "remaining_real_input_sessions": 4,
            "next_playtest_focus": ["Check cue timing."],
            "review_command_suggestion": "python tools\\run_manual_playtest.py --no-launch --review-session-index 1",
        }
    )

    assert "qualitative review" in card["objective"]
    assert card["watch"] == ["Check cue timing."]
    assert "--review-session-index 1" in card["record"]


def test_manual_checklist_includes_fish_behavior_cues() -> None:
	checklist_text = "\n".join(MANUAL_CHECKLIST)

	assert "fish-behavior cues" in checklist_text
	assert "dash" in checklist_text
	assert "dive" in checklist_text
	assert "erratic" in checklist_text


def test_manual_checklist_includes_compact_risk_timing() -> None:
	checklist_text = "\n".join(MANUAL_CHECKLIST)

	assert "risk timing" in checklist_text
	assert "danger seconds" in checklist_text
	assert "slack countdown" in checklist_text
	assert "strike window" in checklist_text


def test_manual_checklist_includes_aquarium_tradeoff() -> None:
	checklist_text = "\n".join(MANUAL_CHECKLIST)

	assert "V exhibit income delta" in checklist_text
	assert "G bag sale value" in checklist_text


def test_asset_review_summary_merges_audit_and_quality() -> None:
    summary = asset_review_summary(
        {
            "assets": [
                {"asset_key": "bobber_basic_bite", "source_type": "placeholder", "status": "warning", "warnings": ["placeholder asset"]}
            ]
        },
        {
            "passed": False,
            "contact_sheet": "reports/sprite_contact_sheet.png",
            "assets": [
                {"asset_key": "bobber_basic_bite", "source_type": "placeholder", "passed": False, "warnings": ["placeholder source"]}
            ],
        },
    )

    assert summary["overall_quality"] == "NEEDS REVIEW"
    assert summary["contact_sheet"] == "reports/sprite_contact_sheet.png"
    assert summary["assets"][0]["asset_key"] == "bobber_basic_bite"
    assert "placeholder source" in summary["assets"][0]["warnings"]


def test_parse_scores_accepts_aliases() -> None:
    scores = parse_scores("input=3,readability=4,fight=2,reward=5,aquarium=3,visual=2")

    assert scores["input_responsiveness"] == 3
    assert scores["fishing_readability"] == 4
    assert scores["fight_tension"] == 2


def test_append_review_writes_jsonl(tmp_path: Path) -> None:
    output = tmp_path / "reviews.jsonl"

    append_review(output, {"scores": {"visual_polish": 2}, "note": "placeholder assets"})

    rows = [json.loads(line) for line in output.read_text(encoding="utf-8").splitlines()]
    assert rows[0]["scores"]["visual_polish"] == 2


def test_resolve_review_session_index_defaults_to_latest_session() -> None:
    assert resolve_review_session_index(3, 0, True) == 3
    assert resolve_review_session_index(3, 2, True) == 2


def test_resolve_review_session_index_rejects_missing_real_input() -> None:
    try:
        resolve_review_session_index(0, 0, True)
    except ValueError as exc:
        assert "before a real-input session exists" in str(exc)
    else:
        raise AssertionError("expected ValueError")


def test_resolve_review_session_index_rejects_out_of_range_session() -> None:
    try:
        resolve_review_session_index(2, 3, True)
    except ValueError as exc:
        assert "out of range" in str(exc)
    else:
        raise AssertionError("expected ValueError")


def test_reviewed_session_indices_reads_existing_review_links(tmp_path: Path) -> None:
    output = tmp_path / "reviews.jsonl"
    output.write_text(
        "\n".join(
            [
                json.dumps({"review_session_index": 1}),
                json.dumps({"review_session_index": "3"}),
                json.dumps({"review_session_index": "bad"}),
            ]
        )
        + "\n",
        encoding="utf-8",
    )

    assert reviewed_session_indices(output) == {1, 3}


def test_validate_review_not_duplicate_rejects_existing_session_link(tmp_path: Path) -> None:
    output = tmp_path / "reviews.jsonl"
    output.write_text(json.dumps({"review_session_index": 2}) + "\n", encoding="utf-8")

    try:
        validate_review_not_duplicate(output, 2, True)
    except ValueError as exc:
        assert "already exists" in str(exc)
    else:
        raise AssertionError("expected ValueError")


def test_validate_review_not_duplicate_allows_explicit_duplicate_override(tmp_path: Path) -> None:
    output = tmp_path / "reviews.jsonl"
    output.write_text(json.dumps({"review_session_index": 2}) + "\n", encoding="utf-8")

    validate_review_not_duplicate(output, 2, True, allow_duplicate=True)


def test_validate_review_not_duplicate_allows_replace(tmp_path: Path) -> None:
    output = tmp_path / "reviews.jsonl"
    output.write_text(json.dumps({"review_session_index": 2}) + "\n", encoding="utf-8")

    validate_review_not_duplicate(output, 2, True, replace=True)


def test_replace_review_rewrites_existing_session_review(tmp_path: Path) -> None:
    output = tmp_path / "reviews.jsonl"
    output.write_text(
        "\n".join(
            [
                json.dumps({"review_session_index": 1, "note": "old"}),
                json.dumps({"review_session_index": 2, "note": "keep"}),
            ]
        )
        + "\n",
        encoding="utf-8",
    )

    replace_review(output, 1, {"review_session_index": 1, "note": "new"})

    rows = [json.loads(line) for line in output.read_text(encoding="utf-8").splitlines()]
    assert len(rows) == 2
    assert rows[0]["review_session_index"] == 2
    assert rows[1]["review_session_index"] == 1
    assert rows[1]["note"] == "new"
