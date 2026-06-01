from __future__ import annotations

import json
from pathlib import Path

from tools.goal_dashboard import build_dashboard, write_reports


def write_json(path: Path, data: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data), encoding="utf-8")


def test_goal_dashboard_summarizes_blockers(tmp_path: Path) -> None:
    write_json(tmp_path / "verification_summary.json", {"passed": True})
    write_json(tmp_path / "godot_asset_integration.json", {"passed": True, "failed_checks": []})
    write_json(
        tmp_path / "completion_audit.json",
        {
            "complete": False,
            "placeholder_assets": ["bobber_basic_bite"],
            "quality_review_assets": ["bobber_basic_bite"],
            "runpod_required_assets": [
                {"asset_key": "bobber_basic_bite", "status": "missing", "matched": 0, "min_frames": 4, "workflow": "bobber.json"}
            ],
        },
    )
    write_json(
        tmp_path / "next_goal_action.json",
        {
            "runpod_required_blockers": [
                {"asset_key": "bobber_basic_bite", "blocking_reason": "missing raw PNG frames", "next_action": "run bobber"}
            ],
            "runpod_environment_blockers": ["DenoLTXSequencer"],
            "runpod_upload_pack_passed": True,
            "runpod_upload_pack_zip": "runpod_upload_pack.zip",
            "runpod_custom_nodes_bundle_passed": True,
            "runpod_custom_nodes_bundle_zip": "runpod_custom_nodes.zip",
            "runpod_start_preflight_ready": True,
            "runpod_start_preflight_selected_pod": "pod1",
            "runpod_start_preflight_command": "python tools\\runpod_goal_orchestrator.py --pod-id pod1 --apply-start --confirm-cost",
            "running_comfyui_urls": [],
            "selected_pod_id": "pod1",
            "real_input_sessions": 2,
            "manual_review_count": 1,
            "manual_reviewed_session_indices": [1],
            "actions": [
                {
                    "priority": "P0",
                    "title": "Generate required RunPod raw PNG assets",
                    "command": "Open reports\\runpod_operator_checklist.md and follow the Copy/Paste Run Sequence.",
                },
                {
                    "priority": "P0",
                    "title": "Receive downloaded RunPod raw outputs",
                    "command": "receive",
                },
            ],
        },
    )
    write_json(
        tmp_path / "playtest_telemetry_summary.json",
        {
            "sessions": 2,
            "next_playtest_focus": ["play more"],
            "failure_diagnostics": [
                {
                    "fail_reason": "line_break",
                    "count": 2,
                    "top_feedback_action": "release_reel_reduce_drag",
                    "top_feedback_controls": "좌클릭 release,휠↓",
                    "tuning_action": "Strengthen high-tension release/drag-down cue before lowering fish pressure.",
                }
            ],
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
        tmp_path / "manual_playtest_run.json",
        {
            "playtest_card": {
                "objective": "Play one real-input loop.",
                "watch": ["cue clarity"],
                "controls": ["Left hold/release"],
                "stop_after": "one result",
                "record": "python tools\\run_manual_playtest.py --no-launch --review-session-index 1",
            }
        },
    )
    write_json(
        tmp_path / "next_manual_playtest_packet.json",
        {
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
                "Check whether the compact tackle HUD stays readable.",
                "After the run, record score/check values with the suggested command.",
            ],
        },
    )
    write_json(
        tmp_path / "manual_playtest_review_summary.json",
        {
            "reviews": 1,
            "review_gate": {"notes": 1},
            "score_counts": {"input_responsiveness": 5, "fishing_readability": 2},
            "check_coverage": {"cast": {"missing": 0}},
        },
    )
    write_json(tmp_path / "polish_priority_plan.json", {"priorities": [{"severity": "P0", "title": "Replace assets", "action": "run RunPod"}]})
    write_json(
        tmp_path / "runpod_asset_receiver.json",
        {
            "status": "no_source",
            "passed": True,
            "source": "",
            "next_action": "Run the RunPod upload pack, download raw PNG outputs, then rerun this script with --source <downloaded_zip_or_folder> --apply --strict.",
        },
    )
    write_json(
        tmp_path / "runpod_start_approval_packet.json",
        {
            "ready_for_user_approval": True,
            "did_start_runpod": False,
            "download_rules_match_required_assets": True,
            "download_rules_have_frame_outputs": True,
            "required_download_rules": [
                {
                    "asset_key": "bobber_basic_bite",
                    "keywords": ["bobber_bite", "bobber"],
                    "min_frames": 4,
                    "expected_output": "outputs/ltx/raw/bobber_bite/frame*.png",
                }
            ],
            "download_acceptance_checks": [
                "Downloaded source must be a RunPod raw PNG output zip/folder, not the upload pack or handoff bundle.",
                "Use outputs/ltx/raw/*/frame*.png raw frames; MP4 preview files are not sprite inputs.",
            ],
        },
    )
    write_json(
        tmp_path / "runpod_operator_checklist.json",
        {
            "operator_phase": {
                "phase": "start_runpod_environment",
                "status": "NEEDS APPROVAL",
                "next_command": "start",
                "done_when": "running URL",
            }
        },
    )

    dashboard = build_dashboard(tmp_path)

    assert dashboard["verification_passed"] is True
    assert dashboard["asset_integration"]["passed"] is True
    assert dashboard["asset_progress"]["ready"] == 0
    assert dashboard["asset_progress"]["total"] == 1
    assert dashboard["runpod"]["environment_blocker_count"] == 1
    assert dashboard["runpod"]["operator_phase"]["phase"] == "start_runpod_environment"
    assert dashboard["runpod"]["start_preflight_ready"] is True
    assert "confirm-cost" in dashboard["runpod"]["start_preflight_command"]
    assert dashboard["runpod"]["approval_packet_ready"] is True
    assert dashboard["runpod"]["approval_packet_did_start"] is False
    assert dashboard["runpod"]["approval_packet_download_rules_match"] is True
    assert dashboard["runpod"]["approval_packet_download_rules_frame_outputs"] is True
    assert dashboard["runpod"]["approval_packet_rules"][0]["asset_key"] == "bobber_basic_bite"
    assert "raw PNG output" in dashboard["runpod"]["approval_packet_download_checks"][0]
    assert dashboard["runpod"]["receiver_status"] == "no_source"
    assert dashboard["runpod"]["receiver_waiting_for_source"] is True
    assert dashboard["playtest"]["real_input_sessions"] == 2
    assert dashboard["playtest"]["preflight_status"] == "READY_TO_LAUNCH"
    assert dashboard["playtest"]["preflight_ready_to_launch"] is True
    assert dashboard["playtest"]["final_asset_visuals_pending"] is True
    assert "fallback/input feel" in dashboard["playtest"]["asset_visual_note"]
    assert dashboard["playtest"]["after_session_review_flow"]["after_play_command"] == "python tools\\suggest_manual_review_command.py"
    assert dashboard["playtest"]["after_session_review_flow"]["suggested_scores"]["visual"] == 2
    assert dashboard["playtest"]["after_session_review_flow"]["suggested_checks"]["result"] == "na"
    assert dashboard["playtest"]["failure_diagnostics"][0]["fail_reason"] == "line_break"
    assert dashboard["playtest"]["failure_diagnostics"][0]["top_feedback_action"] == "release_reel_reduce_drag"
    assert dashboard["playtest"]["score_ready_keys"] == 1
    assert dashboard["playtest"]["score_coverage"][0] == {
        "key": "input_responsiveness",
        "total": 5,
        "required": 5,
        "missing": 0,
    }
    assert dashboard["playtest"]["score_coverage"][1]["missing"] == 3
    assert dashboard["playtest"]["missing_score_coverage"][0]["key"] == "fishing_readability"
    assert dashboard["playtest"]["review_notes"] == 1
    assert dashboard["playtest"]["checklist_ready_keys"] == 1
    assert dashboard["playtest"]["checklist_coverage"][0] == {
        "key": "cast",
        "total": 5,
        "required": 5,
        "missing": 0,
    }
    assert dashboard["playtest"]["missing_checklist_coverage"][0]["key"] == "hud"
    assert dashboard["phases"][1]["name"] == "Godot asset integration"
    assert dashboard["phases"][1]["status"] == "PASS"
    assert dashboard["phases"][2]["status"] == "BLOCKED"
    assert dashboard["top_actions"][0]["command"].startswith("Open reports")
    assert dashboard["playtest_card"]["objective"] == "Play one real-input loop."
    assert dashboard["playtest_card"]["watch"] == ["cue clarity"]
    assert dashboard["execution_brief"][0]["mode"] == "RunPod environment"
    assert dashboard["execution_brief"][0]["status"] == "NEEDS ACTION"
    assert "approval" in dashboard["execution_brief"][0]
    assert dashboard["execution_brief"][1]["mode"] == "RunPod asset generation"
    assert "runpod_operator_checklist.md" in dashboard["execution_brief"][1]["primary_command"]
    assert dashboard["execution_brief"][2]["mode"] == "RunPod asset receive"
    assert dashboard["execution_brief"][2]["status"] == "WAITING"
    assert dashboard["execution_brief"][2]["primary_command"] == "receive"


def test_goal_dashboard_runpod_environment_ready_is_independent_from_assets(tmp_path: Path) -> None:
    write_json(tmp_path / "verification_summary.json", {"passed": True})
    write_json(tmp_path / "godot_asset_integration.json", {"passed": True, "failed_checks": []})
    write_json(
        tmp_path / "completion_audit.json",
        {
            "complete": False,
            "placeholder_assets": ["bobber_basic_bite"],
            "runpod_required_assets": [
                {"asset_key": "bobber_basic_bite", "status": "missing", "matched": 0, "min_frames": 4, "workflow": "bobber.json"}
            ],
        },
    )
    write_json(
        tmp_path / "next_goal_action.json",
        {
            "runpod_required_blockers": [{"asset_key": "bobber_basic_bite", "status": "missing"}],
            "runpod_environment_blockers": [],
            "running_comfyui_urls": ["https://example.runpod.net"],
            "actions": [],
        },
    )
    write_json(tmp_path / "playtest_telemetry_summary.json", {"sessions": 0})
    write_json(tmp_path / "manual_playtest_review_summary.json", {"reviews": 0, "review_gate": {"notes": 0}, "score_counts": {}})
    write_json(tmp_path / "polish_priority_plan.json", {"priorities": []})

    dashboard = build_dashboard(tmp_path)

    assert dashboard["asset_progress"]["ready"] == 0
    assert dashboard["execution_brief"][0]["mode"] == "RunPod environment"
    assert dashboard["execution_brief"][0]["status"] == "READY"
    assert "billable RunPod" in dashboard["execution_brief"][0]["approval"]
    assert dashboard["execution_brief"][1]["mode"] == "RunPod asset generation"
    assert dashboard["execution_brief"][1]["status"] == "NEEDS ACTION"
    assert dashboard["execution_brief"][2]["mode"] == "RunPod asset receive"
    assert dashboard["execution_brief"][2]["status"] == "NEEDS ACTION"


def test_goal_dashboard_report_renders_tables(tmp_path: Path) -> None:
    report = {
        "generated_at": "2026-05-26T00:00:00",
        "completion_complete": False,
        "verification_passed": True,
        "asset_integration": {
            "passed": True,
            "failed_checks": [],
            "report": "reports/godot_asset_integration.md",
        },
        "asset_progress": {
            "ready": 0,
            "total": 1,
            "placeholder_assets": ["bobber_basic_bite"],
            "quality_review_assets": ["bobber_basic_bite"],
        },
        "runpod": {
            "selected_pod_id": "pod1",
            "running_comfyui_urls": 0,
            "environment_blockers": ["DenoLTXSequencer"],
            "environment_blocker_count": 1,
            "upload_pack_passed": True,
            "upload_pack_zip": "upload.zip",
            "custom_nodes_bundle_passed": True,
            "custom_nodes_zip": "nodes.zip",
            "operator_phase": {
                "phase": "start_runpod_environment",
                "status": "NEEDS APPROVAL",
                "next_command": "start",
                "done_when": "running URL",
            },
            "start_preflight_ready": True,
            "start_preflight_pod": "pod1",
            "start_preflight_command": "python tools\\runpod_goal_orchestrator.py --pod-id pod1 --apply-start --confirm-cost",
            "approval_packet_ready": True,
            "approval_packet_did_start": False,
            "approval_packet_download_rules_match": True,
            "approval_packet_download_rules_frame_outputs": True,
            "approval_packet_rules": [
                {
                    "asset_key": "bobber_basic_bite",
                    "keywords": ["bobber_bite", "bobber"],
                    "min_frames": 4,
                    "expected_output": "outputs/ltx/raw/bobber_bite/frame*.png",
                }
            ],
            "approval_packet_download_checks": [
                "Use outputs/ltx/raw/*/frame*.png raw frames; MP4 preview files are not sprite inputs."
            ],
            "receiver_status": "no_source",
            "receiver_waiting_for_source": True,
            "receiver_source": "",
            "receiver_next_action": "Download raw PNGs.",
        },
        "playtest": {
            "real_input_sessions": 0,
            "real_input_remaining": 5,
            "preflight_status": "READY_TO_LAUNCH",
            "preflight_ready_to_launch": True,
            "final_asset_visuals_pending": True,
            "asset_visual_note": "This launch is suitable for fallback/input feel validation; final visual review still needs downloaded RunPod raw PNG assets.",
            "manual_reviews": 0,
            "score_ready_keys": 0,
            "score_total_keys": 6,
            "review_notes": 0,
            "reviewed_session_links": 0,
            "checklist_ready_keys": 0,
            "checklist_total_keys": 8,
            "score_coverage": [
                {"key": "input_responsiveness", "total": 0, "required": 5, "missing": 5},
                {"key": "fishing_readability", "total": 0, "required": 5, "missing": 5},
                {"key": "fight_tension", "total": 0, "required": 5, "missing": 5},
                {"key": "reward_clarity", "total": 0, "required": 5, "missing": 5},
                {"key": "aquarium_motivation", "total": 0, "required": 5, "missing": 5},
                {"key": "visual_polish", "total": 0, "required": 5, "missing": 5},
            ],
            "missing_score_coverage": [
                {"key": "input_responsiveness", "total": 0, "required": 5, "missing": 5},
            ],
            "checklist_coverage": [
                {"key": "cast", "total": 0, "required": 5, "missing": 5},
                {"key": "hud", "total": 0, "required": 5, "missing": 5},
                {"key": "tackle", "total": 0, "required": 5, "missing": 5},
                {"key": "cue", "total": 0, "required": 5, "missing": 5},
                {"key": "pattern", "total": 0, "required": 5, "missing": 5},
                {"key": "result", "total": 0, "required": 5, "missing": 5},
                {"key": "aquarium", "total": 0, "required": 5, "missing": 5},
                {"key": "reward", "total": 0, "required": 5, "missing": 5},
            ],
            "missing_checklist_coverage": [
                {"key": "cast", "total": 0, "required": 5, "missing": 5},
            ],
            "next_focus": [],
            "failure_diagnostics": [
                {
                    "fail_reason": "line_break",
                    "count": 2,
                    "top_feedback_action": "release_reel_reduce_drag",
                    "top_feedback_controls": "좌클릭 release,휠↓",
                    "tuning_action": "Strengthen high-tension release/drag-down cue before lowering fish pressure.",
                }
            ],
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
                    "After the run, record score/check values with the suggested command.",
                ],
            },
        },
        "playtest_card": {
            "objective": "Play one real-input loop.",
            "watch": ["cue clarity"],
            "controls": ["Left hold/release"],
            "stop_after": "one result",
            "record": "python tools\\run_manual_playtest.py --no-launch --review-session-index 1",
            "after_play_record": "python tools\\suggest_manual_review_command.py",
        },
        "required_assets": [
            {"asset_key": "bobber_basic_bite", "status": "missing", "matched": 0, "min_frames": 4, "workflow": "bobber.json", "next_action": "run bobber"}
        ],
        "top_actions": [{"priority": "P0", "title": "Start Pod", "command": "start"}],
        "polish_priorities": [{"severity": "P0", "title": "Replace assets", "action": "run RunPod"}],
        "phases": [{"name": "base verification", "status": "PASS", "evidence": "verification"}],
        "execution_brief": [
            {
                "mode": "RunPod environment",
                "status": "NEEDS ACTION",
                "why": "start pod",
                "primary_command": "start",
                "secondary_command": "install nodes",
                "done_when": "ComfyUI is ready",
                "approval": "Explicit user approval required.",
            }
        ],
    }

    json_path, md_path = write_reports(report, tmp_path / "goal_dashboard.json")

    parsed = json.loads(json_path.read_text(encoding="utf-8"))
    text = md_path.read_text(encoding="utf-8")
    assert parsed["completion_complete"] is False
    assert "Goal Dashboard" in text
    assert "Godot asset integration: PASS" in text
    assert "Required RunPod Assets" in text
    assert "bobber_basic_bite" in text
    assert "RunPod Handoff" in text
    assert "RunPod approval packet: READY" in text
    assert "RunPod receiver: WAITING" in text
    assert "Manual preflight: READY_TO_LAUNCH" in text
    assert "Final asset visuals pending: YES" in text
    assert "asset visual note: This launch is suitable for fallback/input feel validation" in text
    assert "receiver: WAITING" in text
    assert "receiver next: Download raw PNGs." in text
    assert "start preflight: READY" in text
    assert "approval packet: READY" in text
    assert "approval packet did start RunPod: NO" in text
    assert "approval download rules match assets: YES" in text
    assert "approval download rules are raw frame outputs: YES" in text
    assert "preflight-approved billable command" in text
    assert "RunPod Download Acceptance" in text
    assert "bobber_bite, bobber" in text
    assert "RunPod Download Checks" in text
    assert "operator phase: `start_runpod_environment`" in text
    assert "next command: `start`" in text
    assert "Execution Brief" in text
    assert "Score coverage: 0/6" in text
    assert "Manual Score Coverage" in text
    assert "input_responsiveness" in text
    assert "0/5" in text
    assert "Manual Checklist Coverage" in text
    assert "| cast | 0/5 | 5 |" in text
    assert "Failure Diagnostics" in text
    assert "line_break" in text
    assert "release_reel_reduce_drag" in text
    assert "Review notes: 0/5" in text
    assert "Next Real-Input Session" in text
    assert "Play one real-input loop." in text
    assert "Left hold/release" in text
    assert "--review-session-index 1" in text
    assert "after session: `python tools\\suggest_manual_review_command.py`" in text
    assert "review action: Play one real-input session before recording score/check review data." in text
    assert "score seed: `input=3, readability=3, fight=3, reward=3, aquarium=3, visual=2`" in text
    assert "check seed: `cast=na, hud=na, tackle=na, cue=na, pattern=na, result=na, aquarium=na, reward=na`" in text
    assert "after-session observations" in text
    assert "ComfyUI is ready" in text
    assert "approval: Explicit user approval required." in text
