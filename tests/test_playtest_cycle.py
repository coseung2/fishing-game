from __future__ import annotations

import json
from pathlib import Path

from tools import playtest_cycle


def write_json(path: Path, payload: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(payload), encoding="utf-8")


def test_build_cycle_report_prefers_review_command(tmp_path: Path) -> None:
    reports = tmp_path / "reports"
    write_json(
        reports / "manual_playtest_preflight.json",
        {"ready_to_launch": True, "status": "READY_TO_LAUNCH", "watch_command": "python tools\\watch_manual_playtest.py --launch --timeout 900"},
    )
    write_json(
        reports / "manual_playtest_watch.json",
        {"new_real_input_sessions": 1, "timed_out": False, "review_debt": 1},
    )
    write_json(
        reports / "manual_review_command_suggestion.json",
        {
            "suggested_command": "python tools\\run_manual_playtest.py --no-launch --score input_responsiveness=4 --review-note \"good\"",
            "record_suggested_review_command": "python tools\\record_suggested_review.py --note \"what you observed\"",
            "review_debt": 1,
            "remaining_real_input_sessions": 4,
            "remaining_linked_reviews": 5,
        },
    )

    report = playtest_cycle.build_cycle_report([], mode="watch", timeout=1, interval=0.1, reports_dir=reports)

    assert report["status"] == "REVIEW_REQUIRED"
    assert report["new_real_input_sessions"] == 1
    assert "record_suggested_review.py" in report["next_action"]
    assert report["remaining_real_input_sessions"] == 4


def test_write_reports_creates_json_and_markdown(tmp_path: Path) -> None:
    output = tmp_path / "reports" / "playtest_cycle.json"
    report = {
        "generated_at": "2026-05-27T01:00:00",
        "mode": "preflight",
        "status": "READY_TO_WATCH",
        "passed": True,
        "ready_to_launch": True,
        "new_real_input_sessions": 0,
        "review_debt": 0,
        "remaining_real_input_sessions": 5,
        "remaining_linked_reviews": 5,
        "timed_out": False,
        "duplicate_godot_instances": 0,
        "next_action": "python tools\\playtest_cycle.py --watch",
        "steps": [{"command": ["python", "tools/manual_playtest_preflight.py", "--refresh"], "passed": True}],
        "failed_steps": [],
        "review_command": "",
        "short_review_command": "",
        "watch_command": "python tools\\watch_manual_playtest.py --launch --timeout 900",
    }

    json_path, md_path = playtest_cycle.write_reports(report, output)

    assert json_path.exists()
    assert md_path.exists()
    assert "READY_TO_WATCH" in md_path.read_text(encoding="utf-8")


def test_run_cycle_skips_watch_when_preflight_not_ready(monkeypatch, tmp_path: Path) -> None:
    reports = tmp_path / "reports"
    output = reports / "playtest_cycle.json"
    commands: list[list[str]] = []
    monkeypatch.setattr(playtest_cycle, "REPORTS", reports)
    monkeypatch.setattr(playtest_cycle, "DEFAULT_OUTPUT", output)

    def fake_run_step(command: list[str]) -> dict:
        commands.append(command)
        write_json(reports / "manual_playtest_preflight.json", {"ready_to_launch": False, "status": "REVIEW_REQUIRED"})
        return {"command": command, "returncode": 1, "passed": False, "stdout": "", "stderr": "review required"}

    report = playtest_cycle.run_cycle(
        mode="watch",
        timeout=1,
        interval=0.1,
        clean_instances=False,
        strict_watch=False,
        output=output,
        run_step=fake_run_step,
    )

    assert report["passed"] is True
    assert report["status"] == "REVIEW_REQUIRED"
    assert len(commands) == 1
    assert "manual_playtest_preflight.py" in " ".join(commands[0])
    assert not any("watch_manual_playtest.py" in " ".join(command) for command in commands)


def test_run_cycle_runs_watch_after_ready_preflight(monkeypatch, tmp_path: Path) -> None:
    reports = tmp_path / "reports"
    output = reports / "playtest_cycle.json"
    commands: list[list[str]] = []
    monkeypatch.setattr(playtest_cycle, "REPORTS", reports)
    monkeypatch.setattr(playtest_cycle, "DEFAULT_OUTPUT", output)

    def fake_run_step(command: list[str]) -> dict:
        commands.append(command)
        text = " ".join(command)
        if "manual_playtest_preflight.py" in text:
            write_json(reports / "manual_playtest_preflight.json", {"ready_to_launch": True, "status": "READY_TO_LAUNCH"})
        if "watch_manual_playtest.py" in text:
            write_json(reports / "manual_playtest_watch.json", {"new_real_input_sessions": 1, "timed_out": False})
            write_json(
                reports / "manual_review_command_suggestion.json",
                {
                    "suggested_command": "python tools\\run_manual_playtest.py --no-launch --score input_responsiveness=4 --review-note \"ok\"",
                    "record_suggested_review_command": "python tools\\record_suggested_review.py --note \"ok\"",
                },
            )
        return {"command": command, "returncode": 0, "passed": True, "stdout": "", "stderr": ""}

    report = playtest_cycle.run_cycle(
        mode="watch",
        timeout=1,
        interval=0.1,
        clean_instances=True,
        strict_watch=True,
        output=output,
        run_step=fake_run_step,
    )

    command_text = "\n".join(" ".join(command) for command in commands)
    assert "ensure_single_godot_instance.py" in command_text
    assert "manual_playtest_preflight.py" in command_text
    assert "watch_manual_playtest.py" in command_text
    assert "--strict" in command_text
    assert report["status"] == "REVIEW_REQUIRED"


def test_run_cycle_records_review_note_after_new_session(monkeypatch, tmp_path: Path) -> None:
    reports = tmp_path / "reports"
    output = reports / "playtest_cycle.json"
    commands: list[list[str]] = []
    monkeypatch.setattr(playtest_cycle, "REPORTS", reports)
    monkeypatch.setattr(playtest_cycle, "DEFAULT_OUTPUT", output)

    def fake_run_step(command: list[str]) -> dict:
        commands.append(command)
        text = " ".join(command)
        if "manual_playtest_preflight.py" in text:
            write_json(reports / "manual_playtest_preflight.json", {"ready_to_launch": True, "status": "READY_TO_LAUNCH"})
        if "watch_manual_playtest.py" in text:
            write_json(reports / "manual_playtest_watch.json", {"new_real_input_sessions": 1, "timed_out": False})
            write_json(
                reports / "manual_review_command_suggestion.json",
                {
                    "suggested_command": "python tools\\run_manual_playtest.py --no-launch --score input_responsiveness=4 --review-note \"ok\"",
                    "record_suggested_review_command": "python tools\\record_suggested_review.py --note \"ok\"",
                    "review_debt": 1,
                },
            )
        if "record_suggested_review.py" in text:
            assert "bite cue readable" in text
            write_json(reports / "record_suggested_review.json", {"status": "RECORDED", "passed": True})
        if "refresh_goal_reports.py" in text:
            write_json(
                reports / "manual_review_command_suggestion.json",
                {
                    "suggested_command": "python tools\\run_manual_playtest.py --require-review-before-launch --assert-new",
                    "record_suggested_review_command": "",
                    "review_debt": 0,
                    "remaining_real_input_sessions": 4,
                    "remaining_linked_reviews": 4,
                },
            )
        return {"command": command, "returncode": 0, "passed": True, "stdout": "", "stderr": ""}

    report = playtest_cycle.run_cycle(
        mode="watch",
        timeout=1,
        interval=0.1,
        clean_instances=False,
        strict_watch=False,
        output=output,
        review_note="bite cue readable",
        run_step=fake_run_step,
    )

    command_text = "\n".join(" ".join(command) for command in commands)
    assert "watch_manual_playtest.py" in command_text
    assert "record_suggested_review.py" in command_text
    assert "refresh_goal_reports.py" in command_text
    assert report["recorded_review_status"] == "RECORDED"
    assert report["review_debt"] == 0


def test_run_cycle_skips_auto_review_for_placeholder_note(monkeypatch, tmp_path: Path) -> None:
    reports = tmp_path / "reports"
    output = reports / "playtest_cycle.json"
    commands: list[list[str]] = []
    monkeypatch.setattr(playtest_cycle, "REPORTS", reports)
    monkeypatch.setattr(playtest_cycle, "DEFAULT_OUTPUT", output)

    def fake_run_step(command: list[str]) -> dict:
        commands.append(command)
        text = " ".join(command)
        if "manual_playtest_preflight.py" in text:
            write_json(reports / "manual_playtest_preflight.json", {"ready_to_launch": True, "status": "READY_TO_LAUNCH"})
        if "watch_manual_playtest.py" in text:
            write_json(reports / "manual_playtest_watch.json", {"new_real_input_sessions": 1, "timed_out": False})
            write_json(
                reports / "manual_review_command_suggestion.json",
                {
                    "record_suggested_review_command": "python tools\\record_suggested_review.py --note \"<실제 관찰 노트로 교체>\"",
                    "review_debt": 1,
                },
            )
        if "record_suggested_review.py" in text:
            raise AssertionError("placeholder note should not invoke record_suggested_review.py")
        return {"command": command, "returncode": 0, "passed": True, "stdout": "", "stderr": ""}

    report = playtest_cycle.run_cycle(
        mode="watch",
        timeout=1,
        interval=0.1,
        clean_instances=False,
        strict_watch=False,
        output=output,
        review_note="<플레이 후 관찰>",
        run_step=fake_run_step,
    )

    command_text = "\n".join(" ".join(command) for command in commands)
    assert "watch_manual_playtest.py" in command_text
    assert "record_suggested_review.py" not in command_text
    assert report["auto_review_skipped"] is True
    assert report["recorded_review_status"] == ""
    assert "record_suggested_review.py" in report["next_action"]
