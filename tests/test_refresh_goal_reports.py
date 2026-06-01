from __future__ import annotations

import json
from pathlib import Path

from tools.refresh_goal_reports import REPORT_STEPS, write_reports


def test_refresh_goal_report_order_accepts_incomplete_completion_audit() -> None:
    names = [item[0] for item in REPORT_STEPS]

    assert names[0] == "godot_asset_integration"
    assert names[-9:] == [
        "completion_audit",
        "runpod_start_approval_packet",
        "goal_dashboard_preflight_input",
        "manual_practice_plan",
        "manual_playtest_preflight",
        "goal_dashboard",
        "next_manual_playtest_packet",
        "goal_state_card",
        "goal_handoff_validation",
    ]
    assert names.index("manual_practice_plan") < names.index("manual_playtest_preflight")
    assert names.index("manual_practice_plan") < names.index("next_manual_playtest_packet")
    assert names.index("manual_practice_plan") < names.index("goal_state_card")
    completion = next(item for item in REPORT_STEPS if item[0] == "completion_audit")
    assert completion[2] == [0, 1]
    preflight = next(item for item in REPORT_STEPS if item[0] == "manual_playtest_preflight")
    assert preflight[2] == [0, 1]
    assert "--refresh" not in preflight[1]
    integration = next(item for item in REPORT_STEPS if item[0] == "godot_asset_integration")
    assert any("verify_godot_asset_integration.py" in part for part in integration[1])
    assert "--strict" in integration[1]


def test_write_refresh_report_renders_allowed_exit_codes(tmp_path: Path) -> None:
    report = {
        "generated_at": "2026-05-26T00:00:00",
        "passed": True,
        "note": "completion_audit exit 1 is accepted here while the full goal is still incomplete.",
        "steps": [
            {
                "name": "godot_asset_integration",
                "command": ["python", "tools/verify_godot_asset_integration.py", "--strict"],
                "returncode": 0,
                "allowed_exit_codes": [0],
                "passed": True,
                "stdout": "godot_asset_integration_json=reports/godot_asset_integration.json",
                "stderr": "",
            },
            {
                "name": "completion_audit",
                "command": ["python", "tools/completion_audit.py"],
                "returncode": 1,
                "allowed_exit_codes": [0, 1],
                "passed": True,
                "stdout": "completion_audit_json=reports/completion_audit.json",
                "stderr": "",
            },
            {
                "name": "goal_dashboard",
                "command": ["python", "tools/goal_dashboard.py"],
                "returncode": 0,
                "allowed_exit_codes": [0],
                "passed": True,
                "stdout": "goal_dashboard_json=reports/goal_dashboard.json",
                "stderr": "",
            },
        ],
    }

    json_path, md_path = write_reports(report, tmp_path / "goal_report_refresh.json")

    parsed = json.loads(json_path.read_text(encoding="utf-8"))
    text = md_path.read_text(encoding="utf-8")
    assert parsed["passed"] is True
    assert "Goal Report Refresh" in text
    assert "| completion_audit | PASS | 1 | 0, 1 |" in text
    assert "completion_audit exit 1 is accepted" in text
    assert "godot_asset_integration_json" in text
    assert "goal_dashboard_json" in text
