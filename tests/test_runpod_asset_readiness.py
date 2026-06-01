from __future__ import annotations

import json
from pathlib import Path

from tools.check_runpod_asset_readiness import build_report, write_reports


def test_runpod_asset_readiness_reports_jobs() -> None:
    report = build_report()

    assert report["ready_count"] + report["missing_count"] == len(report["jobs"])
    assert {item["name"] for item in report["jobs"]} >= {
        "fish_golden_carp_swim",
        "bobber_basic_bite",
        "aquarium_plant_idle",
        "char_player_cast",
    }
    assert all("workflow_exists" in item for item in report["jobs"])
    assert all("source_image" in item for item in report["jobs"])
    assert all("intended_frames" in item for item in report["jobs"])
    required_missing = {
        item["name"]: item
        for item in report["jobs"]
        if item["name"] in {"bobber_basic_bite", "aquarium_plant_idle", "char_player_cast"}
    }
    assert all("_v03_runpod_safe.json" in item["workflow"] for item in required_missing.values())


def test_write_runpod_asset_readiness_reports(tmp_path: Path) -> None:
    report = {
        "ready_count": 1,
        "missing_count": 1,
        "ready_assets": ["fish"],
        "missing_assets": ["bobber"],
        "jobs": [
            {
                "name": "fish",
                "ready": True,
                "raw_png_count": 17,
                "source_image": "source_fish.png",
                "intended_frames": 17,
                "intended_fps": 10,
                "workflow": "workflow.json",
                "workflow_exists": True,
                "next_action": "Process it.",
                "process_command": ["python", "tool.py", "--apply"],
            },
            {
                "name": "bobber",
                "ready": False,
                "raw_png_count": 0,
                "source_image": "source_bobber.png",
                "intended_frames": 17,
                "intended_fps": 10,
                "workflow": "missing.json",
                "workflow_exists": False,
                "next_action": "Generate it.",
                "process_command": [],
            },
        ],
    }

    json_path, md_path = write_reports(report, tmp_path / "readiness.json")

    assert json.loads(json_path.read_text(encoding="utf-8"))["missing_count"] == 1
    text = md_path.read_text(encoding="utf-8")
    assert "RunPod Asset Readiness" in text
    assert "source_fish.png" in text
    assert "RunPod Input Reminder" in text
    assert "*_v03_runpod_safe.json" in text
    assert "v02 sprite workflow" not in text
    assert "Ready Commands" in text
