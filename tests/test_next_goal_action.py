from __future__ import annotations

import json
from pathlib import Path

from tools.next_goal_action import build_actions, write_reports


def write_json(path: Path, data: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data), encoding="utf-8")


def test_next_goal_action_prioritizes_runpod_and_real_input(tmp_path: Path) -> None:
    write_json(
        tmp_path / "runpod_to_godot_assets.json",
        {
            "import_summary": {
                "required_assets": [
                    {"asset_key": "bobber_basic_bite", "status": "missing", "matched": 0, "min_frames": 4},
                    {"asset_key": "aquarium_plant_idle", "status": "ready", "matched": 4, "min_frames": 4},
                ]
            }
        },
    )
    write_json(
        tmp_path / "runpod_output_import.json",
        {
            "items": [
                {
                    "asset_key": "bobber_basic_bite",
                    "blocking_reason": "missing raw PNG frames",
                    "next_action": "Run/download bobber workflow.",
                }
            ]
        },
    )
    write_json(
        tmp_path / "playtest_telemetry_summary.json",
        {"sessions": 2, "target_progress": {"remaining_sessions": 3}, "target_check": {"passed": False}},
    )
    write_json(tmp_path / "completion_audit.json", {"complete": False})
    write_json(tmp_path / "manual_playtest_run.json", {"remaining_real_input_sessions": 3})
    write_json(tmp_path / "runpod_environment_validation.json", {"blocking_missing_node_types": []})
    write_json(tmp_path / "runpod_custom_nodes_bundle.json", {"passed": True, "zip": "runpod_jobs/custom_nodes/runpod_custom_nodes.zip"})
    write_json(tmp_path / "runpod_pods.json", {"running_comfyui_urls": ["https://abc-8188.proxy.runpod.net"]})
    write_json(tmp_path / "runpod_upload_pack.json", {"passed": True, "output_zip": "runpod_jobs/upload_pack/runpod_upload_pack.zip"})
    write_json(tmp_path / "runpod_start_preflight.json", {"ready_for_cost_approval": True, "selected_pod_id": "pod1", "next_billable_command": "start"})
    write_json(tmp_path / "runpod_asset_receiver.json", {"status": "no_source", "passed": True, "source": ""})
    write_json(tmp_path / "manual_playtest_review_summary.json", {"reviews": 1, "review_gate": {"notes": 1, "note_sample_ready": False}, "checklist_sample_ready": False})
    write_json(
        tmp_path / "manual_review_command_suggestion.json",
        {
            "generated_at": "2026-06-01T21:00:00",
            "real_input_sessions": 2,
            "review_debt": 1,
            "remaining_linked_reviews": 4,
            "next_gate_action": "Record review for the newest real-input session.",
            "unreviewed_session_indices": [2],
            "review_queue": [
                {
                    "session_index": 2,
                    "fish_id": "붕어",
                    "result": "caught",
                    "fish_pattern": "steady",
                    "hookset_quality": "solid",
                    "command": "python tools\\run_manual_playtest.py --no-launch --score input=3 --check cast=pass,hud=pass,tackle=pass,cue=pass,pattern=pass,result=pass,aquarium=pass,reward=pass --review-session-index 2 --review-note \"note\"",
                }
            ],
        },
    )
    write_json(
        tmp_path / "manual_practice_plan.json",
        {
            "completion_evidence": False,
            "source_note": "balance_sim is for practice planning only.",
            "next_command": "python tools\\run_manual_playtest.py --require-review-before-launch --assert-new",
            "drills": [
                {
                    "action": "first_full_loop",
                    "source": "required_first_real_input_session",
                    "drill": "play one full loop",
                    "observe": "cast to result",
                    "check": "result",
                    "evidence_count": 0,
                },
                {
                    "action": "release_reel_reduce_drag",
                    "source": "failure_diagnostic",
                    "drill": "release and drag down",
                    "observe": "release/drag-down cue",
                    "check": "cue",
                    "evidence_count": 2,
                },
            ],
        },
    )

    report = build_actions(tmp_path)

    assert report["runpod_required_blockers"][0]["asset_key"] == "bobber_basic_bite"
    assert report["runpod_required_blockers"][0]["blocking_reason"] == "missing raw PNG frames"
    assert report["real_input_remaining"] == 3
    assert report["manual_review_count"] == 1
    assert report["manual_score_sample_ready"] is False
    assert report["manual_score_coverage"][0] == {
        "key": "input_responsiveness",
        "total": 0,
        "required": 5,
        "missing": 5,
    }
    assert report["manual_missing_score_coverage"][0]["key"] == "input_responsiveness"
    assert report["manual_review_notes"] == 1
    assert report["manual_review_note_sample_ready"] is False
    assert report["manual_checklist_sample_ready"] is False
    assert report["manual_session_link_ready"] is False
    assert report["manual_review_debt"] == 1
    assert report["manual_review_queue_generated_at"] == "2026-06-01T21:00:00"
    assert report["manual_review_queue_real_input_sessions"] == 2
    assert report["manual_review_queue_fresh"] is True
    assert report["manual_remaining_linked_reviews"] == 4
    assert report["manual_next_review_gate_action"] == "Record review for the newest real-input session."
    assert report["manual_unreviewed_session_indices"] == [2]
    assert report["manual_review_queue"][0]["session_index"] == 2
    assert report["manual_review_queue"][0]["fish_id"] == "붕어"
    assert report["runpod_custom_nodes_bundle_passed"] is True
    assert report["runpod_upload_pack_passed"] is True
    assert report["runpod_receiver_status"] == "no_source"
    assert report["runpod_receiver_waiting_for_source"] is True
    assert "runpod_upload_pack.zip" in report["runpod_upload_pack_zip"]
    assert report["selected_pod_id"] == ""
    assert report["actions"][0]["title"] == "Generate required RunPod raw PNG assets"
    assert "missing raw PNG frames" in report["actions"][0]["why"]
    assert "runpod_upload_pack.zip" in report["actions"][0]["why"]
    assert "runpod_operator_checklist.md" in report["actions"][0]["command"]
    assert report["actions"][1]["title"] == "Receive downloaded RunPod raw outputs"
    assert "WAITING/no_source" in report["actions"][1]["why"]
    assert "receive_runpod_assets.py" in report["actions"][1]["command"]
    collect_action = next(item for item in report["actions"] if item["title"] == "Collect scored real-input playtest sessions")
    assert "playtest_cycle.py" in collect_action["command"]
    assert "--watch" in collect_action["command"]
    practice_action = next(item for item in report["actions"] if item["title"] == "Practice handfeel drill before next scored run")
    assert "release_reel_reduce_drag" in practice_action["why"]
    assert "release/drag-down cue" in practice_action["why"]
    assert report["practice_completion_evidence"] is False
    assert report["practice_drills"][1]["source"] == "failure_diagnostic"


def test_write_next_goal_action_report(tmp_path: Path) -> None:
    report = {
        "generated_at": "2026-05-26T01:00:00",
        "completion_complete": False,
        "runpod_required_blockers": [{"asset_key": "char_player_cast", "status": "missing", "matched": 0, "min_frames": 8, "blocking_reason": "missing raw PNG frames", "next_action": "Run/download cast workflow."}],
        "runpod_environment_blockers": ["DenoLTXSequencer"],
        "runpod_custom_nodes_bundle_passed": True,
        "runpod_custom_nodes_bundle_zip": "runpod_jobs/custom_nodes/runpod_custom_nodes.zip",
        "runpod_upload_pack_zip": "runpod_jobs/upload_pack/runpod_upload_pack.zip",
        "runpod_upload_pack_passed": True,
        "runpod_start_preflight_ready": True,
        "runpod_start_preflight_selected_pod": "pod1",
        "runpod_start_preflight_command": "python tools\\runpod_goal_orchestrator.py --pod-id pod1 --apply-start --confirm-cost",
        "runpod_receiver_status": "no_source",
        "runpod_receiver_waiting_for_source": True,
        "runpod_receiver_source": "",
        "selected_pod_id": "pod1",
        "running_comfyui_urls": [],
        "real_input_sessions": 0,
        "real_input_remaining": 5,
        "manual_review_count": 0,
        "manual_score_sample_ready": False,
        "manual_score_coverage": [
            {"key": "input_responsiveness", "total": 0, "required": 5, "missing": 5},
        ],
        "manual_missing_score_coverage": [
            {"key": "input_responsiveness", "total": 0, "required": 5, "missing": 5},
        ],
        "manual_missing_score_keys": ["input_responsiveness"],
        "manual_review_notes": 0,
        "manual_review_note_sample_ready": False,
        "manual_checklist_sample_ready": False,
        "manual_session_link_ready": False,
        "manual_reviewed_session_indices": [],
        "manual_duplicate_session_indices": [],
        "manual_out_of_range_session_indices": [],
        "manual_review_debt": 2,
        "manual_review_queue_generated_at": "2026-06-01T21:00:00",
        "manual_review_queue_real_input_sessions": 2,
        "manual_review_queue_fresh": True,
        "manual_remaining_linked_reviews": 5,
        "manual_next_review_gate_action": "Launch one more real-input session, then refresh this suggestion.",
        "manual_unreviewed_session_indices": [1, 2],
        "manual_review_queue": [
            {
                "session_index": 1,
                "fish_id": "송사리",
                "result": "caught",
                "fail_reason": "",
                "fish_pattern": "steady",
                "hookset_quality": "solid",
                "command": "python tools\\run_manual_playtest.py --no-launch --score input=3 --check cast=pass,hud=pass,tackle=pass,cue=pass,pattern=pass,result=pass,aquarium=pass,reward=pass --review-session-index 1 --review-note \"note\"",
            }
        ],
        "manual_missing_check_coverage": [{"key": "cast", "total": 0, "missing": 5}],
        "polish_priorities": [
            {"severity": "P1", "title": "Pattern feel: dash", "action": "check A/D side matching"}
        ],
        "practice_completion_evidence": False,
        "practice_source_note": "balance_sim is for practice planning only.",
        "practice_drills": [
            {
                "action": "release_reel_reduce_drag",
                "source": "failure_diagnostic",
                "drill": "release and drag down",
                "observe": "release/drag-down cue",
                "check": "cue",
                "evidence_count": 2,
            }
        ],
        "actions": [
            {
                "priority": "P0",
                "title": "Generate required RunPod raw PNG assets",
                "why": "Missing raw PNGs.",
                "command": "Open reports\\runpod_operator_checklist.md and follow the Copy/Paste Run Sequence.",
                "evidence": "reports/runpod_operator_checklist.md + reports/runpod_upload_pack_validation.md",
            },
            {
                "priority": "P0",
                "title": "Receive downloaded RunPod raw outputs",
                "why": "Missing raw PNGs.",
                "command": "python tools\\receive_runpod_assets.py --source <download> --apply --strict",
                "evidence": "reports/runpod_asset_receiver.md + reports/runpod_to_godot_assets.md",
            }
        ],
    }

    json_path, md_path = write_reports(report, tmp_path / "next_goal_action.json")

    assert json.loads(json_path.read_text(encoding="utf-8"))["real_input_remaining"] == 5
    text = md_path.read_text(encoding="utf-8")
    assert "Next Goal Action" in text
    assert "char_player_cast" in text
    assert "missing raw PNG frames" in text
    assert "Run/download cast workflow." in text
    assert "Copy/Paste Run Sequence" in text
    assert "receive_runpod_assets.py" in text
    assert "Top Polish Priorities" in text
    assert "Pattern feel: dash" in text
    assert "RunPod Environment Blockers" in text
    assert "DenoLTXSequencer" in text
    assert "RunPod upload pack: PASS" in text
    assert "RunPod start preflight: READY" in text
    assert "RunPod receiver: WAITING" in text
    assert "RunPod custom nodes bundle: PASS" in text
    assert "runpod_custom_nodes.zip" in text
    assert "runpod_upload_pack.zip" in text
    assert "Selected RunPod Pod" in text
    assert "pod1" in text
    assert "Manual scored reviews: 0/5" in text
    assert "Manual score coverage: INCOMPLETE" in text
    assert "Manual Score Coverage Gaps" in text
    assert "Practice plan completion evidence: NO" in text
    assert "Manual Practice Drills" in text
    assert "release_reel_reduce_drag" in text
    assert "balance_sim is for practice planning only" in text
    assert "input_responsiveness" in text
    assert "input_responsiveness: 0/5, missing 5" in text
    assert "Manual review notes: 0/5" in text
    assert "Manual checklist coverage: INCOMPLETE" in text
    assert "Manual session links: INCOMPLETE" in text
    assert "Manual review debt: 2" in text
    assert "Manual review queue generated: 2026-06-01T21:00:00" in text
    assert "Manual review queue sessions: 2" in text
    assert "Manual review queue freshness: FRESH" in text
    assert "Manual linked reviews remaining: 5" in text
    assert "Next review gate action: Launch one more real-input session" in text
    assert "Manual Checklist Coverage Gaps" in text
    assert "Manual Session Link Gaps" in text
    assert "unreviewed indices: 1, 2" in text
    assert "Manual Review Queue" in text
    assert "Session 1 · 송사리 · caught" in text
    assert "--review-session-index 1" in text


def test_next_goal_action_prioritizes_environment_warning(tmp_path: Path) -> None:
    write_json(tmp_path / "runpod_to_godot_assets.json", {"import_summary": {"required_assets": []}})
    write_json(tmp_path / "runpod_environment_validation.json", {"blocking_missing_node_types": ["DenoLTXSequencer"]})
    write_json(tmp_path / "runpod_custom_nodes_bundle.json", {"passed": True, "zip": "runpod_jobs/custom_nodes/runpod_custom_nodes.zip"})
    write_json(tmp_path / "runpod_pods.json", {"running_comfyui_urls": ["https://abc-8188.proxy.runpod.net"]})
    write_json(tmp_path / "playtest_telemetry_summary.json", {"sessions": 5, "target_progress": {"remaining_sessions": 0}, "target_check": {"passed": True}})
    write_json(tmp_path / "completion_audit.json", {"complete": False})
    write_json(tmp_path / "manual_playtest_review_summary.json", {"reviews": 5, "score_counts": {"input_responsiveness": 5, "fishing_readability": 5, "fight_tension": 5, "reward_clarity": 5, "aquarium_motivation": 5, "visual_polish": 5}, "review_gate": {"notes": 5, "note_sample_ready": True}, "checklist_sample_ready": True, "reviewed_session_indices": [1, 2, 3, 4, 5], "duplicate_session_indices": []})

    report = build_actions(tmp_path)

    assert report["actions"][0]["title"] == "Install RunPod Deno custom nodes before workflow execution"
    assert report["actions"][1]["title"] == "Refresh/repair RunPod Deno LTX environment"
    assert report["runpod_environment_blockers"] == ["DenoLTXSequencer"]
    assert "runpod_custom_nodes.zip" in report["actions"][0]["command"]
    assert "fetch_runpod_object_info.py" in report["actions"][1]["command"]


def test_next_goal_action_prioritizes_exited_runpod_pod(tmp_path: Path) -> None:
    write_json(tmp_path / "runpod_to_godot_assets.json", {"import_summary": {"required_assets": []}})
    write_json(tmp_path / "runpod_environment_validation.json", {"blocking_missing_node_types": []})
    write_json(tmp_path / "runpod_custom_nodes_bundle.json", {"passed": True, "zip": "runpod_jobs/custom_nodes/runpod_custom_nodes.zip"})
    write_json(tmp_path / "runpod_pods.json", {"running_comfyui_urls": [], "pods": [{"id": "pod1", "desired_status": "EXITED"}]})
    write_json(tmp_path / "runpod_start_preflight.json", {"ready_for_cost_approval": True, "selected_pod_id": "pod1", "next_billable_command": "python tools\\runpod_goal_orchestrator.py --pod-id pod1 --apply-start --confirm-cost"})
    write_json(tmp_path / "playtest_telemetry_summary.json", {"sessions": 5, "target_progress": {"remaining_sessions": 0}, "target_check": {"passed": True}})
    write_json(tmp_path / "completion_audit.json", {"complete": False})
    write_json(tmp_path / "manual_playtest_review_summary.json", {"reviews": 5, "score_counts": {"input_responsiveness": 5, "fishing_readability": 5, "fight_tension": 5, "reward_clarity": 5, "aquarium_motivation": 5, "visual_polish": 5}, "review_gate": {"notes": 5, "note_sample_ready": True}, "checklist_sample_ready": True, "reviewed_session_indices": [1, 2, 3, 4, 5], "duplicate_session_indices": []})

    report = build_actions(tmp_path)

    assert report["actions"][0]["title"] == "Confirm RunPod start preflight before cost approval"
    assert "runpod_start_preflight.py" in report["actions"][0]["command"]
    assert report["actions"][1]["title"] == "Start/discover active RunPod ComfyUI Pod"
    assert "pod1" in report["actions"][1]["why"]
    assert report["selected_pod_id"] == "pod1"
    assert report["runpod_start_preflight_ready"] is True
    assert "runpod_goal_orchestrator.py" in report["actions"][1]["command"]
    assert "--pod-id pod1" in report["actions"][1]["command"]
    assert "--apply-start" in report["actions"][1]["command"]
    assert "--confirm-cost" in report["actions"][1]["command"]


def test_next_goal_action_requires_qualitative_reviews_after_sessions(tmp_path: Path) -> None:
    write_json(tmp_path / "runpod_to_godot_assets.json", {"import_summary": {"required_assets": []}})
    write_json(tmp_path / "runpod_environment_validation.json", {"blocking_missing_node_types": []})
    write_json(tmp_path / "runpod_custom_nodes_bundle.json", {"passed": True, "zip": "runpod_jobs/custom_nodes/runpod_custom_nodes.zip"})
    write_json(tmp_path / "runpod_pods.json", {"running_comfyui_urls": ["https://abc-8188.proxy.runpod.net"]})
    write_json(tmp_path / "playtest_telemetry_summary.json", {"sessions": 5, "target_progress": {"remaining_sessions": 0}, "target_check": {"passed": True}})
    write_json(tmp_path / "completion_audit.json", {"complete": False})
    write_json(tmp_path / "manual_playtest_review_summary.json", {"reviews": 2, "review_gate": {"notes": 2, "note_sample_ready": False}})

    report = build_actions(tmp_path)

    assert report["manual_review_count"] == 2
    assert any(item["title"] == "Record qualitative polish reviews" for item in report["actions"])


def test_next_goal_action_keeps_review_debt_as_p0_after_minimum_sample_ready(tmp_path: Path) -> None:
    write_json(tmp_path / "runpod_to_godot_assets.json", {"import_summary": {"required_assets": []}})
    write_json(tmp_path / "runpod_environment_validation.json", {"blocking_missing_node_types": []})
    write_json(tmp_path / "runpod_custom_nodes_bundle.json", {"passed": True, "zip": "runpod_jobs/custom_nodes/runpod_custom_nodes.zip"})
    write_json(tmp_path / "runpod_pods.json", {"running_comfyui_urls": ["https://abc-8188.proxy.runpod.net"]})
    write_json(tmp_path / "playtest_telemetry_summary.json", {"sessions": 8, "target_progress": {"remaining_sessions": 0}, "target_check": {"passed": True}})
    write_json(tmp_path / "completion_audit.json", {"complete": False})
    write_json(
        tmp_path / "manual_playtest_review_summary.json",
        {
            "reviews": 5,
            "score_counts": {"input_responsiveness": 5, "fishing_readability": 5, "fight_tension": 5, "reward_clarity": 5, "aquarium_motivation": 5, "visual_polish": 5},
            "review_gate": {"notes": 5, "note_sample_ready": True},
            "checklist_sample_ready": True,
            "missing_check_coverage": [],
            "reviewed_session_indices": [1, 2, 3, 4, 5],
            "duplicate_session_indices": [],
        },
    )
    write_json(
        tmp_path / "manual_review_command_suggestion.json",
        {
            "review_debt": 3,
            "real_input_sessions": 8,
            "remaining_linked_reviews": 0,
            "unreviewed_session_indices": [6, 7, 8],
            "review_queue": [{"session_index": 6, "fish_id": "붕어", "command": "python tools\\run_manual_playtest.py --review-session-index 6"}],
        },
    )

    report = build_actions(tmp_path)

    assert report["manual_review_debt"] == 3
    assert report["actions"][0]["title"] == "Record qualitative polish reviews"
    assert "session 6" in report["actions"][0]["why"]
    assert "record_suggested_review.py" in report["actions"][0]["command"]


def test_next_goal_action_requires_missing_checklist_coverage_after_reviews(tmp_path: Path) -> None:
    write_json(tmp_path / "runpod_to_godot_assets.json", {"import_summary": {"required_assets": []}})
    write_json(tmp_path / "runpod_environment_validation.json", {"blocking_missing_node_types": []})
    write_json(tmp_path / "runpod_custom_nodes_bundle.json", {"passed": True, "zip": "runpod_jobs/custom_nodes/runpod_custom_nodes.zip"})
    write_json(tmp_path / "runpod_pods.json", {"running_comfyui_urls": ["https://abc-8188.proxy.runpod.net"]})
    write_json(tmp_path / "playtest_telemetry_summary.json", {"sessions": 5, "target_progress": {"remaining_sessions": 0}, "target_check": {"passed": True}})
    write_json(tmp_path / "completion_audit.json", {"complete": False})
    write_json(
        tmp_path / "manual_playtest_review_summary.json",
        {
            "reviews": 5,
            "score_counts": {"input_responsiveness": 5, "fishing_readability": 5, "fight_tension": 5, "reward_clarity": 5, "aquarium_motivation": 5, "visual_polish": 5},
            "review_gate": {"notes": 5, "note_sample_ready": True},
            "checklist_sample_ready": False,
            "missing_check_coverage": [{"key": "cue", "total": 2, "missing": 3}],
            "reviewed_session_indices": [1, 2, 3, 4, 5],
            "duplicate_session_indices": [],
        },
    )

    report = build_actions(tmp_path)

    assert report["manual_review_count"] == 5
    assert report["manual_checklist_sample_ready"] is False
    assert report["manual_missing_check_coverage"][0]["key"] == "cue"
    assert any("Checklist coverage is incomplete" in item["why"] for item in report["actions"])


def test_next_goal_action_requires_missing_session_links_after_reviews(tmp_path: Path) -> None:
    write_json(tmp_path / "runpod_to_godot_assets.json", {"import_summary": {"required_assets": []}})
    write_json(tmp_path / "runpod_environment_validation.json", {"blocking_missing_node_types": []})
    write_json(tmp_path / "runpod_custom_nodes_bundle.json", {"passed": True, "zip": "runpod_jobs/custom_nodes/runpod_custom_nodes.zip"})
    write_json(tmp_path / "runpod_pods.json", {"running_comfyui_urls": ["https://abc-8188.proxy.runpod.net"]})
    write_json(tmp_path / "playtest_telemetry_summary.json", {"sessions": 5, "target_progress": {"remaining_sessions": 0}, "target_check": {"passed": True}})
    write_json(tmp_path / "completion_audit.json", {"complete": False})
    write_json(
        tmp_path / "manual_playtest_review_summary.json",
        {
            "reviews": 5,
            "score_counts": {"input_responsiveness": 5, "fishing_readability": 5, "fight_tension": 5, "reward_clarity": 5, "aquarium_motivation": 5, "visual_polish": 5},
            "review_gate": {"notes": 5, "note_sample_ready": True},
            "checklist_sample_ready": True,
            "missing_check_coverage": [],
            "reviewed_session_indices": [1, 2, 3],
            "duplicate_session_indices": [],
        },
    )

    report = build_actions(tmp_path)

    assert report["manual_session_link_ready"] is False
    assert report["manual_reviewed_session_indices"] == [1, 2, 3]
    assert any("Review session links are incomplete" in item["why"] for item in report["actions"])


def test_next_goal_action_requires_missing_review_notes_after_reviews(tmp_path: Path) -> None:
    write_json(tmp_path / "runpod_to_godot_assets.json", {"import_summary": {"required_assets": []}})
    write_json(tmp_path / "runpod_environment_validation.json", {"blocking_missing_node_types": []})
    write_json(tmp_path / "runpod_custom_nodes_bundle.json", {"passed": True, "zip": "runpod_jobs/custom_nodes/runpod_custom_nodes.zip"})
    write_json(tmp_path / "runpod_pods.json", {"running_comfyui_urls": ["https://abc-8188.proxy.runpod.net"]})
    write_json(tmp_path / "playtest_telemetry_summary.json", {"sessions": 5, "target_progress": {"remaining_sessions": 0}, "target_check": {"passed": True}})
    write_json(tmp_path / "completion_audit.json", {"complete": False})
    full_check_counts = {
        key: {"total": 5, "missing": 0}
        for key in ["cast", "hud", "tackle", "cue", "pattern", "result", "aquarium", "reward"]
    }
    write_json(
        tmp_path / "manual_playtest_review_summary.json",
        {
            "reviews": 5,
            "score_counts": {"input_responsiveness": 5, "fishing_readability": 5, "fight_tension": 5, "reward_clarity": 5, "aquarium_motivation": 5, "visual_polish": 5},
            "review_gate": {"notes": 3, "note_sample_ready": False},
            "checklist_sample_ready": True,
            "check_coverage": full_check_counts,
            "missing_check_coverage": [],
            "reviewed_session_indices": [1, 2, 3, 4, 5],
            "duplicate_session_indices": [],
        },
    )

    report = build_actions(tmp_path)

    assert report["manual_review_count"] == 5
    assert report["manual_review_notes"] == 3
    assert report["manual_review_note_sample_ready"] is False
    assert any("Review notes are incomplete: 3/5" in item["why"] for item in report["actions"])


def test_next_goal_action_requires_missing_score_coverage_after_reviews(tmp_path: Path) -> None:
    write_json(tmp_path / "runpod_to_godot_assets.json", {"import_summary": {"required_assets": []}})
    write_json(tmp_path / "runpod_environment_validation.json", {"blocking_missing_node_types": []})
    write_json(tmp_path / "runpod_custom_nodes_bundle.json", {"passed": True, "zip": "runpod_jobs/custom_nodes/runpod_custom_nodes.zip"})
    write_json(tmp_path / "runpod_pods.json", {"running_comfyui_urls": ["https://abc-8188.proxy.runpod.net"]})
    write_json(tmp_path / "playtest_telemetry_summary.json", {"sessions": 5, "target_progress": {"remaining_sessions": 0}, "target_check": {"passed": True}})
    write_json(tmp_path / "completion_audit.json", {"complete": False})
    full_check_counts = {
        key: {"total": 5, "missing": 0}
        for key in ["cast", "hud", "tackle", "cue", "pattern", "result", "aquarium", "reward"]
    }
    write_json(
        tmp_path / "manual_playtest_review_summary.json",
        {
            "reviews": 5,
            "score_counts": {"input_responsiveness": 5, "fishing_readability": 4, "fight_tension": 5, "reward_clarity": 5, "aquarium_motivation": 5, "visual_polish": 5},
            "review_gate": {"notes": 5, "note_sample_ready": True},
            "checklist_sample_ready": True,
            "check_coverage": full_check_counts,
            "missing_check_coverage": [],
            "reviewed_session_indices": [1, 2, 3, 4, 5],
            "duplicate_session_indices": [],
        },
    )

    report = build_actions(tmp_path)

    assert report["manual_score_sample_ready"] is False
    assert report["manual_missing_score_coverage"] == [
        {"key": "fishing_readability", "total": 4, "required": 5, "missing": 1}
    ]
    assert report["manual_missing_score_keys"] == ["fishing_readability"]
    assert any("Score coverage is incomplete for: fishing_readability" in item["why"] for item in report["actions"])
