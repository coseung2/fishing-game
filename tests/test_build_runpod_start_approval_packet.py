from __future__ import annotations

import json
from pathlib import Path

from tools.build_runpod_start_approval_packet import build_packet, write_reports


def write_json(path: Path, data: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data), encoding="utf-8")


def base_reports(tmp_path: Path) -> Path:
    reports = tmp_path / "reports"
    upload = tmp_path / "runpod_upload_pack.zip"
    upload.write_text("zip", encoding="utf-8")
    command = "python tools\\runpod_goal_orchestrator.py --pod-id pod1 --apply-start --confirm-cost --wait-attempts 12 --wait-interval 10 --strict-object-info"
    write_json(
        reports / "runpod_start_preflight.json",
        {
            "ready_for_cost_approval": True,
            "selected_pod_id": "pod1",
            "selected_pod_name": "fishing-pod",
            "next_billable_command": command,
            "upload_pack_zip": str(upload),
        },
    )
    write_json(
        reports / "runpod_operator_checklist.json",
        {
            "jobs": [
                {
                    "asset_key": "bobber_basic_bite",
                    "workflow": "ltx_bobber_bite_i2v_v03_runpod_safe.json",
                    "expected_raw_glob": "outputs/ltx/raw/bobber_bite/frame*.png",
                },
                {
                    "asset_key": "aquarium_plant_idle",
                    "workflow": "ltx_aquarium_prop_i2v_v03_runpod_safe.json",
                    "expected_raw_glob": "outputs/ltx/raw/aquarium_prop/frame*.png",
                },
            ]
        },
    )
    write_json(reports / "runpod_upload_pack.json", {"output_zip": str(upload)})
    write_json(reports / "runpod_upload_pack_validation.json", {"passed": True})
    write_json(
        reports / "completion_audit.json",
        {
            "runpod_required_assets": [
                {
                    "asset_key": "bobber_basic_bite",
                    "status": "missing",
                    "matched": 0,
                    "min_frames": 4,
                    "workflow": "ltx_bobber_bite_i2v_v03_runpod_safe.json",
                }
            ]
        },
    )
    write_json(
        reports / "runpod_asset_receiver.json",
        {
            "required_download_rules": [
                {
                    "asset_key": "bobber_basic_bite",
                    "keywords": ["bobber_bite", "bobber"],
                    "min_frames": 4,
                    "expected_output": "outputs/ltx/raw/bobber_bite/frame*.png",
                    "workflow": "ltx_bobber_bite_i2v_v03_runpod_safe.json",
                }
            ]
        },
    )
    write_json(reports / "next_goal_action.json", {})
    return reports


def test_runpod_start_approval_packet_is_ready_without_starting(tmp_path: Path) -> None:
    reports = base_reports(tmp_path)

    packet = build_packet(reports)

    assert packet["ready_for_user_approval"] is True
    assert packet["did_start_runpod"] is False
    assert packet["billable_command_has_cost_flags"] is True
    assert packet["clean_workflows"] is True
    assert packet["required_assets"][0]["asset_key"] == "bobber_basic_bite"
    assert packet["download_rules_match_required_assets"] is True
    assert packet["download_rules_have_frame_outputs"] is True
    assert packet["required_download_rules"][0]["asset_key"] == "bobber_basic_bite"
    assert "receive_runpod_assets.py" in packet["post_download_receive_command"]
    assert "Explicit user approval" in packet["approval_required"]


def test_runpod_start_approval_packet_blocks_unclean_workflow(tmp_path: Path) -> None:
    reports = base_reports(tmp_path)
    operator = json.loads((reports / "runpod_operator_checklist.json").read_text(encoding="utf-8"))
    operator["jobs"][0]["workflow"] = "ltx_bobber_bite_i2v_v03_runpod_safe_v03_runpod_safe.json"
    write_json(reports / "runpod_operator_checklist.json", operator)

    packet = build_packet(reports)

    assert packet["ready_for_user_approval"] is False
    assert packet["clean_workflows"] is False


def test_runpod_start_approval_packet_blocks_command_without_cost_flags(tmp_path: Path) -> None:
    reports = base_reports(tmp_path)
    preflight = json.loads((reports / "runpod_start_preflight.json").read_text(encoding="utf-8"))
    preflight["next_billable_command"] = "python tools\\runpod_goal_orchestrator.py --pod-id pod1"
    write_json(reports / "runpod_start_preflight.json", preflight)

    packet = build_packet(reports)

    assert packet["ready_for_user_approval"] is False
    assert packet["billable_command_has_cost_flags"] is False


def test_runpod_start_approval_packet_blocks_stale_receiver_rules(tmp_path: Path) -> None:
    reports = base_reports(tmp_path)
    write_json(
        reports / "runpod_asset_receiver.json",
        {
            "required_download_rules": [
                {
                    "asset_key": "old_asset",
                    "keywords": ["old"],
                    "min_frames": 4,
                    "expected_output": "outputs/ltx/raw/old/frame*.png",
                    "workflow": "old_v03_runpod_safe.json",
                }
            ]
        },
    )

    packet = build_packet(reports)

    assert packet["ready_for_user_approval"] is False
    assert packet["download_rules_match_required_assets"] is False


def test_runpod_start_approval_packet_blocks_non_frame_output_rules(tmp_path: Path) -> None:
    reports = base_reports(tmp_path)
    receiver = json.loads((reports / "runpod_asset_receiver.json").read_text(encoding="utf-8"))
    receiver["required_download_rules"][0]["expected_output"] = "outputs/ltx/raw/bobber_bite/preview.mp4"
    write_json(reports / "runpod_asset_receiver.json", receiver)

    packet = build_packet(reports)

    assert packet["ready_for_user_approval"] is False
    assert packet["download_rules_have_frame_outputs"] is False


def test_write_runpod_start_approval_packet(tmp_path: Path) -> None:
    reports = base_reports(tmp_path)
    packet = build_packet(reports)

    json_path, md_path = write_reports(packet, tmp_path / "approval.json")

    parsed = json.loads(json_path.read_text(encoding="utf-8"))
    text = md_path.read_text(encoding="utf-8")
    assert parsed["ready_for_user_approval"] is True
    assert "RunPod Start Approval Packet" in text
    assert "Did start RunPod: NO" in text
    assert "Billable Command" in text
    assert "Download Acceptance Rules" in text
    assert "bobber_bite, bobber" in text
    assert "Download Checks" in text
    assert "After Approval Sequence" in text
    assert "raw PNG frames, not MP4 previews" in text
