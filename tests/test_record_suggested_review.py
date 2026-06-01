from __future__ import annotations

import json
from pathlib import Path

from tools import record_suggested_review


def write_json(path: Path, payload: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(payload), encoding="utf-8")


def suggestion_payload() -> dict:
    return {
        "action": "review_unreviewed_real_input_session",
        "real_input_sessions": 2,
        "target_real_input_index": 2,
        "latest_real_input_index": 2,
        "review_debt": 1,
        "remaining_real_input_sessions": 3,
        "remaining_linked_reviews": 4,
        "suggested_scores": {
            "input": 4,
            "readability": 3,
            "fight": 4,
            "reward": 3,
            "aquarium": 3,
            "visual": 4,
        },
        "suggested_checks": {
            "cast": "pass",
            "hud": "pass",
            "tackle": "pass",
            "cue": "fail",
            "pattern": "pass",
            "result": "pass",
            "aquarium": "na",
            "reward": "na",
        },
        "suggested_note": "붕어 failed:missed_hookset; cue late",
    }


def test_record_suggested_review_builds_safe_command(tmp_path: Path) -> None:
    suggestion = tmp_path / "reports" / "manual_review_command_suggestion.json"
    output = tmp_path / "reports" / "record_suggested_review.json"
    commands: list[list[str]] = []
    write_json(suggestion, suggestion_payload())
    write_json(suggestion.parent / "playtest_telemetry_summary.json", {"sessions": 2})

    def fake_run(command: list[str]) -> dict:
        commands.append(command)
        return {"command": command, "returncode": 0, "passed": True, "stdout": "ok", "stderr": ""}

    report = record_suggested_review.record_suggested_review(
        suggestion_path=suggestion,
        output=output,
        note="hookset cue looked late",
        accept_suggested_note=False,
        score_override="",
        check_override="",
        replace_review=False,
        allow_duplicate_review=False,
        dry_run=False,
        run_step=fake_run,
    )

    assert report["status"] == "RECORDED"
    assert report["passed"] is True
    assert len(commands) == 1
    text = " ".join(commands[0])
    assert "run_manual_playtest.py" in text
    assert "--no-launch" in text
    assert "--review-session-index 2" in text
    assert "input=4" in text
    assert "cue=fail" in text
    assert "hookset cue looked late" in text
    assert output.exists()
    assert output.with_suffix(".md").exists()


def test_record_suggested_review_requires_note_for_real_review(tmp_path: Path) -> None:
    suggestion = tmp_path / "reports" / "manual_review_command_suggestion.json"
    output = tmp_path / "reports" / "record_suggested_review.json"
    write_json(suggestion, suggestion_payload())
    write_json(suggestion.parent / "playtest_telemetry_summary.json", {"sessions": 2})

    report = record_suggested_review.record_suggested_review(
        suggestion_path=suggestion,
        output=output,
        note="",
        accept_suggested_note=False,
        score_override="",
        check_override="",
        replace_review=False,
        allow_duplicate_review=False,
        dry_run=False,
        run_step=lambda command: {"command": command, "returncode": 0, "passed": True, "stdout": "", "stderr": ""},
    )

    assert report["status"] == "FAILED"
    assert report["passed"] is False
    assert "real observation" in report["next_action"]
    assert "review note is required" in output.with_suffix(".md").read_text(encoding="utf-8").lower()


def test_record_suggested_review_dry_run_uses_suggested_note_when_accepted(tmp_path: Path) -> None:
    suggestion = tmp_path / "reports" / "manual_review_command_suggestion.json"
    output = tmp_path / "reports" / "record_suggested_review.json"
    write_json(suggestion, suggestion_payload())
    write_json(suggestion.parent / "playtest_telemetry_summary.json", {"sessions": 2})

    report = record_suggested_review.record_suggested_review(
        suggestion_path=suggestion,
        output=output,
        note="",
        accept_suggested_note=True,
        score_override="input=5,readability=4,fight=4,reward=3,aquarium=3,visual=4",
        check_override="cast=pass,hud=pass,tackle=pass,cue=pass,pattern=pass,result=pass,aquarium=na,reward=na",
        replace_review=True,
        allow_duplicate_review=False,
        dry_run=True,
        run_step=lambda command: {"command": command, "returncode": 99, "passed": False, "stdout": "", "stderr": ""},
    )

    command_text = " ".join(report["command"])
    assert report["status"] == "DRY_RUN"
    assert report["passed"] is True
    assert report["note_source"] == "suggested"
    assert "--replace-review" in command_text
    assert "input=5" in command_text
    assert "cue=pass" in command_text


def test_record_suggested_review_rejects_placeholder_note_without_explicit_acceptance(tmp_path: Path) -> None:
    suggestion = tmp_path / "reports" / "manual_review_command_suggestion.json"
    output = tmp_path / "reports" / "record_suggested_review.json"
    write_json(suggestion, suggestion_payload())
    write_json(suggestion.parent / "playtest_telemetry_summary.json", {"sessions": 2})

    report = record_suggested_review.record_suggested_review(
        suggestion_path=suggestion,
        output=output,
        note="<플레이 후 관찰>",
        accept_suggested_note=False,
        score_override="",
        check_override="",
        replace_review=False,
        allow_duplicate_review=False,
        dry_run=True,
        run_step=lambda command: {"command": command, "returncode": 99, "passed": False, "stdout": "", "stderr": ""},
    )

    assert report["status"] == "FAILED"
    assert report["passed"] is False
    assert report["note_source"] == "placeholder_rejected"
    assert report["command"] == []
    assert "Replace the placeholder" in report["next_action"]
    assert "real review note is required" in output.with_suffix(".md").read_text(encoding="utf-8").lower()


def test_record_suggested_review_accepts_placeholder_only_with_explicit_suggested_note(tmp_path: Path) -> None:
    suggestion = tmp_path / "reports" / "manual_review_command_suggestion.json"
    output = tmp_path / "reports" / "record_suggested_review.json"
    write_json(suggestion, suggestion_payload())
    write_json(suggestion.parent / "playtest_telemetry_summary.json", {"sessions": 2})

    report = record_suggested_review.record_suggested_review(
        suggestion_path=suggestion,
        output=output,
        note="<플레이 후 관찰>",
        accept_suggested_note=True,
        score_override="",
        check_override="",
        replace_review=False,
        allow_duplicate_review=False,
        dry_run=True,
        run_step=lambda command: {"command": command, "returncode": 99, "passed": False, "stdout": "", "stderr": ""},
    )

    command_text = " ".join(report["command"])
    assert report["status"] == "DRY_RUN"
    assert report["note_source"] == "suggested"
    assert "붕어 failed:missed_hookset; cue late" in command_text
    assert "<플레이 후 관찰>" not in command_text


def test_record_suggested_review_refuses_stale_suggestion(tmp_path: Path) -> None:
    suggestion = tmp_path / "reports" / "manual_review_command_suggestion.json"
    output = tmp_path / "reports" / "record_suggested_review.json"
    commands: list[list[str]] = []
    write_json(suggestion, suggestion_payload())
    write_json(suggestion.parent / "playtest_telemetry_summary.json", {"sessions": 3})

    report = record_suggested_review.record_suggested_review(
        suggestion_path=suggestion,
        output=output,
        note="review after real play",
        accept_suggested_note=False,
        score_override="",
        check_override="",
        replace_review=False,
        allow_duplicate_review=False,
        dry_run=False,
        run_step=lambda command: commands.append(command) or {"command": command, "returncode": 0, "passed": True, "stdout": "", "stderr": ""},
    )

    assert report["status"] == "STALE_SUGGESTION"
    assert report["passed"] is False
    assert report["command"] == []
    assert commands == []
    assert report["suggestion_real_input_sessions"] == 2
    assert report["telemetry_real_input_sessions"] == 3
    assert report["suggestion_fresh"] is False
    assert "Suggestion fresh: NO" in output.with_suffix(".md").read_text(encoding="utf-8")


def test_record_suggested_review_noops_when_no_review_target(tmp_path: Path) -> None:
    suggestion = tmp_path / "reports" / "manual_review_command_suggestion.json"
    output = tmp_path / "reports" / "record_suggested_review.json"
    write_json(
        suggestion,
        {
            "action": "run_real_input_playtest",
            "required_action": "Play one real-input session before recording score/check review data.",
        },
    )

    report = record_suggested_review.record_suggested_review(
        suggestion_path=suggestion,
        output=output,
        note="",
        accept_suggested_note=False,
        score_override="",
        check_override="",
        replace_review=False,
        allow_duplicate_review=False,
        dry_run=False,
        run_step=lambda command: {"command": command, "returncode": 99, "passed": False, "stdout": "", "stderr": ""},
    )

    assert report["status"] == "NO_REVIEW_TARGET"
    assert report["passed"] is True
    assert report["command"] == []
