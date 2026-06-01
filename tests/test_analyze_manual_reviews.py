from __future__ import annotations

import json
from pathlib import Path

from tools.analyze_manual_reviews import read_reviews, summarize_reviews, write_reports


def test_summarize_manual_reviews_reports_low_scores(tmp_path: Path) -> None:
    path = tmp_path / "reviews.jsonl"
    path.write_text(
        "\n".join(
            [
                json.dumps({"review_session_index": 1, "scores": {"input_responsiveness": 3, "visual_polish": 2}, "note": "input okay, visuals rough"}),
                json.dumps({"review_session_index": 1, "scores": {"input_responsiveness": 4, "visual_polish": 2}, "checks": {"tackle": "fail", "cue": "pass"}, "note": "placeholder assets", "practice_focus": "느슨 라벨에서 짧게 감기", "review_metric": "slack_time", "feedback_action_key": "short_reel_recover_slack", "asset_visual_review_state": "final_visual_blocked", "asset_placeholder_keys": ["bobber_basic_bite", "char_player_cast"]}),
            ]
        )
        + "\n",
        encoding="utf-8",
    )

    summary = summarize_reviews(read_reviews(path))

    assert summary["reviews"] == 2
    assert summary["averages"]["input_responsiveness"] == 3.5
    assert summary["averages"]["visual_polish"] == 2.0
    assert summary["score_counts"]["visual_polish"] == 1
    assert summary["provisional_visual_score_count"] == 1
    assert summary["provisional_visual_average"] == 2.0
    assert summary["low_scores"][0]["key"] == "visual_polish"
    assert summary["recent_notes"][-1] == "placeholder assets"
    assert summary["check_counts"]["tackle"]["fail"] == 1
    assert summary["check_coverage"]["tackle"]["total"] == 1
    assert summary["check_coverage"]["tackle"]["missing"] == 4
    assert not summary["checklist_sample_ready"]
    assert summary["reviewed_session_indices"] == [1]
    assert summary["duplicate_session_indices"] == [1]
    assert summary["failed_checks"][0]["key"] == "tackle"
    assert summary["practice_focus_counts"]["느슨 라벨에서 짧게 감기"] == 1
    assert summary["review_metric_counts"]["slack_time"] == 1
    assert summary["feedback_action_counts"]["short_reel_recover_slack"] == 1
    assert summary["asset_visual_state_counts"]["final_visual_blocked"] == 1
    assert summary["asset_placeholder_key_counts"]["bobber_basic_bite"] == 1
    assert summary["review_gate"]["ready"] is False
    assert summary["review_gate"]["reviews_missing"] == 3
    assert summary["review_gate"]["note_sample_ready"] is False
    assert summary["review_gate"]["notes_missing"] == 3
    assert summary["review_gate"]["unique_reviewed_sessions_missing"] == 4
    assert summary["next_review_actions"]
    assert summary["next_focus"]
    assert any("placeholder sessions" in item for item in summary["next_focus"])
    assert any("excluded from final visual polish coverage" in item for item in summary["next_focus"])


def test_write_manual_review_summary(tmp_path: Path) -> None:
    summary = summarize_reviews([])
    json_path, md_path = write_reports(summary, tmp_path / "summary.json")

    assert json_path.exists()
    text = md_path.read_text(encoding="utf-8")
    assert "Manual Playtest Review Summary" in text
    assert "Checklist Coverage" in text
    assert "Session Review Links" in text
    assert "Review Gate" in text
    assert "Next Review Actions" in text
    assert "Coaching Coverage" in text
    assert "Visual Review Context" in text
    assert "cast: 0/5" in text
    assert "No qualitative reviews yet" in text


def test_write_manual_review_summary_includes_check_failures(tmp_path: Path) -> None:
    summary = summarize_reviews([
        {"checks": {"pattern": "fail", "reward": "na"}, "note": "pattern cue unclear"}
    ])

    _, md_path = write_reports(summary, tmp_path / "summary.json")

    text = md_path.read_text(encoding="utf-8")
    assert "Checklist Failures" in text
    assert "Checklist Coverage" in text
    assert "pattern" in text


def test_manual_review_checklist_sample_ready() -> None:
    reviews = []
    checks = {key: "pass" for key in ["cast", "hud", "tackle", "cue", "pattern", "result", "aquarium", "reward"]}
    scores = {
        "input_responsiveness": 4,
        "fishing_readability": 4,
        "fight_tension": 4,
        "reward_clarity": 4,
        "aquarium_motivation": 4,
        "visual_polish": 4,
    }
    for index in range(1, 6):
        reviews.append({"review_session_index": index, "checks": checks, "scores": scores, "note": f"session {index} felt readable"})

    summary = summarize_reviews(reviews)

    assert summary["checklist_sample_ready"]
    assert summary["missing_check_coverage"] == []
    assert summary["check_coverage"]["reward"]["total"] == 5
    assert summary["review_gate"]["note_sample_ready"]
    assert summary["review_gate"]["ready"]
    assert summary["next_review_actions"] == []


def test_manual_review_gate_requires_qualitative_notes() -> None:
    reviews = []
    checks = {key: "pass" for key in ["cast", "hud", "tackle", "cue", "pattern", "result", "aquarium", "reward"]}
    scores = {
        "input_responsiveness": 4,
        "fishing_readability": 4,
        "fight_tension": 4,
        "reward_clarity": 4,
        "aquarium_motivation": 4,
        "visual_polish": 4,
    }
    for index in range(1, 6):
        reviews.append({"review_session_index": index, "checks": checks, "scores": scores, "note": ""})

    summary = summarize_reviews(reviews)

    assert summary["reviews"] == 5
    assert summary["review_gate"]["score_sample_ready"]
    assert summary["review_gate"]["checklist_sample_ready"]
    assert summary["review_gate"]["session_link_sample_ready"]
    assert summary["review_gate"]["note_sample_ready"] is False
    assert summary["review_gate"]["ready"] is False
    assert any("qualitative review note" in item for item in summary["next_review_actions"])


def test_write_manual_review_summary_includes_session_links(tmp_path: Path) -> None:
    summary = summarize_reviews([
        {"review_session_index": 2, "checks": {"cast": "pass"}},
        {"review_session_index": 3, "checks": {"cast": "pass"}},
    ])

    _, md_path = write_reports(summary, tmp_path / "summary.json")

    text = md_path.read_text(encoding="utf-8")
    assert "reviewed real-input sessions: 2, 3" in text
    assert "duplicate session reviews: none" in text


def test_write_manual_review_summary_includes_coaching_counts(tmp_path: Path) -> None:
    summary = summarize_reviews([
        {
            "review_session_index": 1,
            "practice_focus": "찌가 잠길 때 훅셋",
            "review_metric": "hookset_window_remaining",
            "feedback_action_key": "hookset_on_bobber_spike",
        }
    ])

    _, md_path = write_reports(summary, tmp_path / "summary.json")

    text = md_path.read_text(encoding="utf-8")
    assert "Coaching Coverage" in text
    assert "찌가 잠길 때 훅셋: 1" in text
    assert "hookset_window_remaining: 1" in text
    assert "hookset_on_bobber_spike: 1" in text


def test_manual_review_summary_tracks_visual_blockers(tmp_path: Path) -> None:
    summary = summarize_reviews([
        {
            "review_session_index": 1,
            "scores": {"visual_polish": 2},
            "note": "sprite is fallback",
            "asset_visual_review_state": "final_visual_blocked",
            "asset_placeholder_keys": ["bobber_basic_bite"],
        }
    ])

    _, md_path = write_reports(summary, tmp_path / "summary.json")
    text = md_path.read_text(encoding="utf-8")

    assert summary["asset_visual_state_counts"]["final_visual_blocked"] == 1
    assert summary["asset_placeholder_key_counts"]["bobber_basic_bite"] == 1
    assert summary["score_counts"]["visual_polish"] == 0
    assert summary["provisional_visual_score_count"] == 1
    assert "visual_polish" not in summary["averages"]
    assert any("fallback/input feel reviews separate" in item for item in summary["next_focus"])
    assert "final_visual_blocked: 1" in text
    assert "bobber_basic_bite: 1" in text
    assert "provisional visual scores excluded" in text


def test_placeholder_visual_scores_do_not_open_final_review_gate() -> None:
    checks = {key: "pass" for key in ["cast", "hud", "tackle", "cue", "pattern", "result", "aquarium", "reward"]}
    reviews = []
    for index in range(1, 6):
        reviews.append(
            {
                "review_session_index": index,
                "checks": checks,
                "scores": {
                    "input_responsiveness": 4,
                    "fishing_readability": 4,
                    "fight_tension": 4,
                    "reward_clarity": 4,
                    "aquarium_motivation": 4,
                    "visual_polish": 4,
                },
                "note": f"session {index} fallback visual only",
                "asset_visual_review_state": "final_visual_blocked",
                "asset_placeholder_keys": ["bobber_basic_bite"],
            }
        )

    summary = summarize_reviews(reviews)

    assert summary["reviews"] == 5
    assert summary["score_counts"]["input_responsiveness"] == 5
    assert summary["score_counts"]["visual_polish"] == 0
    assert summary["provisional_visual_score_count"] == 5
    assert summary["review_gate"]["score_sample_ready"] is False
    assert summary["review_gate"]["ready"] is False
    assert any("visual_polish" in item for item in summary["next_review_actions"])
