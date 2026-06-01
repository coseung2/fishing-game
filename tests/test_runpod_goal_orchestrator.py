from __future__ import annotations

import json
from pathlib import Path

from tools.runpod_goal_orchestrator import orchestrate, write_reports


def test_orchestrator_is_dry_run_by_default(monkeypatch) -> None:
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

    monkeypatch.setattr("tools.runpod_goal_orchestrator.run_command", fake_run_command)

    report = orchestrate()

    assert report["passed"] is True
    start_command = next(command for command in commands if "start_runpod_pod.py" in " ".join(command))
    assert "--apply" not in start_command
    assert "dry-run" in report["cost_guard"]
    names = [step["name"] for step in report["steps"]]
    assert names.index("build_runpod_operator_checklist_prepack") < names.index("export_runpod_upload_pack")
    assert names.index("export_runpod_upload_pack") < names.index("validate_runpod_upload_pack")


def test_orchestrator_apply_start_is_explicit(monkeypatch) -> None:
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

    monkeypatch.setattr("tools.runpod_goal_orchestrator.run_command", fake_run_command)

    report = orchestrate(apply_start=True, wait_attempts=3, wait_interval=0.5, strict_object_info=True, pod_id="pod1", confirm_cost=True)

    start_command = next(command for command in commands if "start_runpod_pod.py" in " ".join(command))
    wait_command = next(command for command in commands if "wait_for_runpod_comfyui.py" in " ".join(command))
    assert "--apply" in start_command
    assert "--confirm-cost" in start_command
    assert "--pod-id" in start_command
    assert "pod1" in start_command
    assert "--strict-object-info" in wait_command
    assert report["wait_attempts"] == 3
    assert report["wait_interval"] == 0.5
    assert report["pod_id"] == "pod1"
    assert report["confirm_cost"] is True
    assert report["resolved_pod_id"] == "pod1"


def test_write_orchestrator_report(tmp_path: Path) -> None:
    report = {
        "generated_at": "2026-05-26T00:00:00",
        "apply_start": False,
        "wait_attempts": 1,
        "wait_interval": 0.0,
        "strict_object_info": False,
        "pod_id": "",
        "resolved_pod_id": "pod1",
        "passed": True,
        "confirm_cost": False,
        "cost_guard": "Pod start is dry-run unless --apply-start and --confirm-cost are both explicitly provided.",
        "upload_pack": "runpod_upload_pack.zip",
        "steps": [
            {
                "name": "validate_runpod_upload_pack",
                "command": ["python", "tools/validate_runpod_upload_pack.py"],
                "returncode": 0,
                "passed": True,
                "required": True,
                "stdout": "ok",
                "stderr": "",
            }
        ],
    }

    json_path, md_path = write_reports(report, tmp_path / "orchestrator.json")

    assert json.loads(json_path.read_text(encoding="utf-8"))["passed"] is True
    text = md_path.read_text(encoding="utf-8")
    assert "RunPod Goal Orchestrator" in text
    assert "validate_runpod_upload_pack" in text
    assert "--apply-start" in text
    assert "--confirm-cost" in text
    assert "receive_runpod_assets.py" in text
    assert "manual_playtest_preflight.py --refresh" in text
    assert text.find("receive_runpod_assets.py") < text.find("manual_playtest_preflight.py --refresh")
    assert "runpod_to_godot_assets.py" not in text
