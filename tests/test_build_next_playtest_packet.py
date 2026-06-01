from __future__ import annotations

import json
from pathlib import Path

from tools.build_next_playtest_packet import build_packet, write_reports


def write_json(path: Path, data: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data), encoding="utf-8")


def base_reports(tmp_path: Path) -> Path:
    reports = tmp_path / "reports"
    write_json(
        reports / "goal_dashboard.json",
        {
            "playtest_card": {
                "record": "python tools\\run_manual_playtest.py --require-review-before-launch --assert-new",
                "watch": ["Watch compact HUD and bottom cue during one full loop."],
            },
            "playtest": {
                "real_input_sessions": 0,
                "manual_reviews": 0,
                "final_asset_visuals_pending": True,
                "asset_visual_note": "fallback/input feel validation only",
            },
        },
    )
    write_json(
        reports / "manual_playtest_preflight.json",
        {
            "status": "READY_TO_LAUNCH",
            "ready_to_launch": True,
            "next_command": "python tools\\run_manual_playtest.py --require-review-before-launch --assert-new",
            "asset_visual_note": "fallback/input feel validation only",
            "final_asset_visuals_pending": True,
        },
    )
    write_json(
        reports / "manual_review_command_suggestion.json",
        {
            "action": "run_real_input_playtest",
            "required_action": "Play one real-input session before recording score/check review data.",
            "suggested_command": "python tools\\run_manual_playtest.py --require-review-before-launch --assert-new",
            "remaining_real_input_sessions": 5,
            "remaining_linked_reviews": 5,
            "review_debt": 0,
            "next_gate_action": "Launch one more real-input session, then refresh this suggestion.",
            "observation_points": ["Check whether danger release and drag-down cues are understood."],
            "suggested_scores": {"input": 3, "readability": 3},
            "suggested_checks": {"cue": "na", "pattern": "na"},
            "review_rubric": {"cue": "pass if cues say the next hand action in time."},
        },
    )
    write_json(reports / "polish_priority_plan.json", {"telemetry_focus": ["Record one full loop."]})
    write_json(
        reports / "next_goal_action.json",
        {
            "actions": [
                {
                    "title": "Generate required RunPod raw PNG assets",
                    "command": "Open reports\\runpod_operator_checklist.md and follow the Copy/Paste Run Sequence.",
                },
                {
                    "title": "Receive downloaded RunPod raw outputs",
                    "command": "python tools\\receive_runpod_assets.py --source <downloaded_runpod_zip_or_folder> --apply --strict",
                },
            ]
        },
    )
    write_json(
        reports / "completion_audit.json",
        {
            "runpod_required_frame_status": [
                {"asset_key": "bobber_basic_bite", "status": "missing", "matched": 0, "min_frames": 4},
                {"asset_key": "aquarium_plant_idle", "status": "missing", "matched": 0, "min_frames": 4},
                {"asset_key": "char_player_cast", "status": "missing", "matched": 0, "min_frames": 8},
            ]
        },
    )
    write_json(reports / "runpod_asset_receiver.json", {"status": "no_source"})
    write_json(reports / "playtest_telemetry_summary.json", {"sessions": 0})
    write_json(reports / "manual_playtest_review_summary.json", {"reviews": 0})
    write_json(
        reports / "manual_practice_plan.json",
        {
            "drills": [
                {
                    "action": "rod_lift_depth_control",
                    "drill": "Use right-click or mouse-up during dive.",
                    "observe": "rod_lift_time",
                    "check": "pattern",
                    "evidence_count": 0.0,
                },
                {
                    "action": "drag_adjustment",
                    "drill": "Use wheel up/down when danger or line-out appears.",
                    "observe": "drag_adjustments",
                    "check": "tackle",
                    "evidence_count": 0,
                },
            ],
            "handfeel_metrics": {
                "avg_danger_reel_time": 0.05,
                "avg_reel_release_ratio": 0.74,
                "avg_rod_lift_time": 0.0,
                "total_drag_adjustments": 0,
            },
        },
    )
    return reports


def test_build_next_playtest_packet_for_ready_fallback_session(tmp_path: Path) -> None:
    reports = base_reports(tmp_path)

    packet = build_packet(reports)

    assert packet["safe_to_launch"] is True
    assert packet["next_command_safe"] is True
    assert "playtest_cycle.py --clean-instances --watch --review-note" in packet["next_command"]
    assert packet["asset_visuals_pending"] is True
    assert packet["runpod_billable_note"].startswith("Do not start")
    assert packet["review_debt"] == 0
    assert packet["remaining_real_input_sessions"] == 5
    assert packet["remaining_linked_reviews"] == 5
    assert packet["next_review_gate_action"].startswith("Launch one more")
    assert packet["observation_points"][0].startswith("Check whether danger")
    assert packet["suggested_scores"]["input"] == 3
    assert packet["suggested_checks"]["cue"] == "na"
    assert packet["review_rubric"]["cue"].startswith("pass if")
    assert packet["practice_drills"][0]["action"] == "rod_lift_depth_control"
    assert packet["handfeel_metrics"]["avg_reel_release_ratio"] == 0.74
    assert len(packet["checklist"]) == 8
    surfaces = [item["surface"] for item in packet["contexts"]]
    assert surfaces == ["Primary activity", "Management", "Review"]
    assert "receive_runpod_assets.py" in packet["runpod_receive_command"]
    assert "A/D 맞춤=줄회복" in packet["focus"][-1]
    assert "우클릭/마우스↑=압력↓" in packet["checklist"][4]["observe"]


def test_build_next_playtest_packet_requires_review_before_launch(tmp_path: Path) -> None:
    reports = base_reports(tmp_path)
    write_json(
        reports / "manual_playtest_preflight.json",
        {
            "status": "REVIEW_REQUIRED",
            "ready_to_launch": False,
            "next_command": 'python tools\\run_manual_playtest.py --no-launch --score input=3 --review-note "note"',
        },
    )
    write_json(
        reports / "manual_review_command_suggestion.json",
        {
            "action": "review_unreviewed_real_input_session",
            "required_action": "Record the review for real-input session 1 before launching another session.",
            "record_review_command": 'python tools\\run_manual_playtest.py --no-launch --score input=3 --review-note "note"',
            "record_suggested_review_command": 'python tools\\record_suggested_review.py --note "<실제 관찰 노트로 교체>"',
        },
    )

    packet = build_packet(reports)

    assert packet["status"] == "REVIEW_REQUIRED"
    assert packet["safe_to_launch"] is False
    assert packet["next_command_safe"] is True
    assert "record_suggested_review.py" in packet["next_command"]
    assert "record_suggested_review.py" in packet["record_review_command"]


def test_write_next_playtest_packet_renders_sections(tmp_path: Path) -> None:
    reports = base_reports(tmp_path)
    packet = build_packet(reports)

    json_path, md_path = write_reports(packet, tmp_path / "next_manual_playtest_packet.json")

    parsed = json.loads(json_path.read_text(encoding="utf-8"))
    text = md_path.read_text(encoding="utf-8")
    assert parsed["next_command_safe"] is True
    assert "Next Manual Playtest Packet" in text
    assert "After-Session Review Flow" in text
    assert "Review debt: 0" in text
    assert "Remaining linked reviews: 5" in text
    assert "Launch one more real-input session" in text
    assert "Check whether danger release" in text
    assert "Suggested scores seed" in text
    assert "input=3" in text
    assert "Suggested checks seed" in text
    assert "cue=na" in text
    assert "Screen Responsibilities" in text
    assert "Primary activity" in text
    assert "Review Checklist" in text
    assert "Practice Drills" in text
    assert "rod_lift_depth_control" in text
    assert "Handfeel Evidence" in text
    assert "avg reel release ratio" in text
    assert "RunPod Asset Handoff" in text
    assert "bobber_basic_bite: missing (0/4)" in text
    assert "char_player_cast: missing (0/8)" in text
