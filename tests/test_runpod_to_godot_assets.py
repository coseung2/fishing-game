from __future__ import annotations

import json
import zipfile
from pathlib import Path

from tools.runpod_to_godot_assets import command_line, skipped_step, summarize_import_report, run_pipeline, write_reports


def test_command_line_quotes_paths_with_spaces() -> None:
    line = command_line(["python", "tools/script.py", "--source", "C:/tmp/runpod outputs"])

    assert '"C:/tmp/runpod outputs"' in line


def test_write_reports_includes_step_commands(tmp_path: Path) -> None:
    report = {
        "generated_at": "2026-05-25T00:00:00",
        "source": "downloaded",
        "source_type": "folder",
        "applied": False,
        "strict": False,
        "passed": True,
        "import_summary": {
            "missing_required": 3,
            "insufficient_required": 0,
            "missing_optional": 1,
            "required_assets": [
                {"asset_key": "bobber_basic_bite", "status": "missing", "matched": 0, "min_frames": 4, "workflow": "ltx_bobber_bite_i2v_v02_sprite.json", "next_action": "run bobber workflow"}
            ],
            "optional_assets": [
                {"asset_key": "fish_golden_carp_swim", "status": "missing", "matched": 0, "min_frames": 4, "workflow": "ltx_fish_swim_i2v_v02_sprite.json", "next_action": "optional"}
            ],
        },
        "steps": [
            {
                "name": "import_runpod_outputs",
                "command": ["python", "tools/import_runpod_outputs.py"],
                "returncode": 0,
                "passed": True,
                "required": False,
                "stdout": "ok",
                "stderr": "",
            }
        ],
    }

    json_path, md_path = write_reports(report, tmp_path / "runpod_to_godot_assets.json")

    assert json.loads(json_path.read_text(encoding="utf-8"))["passed"] is True
    md = md_path.read_text(encoding="utf-8")
    assert "RunPod To Godot Assets" in md
    assert "import_runpod_outputs" in md
    assert "Source type" in md
    assert "Required import missing: 3" in md
    assert "bobber_basic_bite" in md
    assert "ltx_bobber_bite_i2v_v02_sprite.json" in md
    assert "ltx_fish_swim_i2v_v02_sprite.json" in md
    assert "optional" in md


def test_write_reports_shows_skipped_steps(tmp_path: Path) -> None:
    report = {
        "generated_at": "2026-05-25T00:00:00",
        "source": "downloaded",
        "source_type": "folder",
        "applied": True,
        "strict": True,
        "passed": False,
        "import_summary": {},
        "steps": [
            skipped_step("finalize_runpod_assets", "strict import failed", required=True),
        ],
    }

    _, md_path = write_reports(report, tmp_path / "runpod_to_godot_assets.json")

    text = md_path.read_text(encoding="utf-8")
    assert "SKIP" in text
    assert "strict import failed" in text


def test_summarize_import_report_separates_required_and_optional() -> None:
    summary = summarize_import_report(
        {
            "ready_count": 1,
            "missing_count": 2,
            "insufficient_count": 1,
            "optional_missing_count": 1,
            "items": [
                {"asset_key": "bobber", "required": True, "status": "missing", "matched": 0, "min_frames": 4, "workflow": "bobber.json", "next_action": "run bobber"},
                {"asset_key": "fish", "required": False, "status": "ready", "matched": 4, "min_frames": 4, "workflow": "fish.json", "next_action": "ready"},
            ],
        }
    )

    assert summary["missing_required"] == 2
    assert summary["insufficient_required"] == 1
    assert summary["missing_optional"] == 1
    assert summary["required_assets"][0]["asset_key"] == "bobber"
    assert summary["required_assets"][0]["workflow"] == "bobber.json"
    assert summary["optional_assets"][0]["asset_key"] == "fish"
    assert summary["optional_assets"][0]["next_action"] == "ready"


def test_run_pipeline_includes_sprite_quality_step(monkeypatch, tmp_path: Path) -> None:
    commands: list[list[str]] = []

    def fake_run_command(command: list[str], required: bool = True) -> dict:
        commands.append(command)
        return {
            "command": command,
            "returncode": 0,
            "passed": True,
            "required": required,
            "stdout": "",
            "stderr": "",
        }

    monkeypatch.setattr("tools.runpod_to_godot_assets.run_command", fake_run_command)

    report = run_pipeline(tmp_path, apply=True, strict=True)

    assert report["passed"] is True
    assert any("inspect_sprite_quality.py" in " ".join(command) for command in commands)
    quality_command = next(command for command in commands if "inspect_sprite_quality.py" in " ".join(command))
    assert "--strict" in quality_command
    refresh_step = next(step for step in report["steps"] if step["name"] == "goal_report_refresh")
    assert refresh_step["required"] is False
    assert any("refresh_goal_reports.py" in " ".join(command) for command in commands)


def test_run_pipeline_strict_asset_handoff_can_pass_while_completion_audit_remains_blocked_in_refresh(monkeypatch, tmp_path: Path) -> None:
    def fake_run_command(command: list[str], required: bool = True) -> dict:
        command_text = " ".join(command)
        if "refresh_goal_reports.py" in command_text:
            return {
                "command": command,
                "returncode": 0,
                "passed": True,
                "required": required,
                "stdout": "goal_report_refresh_json=reports/goal_report_refresh.json",
                "stderr": "",
            }
        return {
            "command": command,
            "returncode": 0,
            "passed": True,
            "required": required,
            "stdout": "",
            "stderr": "",
        }

    monkeypatch.setattr("tools.runpod_to_godot_assets.run_command", fake_run_command)

    report = run_pipeline(tmp_path, apply=True, strict=True)

    assert report["passed"] is True
    refresh_step = next(step for step in report["steps"] if step["name"] == "goal_report_refresh")
    assert refresh_step["passed"] is True
    assert refresh_step["required"] is False


def test_run_pipeline_strict_import_failure_skips_followup(monkeypatch, tmp_path: Path) -> None:
    commands: list[list[str]] = []

    def fake_run_command(command: list[str], required: bool = True) -> dict:
        commands.append(command)
        return {
            "command": command,
            "returncode": 1,
            "passed": False,
            "required": required,
            "stdout": "",
            "stderr": "missing required",
        }

    monkeypatch.setattr("tools.runpod_to_godot_assets.run_command", fake_run_command)

    report = run_pipeline(tmp_path, apply=True, strict=True)

    assert report["passed"] is False
    assert len(commands) == 1
    assert "import_runpod_outputs.py" in " ".join(commands[0])
    assert all(step.get("skipped") for step in report["steps"][1:])


def test_run_pipeline_accepts_zip_source(monkeypatch, tmp_path: Path) -> None:
    zip_path = tmp_path / "download.zip"
    with zipfile.ZipFile(zip_path, "w") as archive:
        archive.writestr("ltx/bobber_bite/frame_0001.png", "fake")

    def fake_run_command(command: list[str], required: bool = True) -> dict:
        return {
            "command": command,
            "returncode": 0,
            "passed": True,
            "required": required,
            "stdout": "",
            "stderr": "",
        }

    monkeypatch.setattr("tools.runpod_to_godot_assets.run_command", fake_run_command)

    report = run_pipeline(zip_path, apply=False, strict=False)

    assert report["source_type"] == "zip"
    assert report["passed"] is True
