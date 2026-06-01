from __future__ import annotations

import json
from pathlib import Path

from tools.completion_audit import audit_completion, write_reports


def write_playtest_packet(path: Path, command: str = "python tools\\run_manual_playtest.py --require-review-before-launch --assert-new") -> None:
    (path.parent / "godot_asset_integration.json").write_text(
        json.dumps({"passed": True, "failed_checks": []}),
        encoding="utf-8",
    )
    path.write_text(
        json.dumps(
            {
                "status": "READY_TO_LAUNCH",
                "safe_to_launch": True,
                "next_command_safe": True,
                "next_command": command,
                "asset_visuals_pending": True,
                "checklist": [{"key": f"check_{index}", "observe": "observe"} for index in range(8)],
                "contexts": [{"surface": f"context_{index}"} for index in range(3)],
            }
        ),
        encoding="utf-8",
    )


def write_handoff_reports(tmp_path: Path) -> None:
    download_rules = [
        {
            "asset_key": "bobber_basic_bite",
            "expected_output": "outputs/ltx/raw/bobber_bite/frame*.png",
            "min_frames": 4,
            "workflow": "ltx_bobber_bite_i2v_v03_runpod_safe.json",
        }
    ]
    goal_state = {
        "immediate_handoff": {
            "runpod": {
                "approval_ready": True,
                "billable_command": "python tools\\runpod_goal_orchestrator.py --pod-id tt1byoynu1iadf --apply-start --confirm-cost",
                "download_rules_match": True,
                "download_rules_are_raw_frames": True,
                "download_rules": download_rules,
                "download_checks": ["Use outputs/ltx/raw/*/frame*.png raw frames."],
                "receiver_next": "Download raw PNG outputs, then receive them.",
            },
            "playtest": {
                "record": "python tools\\run_manual_playtest.py --require-review-before-launch --assert-new",
                "after_session": "python tools\\suggest_manual_review_command.py",
                "review_action": "Play one real-input session before recording review data.",
                "score_seed": {"input": 3, "readability": 3},
                "check_seed": {"cast": "na", "hud": "na"},
                "asset_visual_note": "Fallback feel validation only.",
            },
        }
    }
    approval = {
        "ready_for_user_approval": True,
        "did_start_runpod": False,
        "billable_command": "python tools\\runpod_goal_orchestrator.py --pod-id tt1byoynu1iadf --apply-start --confirm-cost",
        "approval_required": "Explicit user approval is required before running the billable command.",
        "required_download_rules": download_rules,
        "download_rules_match_required_assets": True,
        "download_rules_have_frame_outputs": True,
        "download_acceptance_checks": ["Use outputs/ltx/raw/*/frame*.png raw frames."],
    }
    (tmp_path / "goal_state_card.json").write_text(json.dumps(goal_state), encoding="utf-8")
    (tmp_path / "runpod_start_approval_packet.json").write_text(json.dumps(approval), encoding="utf-8")


def test_completion_audit_reports_blockers(tmp_path: Path) -> None:
    (tmp_path / "verification_summary.json").write_text(json.dumps({"passed": True}), encoding="utf-8")
    (tmp_path / "godot_asset_audit.json").write_text(
        json.dumps({"assets": [{"asset_key": "bobber", "source_type": "placeholder", "status": "warning"}]}),
        encoding="utf-8",
    )
    (tmp_path / "vertical_slice_asset_verification.json").write_text(
        json.dumps({
            "passed": False,
            "required_assets": ["bobber"],
            "audited_assets": [
                {
                    "asset_key": "bobber",
                    "metadata_exists": True,
                    "png_exists": True,
                    "frames": 4,
                    "source_type": "placeholder",
                }
            ],
        }),
        encoding="utf-8",
    )
    (tmp_path / "sprite_quality_report.json").write_text(
        json.dumps({"passed": False, "assets": [{"asset_key": "bobber", "passed": False}]}),
        encoding="utf-8",
    )
    (tmp_path / "playtest_telemetry_summary.json").write_text(
        json.dumps({"sessions": 2, "raw_sessions": 8, "source_filter": "real_input", "target_check": {"passed": False}}),
        encoding="utf-8",
    )
    (tmp_path / "runpod_to_godot_assets.json").write_text(
        json.dumps(
            {
                "import_summary": {
                    "required_assets": [
                        {"asset_key": "bobber", "status": "missing", "matched": 0, "min_frames": 4}
                    ]
                }
            }
        ),
        encoding="utf-8",
    )
    (tmp_path / "next_goal_action.json").write_text(
        json.dumps(
            {
                "selected_pod_id": "tt1byoynu1iadf",
                "running_comfyui_urls": [],
                "runpod_environment_blockers": ["DenoLTXSequencer"],
            }
        ),
        encoding="utf-8",
    )
    (tmp_path / "runpod_operator_checklist.json").write_text(
        json.dumps(
            {
                "operator_phase": {
                    "phase": "start_runpod_environment",
                    "status": "NEEDS APPROVAL",
                }
            }
        ),
        encoding="utf-8",
    )
    (tmp_path / "manual_playtest_review_summary.json").write_text(
        json.dumps({
            "reviews": 0,
            "score_counts": {},
            "check_counts": {},
            "low_scores": [],
            "failed_checks": [],
            "review_gate": {
                "ready": False,
                "reviews": 0,
                "reviews_required": 5,
                "score_sample_ready": False,
                "checklist_sample_ready": False,
                "unique_reviewed_sessions": 0,
                "unique_reviewed_sessions_required": 5,
            },
            "provisional_visual_score_count": 2,
            "provisional_visual_average": 2.5,
        }),
        encoding="utf-8",
    )
    write_playtest_packet(tmp_path / "next_manual_playtest_packet.json")
    write_handoff_reports(tmp_path)

    audit = audit_completion(tmp_path)
    assert audit["complete"] is False
    assert audit["placeholder_assets"] == ["bobber"]
    assert audit["runpod_frame_blockers"][0]["asset_key"] == "bobber"
    assert audit["quality_review_assets"] == ["bobber"]
    assert any(item["phase"] == "1차 vertical slice" for item in audit["evidence_matrix"])
    assert any(item["phase"] == "2차 polish loop" for item in audit["evidence_matrix"])
    assert any(item["requirement"] == "Godot가 플레이 가능한 필수 sprite 또는 placeholder fallback을 로드한다" and item["passed"] for item in audit["evidence_matrix"])
    assert any(item["requirement"] == "실제 입력 세션 5회 이상이 수집된다" and not item["passed"] for item in audit["evidence_matrix"])
    assert any("점수/노트/체크리스트" in item["requirement"] for item in audit["evidence_matrix"])
    assert len(audit["blockers"]) == 5
    assert audit["manual_review_count"] == 0
    assert audit["manual_review_provisional_visual_score_count"] == 2
    assert audit["manual_review_provisional_visual_average"] == 2.5
    assert audit["manual_playtest_packet"]["checklist_items"] == 8
    assert audit["handoff_snapshot"]["runpod"]["approval_ready"] is True
    assert audit["handoff_snapshot"]["runpod"]["did_start_runpod"] is False
    assert audit["handoff_snapshot"]["runpod"]["download_rules_are_raw_frames"] is True
    assert audit["handoff_snapshot"]["playtest"]["after_session"] == "python tools\\suggest_manual_review_command.py"
    assert audit["manual_review_checklist_sample_ready"] is False
    assert audit["manual_review_session_links_ready"] is False
    assert audit["next_completion_sequence"][0]["step"] == "Start and repair RunPod environment"
    assert audit["next_completion_sequence"][1]["step"] == "Run required v03 workflows on RunPod"
    assert audit["next_completion_sequence"][2]["step"] == "Replace required RunPod assets"
    assert audit["next_completion_sequence"][-1]["step"] == "Run strict completion gate"
    _, md_path = write_reports(audit, tmp_path / "completion_audit.json")
    text = md_path.read_text(encoding="utf-8")
    assert "Required RunPod Frame Status" in text
    assert "Goal Evidence Matrix" in text
    assert "Next Completion Sequence" in text
    assert "runpod_goal_orchestrator.py" in text
    assert "--confirm-cost" in text
    assert "explicit user approval" in text
    assert "Copy/Paste Run Sequence" in text
    assert "receive_runpod_assets.py" in text
    assert "run_manual_playtest.py" in text
    assert "run_verification.py --strict-assets --assert-targets --strict-completion" in text
    assert "1차 vertical slice" in text
    assert "2차 polish loop" in text
    assert "0/4" in text
    assert "Manual Review Gate" in text
    assert "reviews: 0/5" in text
    assert "Provisional Visual Reviews" in text
    assert "excluded from final visual_polish coverage: 2" in text
    assert "Manual Playtest Packet" in text
    assert "Immediate Handoff Snapshot" in text
    assert "did start RunPod: NO" in text
    assert "outputs/ltx/raw/bobber_bite/frame*.png" in text
    assert "after session: `python tools\\suggest_manual_review_command.py`" in text
    assert "score seed" in text


def test_completion_audit_passes_when_all_strict_checks_pass(tmp_path: Path) -> None:
    (tmp_path / "verification_summary.json").write_text(json.dumps({"passed": True}), encoding="utf-8")
    (tmp_path / "godot_asset_audit.json").write_text(
        json.dumps({"assets": [{"asset_key": "fish", "source_type": "runpod_raw", "status": "ok"}]}),
        encoding="utf-8",
    )
    (tmp_path / "vertical_slice_asset_verification.json").write_text(
        json.dumps({
            "passed": True,
            "required_assets": ["fish"],
            "audited_assets": [{"asset_key": "fish", "metadata_exists": True, "png_exists": True, "frames": 4}],
        }),
        encoding="utf-8",
    )
    (tmp_path / "sprite_quality_report.json").write_text(
        json.dumps({"passed": True, "assets": [{"asset_key": "fish", "passed": True}]}),
        encoding="utf-8",
    )
    (tmp_path / "playtest_telemetry_summary.json").write_text(
        json.dumps({"sessions": 6, "raw_sessions": 10, "source_filter": "real_input", "target_check": {"passed": True}}),
        encoding="utf-8",
    )
    (tmp_path / "runpod_to_godot_assets.json").write_text(
        json.dumps({"import_summary": {"required_assets": [{"asset_key": "fish", "status": "ready", "matched": 4, "min_frames": 4}]}}),
        encoding="utf-8",
    )
    full_check_counts = {
        key: {"pass": 5, "fail": 0, "na": 0}
        for key in ["cast", "hud", "tackle", "cue", "pattern", "result", "aquarium", "reward"]
    }
    (tmp_path / "manual_playtest_review_summary.json").write_text(
        json.dumps(
            {
                "reviews": 5,
                "score_counts": {
                    "input_responsiveness": 5,
                    "fishing_readability": 5,
                    "fight_tension": 5,
                    "reward_clarity": 5,
                    "aquarium_motivation": 5,
                    "visual_polish": 5,
                },
                "check_counts": full_check_counts,
                "reviewed_session_indices": [1, 2, 3, 4, 5],
                "duplicate_session_indices": [],
                "review_gate": {
                    "note_sample_ready": True,
                    "notes": 5,
                    "notes_required": 5,
                },
                "low_scores": [],
                "failed_checks": [],
            }
        ),
        encoding="utf-8",
    )
    write_playtest_packet(tmp_path / "next_manual_playtest_packet.json")

    audit = audit_completion(tmp_path)
    assert audit["complete"] is True
    assert all(item["passed"] for item in audit["evidence_matrix"])
    assert audit["manual_review_session_links_ready"] is True
    assert audit["next_completion_sequence"] == [
        {
            "step": "Run strict completion gate",
            "command": "python tools\\run_verification.py --strict-assets --assert-targets --strict-completion",
            "done_when": "The strict verification command exits successfully and reports completion.",
        }
    ]
    json_path, md_path = write_reports(audit, tmp_path / "completion_audit.json")
    assert json_path.exists()
    assert "Complete: YES" in md_path.read_text(encoding="utf-8")


def test_completion_audit_blocks_on_sprite_quality_even_after_asset_replacement(tmp_path: Path) -> None:
    (tmp_path / "verification_summary.json").write_text(json.dumps({"passed": True}), encoding="utf-8")
    (tmp_path / "godot_asset_audit.json").write_text(
        json.dumps({"assets": [{"asset_key": "bobber", "source_type": "runpod_raw", "status": "ok"}]}),
        encoding="utf-8",
    )
    (tmp_path / "vertical_slice_asset_verification.json").write_text(json.dumps({"passed": True}), encoding="utf-8")
    (tmp_path / "sprite_quality_report.json").write_text(
        json.dumps({"passed": False, "assets": [{"asset_key": "bobber", "passed": False}]}),
        encoding="utf-8",
    )
    (tmp_path / "playtest_telemetry_summary.json").write_text(
        json.dumps({"sessions": 6, "source_filter": "real_input", "target_check": {"passed": True}}),
        encoding="utf-8",
    )
    full_check_counts = {
        key: {"pass": 5, "fail": 0, "na": 0}
        for key in ["cast", "hud", "tackle", "cue", "pattern", "result", "aquarium", "reward"]
    }
    (tmp_path / "manual_playtest_review_summary.json").write_text(
        json.dumps(
            {
                "reviews": 5,
                "score_counts": {
                    "input_responsiveness": 5,
                    "fishing_readability": 5,
                    "fight_tension": 5,
                    "reward_clarity": 5,
                    "aquarium_motivation": 5,
                    "visual_polish": 5,
                },
                "check_counts": full_check_counts,
                "reviewed_session_indices": [1, 2, 3, 4, 5],
                "duplicate_session_indices": [],
                "low_scores": [],
                "failed_checks": [],
            }
        ),
        encoding="utf-8",
    )
    write_playtest_packet(tmp_path / "next_manual_playtest_packet.json")

    audit = audit_completion(tmp_path)

    assert audit["complete"] is False
    assert audit["quality_review_assets"] == ["bobber"]
    assert any(item["name"] == "sprite_quality_gate" for item in audit["blockers"])


def test_completion_audit_blocks_on_missing_qualitative_review_sample(tmp_path: Path) -> None:
    (tmp_path / "verification_summary.json").write_text(json.dumps({"passed": True}), encoding="utf-8")
    (tmp_path / "godot_asset_audit.json").write_text(
        json.dumps({"assets": [{"asset_key": "fish", "source_type": "runpod_raw", "status": "ok"}]}),
        encoding="utf-8",
    )
    (tmp_path / "vertical_slice_asset_verification.json").write_text(json.dumps({"passed": True}), encoding="utf-8")
    (tmp_path / "sprite_quality_report.json").write_text(
        json.dumps({"passed": True, "assets": [{"asset_key": "fish", "passed": True}]}),
        encoding="utf-8",
    )
    (tmp_path / "playtest_telemetry_summary.json").write_text(
        json.dumps({"sessions": 6, "source_filter": "real_input", "target_check": {"passed": True}}),
        encoding="utf-8",
    )
    (tmp_path / "runpod_to_godot_assets.json").write_text(
        json.dumps({"import_summary": {"required_assets": [{"asset_key": "fish", "status": "ready", "matched": 4, "min_frames": 4}]}}),
        encoding="utf-8",
    )
    (tmp_path / "manual_playtest_review_summary.json").write_text(
        json.dumps(
            {
                "reviews": 2,
                "score_counts": {
                    "input_responsiveness": 2,
                    "fishing_readability": 2,
                    "fight_tension": 2,
                    "reward_clarity": 2,
                    "aquarium_motivation": 2,
                    "visual_polish": 2,
                },
                "low_scores": [{"key": "visual_polish", "average": 2.5, "count": 2}],
                "failed_checks": [{"key": "cue", "fail": 1}],
                "check_counts": {
                    "cast": {"pass": 2, "fail": 0, "na": 0},
                    "cue": {"pass": 1, "fail": 1, "na": 0},
                },
                "reviewed_session_indices": [1, 2],
                "duplicate_session_indices": [],
            }
        ),
        encoding="utf-8",
    )
    write_playtest_packet(tmp_path / "next_manual_playtest_packet.json")

    audit = audit_completion(tmp_path)
    _, md_path = write_reports(audit, tmp_path / "completion_audit.json")

    assert audit["complete"] is False
    assert any(item["name"] == "qualitative_polish_review" for item in audit["blockers"])
    assert audit["manual_review_count"] == 2
    assert audit["manual_review_checklist_sample_ready"] is False
    assert audit["manual_review_session_links_ready"] is False
    text = md_path.read_text(encoding="utf-8")
    assert "Manual Review Polish Blockers" in text
    assert "visual_polish" in text
    assert "cue" in text
    assert "Manual Review Checklist Coverage" in text


def test_completion_audit_surfaces_waiting_runpod_receiver(tmp_path: Path) -> None:
    (tmp_path / "verification_summary.json").write_text(json.dumps({"passed": True}), encoding="utf-8")
    (tmp_path / "godot_asset_audit.json").write_text(
        json.dumps({"assets": [{"asset_key": "bobber", "source_type": "placeholder", "status": "warning"}]}),
        encoding="utf-8",
    )
    (tmp_path / "vertical_slice_asset_verification.json").write_text(json.dumps({"passed": False}), encoding="utf-8")
    (tmp_path / "sprite_quality_report.json").write_text(json.dumps({"passed": False, "assets": []}), encoding="utf-8")
    (tmp_path / "playtest_telemetry_summary.json").write_text(
        json.dumps({"sessions": 0, "source_filter": "real_input", "target_check": {"passed": False}}),
        encoding="utf-8",
    )
    (tmp_path / "runpod_to_godot_assets.json").write_text(
        json.dumps({"import_summary": {"required_assets": [{"asset_key": "bobber", "status": "missing", "matched": 0, "min_frames": 4}]}}),
        encoding="utf-8",
    )
    (tmp_path / "runpod_asset_receiver.json").write_text(
        json.dumps(
            {
                "status": "no_source",
                "passed": True,
                "source": "",
                "next_action": "Download RunPod raw PNG outputs.",
            }
        ),
        encoding="utf-8",
    )
    (tmp_path / "manual_playtest_review_summary.json").write_text(
        json.dumps({"reviews": 0, "score_counts": {}, "check_counts": {}, "review_gate": {}}),
        encoding="utf-8",
    )
    write_playtest_packet(tmp_path / "next_manual_playtest_packet.json")

    audit = audit_completion(tmp_path)
    _, md_path = write_reports(audit, tmp_path / "completion_audit.json")

    assert audit["complete"] is False
    assert any(item["name"] == "runpod_raw_output_source" for item in audit["blockers"])
    assert audit["runpod_receiver"]["waiting_for_source"] is True
    assert any("raw PNG output source" in item["requirement"] and not item["passed"] for item in audit["evidence_matrix"])
    text = md_path.read_text(encoding="utf-8")
    assert "RunPod Receiver" in text
    assert "status: WAITING" in text
    assert "Download RunPod raw PNG outputs." in text


def test_completion_audit_blocks_on_missing_checklist_coverage(tmp_path: Path) -> None:
    (tmp_path / "verification_summary.json").write_text(json.dumps({"passed": True}), encoding="utf-8")
    (tmp_path / "godot_asset_audit.json").write_text(
        json.dumps({"assets": [{"asset_key": "fish", "source_type": "runpod_raw", "status": "ok"}]}),
        encoding="utf-8",
    )
    (tmp_path / "vertical_slice_asset_verification.json").write_text(json.dumps({"passed": True}), encoding="utf-8")
    (tmp_path / "sprite_quality_report.json").write_text(
        json.dumps({"passed": True, "assets": [{"asset_key": "fish", "passed": True}]}),
        encoding="utf-8",
    )
    (tmp_path / "playtest_telemetry_summary.json").write_text(
        json.dumps({"sessions": 6, "source_filter": "real_input", "target_check": {"passed": True}}),
        encoding="utf-8",
    )
    (tmp_path / "runpod_to_godot_assets.json").write_text(
        json.dumps({"import_summary": {"required_assets": [{"asset_key": "fish", "status": "ready", "matched": 4, "min_frames": 4}]}}),
        encoding="utf-8",
    )
    (tmp_path / "manual_playtest_review_summary.json").write_text(
        json.dumps(
            {
                "reviews": 5,
                "score_counts": {
                    "input_responsiveness": 5,
                    "fishing_readability": 5,
                    "fight_tension": 5,
                    "reward_clarity": 5,
                    "aquarium_motivation": 5,
                    "visual_polish": 5,
                },
                "check_counts": {"cast": {"pass": 5, "fail": 0, "na": 0}},
                "reviewed_session_indices": [1, 2, 3, 4, 5],
                "duplicate_session_indices": [],
                "low_scores": [],
                "failed_checks": [],
            }
        ),
        encoding="utf-8",
    )
    write_playtest_packet(tmp_path / "next_manual_playtest_packet.json")

    audit = audit_completion(tmp_path)
    _, md_path = write_reports(audit, tmp_path / "completion_audit.json")

    assert audit["complete"] is False
    assert audit["manual_review_checklist_sample_ready"] is False
    assert any(item["name"] == "qualitative_polish_review" for item in audit["blockers"])
    assert "Manual Review Checklist Coverage" in md_path.read_text(encoding="utf-8")


def test_completion_audit_blocks_on_unlinked_or_duplicate_reviews(tmp_path: Path) -> None:
    (tmp_path / "verification_summary.json").write_text(json.dumps({"passed": True}), encoding="utf-8")
    (tmp_path / "godot_asset_audit.json").write_text(
        json.dumps({"assets": [{"asset_key": "fish", "source_type": "runpod_raw", "status": "ok"}]}),
        encoding="utf-8",
    )
    (tmp_path / "vertical_slice_asset_verification.json").write_text(json.dumps({"passed": True}), encoding="utf-8")
    (tmp_path / "sprite_quality_report.json").write_text(
        json.dumps({"passed": True, "assets": [{"asset_key": "fish", "passed": True}]}),
        encoding="utf-8",
    )
    (tmp_path / "playtest_telemetry_summary.json").write_text(
        json.dumps({"sessions": 5, "source_filter": "real_input", "target_check": {"passed": True}}),
        encoding="utf-8",
    )
    (tmp_path / "runpod_to_godot_assets.json").write_text(
        json.dumps({"import_summary": {"required_assets": [{"asset_key": "fish", "status": "ready", "matched": 4, "min_frames": 4}]}}),
        encoding="utf-8",
    )
    full_check_counts = {
        key: {"pass": 5, "fail": 0, "na": 0}
        for key in ["cast", "hud", "tackle", "cue", "pattern", "result", "aquarium", "reward"]
    }
    (tmp_path / "manual_playtest_review_summary.json").write_text(
        json.dumps(
            {
                "reviews": 5,
                "score_counts": {
                    "input_responsiveness": 5,
                    "fishing_readability": 5,
                    "fight_tension": 5,
                    "reward_clarity": 5,
                    "aquarium_motivation": 5,
                    "visual_polish": 5,
                },
                "check_counts": full_check_counts,
                "reviewed_session_indices": [1, 2, 3, 3, 6],
                "duplicate_session_indices": [3],
                "low_scores": [],
                "failed_checks": [],
            }
        ),
        encoding="utf-8",
    )
    write_playtest_packet(tmp_path / "next_manual_playtest_packet.json")

    audit = audit_completion(tmp_path)
    _, md_path = write_reports(audit, tmp_path / "completion_audit.json")

    assert audit["complete"] is False
    assert audit["manual_review_session_links_ready"] is False
    assert audit["manual_review_duplicate_session_indices"] == [3]
    assert audit["manual_review_out_of_range_session_indices"] == [6]
    text = md_path.read_text(encoding="utf-8")
    assert "Manual Review Session Links" in text
    assert "duplicate indices: 3" in text


def test_completion_audit_blocks_on_missing_playtest_packet(tmp_path: Path) -> None:
    (tmp_path / "verification_summary.json").write_text(json.dumps({"passed": True}), encoding="utf-8")
    (tmp_path / "godot_asset_audit.json").write_text(
        json.dumps({"assets": [{"asset_key": "fish", "source_type": "runpod_raw", "status": "ok"}]}),
        encoding="utf-8",
    )
    (tmp_path / "vertical_slice_asset_verification.json").write_text(
        json.dumps({
            "passed": True,
            "required_assets": ["fish"],
            "audited_assets": [{"asset_key": "fish", "metadata_exists": True, "png_exists": True, "frames": 4}],
        }),
        encoding="utf-8",
    )
    (tmp_path / "sprite_quality_report.json").write_text(
        json.dumps({"passed": True, "assets": [{"asset_key": "fish", "passed": True}]}),
        encoding="utf-8",
    )
    (tmp_path / "playtest_telemetry_summary.json").write_text(
        json.dumps({"sessions": 5, "source_filter": "real_input", "target_check": {"passed": True}}),
        encoding="utf-8",
    )
    (tmp_path / "runpod_to_godot_assets.json").write_text(
        json.dumps({"import_summary": {"required_assets": [{"asset_key": "fish", "status": "ready", "matched": 4, "min_frames": 4}]}}),
        encoding="utf-8",
    )
    full_check_counts = {
        key: {"pass": 5, "fail": 0, "na": 0}
        for key in ["cast", "hud", "tackle", "cue", "pattern", "result", "aquarium", "reward"]
    }
    (tmp_path / "manual_playtest_review_summary.json").write_text(
        json.dumps(
            {
                "reviews": 5,
                "score_counts": {
                    "input_responsiveness": 5,
                    "fishing_readability": 5,
                    "fight_tension": 5,
                    "reward_clarity": 5,
                    "aquarium_motivation": 5,
                    "visual_polish": 5,
                },
                "check_counts": full_check_counts,
                "reviewed_session_indices": [1, 2, 3, 4, 5],
                "duplicate_session_indices": [],
                "review_gate": {"note_sample_ready": True, "notes": 5, "notes_required": 5},
                "low_scores": [],
                "failed_checks": [],
            }
        ),
        encoding="utf-8",
    )

    audit = audit_completion(tmp_path)
    _, md_path = write_reports(audit, tmp_path / "completion_audit.json")

    assert audit["complete"] is False
    assert any(item["name"] == "manual_playtest_packet_ready" for item in audit["blockers"])
    text = md_path.read_text(encoding="utf-8")
    assert "manual_playtest_packet_ready" in text
