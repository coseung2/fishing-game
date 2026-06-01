from __future__ import annotations

import json
from pathlib import Path

from tools.finalize_runpod_assets import selected_jobs, write_reports


def test_finalize_selected_jobs_filters_only() -> None:
    jobs = selected_jobs("bobber_basic_bite")

    assert [item["name"] for item in jobs] == ["bobber_basic_bite"]


def test_write_finalize_report(tmp_path: Path) -> None:
    report = {
        "generated_at": "2026-05-25T23:00:00",
        "applied": False,
        "strict_ready": False,
        "next_action": "Download/import missing raw PNG frames for: bobber.",
        "processed": [{"name": "fish", "returncode": None}],
        "skipped": [{"name": "bobber", "reason": "missing_raw_frames", "expected": "outputs/raw"}],
        "failed": [],
        "commands": [{"name": "fish", "command": ["python", "tool.py"]}],
        "vertical_asset_verification_passed": False,
        "vertical_asset_checks": [
            {"asset_key": "fish", "passed": True, "status": "ok", "source_type": "runpod_raw"},
            {"asset_key": "bobber", "passed": False, "status": "warning", "source_type": "placeholder"},
        ],
    }

    json_path, md_path = write_reports(report, tmp_path / "finalize.json")

    assert json.loads(json_path.read_text(encoding="utf-8"))["skipped"][0]["name"] == "bobber"
    text = md_path.read_text(encoding="utf-8")
    assert "RunPod Asset Finalize" in text
    assert "Vertical asset verification: FAIL" in text
    assert "Strict ready: NO" in text
    assert "Download/import missing raw PNG frames" in text
