from __future__ import annotations

import json
from pathlib import Path

from tools.validate_goal_handoff import build_validation, write_reports


def write_json(path: Path, data: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data), encoding="utf-8")


def base_reports(tmp_path: Path) -> None:
    assets = ["bobber_basic_bite", "aquarium_plant_idle", "char_player_cast"]
    jobs = [
        {
            "asset_key": key,
            "workflow": workflow,
            "expected_raw_glob": raw,
        }
        for key, workflow, raw in [
            ("bobber_basic_bite", "ltx_bobber_bite_i2v_v03_runpod_safe.json", "outputs/ltx/raw/bobber_bite/frame*.png"),
            ("aquarium_plant_idle", "ltx_aquarium_prop_i2v_v03_runpod_safe.json", "outputs/ltx/raw/aquarium_prop/frame*.png"),
            ("char_player_cast", "ltx_character_cast_i2v_v03_runpod_safe.json", "outputs/ltx/raw/character_cast/frame*.png"),
        ]
    ]
    write_json(
        tmp_path / "completion_audit.json",
        {
            "next_completion_sequence": [
                {
                    "step": "Start and repair RunPod environment",
                    "command": "python tools\\runpod_goal_orchestrator.py --pod-id pod1 --apply-start --confirm-cost",
                    "approval": "Requires explicit user approval because --apply-start --confirm-cost may start a billable RunPod Pod.",
                },
                {
                    "step": "Run required v03 workflows on RunPod",
                    "command": "Open reports\\runpod_operator_checklist.md and follow the Copy/Paste Run Sequence.",
                },
                {
                    "step": "Replace required RunPod assets",
                    "command": "python tools\\receive_runpod_assets.py --source <download> --apply --strict",
                },
            ],
            "runpod_required_assets": [{"asset_key": key} for key in assets],
        },
    )
    write_json(
        tmp_path / "goal_dashboard.json",
        {
            "required_assets": [{"asset_key": key} for key in assets],
            "asset_progress": {
                "placeholder_assets": assets,
            },
            "runpod": {
                "receiver_waiting_for_source": True,
            },
            "playtest_card": {
                "record": "python tools\\run_manual_playtest.py --require-review-before-launch --assert-new",
            },
            "playtest": {
                "manual_reviews": 0,
                "final_asset_visuals_pending": True,
                "asset_visual_note": "This launch is suitable for fallback/input feel validation; final visual review still needs downloaded RunPod raw PNG assets.",
                "after_session_review_flow": {
                    "after_play_command": "python tools\\suggest_manual_review_command.py",
                    "required_action": "Play one real-input session before recording score/check review data.",
                    "suggested_scores": {
                        "input": 3,
                        "readability": 3,
                        "fight": 3,
                        "reward": 3,
                        "aquarium": 3,
                        "visual": 2,
                    },
                    "suggested_checks": {
                        "cast": "na",
                        "hud": "na",
                        "tackle": "na",
                        "cue": "na",
                        "pattern": "na",
                        "result": "na",
                        "aquarium": "na",
                        "reward": "na",
                    },
                    "observation_points": [
                        "Play one real-input loop from cast to catch/fail result.",
                        "After the run, record score/check values with the suggested command instead of writing an unlinked review.",
                    ],
                },
            },
            "execution_brief": [
                {"mode": "RunPod environment", "primary_command": "start"},
                {
                    "mode": "RunPod asset generation",
                    "primary_command": "Open reports\\runpod_operator_checklist.md and follow the Copy/Paste Run Sequence.",
                },
                {
                    "mode": "RunPod asset receive",
                    "primary_command": "python tools\\receive_runpod_assets.py --source <download> --apply --strict",
                },
                {"mode": "Real-input playtest", "primary_command": "play"},
                {"mode": "Qualitative polish review", "primary_command": "review"},
                {"mode": "Completion gate", "primary_command": "verify"},
            ],
        },
    )
    write_json(
        tmp_path / "manual_playtest_run.json",
        {
            "playtest_card": {
                "record": "python tools\\run_manual_playtest.py --require-review-before-launch --assert-new",
                "after_play_record": "python tools\\suggest_manual_review_command.py",
            }
        },
    )
    write_json(
        tmp_path / "next_manual_playtest_packet.json",
        {
            "after_play_command": "python tools\\suggest_manual_review_command.py",
            "required_action": "Play one real-input session before recording score/check review data.",
            "observation_points": [
                "Play one real-input loop from cast to catch/fail result.",
                "After the run, record score/check values with the suggested command instead of writing an unlinked review.",
            ],
            "suggested_scores": {
                "input": 3,
                "readability": 3,
                "fight": 3,
                "reward": 3,
                "aquarium": 3,
                "visual": 2,
            },
            "suggested_checks": {
                "cast": "na",
                "hud": "na",
                "tackle": "na",
                "cue": "na",
                "pattern": "na",
                "result": "na",
                "aquarium": "na",
                "reward": "na",
            },
        },
    )
    write_json(
        tmp_path / "manual_playtest_preflight.json",
        {
            "status": "READY_TO_LAUNCH",
            "ready_to_launch": True,
            "final_asset_visuals_pending": True,
            "asset_visual_note": "This launch is suitable for fallback/input feel validation; final visual review still needs downloaded RunPod raw PNG assets.",
        },
    )
    write_json(
        tmp_path / "manual_review_command_suggestion.json",
        {
            "action": "run_real_input_playtest",
            "required_action": "Play one real-input session before recording score/check review data.",
            "real_input_sessions": 0,
            "unreviewed_session_indices": [],
            "review_queue": [],
            "reviews": str(tmp_path / "reports" / "manual_playtest_reviews.jsonl"),
            "suggested_command": "python tools\\run_manual_playtest.py --require-review-before-launch --assert-new",
        },
    )
    write_json(tmp_path / "playtest_telemetry_summary.json", {"sessions": 0, "source_filter": "real_input"})
    write_json(
        tmp_path / "manual_practice_plan.json",
        {
            "completion_evidence": False,
            "drills": [
                {
                    "id": "first_full_loop",
                    "title": "First full loop",
                    "source": "balance_simulation",
                },
                {
                    "id": "release_reel_reduce_drag",
                    "title": "Release reel and reduce drag",
                    "source": "balance_simulation",
                },
            ],
        },
    )
    write_json(tmp_path / "manual_playtest_review_summary.json", {"reviews": 0})
    write_json(
        tmp_path / "verification_summary.json",
        {"passed": True},
    )
    write_json(
        tmp_path / "runpod_start_approval_packet.json",
        {
            "ready_for_user_approval": True,
            "did_start_runpod": False,
            "billable_command": "python tools\\runpod_goal_orchestrator.py --pod-id pod1 --apply-start --confirm-cost",
            "billable_command_has_cost_flags": True,
            "approval_required": "Explicit user approval is required before running the billable command.",
            "download_rules_match_required_assets": True,
            "download_rules_have_frame_outputs": True,
            "required_download_rules": [
                {
                    "asset_key": item["asset_key"],
                    "keywords": ["key"],
                    "min_frames": 4,
                    "expected_output": item["expected_raw_glob"],
                    "workflow": item["workflow"],
                }
                for item in jobs
            ],
        },
    )
    write_json(
        tmp_path / "goal_state_card.json",
        {
            "phase_cards": [
                {"phase": "1차 vertical slice", "passed": 2, "total": 5},
                {"phase": "2차 polish loop", "passed": 0, "total": 4},
            ],
            "immediate_handoff": {
                "runpod": {
                    "approval_ready": True,
                    "billable_command": "python tools\\runpod_goal_orchestrator.py --pod-id pod1 --apply-start --confirm-cost",
                    "download_rules_match": True,
                    "download_rules_are_raw_frames": True,
                    "download_rules": [
                        {
                            "asset_key": item["asset_key"],
                            "keywords": ["key"],
                            "min_frames": 4,
                            "expected_output": item["expected_raw_glob"],
                            "workflow": item["workflow"],
                        }
                        for item in jobs
                    ],
                    "download_checks": [],
                    "receiver_next": "",
                },
                "playtest": {
                    "record": "python tools\\run_manual_playtest.py --require-review-before-launch --assert-new",
                    "after_session": "",
                    "review_action": "Play one real-input session before recording score/check review data.",
                    "score_seed": {
                        "input": 3,
                        "readability": 3,
                        "fight": 3,
                        "reward": 3,
                        "aquarium": 3,
                        "visual": 2,
                    },
                    "check_seed": {
                        "cast": "na",
                        "hud": "na",
                        "tackle": "na",
                        "cue": "na",
                        "pattern": "na",
                        "result": "na",
                        "aquarium": "na",
                        "reward": "na",
                    },
                    "asset_visual_note": "This launch is suitable for fallback/input feel validation; final visual review still needs downloaded RunPod raw PNG assets.",
                },
            },
            "readiness": [
                {"name": "base verification", "state": "PASS"},
                {"name": "RunPod start approval packet", "state": "PASS"},
                {"name": "RunPod receiver raw PNG source", "state": "WAITING"},
            ],
            "required_runpod_assets": [{"asset_key": key} for key in assets],
        },
    )
    write_json(
        tmp_path / "runpod_asset_receiver.json",
        {
            "status": "no_source",
            "required_download_rules": [
                {
                    "asset_key": item["asset_key"],
                    "keywords": ["key"],
                    "min_frames": 4,
                    "expected_output": item["expected_raw_glob"],
                    "workflow": item["workflow"],
                }
                for item in jobs
            ],
        },
    )
    write_json(
        tmp_path / "runpod_operator_checklist.json",
        {
            "jobs": jobs,
            "copy_paste_sequence": [
                {
                    "label": "1. Local: start or discover RunPod ComfyUI",
                    "commands": ["python tools\\runpod_goal_orchestrator.py --apply-start --confirm-cost"],
                    "note": "This command may start a billable Pod.",
                },
                {"label": "2. RunPod terminal: unpack upload pack and install nodes", "commands": ["unzip"]},
                {"label": "3. Local: verify active ComfyUI nodes", "commands": ["fetch"]},
                {
                    "label": "4. RunPod ComfyUI: execute required v03 workflows",
                    "commands": [f"{item['asset_key']}: {item['workflow']} -> {item['expected_raw_glob']}" for item in jobs],
                    "note": "Download raw PNG frames, not MP4 preview output.",
                },
                {
                    "label": "5. Local: receive downloaded raw outputs",
                    "commands": [
                        "python tools\\receive_runpod_assets.py --source <download> --apply --strict",
                        "python tools\\manual_playtest_preflight.py --refresh",
                        "python tools\\run_manual_playtest.py --require-review-before-launch --assert-new",
                    ],
                },
            ],
        },
    )
    write_json(
        tmp_path / "next_goal_action.json",
        {
            "runpod_required_blockers": [{"asset_key": key} for key in assets],
            "practice_completion_evidence": False,
            "practice_source_note": "Manual practice drills are preparation, not completion evidence.",
            "practice_drills": [
                {
                    "id": "first_full_loop",
                    "title": "First full loop",
                    "source": "balance_simulation",
                },
                {
                    "id": "release_reel_reduce_drag",
                    "title": "Release reel and reduce drag",
                    "source": "balance_simulation",
                },
            ],
            "actions": [
                {
                    "title": "Generate required RunPod raw PNG assets",
                    "command": "Open reports\\runpod_operator_checklist.md and follow the Copy/Paste Run Sequence.",
                },
                {
                    "title": "Receive downloaded RunPod raw outputs",
                    "command": "python tools\\receive_runpod_assets.py --source <download> --apply --strict",
                },
                {
                    "title": "Practice handfeel drill before next scored run",
                    "command": "Open reports\\manual_practice_plan.md and run first_full_loop, then release_reel_reduce_drag before the next scored run.",
                },
            ],
        },
    )


def test_goal_handoff_validation_passes_for_consistent_reports(tmp_path: Path) -> None:
    base_reports(tmp_path)

    report = build_validation(tmp_path)
    json_path, md_path = write_reports(report, tmp_path / "goal_handoff_validation.json")

    assert report["passed"] is True
    assert not report["failed_checks"]
    assert json_path.exists()
    text = md_path.read_text(encoding="utf-8")
    assert "Goal Handoff Validation" in text
    assert "dashboard_execution_brief_splits_generation_and_receive" in text
    assert "dashboard_playtest_card_uses_safe_real_input_command" in text
    assert "manual_preflight_visual_pending_matches_dashboard_assets" in text
    assert "manual_review_suggestion_names_required_action" in text
    assert "manual_review_suggestion_uses_safe_suggested_command" in text
    assert "manual_review_suggestion_matches_telemetry_summary" in text
    assert "manual_playtest_card_separates_launch_and_after_play_review" in text
    assert "next_manual_packet_has_after_session_review_flow" in text
    assert "dashboard_has_after_session_review_flow" in text
    assert "goal_state_card_has_vertical_and_polish_phases" in text
    assert "goal_state_card_assets_match_required_assets" in text
    assert "goal_state_card_immediate_runpod_handoff_matches_approval" in text
    assert "goal_state_card_immediate_playtest_handoff_matches_dashboard" in text
    assert "receiver_download_rules_match_required_assets" in text
    assert "approval_packet_download_rules_match_receiver" in text
    assert "approval_packet_is_nonexecuting_billable_handoff" in text
    assert "next_action_splits_runpod_generation_and_receive" in text
    assert "next_action_includes_manual_practice_drills_when_real_input_remains" in text
    assert "next_action_keeps_manual_practice_out_of_completion_evidence" in text
    assert "next_action_practice_action_points_to_drills" in text
    assert "operator_receive_step_runs_preflight_before_manual_playtest" in text


def test_goal_handoff_validation_fails_when_dashboard_skips_generation(tmp_path: Path) -> None:
    base_reports(tmp_path)
    dashboard = json.loads((tmp_path / "goal_dashboard.json").read_text(encoding="utf-8"))
    dashboard["execution_brief"] = [
        {"mode": "RunPod environment", "primary_command": "start"},
        {"mode": "RunPod asset receive", "primary_command": "python tools\\receive_runpod_assets.py"},
    ]
    write_json(tmp_path / "goal_dashboard.json", dashboard)

    report = build_validation(tmp_path)

    assert report["passed"] is False
    failed_names = {item["name"] for item in report["failed_checks"]}
    assert "dashboard_execution_brief_splits_generation_and_receive" in failed_names
    assert "dashboard_generation_points_to_operator_checklist" in failed_names


def test_goal_handoff_validation_fails_on_asset_mismatch(tmp_path: Path) -> None:
    base_reports(tmp_path)
    dashboard = json.loads((tmp_path / "goal_dashboard.json").read_text(encoding="utf-8"))
    dashboard["required_assets"] = [{"asset_key": "bobber_basic_bite"}]
    write_json(tmp_path / "goal_dashboard.json", dashboard)

    report = build_validation(tmp_path)

    assert report["passed"] is False
    assert any(item["name"] == "required_assets_match_across_reports" for item in report["failed_checks"])


def test_goal_handoff_validation_fails_when_goal_state_card_is_stale(tmp_path: Path) -> None:
    base_reports(tmp_path)
    state = json.loads((tmp_path / "goal_state_card.json").read_text(encoding="utf-8"))
    state["required_runpod_assets"] = [{"asset_key": "bobber_basic_bite"}]
    state["readiness"][2]["state"] = "PASS"
    write_json(tmp_path / "goal_state_card.json", state)

    report = build_validation(tmp_path)

    assert report["passed"] is False
    failed_names = {item["name"] for item in report["failed_checks"]}
    assert "goal_state_card_assets_match_required_assets" in failed_names
    assert "goal_state_card_readiness_matches_current_gates" in failed_names


def test_goal_handoff_validation_keeps_base_verification_pass_when_only_goal_gates_fail(tmp_path: Path) -> None:
    base_reports(tmp_path)
    write_json(
        tmp_path / "verification_summary.json",
        {
            "passed": False,
            "steps": [
                {"name": "python_tests", "required": True, "passed": True},
                {"name": "godot_vertical_slice_smoke", "required": True, "passed": True},
                {"name": "completion_audit", "required": False, "passed": False},
                {"name": "manual_playtest_preflight", "required": True, "passed": False},
                {"name": "goal_handoff_validation", "required": True, "passed": False},
            ],
        },
    )

    report = build_validation(tmp_path)

    assert not any(item["name"] == "goal_state_card_readiness_matches_current_gates" for item in report["failed_checks"])


def test_goal_handoff_validation_fails_base_verification_when_required_smoke_fails(tmp_path: Path) -> None:
    base_reports(tmp_path)
    write_json(
        tmp_path / "verification_summary.json",
        {
            "passed": False,
            "steps": [
                {"name": "python_tests", "required": True, "passed": False},
                {"name": "manual_playtest_preflight", "required": True, "passed": False},
            ],
        },
    )

    report = build_validation(tmp_path)

    assert report["passed"] is False
    assert any(item["name"] == "goal_state_card_readiness_matches_current_gates" for item in report["failed_checks"])


def test_goal_handoff_validation_fails_when_goal_state_runpod_handoff_is_stale(tmp_path: Path) -> None:
    base_reports(tmp_path)
    state = json.loads((tmp_path / "goal_state_card.json").read_text(encoding="utf-8"))
    state["immediate_handoff"]["runpod"]["download_rules_are_raw_frames"] = False
    write_json(tmp_path / "goal_state_card.json", state)

    report = build_validation(tmp_path)

    assert report["passed"] is False
    assert any(
        item["name"] == "goal_state_card_immediate_runpod_handoff_matches_approval"
        for item in report["failed_checks"]
    )


def test_goal_handoff_validation_fails_when_goal_state_playtest_handoff_is_stale(tmp_path: Path) -> None:
    base_reports(tmp_path)
    state = json.loads((tmp_path / "goal_state_card.json").read_text(encoding="utf-8"))
    state["immediate_handoff"]["playtest"]["score_seed"]["visual"] = 5
    write_json(tmp_path / "goal_state_card.json", state)

    report = build_validation(tmp_path)

    assert report["passed"] is False
    assert any(
        item["name"] == "goal_state_card_immediate_playtest_handoff_matches_dashboard"
        for item in report["failed_checks"]
    )


def test_goal_handoff_validation_fails_when_receiver_rules_are_stale(tmp_path: Path) -> None:
    base_reports(tmp_path)
    receiver = json.loads((tmp_path / "runpod_asset_receiver.json").read_text(encoding="utf-8"))
    receiver["required_download_rules"] = [
        {
            "asset_key": "bobber_basic_bite",
            "keywords": ["bobber"],
            "min_frames": 4,
            "expected_output": "outputs/ltx/raw/bobber_bite/frame*.png",
            "workflow": "ltx_bobber_bite_i2v_v03_runpod_safe.json",
        }
    ]
    write_json(tmp_path / "runpod_asset_receiver.json", receiver)

    report = build_validation(tmp_path)

    assert report["passed"] is False
    assert any(item["name"] == "receiver_download_rules_match_required_assets" for item in report["failed_checks"])


def test_goal_handoff_validation_fails_when_approval_packet_rules_are_stale(tmp_path: Path) -> None:
    base_reports(tmp_path)
    approval = json.loads((tmp_path / "runpod_start_approval_packet.json").read_text(encoding="utf-8"))
    approval["required_download_rules"][0]["expected_output"] = "outputs/ltx/raw/bobber_bite/preview.mp4"
    write_json(tmp_path / "runpod_start_approval_packet.json", approval)

    report = build_validation(tmp_path)

    assert report["passed"] is False
    assert any(item["name"] == "approval_packet_download_rules_match_receiver" for item in report["failed_checks"])


def test_goal_handoff_validation_fails_when_approval_packet_looks_executed(tmp_path: Path) -> None:
    base_reports(tmp_path)
    approval = json.loads((tmp_path / "runpod_start_approval_packet.json").read_text(encoding="utf-8"))
    approval["did_start_runpod"] = True
    write_json(tmp_path / "runpod_start_approval_packet.json", approval)

    report = build_validation(tmp_path)

    assert report["passed"] is False
    assert any(item["name"] == "approval_packet_is_nonexecuting_billable_handoff" for item in report["failed_checks"])


def test_goal_handoff_validation_fails_when_next_action_merges_generation_and_receive(tmp_path: Path) -> None:
    base_reports(tmp_path)
    next_action = json.loads((tmp_path / "next_goal_action.json").read_text(encoding="utf-8"))
    next_action["actions"] = [
        {
            "title": "Generate/import required RunPod assets",
            "command": "python tools\\receive_runpod_assets.py --source <download> --apply --strict",
        }
    ]
    write_json(tmp_path / "next_goal_action.json", next_action)

    report = build_validation(tmp_path)

    assert report["passed"] is False
    assert any(item["name"] == "next_action_splits_runpod_generation_and_receive" for item in report["failed_checks"])


def test_goal_handoff_validation_fails_when_practice_drills_are_missing_from_next_action(tmp_path: Path) -> None:
    base_reports(tmp_path)
    next_action = json.loads((tmp_path / "next_goal_action.json").read_text(encoding="utf-8"))
    next_action["practice_drills"] = []
    next_action["actions"] = [
        item
        for item in next_action["actions"]
        if item["title"] != "Practice handfeel drill before next scored run"
    ]
    write_json(tmp_path / "next_goal_action.json", next_action)

    report = build_validation(tmp_path)

    assert report["passed"] is False
    failed_names = {item["name"] for item in report["failed_checks"]}
    assert "next_action_includes_manual_practice_drills_when_real_input_remains" in failed_names
    assert "next_action_practice_action_points_to_drills" in failed_names


def test_goal_handoff_validation_fails_when_practice_counts_as_completion_evidence(tmp_path: Path) -> None:
    base_reports(tmp_path)
    next_action = json.loads((tmp_path / "next_goal_action.json").read_text(encoding="utf-8"))
    next_action["practice_completion_evidence"] = True
    next_action["practice_source_note"] = "Manual practice completed."
    write_json(tmp_path / "next_goal_action.json", next_action)

    report = build_validation(tmp_path)

    assert report["passed"] is False
    assert any(
        item["name"] == "next_action_keeps_manual_practice_out_of_completion_evidence"
        for item in report["failed_checks"]
    )


def test_goal_handoff_validation_fails_when_failure_drill_is_not_referenced(tmp_path: Path) -> None:
    base_reports(tmp_path)
    practice = json.loads((tmp_path / "manual_practice_plan.json").read_text(encoding="utf-8"))
    practice["drills"].append(
        {
            "id": "failure_line_break",
            "title": "Line break diagnostic",
            "source": "failure_diagnostics",
        }
    )
    write_json(tmp_path / "manual_practice_plan.json", practice)
    next_action = json.loads((tmp_path / "next_goal_action.json").read_text(encoding="utf-8"))
    next_action["practice_drills"].append(
        {
            "id": "failure_line_break",
            "title": "Line break diagnostic",
            "source": "failure_diagnostics",
        }
    )
    next_action["actions"][-1]["command"] = "Open reports\\manual_practice_plan.md and run the balance drills."
    write_json(tmp_path / "next_goal_action.json", next_action)

    report = build_validation(tmp_path)

    assert report["passed"] is False
    assert any(
        item["name"] == "next_action_references_failure_diagnostic_practice_drills"
        for item in report["failed_checks"]
    )


def test_goal_handoff_validation_fails_when_playtest_card_uses_unsafe_command(tmp_path: Path) -> None:
    base_reports(tmp_path)
    dashboard = json.loads((tmp_path / "goal_dashboard.json").read_text(encoding="utf-8"))
    dashboard["playtest_card"]["record"] = "python tools\\run_manual_playtest.py --assert-new"
    write_json(tmp_path / "goal_dashboard.json", dashboard)

    report = build_validation(tmp_path)

    assert report["passed"] is False
    assert any(item["name"] == "dashboard_playtest_card_uses_safe_real_input_command" for item in report["failed_checks"])


def test_goal_handoff_validation_fails_when_manual_card_merges_after_play_review(tmp_path: Path) -> None:
    base_reports(tmp_path)
    manual_run = json.loads((tmp_path / "manual_playtest_run.json").read_text(encoding="utf-8"))
    manual_run["playtest_card"]["after_play_record"] = manual_run["playtest_card"]["record"]
    write_json(tmp_path / "manual_playtest_run.json", manual_run)

    report = build_validation(tmp_path)

    assert report["passed"] is False
    assert any(
        item["name"] == "manual_playtest_card_separates_launch_and_after_play_review"
        for item in report["failed_checks"]
    )


def test_goal_handoff_validation_fails_when_next_manual_packet_lacks_review_flow(tmp_path: Path) -> None:
    base_reports(tmp_path)
    packet = json.loads((tmp_path / "next_manual_playtest_packet.json").read_text(encoding="utf-8"))
    packet["after_play_command"] = ""
    packet["observation_points"] = ["Play one real-input loop."]
    write_json(tmp_path / "next_manual_playtest_packet.json", packet)

    report = build_validation(tmp_path)

    assert report["passed"] is False
    assert any(item["name"] == "next_manual_packet_has_after_session_review_flow" for item in report["failed_checks"])


def test_goal_handoff_validation_fails_when_dashboard_review_flow_is_stale(tmp_path: Path) -> None:
    base_reports(tmp_path)
    dashboard = json.loads((tmp_path / "goal_dashboard.json").read_text(encoding="utf-8"))
    dashboard["playtest"]["after_session_review_flow"]["suggested_checks"]["result"] = "pass"
    write_json(tmp_path / "goal_dashboard.json", dashboard)

    report = build_validation(tmp_path)

    assert report["passed"] is False
    assert any(item["name"] == "dashboard_has_after_session_review_flow" for item in report["failed_checks"])


def test_goal_handoff_validation_fails_when_review_required_action_missing(tmp_path: Path) -> None:
    base_reports(tmp_path)
    write_json(tmp_path / "manual_review_command_suggestion.json", {"action": "run_real_input_playtest"})

    report = build_validation(tmp_path)

    assert report["passed"] is False
    assert any(item["name"] == "manual_review_suggestion_names_required_action" for item in report["failed_checks"])


def test_goal_handoff_validation_fails_when_suggested_play_command_is_unsafe(tmp_path: Path) -> None:
    base_reports(tmp_path)
    suggestion = json.loads((tmp_path / "manual_review_command_suggestion.json").read_text(encoding="utf-8"))
    suggestion["suggested_command"] = "python tools\\run_manual_playtest.py --assert-new"
    write_json(tmp_path / "manual_review_command_suggestion.json", suggestion)

    report = build_validation(tmp_path)

    assert report["passed"] is False
    assert any(item["name"] == "manual_review_suggestion_uses_safe_suggested_command" for item in report["failed_checks"])


def test_goal_handoff_validation_fails_when_preflight_visual_warning_missing(tmp_path: Path) -> None:
    base_reports(tmp_path)
    preflight = json.loads((tmp_path / "manual_playtest_preflight.json").read_text(encoding="utf-8"))
    preflight["final_asset_visuals_pending"] = False
    preflight["asset_visual_note"] = ""
    write_json(tmp_path / "manual_playtest_preflight.json", preflight)

    report = build_validation(tmp_path)

    assert report["passed"] is False
    assert any(item["name"] == "manual_preflight_visual_pending_matches_dashboard_assets" for item in report["failed_checks"])


def test_goal_handoff_validation_accepts_safe_review_suggested_command(tmp_path: Path) -> None:
    base_reports(tmp_path)
    suggestion = json.loads((tmp_path / "manual_review_command_suggestion.json").read_text(encoding="utf-8"))
    suggestion.update(
        {
            "action": "review_unreviewed_real_input_session",
            "required_action": "Record the linked qualitative review for real-input session 1 before launching another run.",
            "real_input_sessions": 1,
            "unreviewed_session_indices": [1],
            "review_queue": [
                {
                    "session_index": 1,
                    "command": "python tools\\run_manual_playtest.py --no-launch --score input=3 --check cast=pass,hud=pass,tackle=pass,cue=pass,pattern=pass,result=pass,aquarium=pass,reward=pass --review-session-index 1 --review-note \"note\"",
                }
            ],
            "suggested_command": "python tools\\run_manual_playtest.py --no-launch --score input=3 --review-session-index 1 --review-note \"note\"",
        }
    )
    write_json(tmp_path / "manual_review_command_suggestion.json", suggestion)
    write_json(tmp_path / "playtest_telemetry_summary.json", {"sessions": 1, "source_filter": "real_input"})

    report = build_validation(tmp_path)

    assert not any(item["name"] == "manual_review_suggestion_uses_safe_suggested_command" for item in report["failed_checks"])
    assert not any(item["name"] == "manual_review_queue_matches_unreviewed_sessions" for item in report["failed_checks"])
    assert not any(item["name"] == "manual_review_queue_is_fresh_for_current_telemetry" for item in report["failed_checks"])


def test_goal_handoff_validation_fails_when_review_queue_is_stale_for_telemetry(tmp_path: Path) -> None:
    base_reports(tmp_path)
    suggestion = json.loads((tmp_path / "manual_review_command_suggestion.json").read_text(encoding="utf-8"))
    suggestion.update(
        {
            "action": "review_unreviewed_real_input_session",
            "required_action": "Record the linked qualitative review for real-input session 1 before launching another run.",
            "real_input_sessions": 1,
            "unreviewed_session_indices": [1],
            "review_queue": [
                {
                    "session_index": 1,
                    "command": "python tools\\run_manual_playtest.py --no-launch --score input=3 --check cast=pass,hud=pass,tackle=pass,cue=pass,pattern=pass,result=pass,aquarium=pass,reward=pass --review-session-index 1 --review-note \"note\"",
                }
            ],
            "suggested_command": "python tools\\run_manual_playtest.py --no-launch --score input=3 --review-session-index 1 --review-note \"note\"",
        }
    )
    write_json(tmp_path / "manual_review_command_suggestion.json", suggestion)
    write_json(tmp_path / "playtest_telemetry_summary.json", {"sessions": 2, "source_filter": "real_input"})

    report = build_validation(tmp_path)

    assert report["passed"] is False
    assert any(item["name"] == "manual_review_queue_is_fresh_for_current_telemetry" for item in report["failed_checks"])


def test_goal_handoff_validation_fails_when_review_queue_omits_unreviewed_session(tmp_path: Path) -> None:
    base_reports(tmp_path)
    suggestion = json.loads((tmp_path / "manual_review_command_suggestion.json").read_text(encoding="utf-8"))
    suggestion.update(
        {
            "action": "review_unreviewed_real_input_session",
            "required_action": "Record the linked qualitative review for real-input session 1 before launching another run.",
            "real_input_sessions": 2,
            "unreviewed_session_indices": [1, 2],
            "review_queue": [
                {
                    "session_index": 1,
                    "command": "python tools\\run_manual_playtest.py --no-launch --score input=3 --check cast=pass,hud=pass,tackle=pass,cue=pass,pattern=pass,result=pass,aquarium=pass,reward=pass --review-session-index 1 --review-note \"note\"",
                }
            ],
            "suggested_command": "python tools\\run_manual_playtest.py --no-launch --score input=3 --review-session-index 1 --review-note \"note\"",
        }
    )
    write_json(tmp_path / "manual_review_command_suggestion.json", suggestion)
    write_json(tmp_path / "playtest_telemetry_summary.json", {"sessions": 2, "source_filter": "real_input"})

    report = build_validation(tmp_path)

    assert report["passed"] is False
    assert any(item["name"] == "manual_review_queue_matches_unreviewed_sessions" for item in report["failed_checks"])


def test_goal_handoff_validation_fails_when_review_queue_command_is_unsafe(tmp_path: Path) -> None:
    base_reports(tmp_path)
    suggestion = json.loads((tmp_path / "manual_review_command_suggestion.json").read_text(encoding="utf-8"))
    suggestion.update(
        {
            "action": "review_unreviewed_real_input_session",
            "required_action": "Record the linked qualitative review for real-input session 1 before launching another run.",
            "real_input_sessions": 1,
            "unreviewed_session_indices": [1],
            "review_queue": [{"session_index": 1, "command": "python tools\\run_manual_playtest.py --assert-new"}],
            "suggested_command": "python tools\\run_manual_playtest.py --no-launch --score input=3 --review-session-index 1 --review-note \"note\"",
        }
    )
    write_json(tmp_path / "manual_review_command_suggestion.json", suggestion)
    write_json(tmp_path / "playtest_telemetry_summary.json", {"sessions": 1, "source_filter": "real_input"})

    report = build_validation(tmp_path)

    assert report["passed"] is False
    assert any(item["name"] == "manual_review_queue_matches_unreviewed_sessions" for item in report["failed_checks"])


def test_goal_handoff_validation_fails_when_review_suggestion_uses_foreign_source(tmp_path: Path) -> None:
    base_reports(tmp_path)
    write_json(
        tmp_path / "manual_review_command_suggestion.json",
        {
            "action": "all_real_input_sessions_reviewed",
            "required_action": "All current real-input sessions have reviews; play the next real-input session.",
            "real_input_sessions": 1,
            "reviews": str(tmp_path / "foreign" / "reviews.jsonl"),
            "suggested_command": "python tools\\run_manual_playtest.py --require-review-before-launch --assert-new",
        },
    )

    report = build_validation(tmp_path)

    assert report["passed"] is False
    assert any(item["name"] == "manual_review_suggestion_matches_telemetry_summary" for item in report["failed_checks"])


def test_goal_handoff_validation_fails_when_operator_skips_playtest_preflight(tmp_path: Path) -> None:
    base_reports(tmp_path)
    operator = json.loads((tmp_path / "runpod_operator_checklist.json").read_text(encoding="utf-8"))
    operator["copy_paste_sequence"][4]["commands"] = [
        "python tools\\receive_runpod_assets.py --source <download> --apply --strict",
        "python tools\\run_manual_playtest.py --require-review-before-launch --assert-new",
    ]
    write_json(tmp_path / "runpod_operator_checklist.json", operator)

    report = build_validation(tmp_path)

    assert report["passed"] is False
    assert any(item["name"] == "operator_receive_step_runs_preflight_before_manual_playtest" for item in report["failed_checks"])


def test_goal_handoff_validation_fails_on_doubled_v03_workflow_suffix(tmp_path: Path) -> None:
    base_reports(tmp_path)
    operator = json.loads((tmp_path / "runpod_operator_checklist.json").read_text(encoding="utf-8"))
    operator["jobs"][0]["workflow"] = "ltx_bobber_bite_i2v_v03_runpod_safe_v03_runpod_safe.json"
    write_json(tmp_path / "runpod_operator_checklist.json", operator)

    report = build_validation(tmp_path)

    assert report["passed"] is False
    assert any(item["name"] == "required_workflows_are_v03_runpod_safe" for item in report["failed_checks"])
