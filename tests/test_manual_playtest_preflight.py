from __future__ import annotations

import json
from pathlib import Path

from tools.manual_playtest_preflight import build_preflight, write_reports


def write_json(path: Path, data: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data), encoding="utf-8")


def base_reports(tmp_path: Path) -> tuple[Path, Path, Path, Path, Path]:
    reports = tmp_path / "reports"
    godot = tmp_path / "Godot.exe"
    godot.write_text("stub", encoding="utf-8")
    project = tmp_path / "godot_fishing_aquarium"
    project.mkdir()
    (project / "project.godot").write_text("[application]\n", encoding="utf-8")
    telemetry = tmp_path / "appdata" / "Godot" / "app_userdata" / "Fishing Aquarium Tycoon" / "playtest_sessions.jsonl"
    telemetry.parent.mkdir(parents=True)
    reviews = reports / "manual_playtest_reviews.jsonl"

    write_json(
        reports / "goal_dashboard.json",
        {
            "playtest_card": {
                "record": "python tools\\run_manual_playtest.py --require-review-before-launch --assert-new",
            },
            "playtest": {"real_input_sessions": 0, "manual_reviews": 0},
        },
    )
    write_json(
        reports / "manual_review_command_suggestion.json",
        {
            "action": "run_real_input_playtest",
            "required_action": "Play one real-input session before recording score/check review data.",
            "generated_at": "2026-06-01T21:00:00",
            "real_input_sessions": 0,
            "review_debt": 0,
            "remaining_real_input_sessions": 5,
            "remaining_linked_reviews": 5,
            "next_gate_action": "Launch one more real-input session, then refresh this suggestion.",
            "reviews": str(reviews),
            "next_play_command": "python tools\\run_manual_playtest.py --require-review-before-launch --assert-new",
            "record_review_command": "",
        },
    )
    write_json(reports / "playtest_telemetry_summary.json", {"sessions": 0})
    write_json(reports / "goal_report_refresh.json", {"passed": True})
    write_json(reports / "goal_handoff_validation.json", {"passed": True})
    write_json(reports / "manual_playtest_run.json", {"goal_report_refresh": {"passed": True}})
    write_json(reports / "runpod_asset_receiver.json", {"status": "no_source", "passed": True})
    write_json(
        reports / "manual_practice_plan.json",
        {
            "drills": [
                {
                    "action": "release_rhythm",
                    "drill": "릴 감기 중 위험 장력에서 짧게 풀기",
                    "observe": "danger_reel_time",
                    "check": "위험 장력에서 계속 감지 않는다",
                    "evidence": "avg_danger_reel_time=1.2",
                },
                {
                    "action": "rod_lift_depth_control",
                    "drill": "우클릭 로드 리프트로 잠수 대응",
                    "observe": "rod_lift_time",
                    "check": "깊이 변화에 반응한다",
                    "evidence": "avg_rod_lift_time=0.7",
                },
            ],
            "handfeel_metrics": {
                "avg_danger_reel_time": 1.2,
                "avg_reel_release_ratio": 0.34,
                "avg_rod_lift_time": 0.7,
                "total_drag_adjustments": 3,
            },
        },
    )
    write_json(
        reports / "polish_priority_plan.json",
        {
            "priorities": [
                {
                    "severity": "P0",
                    "title": "Collect real-input playtest sample",
                    "why": "5 real-input session(s) remain",
                    "action": "Run manual playtests with score/review notes.",
                },
                {
                    "severity": "P0",
                    "title": "Replace placeholder vertical-slice assets",
                    "why": "bobber_basic_bite",
                    "action": "Run the validated RunPod bundle.",
                },
            ]
        },
    )
    write_json(
        reports / "godot_asset_audit.json",
        {
            "assets": [
                {"asset_key": "bobber_basic_bite", "source_type": "placeholder"},
                {"asset_key": "aquarium_plant_idle", "source_type": "placeholder"},
            ]
        },
    )
    return reports, godot, project, telemetry, reviews


def test_preflight_ready_for_first_real_input_session(tmp_path: Path) -> None:
    reports, godot, project, telemetry, reviews = base_reports(tmp_path)

    report = build_preflight(
        godot=godot,
        project=project,
        telemetry=telemetry,
        reviews=reviews,
        reports_dir=reports,
    )

    assert report["passed"] is True
    assert report["ready_to_launch"] is True
    assert report["status"] == "READY_TO_LAUNCH"
    assert report["next_command"].endswith('playtest_cycle.py --clean-instances --watch --review-note "<플레이 후 관찰>"')
    assert report["placeholder_assets"] == ["bobber_basic_bite", "aquarium_plant_idle"]
    assert report["final_asset_visuals_pending"] is True
    assert any(item["name"] == "final_asset_visuals_pending" for item in report["warning_checks"])
    assert "fallback/input feel validation" in report["asset_visual_note"]
    assert report["review_debt"] == 0
    assert report["review_queue_generated_at"] == "2026-06-01T21:00:00"
    assert report["review_queue_real_input_sessions"] == 0
    assert report["review_queue_fresh"] is True
    assert report["next_review_session_index"] == 0
    assert report["remaining_real_input_sessions"] == 5
    assert report["remaining_linked_reviews"] == 5
    assert "Launch one more" in report["next_review_gate_action"]
    assert report["practice_drills"][0]["action"] == "release_rhythm"
    assert report["handfeel_metrics"]["avg_reel_release_ratio"] == 0.34
    assert report["top_polish_priorities"][0]["title"] == "Collect real-input playtest sample"


def test_preflight_accepts_current_goal_refresh_when_manual_report_refresh_is_stale(tmp_path: Path) -> None:
    reports, godot, project, telemetry, reviews = base_reports(tmp_path)
    write_json(reports / "manual_playtest_run.json", {"goal_report_refresh": {}})

    report = build_preflight(
        godot=godot,
        project=project,
        telemetry=telemetry,
        reviews=reviews,
        reports_dir=reports,
    )

    check = next(item for item in report["checks"] if item["name"] == "manual_report_refresh_passed")
    assert check["passed"] is True
    assert "current goal refresh is PASS" in check["detail"]
    assert all(item["name"] != "manual_report_refresh_passed" for item in report["warning_checks"])


def test_preflight_requires_review_before_new_launch(tmp_path: Path) -> None:
    reports, godot, project, telemetry, reviews = base_reports(tmp_path)
    write_json(
        reports / "manual_review_command_suggestion.json",
        {
            "action": "review_unreviewed_real_input_session",
            "required_action": "Record the review for real-input session 1 before launching another session.",
            "generated_at": "2026-06-01T21:00:00",
            "real_input_sessions": 1,
            "reviews": str(reviews),
            "review_queue": [
                {
                    "session_index": 1,
                    "fish_id": "붕어",
                    "result": "caught",
                    "command": "python tools\\run_manual_playtest.py --no-launch --score input=3 --check cast=pass,hud=pass,tackle=pass,cue=pass,pattern=pass,result=pass,aquarium=pass,reward=pass --review-session-index 1 --review-note \"note\"",
                }
            ],
            "record_review_command": "python tools\\run_manual_playtest.py --no-launch --score input=3 --review-session-index 1",
            "record_suggested_review_command": "python tools\\record_suggested_review.py --note \"<실제 관찰 노트로 교체>\"",
        },
    )
    write_json(reports / "playtest_telemetry_summary.json", {"sessions": 1})

    report = build_preflight(
        godot=godot,
        project=project,
        telemetry=telemetry,
        reviews=reviews,
        reports_dir=reports,
    )

    assert report["passed"] is True
    assert report["ready_to_launch"] is False
    assert report["status"] == "REVIEW_REQUIRED"
    assert "record_suggested_review.py" in report["next_command"]
    assert "--no-launch --score" in report["direct_review_command"]
    assert report["review_queue_fresh"] is True
    assert report["next_review_session_index"] == 1
    assert report["next_review_fish_id"] == "붕어"


def test_preflight_blocks_unsafe_dashboard_command(tmp_path: Path) -> None:
    reports, godot, project, telemetry, reviews = base_reports(tmp_path)
    dashboard = json.loads((reports / "goal_dashboard.json").read_text(encoding="utf-8"))
    dashboard["playtest_card"]["record"] = "python tools\\run_manual_playtest.py --assert-new"
    write_json(reports / "goal_dashboard.json", dashboard)

    report = build_preflight(
        godot=godot,
        project=project,
        telemetry=telemetry,
        reviews=reviews,
        reports_dir=reports,
    )

    assert report["passed"] is False
    assert report["ready_to_launch"] is False
    failed = {item["name"] for item in report["blocking_checks"]}
    assert "dashboard_record_command_safe" in failed


def test_preflight_blocks_foreign_review_source(tmp_path: Path) -> None:
    reports, godot, project, telemetry, reviews = base_reports(tmp_path)
    suggestion = json.loads((reports / "manual_review_command_suggestion.json").read_text(encoding="utf-8"))
    suggestion["reviews"] = str(tmp_path / "foreign" / "reviews.jsonl")
    write_json(reports / "manual_review_command_suggestion.json", suggestion)

    report = build_preflight(
        godot=godot,
        project=project,
        telemetry=telemetry,
        reviews=reviews,
        reports_dir=reports,
    )

    assert report["passed"] is False
    assert any(item["name"] == "review_source_matches_default" for item in report["blocking_checks"])


def test_preflight_write_reports_renders_ready_state(tmp_path: Path) -> None:
    reports, godot, project, telemetry, reviews = base_reports(tmp_path)
    report = build_preflight(
        godot=godot,
        project=project,
        telemetry=telemetry,
        reviews=reviews,
        reports_dir=reports,
    )

    json_path, md_path = write_reports(report, tmp_path / "manual_playtest_preflight.json")

    assert json_path.exists()
    text = md_path.read_text(encoding="utf-8")
    assert "Manual Playtest Preflight" in text
    assert "Ready to launch: YES" in text
    assert "Review debt: 0" in text
    assert "Review queue generated: 2026-06-01T21:00:00" in text
    assert "Review queue freshness: FRESH" in text
    assert "Next review session: none" in text
    assert "Remaining linked reviews: 5" in text
    assert "Top Polish Priorities" in text
    assert "Collect real-input playtest sample" in text
    assert "placeholder_assets_known" in text
    assert "Asset visual note" in text
    assert "final_asset_visuals_pending" in text
    assert "Practice Drills" in text
    assert "release_rhythm" in text
    assert "Handfeel Evidence" in text
    assert "Avg danger reel time: 1.2" in text
