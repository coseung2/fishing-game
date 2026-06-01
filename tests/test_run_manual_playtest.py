from __future__ import annotations

import json
import subprocess
import sys
from pathlib import Path

from tools.run_manual_playtest import unreviewed_real_input_indices


ROOT = Path(__file__).resolve().parents[1]


def test_unreviewed_real_input_indices_ignore_smoke_and_reviewed_sessions(tmp_path: Path) -> None:
    telemetry = tmp_path / "sessions.jsonl"
    telemetry.write_text(
        "\n".join(
            [
                json.dumps({"source": "smoke", "result": "caught"}),
                json.dumps({"source": "real_input", "result": "caught"}),
                json.dumps({"source": "real_input", "result": "failed"}),
                json.dumps({"source": "real_input", "result": "caught"}),
            ]
        )
        + "\n",
        encoding="utf-8",
    )
    reviews = tmp_path / "reviews.jsonl"
    reviews.write_text(
        json.dumps({"review_session_index": 2, "note": "reviewed second real session"}) + "\n",
        encoding="utf-8",
    )

    assert unreviewed_real_input_indices(telemetry, reviews) == [1, 3]


def test_unreviewed_real_input_indices_empty_when_all_reviewed(tmp_path: Path) -> None:
    telemetry = tmp_path / "sessions.jsonl"
    telemetry.write_text(
        "\n".join(
            [
                json.dumps({"source": "real_input", "result": "caught"}),
                json.dumps({"source": "real_input", "result": "caught"}),
            ]
        )
        + "\n",
        encoding="utf-8",
    )
    reviews = tmp_path / "reviews.jsonl"
    reviews.write_text(
        "\n".join(
            [
                json.dumps({"review_session_index": 1}),
                json.dumps({"review_session_index": 2}),
            ]
        )
        + "\n",
        encoding="utf-8",
    )

    assert unreviewed_real_input_indices(telemetry, reviews) == []


def test_manual_review_record_keeps_session_coaching_metadata(tmp_path: Path) -> None:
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
                "feedback_action_key": "short_reel_recover_slack",
                "feedback_controls": "좌클릭 short",
            },
            ensure_ascii=False,
        )
        + "\n",
        encoding="utf-8",
    )
    reviews = tmp_path / "reviews.jsonl"

    completed = subprocess.run(
        [
            sys.executable,
            str(ROOT / "tools" / "run_manual_playtest.py"),
            "--no-launch",
            "--telemetry",
            str(telemetry),
            "--review-output",
            str(reviews),
            "--summary-output",
            str(tmp_path / "summary.json"),
            "--run-output",
            str(tmp_path / "manual_run.json"),
            "--review-summary-output",
            str(tmp_path / "manual_review_summary.json"),
            "--polish-output",
            str(tmp_path / "polish_plan.json"),
            "--csv-output",
            str(tmp_path / "sessions.csv"),
            "--csv-report",
            str(tmp_path / "csv_report.json"),
            "--suggestion-output",
            str(tmp_path / "suggestion.json"),
            "--no-refresh-goal-reports",
            "--review-session-index",
            "1",
            "--score",
            "input=4,readability=3,fight=3,reward=3,aquarium=3,visual=2",
            "--check",
            "cast=pass,hud=pass,tackle=pass,cue=fail,pattern=na,result=pass,aquarium=na,reward=na",
            "--review-note",
            "slack warning was late",
        ],
        cwd=ROOT,
        check=True,
        capture_output=True,
        text=True,
    )

    assert completed.returncode == 0
    record = json.loads(reviews.read_text(encoding="utf-8").strip())
    assert record["practice_focus"] == "느슨 라벨에서 짧게 감기"
    assert record["review_metric"] == "slack_time과 짧은 릴 반응"
    assert record["feedback_action_key"] == "short_reel_recover_slack"
    assert record["feedback_controls"] == "좌클릭 short"
    report = json.loads((tmp_path / "manual_run.json").read_text(encoding="utf-8"))
    text = (tmp_path / "manual_run.md").read_text(encoding="utf-8")
    assert report["review_debt"] == 0
    assert report["remaining_linked_reviews"] == 4
    assert "Review debt: 0" in text
    assert "Remaining linked reviews: 4" in text
    assert "Next review gate action" in text


def test_manual_review_record_requires_note_when_scoring(tmp_path: Path) -> None:
    telemetry = tmp_path / "sessions.jsonl"
    telemetry.write_text(
        json.dumps({"source": "real_input", "fish_id": "붕어", "result": "caught"}, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )
    reviews = tmp_path / "reviews.jsonl"

    completed = subprocess.run(
        [
            sys.executable,
            str(ROOT / "tools" / "run_manual_playtest.py"),
            "--no-launch",
            "--telemetry",
            str(telemetry),
            "--review-output",
            str(reviews),
            "--summary-output",
            str(tmp_path / "summary.json"),
            "--run-output",
            str(tmp_path / "manual_run.json"),
            "--review-summary-output",
            str(tmp_path / "manual_review_summary.json"),
            "--polish-output",
            str(tmp_path / "polish_plan.json"),
            "--csv-output",
            str(tmp_path / "sessions.csv"),
            "--csv-report",
            str(tmp_path / "csv_report.json"),
            "--suggestion-output",
            str(tmp_path / "suggestion.json"),
            "--no-refresh-goal-reports",
            "--review-session-index",
            "1",
            "--score",
            "input=4,readability=3,fight=3,reward=3,aquarium=3,visual=2",
            "--check",
            "cast=pass,hud=pass,tackle=pass,cue=pass,pattern=na,result=pass,aquarium=na,reward=na",
        ],
        cwd=ROOT,
        capture_output=True,
        text=True,
    )

    assert completed.returncode == 2
    assert "non-empty --review-note is required" in completed.stderr
    assert not reviews.exists()


def test_manual_playtest_custom_outputs_do_not_touch_default_reports(tmp_path: Path) -> None:
    telemetry = tmp_path / "sessions.jsonl"
    telemetry.write_text(
        json.dumps({"source": "real_input", "fish_id": "붕어", "result": "caught"}, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )
    reviews = tmp_path / "reviews.jsonl"
    suggestion = tmp_path / "suggestion.json"

    completed = subprocess.run(
        [
            sys.executable,
            str(ROOT / "tools" / "run_manual_playtest.py"),
            "--no-launch",
            "--telemetry",
            str(telemetry),
            "--review-output",
            str(reviews),
            "--summary-output",
            str(tmp_path / "summary.json"),
            "--run-output",
            str(tmp_path / "manual_run.json"),
            "--review-summary-output",
            str(tmp_path / "manual_review_summary.json"),
            "--polish-output",
            str(tmp_path / "polish_plan.json"),
            "--csv-output",
            str(tmp_path / "sessions.csv"),
            "--csv-report",
            str(tmp_path / "csv_report.json"),
            "--suggestion-output",
            str(suggestion),
            "--no-refresh-goal-reports",
        ],
        cwd=ROOT,
        check=True,
        capture_output=True,
        text=True,
    )

    assert completed.returncode == 0
    assert suggestion.exists()
    parsed = json.loads(suggestion.read_text(encoding="utf-8"))
    assert parsed["telemetry"] == str(telemetry)
    assert parsed["reviews"] == str(reviews)


def test_manual_playtest_report_shows_review_debt_when_no_review_recorded(tmp_path: Path) -> None:
    telemetry = tmp_path / "sessions.jsonl"
    telemetry.write_text(
        json.dumps({"source": "real_input", "fish_id": "붕어", "result": "caught"}, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )
    reviews = tmp_path / "reviews.jsonl"

    completed = subprocess.run(
        [
            sys.executable,
            str(ROOT / "tools" / "run_manual_playtest.py"),
            "--no-launch",
            "--telemetry",
            str(telemetry),
            "--review-output",
            str(reviews),
            "--summary-output",
            str(tmp_path / "summary.json"),
            "--run-output",
            str(tmp_path / "manual_run.json"),
            "--review-summary-output",
            str(tmp_path / "manual_review_summary.json"),
            "--polish-output",
            str(tmp_path / "polish_plan.json"),
            "--csv-output",
            str(tmp_path / "sessions.csv"),
            "--csv-report",
            str(tmp_path / "csv_report.json"),
            "--suggestion-output",
            str(tmp_path / "suggestion.json"),
            "--no-refresh-goal-reports",
        ],
        cwd=ROOT,
        check=True,
        capture_output=True,
        text=True,
    )

    assert completed.returncode == 0
    report = json.loads((tmp_path / "manual_run.json").read_text(encoding="utf-8"))
    text = (tmp_path / "manual_run.md").read_text(encoding="utf-8")
    assert report["review_debt"] == 1
    assert report["remaining_linked_reviews"] == 5
    assert "Record the oldest unreviewed session" in report["next_review_gate_action"]
    assert "Review debt: 1" in text
    assert "remaining linked reviews: 5" in text
