from __future__ import annotations

import json
import threading
import time
from pathlib import Path

from tools.watch_manual_playtest import launch_godot, watch_for_session


def append_session(path: Path, source: str = "real_input", review_hint: str = "") -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("a", encoding="utf-8") as handle:
        handle.write(json.dumps({"source": source, "result": "caught", "fish_id": "test", "review_hint": review_hint}, ensure_ascii=False) + "\n")


def test_watch_manual_playtest_times_out_without_session(tmp_path: Path) -> None:
    telemetry = tmp_path / "playtest_sessions.jsonl"
    output = tmp_path / "reports" / "manual_playtest_watch.json"

    report = watch_for_session(telemetry, output, timeout=0, interval=0.25, refresh=False)

    assert report["new_real_input_sessions"] == 0
    assert report["timed_out"] is True
    assert report["refreshed"] is False
    assert report["telemetry_after"]["raw_sessions"] == 0
    assert report["timeout_diagnostics"]
    assert output.exists()
    assert output.with_suffix(".md").exists()


def test_watch_manual_playtest_detects_new_real_input_session(tmp_path: Path) -> None:
    telemetry = tmp_path / "playtest_sessions.jsonl"
    output = tmp_path / "reports" / "manual_playtest_watch.json"

    def delayed_write() -> None:
        time.sleep(0.2)
        append_session(telemetry)

    thread = threading.Thread(target=delayed_write)
    thread.start()
    try:
        report = watch_for_session(telemetry, output, timeout=3, interval=0.1, refresh=False)
    finally:
        thread.join(timeout=2)

    assert report["before_real_input_sessions"] == 0
    assert report["after_real_input_sessions"] == 1
    assert report["new_real_input_sessions"] == 1
    assert report["timed_out"] is False
    assert "Record the suggested linked qualitative review" in report["next_action"]
    assert report["telemetry_after"]["source_counts"]["real_input"] == 1


def test_watch_manual_playtest_recent_rows_include_review_hint(tmp_path: Path) -> None:
    telemetry = tmp_path / "playtest_sessions.jsonl"
    output = tmp_path / "reports" / "manual_playtest_watch.json"

    append_session(telemetry, review_hint="result/aquarium/reward 체크")

    report = watch_for_session(telemetry, output, timeout=0, interval=0.25, refresh=False)

    assert report["telemetry_after"]["recent_sessions"][-1]["review_hint"] == "result/aquarium/reward 체크"
    assert "review hint" in output.with_suffix(".md").read_text(encoding="utf-8")
    assert "result/aquarium/reward 체크" in output.with_suffix(".md").read_text(encoding="utf-8")


def test_watch_manual_playtest_explains_non_real_input_rows(tmp_path: Path) -> None:
    telemetry = tmp_path / "playtest_sessions.jsonl"
    output = tmp_path / "reports" / "manual_playtest_watch.json"

    def delayed_write() -> None:
        time.sleep(0.2)
        append_session(telemetry, source="smoke")

    thread = threading.Thread(target=delayed_write)
    thread.start()
    try:
        report = watch_for_session(telemetry, output, timeout=1, interval=0.1, refresh=False)
    finally:
        thread.join(timeout=2)

    assert report["new_real_input_sessions"] == 0
    assert report["timed_out"] is True
    assert report["telemetry_after"]["source_counts"]["smoke"] == 1
    assert any("source=real_input" in item for item in report["timeout_diagnostics"])


def test_watch_manual_playtest_refreshes_followup_reports(monkeypatch, tmp_path: Path) -> None:
    telemetry = tmp_path / "playtest_sessions.jsonl"
    output = tmp_path / "reports" / "manual_playtest_watch.json"
    commands: list[list[str]] = []

    append_session(telemetry)
    monkeypatch.setattr("tools.watch_manual_playtest.ROOT", tmp_path)

    def fake_run_command(command: list[str]) -> dict:
        commands.append(command)
        if "suggest_manual_review_command.py" in " ".join(command):
            suggestion = tmp_path / "reports" / "manual_review_command_suggestion.json"
            suggestion.parent.mkdir(parents=True, exist_ok=True)
            suggestion.write_text(
                json.dumps(
                    {
                        "suggested_command": "python tools\\run_manual_playtest.py --no-launch --score input=3 --review-note \"note\"",
                        "required_action": "Record review",
                        "target_real_input_index": 1,
                        "review_debt": 1,
                        "remaining_real_input_sessions": 4,
                        "remaining_linked_reviews": 5,
                        "next_gate_action": "Record the oldest unreviewed session before launching another playtest.",
                    }
                ),
                encoding="utf-8",
            )
        if "build_next_playtest_packet.py" in " ".join(command):
            packet = tmp_path / "reports" / "next_manual_playtest_packet.json"
            packet.parent.mkdir(parents=True, exist_ok=True)
            packet.write_text(json.dumps({"status": "REVIEW_REQUIRED", "safe_to_launch": False}), encoding="utf-8")
        return {"command": command, "returncode": 0, "passed": True, "stdout": "", "stderr": ""}

    monkeypatch.setattr("tools.watch_manual_playtest.run_command", fake_run_command)

    def delayed_write() -> None:
        time.sleep(0.2)
        append_session(telemetry)

    thread = threading.Thread(target=delayed_write)
    thread.start()
    try:
        report = watch_for_session(telemetry, output, timeout=3, interval=0.1, refresh=True)
    finally:
        thread.join(timeout=2)

    command_text = "\n".join(" ".join(command) for command in commands)
    assert "run_manual_playtest.py" in command_text
    assert "suggest_manual_review_command.py" in command_text
    assert "manual_playtest_preflight.py" in command_text
    assert "build_next_playtest_packet.py" in command_text
    assert "goal_dashboard.py" in command_text
    assert report["review_debt"] == 1
    assert report["remaining_real_input_sessions"] == 4
    assert report["packet_status"] == "REVIEW_REQUIRED"
    assert report["packet_safe_to_launch"] is False


def test_launch_godot_reports_missing_executable(tmp_path: Path) -> None:
    missing_godot = tmp_path / "MissingGodot.exe"
    project = tmp_path / "project"
    project.mkdir()
    (project / "project.godot").write_text("[application]\n", encoding="utf-8")

    report = launch_godot(missing_godot, project, force=True)

    assert report["launched"] is False
    assert "does not exist" in report["error"]
