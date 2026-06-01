from __future__ import annotations

import json
from pathlib import Path

from tools.suggest_manual_review_command import build_suggestion, infer_checks, observation_points, read_visual_context, review_queue_items, review_rubric, select_review_target, write_reports


def test_infer_checks_marks_hookset_fail_as_cue_problem() -> None:
    checks = infer_checks(
        {
            "source": "real_input",
            "result": "failed",
            "fail_reason": "missed_hookset",
            "fish_pattern": "dash",
            "max_abs_fish_side": 0.5,
        }
    )

    assert checks["result"] == "pass"
    assert checks["cue"] == "fail"
    assert checks["pattern"] == "fail"


def test_infer_checks_marks_late_hookset_as_cue_problem() -> None:
    checks = infer_checks(
        {
            "source": "real_input",
            "result": "caught",
            "hookset_quality": "late",
            "hookset_window_remaining": 0.18,
            "fish_pattern": "steady",
            "feedback": "수족관 탭에서 V 전시",
        }
    )

    assert checks["cue"] == "fail"
    assert checks["aquarium"] == "pass"


def test_build_suggestion_uses_latest_real_input_session(tmp_path: Path) -> None:
    telemetry = tmp_path / "sessions.jsonl"
    telemetry.write_text(
        "\n".join(
            [
                json.dumps({"source": "smoke", "result": "caught"}),
                json.dumps({"source": "real_input", "fish_id": "붕어", "fish_pattern": "steady", "result": "caught", "hookset_quality": "late", "hookset_window_remaining": 0.18, "feedback": "수족관 탭에서 V 전시", "practice_focus": "전시 선택", "review_metric": "보상 이해", "review_hint": "cue·입질 링·타격 라벨·훅셋 타이밍 체크", "asset_visual_review_state": "final_visual_blocked", "asset_placeholder_keys": ["bobber_basic_bite"]}),
            ]
        )
        + "\n",
        encoding="utf-8",
    )

    report = build_suggestion(telemetry, tmp_path / "reviews.jsonl")

    assert report["real_input_sessions"] == 1
    assert report["target_real_input_sessions"] == 5
    assert report["remaining_real_input_sessions"] == 4
    assert report["unreviewed_session_indices"] == [1]
    assert len(report["review_queue"]) == 1
    assert report["review_queue"][0]["session_index"] == 1
    assert "--review-session-index 1" in report["review_queue"][0]["command"]
    assert report["linked_review_count"] == 0
    assert report["remaining_linked_reviews"] == 5
    assert report["review_debt"] == 1
    assert "oldest unreviewed" in report["next_gate_action"]
    assert report["latest_real_input_index"] == 1
    assert report["target_real_input_index"] == 1
    assert report["action"] == "review_unreviewed_real_input_session"
    assert "session 1" in report["required_action"]
    assert report["suggested_checks"]["aquarium"] == "pass"
    assert "aquarium" in report["review_rubric"]
    assert "caught" in report["review_rubric"]["aquarium"]
    assert "run_manual_playtest.py" in report["suggested_command"]
    assert "--review-session-index 1" in report["suggested_command"]
    assert "붕어" in report["suggested_note"]
    assert "hook:late" in report["suggested_note"]
    assert "review cue·입질 링" in report["suggested_note"]
    assert any("in-game review hint" in item and "훅셋 타이밍" in item for item in report["observation_points"])
    assert report["suggested_checks"]["cue"] == "fail"
    assert report["record_review_command"] == report["suggested_command"]
    assert "record_suggested_review.py" in report["record_suggested_review_command"]
    assert report["next_play_command"] == ""
    assert "&& python tools\\playtest_cycle.py --clean-instances --watch" in report["cycle_commands"]["safe_cycle"]
    assert any("aquarium" in item.lower() or "수족관" in item for item in report["observation_points"])
    assert any("V 전시" in item and "G 판매" in item for item in report["observation_points"])
    assert any("hookset timing quality" in item for item in report["observation_points"])
    assert "V 전시 +xG/s" in report["review_rubric"]["reward"]
    assert report["asset_visual_review_state"] == "final_visual_blocked"
    assert report["asset_placeholder_keys"] == ["bobber_basic_bite"]
    assert "placeholder" in report["visual_review_note"]
    assert "RunPod raw PNG" in report["review_rubric"]["visual"]
    assert any("Visual polish is blocked" in item for item in report["observation_points"])
    assert report["practice_focus"] == "전시 선택"
    assert report["review_metric"] == "보상 이해"
    assert report["packet_checklist"]["tackle"].startswith("Bait, float depth")
    assert [item["surface"] for item in report["screen_contexts"]] == ["Primary activity", "Management", "Review"]
    _, md_path = write_reports(report, tmp_path / "suggestion_review.json")
    assert "Short Review Command" in md_path.read_text(encoding="utf-8")


def test_write_suggestion_report(tmp_path: Path) -> None:
    report = build_suggestion(tmp_path / "missing.jsonl", tmp_path / "reviews.jsonl")

    json_path, md_path = write_reports(report, tmp_path / "suggestion.json")

    assert json.loads(json_path.read_text(encoding="utf-8"))["real_input_sessions"] == 0
    assert json.loads(json_path.read_text(encoding="utf-8"))["action"] == "run_real_input_playtest"
    text = md_path.read_text(encoding="utf-8")
    assert "Manual Review Command Suggestion" in text
    assert "Real-input sessions: 0/5" in text
    assert "Remaining real-input sessions: 5" in text
    assert "Reviewed session indices: none" in text
    assert "Unreviewed session indices: none" in text
    assert "Linked reviews: 0/5" in text
    assert "Review debt: 0" in text
    assert "Next gate action: Launch one more real-input session" in text
    assert "Target real-input index" in text
    assert "Latest real-input index" in text
    assert "Action: run_real_input_playtest" in text
    assert "Required action: Play one real-input session before recording score/check review data." in text
    assert "playtest_cycle.py --clean-instances --watch" in text
    assert "Review Cycle Commands" in text
    assert "Unreviewed Review Queue" not in text
    assert "Play Next Real-Input Session" in text
    assert "Safe Cycle" in text
    assert "Observation Points" in text
    assert "Review Rubric" in text
    assert "Packet Checklist Alignment" in text
    assert "Screen Context Review" in text
    assert "Primary activity" in text
    assert "compact tackle HUD" in text
    assert "V 전시 +xG/s" in text
    assert "G 판매 yG" in text
    assert "cast:" in text
    assert "--check" not in text


def test_read_visual_context_marks_preflight_pending_as_final_visual_blocked(tmp_path: Path) -> None:
    preflight = tmp_path / "preflight.json"
    preflight.write_text(
        json.dumps(
            {
                "final_asset_visuals_pending": True,
                "placeholder_assets": ["bobber_basic_bite", "char_player_cast"],
            }
        ),
        encoding="utf-8",
    )

    context = read_visual_context(preflight)

    assert context["asset_visual_review_state"] == "final_visual_blocked"
    assert context["asset_placeholder_keys"] == ["bobber_basic_bite", "char_player_cast"]
    assert "temporary fallback" in context["visual_review_note"]


def test_build_suggestion_includes_preflight_visual_context_before_first_session(tmp_path: Path) -> None:
    report = build_suggestion(
        tmp_path / "missing.jsonl",
        tmp_path / "reviews.jsonl",
        {
            "asset_visual_review_state": "final_visual_blocked",
            "asset_placeholder_keys": ["bobber_basic_bite"],
            "visual_review_note": "Final visual polish is blocked by placeholder assets; score visual as temporary fallback only.",
        },
    )
    _, md_path = write_reports(report, tmp_path / "suggestion.json")
    text = md_path.read_text(encoding="utf-8")

    assert report["asset_visual_review_state"] == "final_visual_blocked"
    assert report["asset_placeholder_keys"] == ["bobber_basic_bite"]
    assert "temporary fallback" in report["visual_review_note"]
    assert "Visual Review Context" in text
    assert "bobber_basic_bite" in text


def test_write_suggestion_report_includes_session_coaching(tmp_path: Path) -> None:
    telemetry = tmp_path / "sessions.jsonl"
    telemetry.write_text(
        json.dumps(
            {
                "source": "real_input",
                "fish_id": "붕어",
                "result": "failed",
                "fail_reason": "slack_lost",
                "practice_focus": "느슨 라벨에서 짧게 감기",
                "review_metric": "slack_time과 짧은 릴 반응",
            },
            ensure_ascii=False,
        )
        + "\n",
        encoding="utf-8",
    )

    report = build_suggestion(telemetry, tmp_path / "reviews.jsonl")
    _, md_path = write_reports(report, tmp_path / "suggestion.json")

    text = md_path.read_text(encoding="utf-8")
    assert "Session Coaching" in text
    assert "Practice: 느슨 라벨에서 짧게 감기" in text
    assert "Observe: slack_time과 짧은 릴 반응" in text


def test_suggestion_includes_failure_diagnostic_for_target_session(tmp_path: Path) -> None:
    telemetry = tmp_path / "sessions.jsonl"
    telemetry.write_text(
        "\n".join(
            [
                json.dumps(
                    {
                        "source": "real_input",
                        "fish_id": "청줄돔",
                        "result": "failed",
                        "fail_reason": "line_break",
                        "fight_duration": 11.0,
                        "max_tension": 118.0,
                        "slack_time": 0.1,
                        "danger_reel_time": 1.3,
                        "risk_cue_time": 3.5,
                        "feedback_action_key": "release_reel_reduce_drag",
                        "feedback_controls": "좌클릭 release,휠↓",
                    },
                    ensure_ascii=False,
                ),
                json.dumps(
                    {
                        "source": "real_input",
                        "fish_id": "청줄돔",
                        "result": "failed",
                        "fail_reason": "line_break",
                        "fight_duration": 12.0,
                        "max_tension": 116.0,
                        "slack_time": 0.2,
                        "danger_reel_time": 1.1,
                        "risk_cue_time": 2.8,
                        "feedback_action_key": "release_reel_reduce_drag",
                        "feedback_controls": "좌클릭 release,휠↓",
                    },
                    ensure_ascii=False,
                ),
            ]
        )
        + "\n",
        encoding="utf-8",
    )

    report = build_suggestion(telemetry, tmp_path / "reviews.jsonl")
    _, md_path = write_reports(report, tmp_path / "suggestion.json")

    assert report["failure_diagnostic"]["fail_reason"] == "line_break"
    assert report["failure_diagnostic"]["count"] == 2
    assert report["failure_diagnostic"]["top_feedback_action"] == "release_reel_reduce_drag"
    assert "release/drag-down cue" in report["failure_diagnostic"]["tuning_action"]
    assert any("Failure diagnostic" in item for item in report["observation_points"])
    text = md_path.read_text(encoding="utf-8")
    assert "Failure Diagnostic" in text
    assert "line_break" in text
    assert "release_reel_reduce_drag" in text
    assert "next tuning action" in text


def test_build_suggestion_targets_first_unreviewed_session(tmp_path: Path) -> None:
    telemetry = tmp_path / "sessions.jsonl"
    telemetry.write_text(
        "\n".join(
            [
                json.dumps({"source": "real_input", "fish_id": "송사리", "fish_pattern": "steady", "result": "caught", "feedback": "수족관 탭에서 V 전시"}),
                json.dumps({"source": "real_input", "fish_id": "붕어", "fish_pattern": "dash", "result": "failed", "fail_reason": "missed_hookset"}),
                json.dumps({"source": "real_input", "fish_id": "메기", "fish_pattern": "dive", "result": "caught", "feedback": "수족관 탭에서 V 전시"}),
            ]
        )
        + "\n",
        encoding="utf-8",
    )
    reviews = tmp_path / "reviews.jsonl"
    reviews.write_text(json.dumps({"review_session_index": 1, "note": "done"}) + "\n", encoding="utf-8")

    report = build_suggestion(telemetry, reviews)

    assert report["reviewed_session_indices"] == [1]
    assert report["unreviewed_session_indices"] == [2, 3]
    assert report["review_debt"] == 2
    assert [item["session_index"] for item in report["review_queue"]] == [2, 3]
    assert report["review_queue"][0]["result"] == "failed"
    assert "--review-session-index 2" in report["review_queue"][0]["command"]
    assert report["target_real_input_index"] == 2
    assert "--review-session-index 2" in report["suggested_command"]
    assert "붕어" in report["suggested_note"]


def test_review_queue_items_summarizes_unreviewed_sessions_with_commands() -> None:
    sessions = [
        {"fish_id": "송사리", "fish_pattern": "steady", "result": "caught", "feedback": "수족관 탭에서 V 전시"},
        {"fish_id": "붕어", "fish_pattern": "dash", "result": "failed", "fail_reason": "missed_hookset"},
        {"fish_id": "메기", "fish_pattern": "dive", "result": "caught", "feedback": "수족관 탭에서 V 전시", "practice_focus": "잠수 대응"},
    ]

    queue = review_queue_items(sessions, {1})

    assert [item["session_index"] for item in queue] == [2, 3]
    assert queue[0]["checks"]["cue"] == "fail"
    assert queue[0]["result"] == "failed"
    assert "붕어" in queue[0]["note"]
    assert "--review-session-index 2" in queue[0]["command"]
    assert queue[1]["practice_focus"] == "잠수 대응"


def test_build_suggestion_runs_new_playtest_when_all_sessions_reviewed(tmp_path: Path) -> None:
    telemetry = tmp_path / "sessions.jsonl"
    telemetry.write_text(
        json.dumps({"source": "real_input", "fish_id": "붕어", "result": "caught"}) + "\n",
        encoding="utf-8",
    )
    reviews = tmp_path / "reviews.jsonl"
    reviews.write_text(json.dumps({"review_session_index": 1}) + "\n", encoding="utf-8")

    report = build_suggestion(telemetry, reviews)

    assert report["action"] == "all_real_input_sessions_reviewed"
    assert report["unreviewed_session_indices"] == []
    assert report["linked_review_count"] == 1
    assert report["remaining_linked_reviews"] == 4
    assert report["review_debt"] == 0
    assert report["required_action"] == "All current real-input sessions have reviews; play the next real-input session."
    assert report["suggested_command"] == 'python tools\\playtest_cycle.py --clean-instances --watch --review-note "<플레이 후 관찰>"'
    assert report["next_play_command"] == 'python tools\\playtest_cycle.py --clean-instances --watch --review-note "<플레이 후 관찰>"'
    assert report["record_review_command"] == ""


def test_select_review_target_returns_first_missing_index() -> None:
    index, session = select_review_target([{"fish_id": "a"}, {"fish_id": "b"}], {1})

    assert index == 2
    assert session == {"fish_id": "b"}


def test_observation_points_call_out_fight_risk_labels() -> None:
    points = observation_points(
        {
            "source": "real_input",
            "result": "failed",
            "fail_reason": "slack_lost",
            "fish_pattern": "dash",
            "max_tension": 101,
            "tension_danger_time": 1.3,
            "risk_cue_time": 4.2,
            "line_out_warning_time": 0.7,
            "strike_window_time": 0.5,
            "slack_time": 1.2,
            "max_line_out_ratio": 0.72,
            "strike_attempts": 2,
            "perfect_hits": 1,
            "hookset_quality": "late",
            "hookset_window_remaining": 0.12,
            "feedback": "짧게 감고 장력을 회복",
        }
    )

    joined = "\n".join(points)
    assert "slack_lost" in joined
    assert "dash" in joined
    assert "위험" in joined
    assert "1.3s" in joined
    assert "4.2s" in joined
    assert "느슨" in joined
    assert "풀림" in joined
    assert "0.7s" in joined
    assert "타격" in joined
    assert "0.5s" in joined
    assert "1/2" in joined
    assert "late" in joined


def test_review_rubric_tails_failed_session_context() -> None:
    rubric = review_rubric(
        {
            "source": "real_input",
            "result": "failed",
            "fail_reason": "line_break",
            "fish_pattern": "erratic",
            "hookset_quality": "late",
        }
    )

    assert "line_break" in rubric["result"]
    assert "erratic" in rubric["pattern"]
    assert "late" in rubric["cue"]
    assert "failed before exhibition" in rubric["aquarium"]
