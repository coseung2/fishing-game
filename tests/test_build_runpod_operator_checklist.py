from __future__ import annotations

import json
from pathlib import Path

from tools.build_runpod_operator_checklist import build_checklist, write_reports


def test_build_runpod_operator_checklist_links_jobs_and_status(tmp_path: Path) -> None:
    manifest = {
        "jobs": [
            {
                "asset_key": "bobber_basic_bite",
                "workflow": "comfyui_workflows/ltx/ltx_bobber_bite_i2v_v03_runpod_safe.json",
                "source_image": "source_bobber.png",
                "intended_frames": 17,
                "intended_fps": 10,
                "min_final_sprite_frames": 4,
                "expected_local_raw_dir": "outputs/ltx/raw/bobber_bite",
                "godot_output": "godot_fishing_aquarium/assets/sprites/bobber/bobber_basic_bite_32x32_4f_v01.png",
            }
        ]
    }
    validation = {
        "passed": True,
        "source_contact_sheet": "reports/runpod_source_contact_sheet.png",
        "jobs": [
            {
                "asset_key": "bobber_basic_bite",
                "passed": True,
                "workflow_mentions_source_image": True,
                "workflow_mentions_raw_prefix": True,
                "zipped_workflow_mentions_source_image": True,
                "zipped_workflow_mentions_raw_prefix": True,
            }
        ],
    }
    handoff = {
        "import_summary": {
            "source_diagnosis": {"status": "handoff_bundle", "message": "upload first"},
            "required_assets": [
                {"asset_key": "bobber_basic_bite", "status": "missing", "matched": 0, "min_frames": 4}
            ],
        }
    }
    environment = {
        "passed": False,
        "blocking_missing_node_types": ["DenoLTXSequencer"],
    }
    pods = {
        "running_comfyui_urls": [],
        "pods": [{"id": "pod1", "desired_status": "EXITED", "running": False}],
    }
    custom_nodes = {
        "passed": True,
        "zip": "runpod_jobs/custom_nodes/runpod_custom_nodes.zip",
        "plugin_count": 1,
    }
    upload_pack = {
        "passed": True,
        "output_zip": "runpod_jobs/upload_pack/runpod_upload_pack.zip",
        "output_zip_info": {"size_bytes": 1234, "sha256": "pack-sha"},
    }
    upload_pack_validation = {
        "passed": True,
    }
    import_report = {
        "items": [
            {
                "asset_key": "bobber_basic_bite",
                "required": True,
                "status": "missing",
                "matched": 0,
                "min_frames": 4,
                "blocking_reason": "missing raw PNG frames",
                "next_action": "Run/download bobber workflow.",
            }
        ]
    }

    report = build_checklist(manifest, validation, handoff, environment, pods, custom_nodes, upload_pack, upload_pack_validation, import_report)
    json_path, md_path = write_reports(report, tmp_path / "operator.json")

    assert report["validation_passed"] is True
    assert report["source_contact_sheet"] == "reports/runpod_source_contact_sheet.png"
    assert report["environment_passed"] is False
    assert report["environment_blocking_missing"] == ["DenoLTXSequencer"]
    assert report["custom_nodes_bundle_passed"] is True
    assert report["custom_nodes_bundle_zip"] == "runpod_jobs/custom_nodes/runpod_custom_nodes.zip"
    assert report["upload_pack_passed"] is True
    assert report["upload_pack_zip"] == "runpod_jobs/upload_pack/runpod_upload_pack.zip"
    assert report["upload_pack_info"]["sha256"] == "pack-sha"
    assert report["upload_pack_validation_passed"] is True
    assert report["running_comfyui_urls"] == []
    assert report["selected_pod_id"] == "pod1"
    assert report["operator_phase"]["phase"] == "start_runpod_environment"
    assert report["operator_phase"]["status"] == "NEEDS APPROVAL"
    assert "--apply-start" in report["operator_phase"]["next_command"]
    assert "--confirm-cost" in report["operator_phase"]["next_command"]
    assert "--pod-id pod1" in report["operator_phase"]["next_command"]
    assert any("unzip -o runpod_upload_pack.zip" in item for item in report["runpod_terminal_commands"])
    assert any("unzip -o runpod_custom_nodes.zip" in item for item in report["runpod_terminal_commands"])
    assert any("find /workspace/fishing_asset_job/vertical_slice_assets/workflows" in item for item in report["runpod_terminal_commands"])
    assert report["copy_paste_sequence"][0]["label"].startswith("1. Local")
    assert "runpod_goal_orchestrator.py" in report["copy_paste_sequence"][0]["commands"][0]
    assert any("bobber_basic_bite" in command for command in report["copy_paste_sequence"][3]["commands"])
    assert "receive_runpod_assets.py" in report["copy_paste_sequence"][4]["commands"][0]
    assert "manual_playtest_preflight.py --refresh" in report["copy_paste_sequence"][4]["commands"][1]
    assert "playtest_cycle.py" in report["copy_paste_sequence"][4]["commands"][2]
    assert "--review-note" in report["copy_paste_sequence"][4]["commands"][2]
    assert "5 linked real-input playtest reviews" in report["copy_paste_sequence"][4]["note"]
    assert report["jobs"][0]["workflow_refs"] == "YES"
    assert report["jobs"][0]["expected_raw_glob"] == "outputs/ltx/raw/bobber_bite/frame*.png"
    assert report["jobs"][0]["expected_keywords"] == ["bobber_bite", "bobber"]
    assert report["jobs"][0]["blocking_reason"] == "missing raw PNG frames"
    assert report["required_output_blockers"][0]["asset_key"] == "bobber_basic_bite"
    assert report["required_output_blockers"][0]["blocking_reason"] == "missing raw PNG frames"
    assert report["required_output_blockers"][0]["expected_keywords"] == ["bobber_bite", "bobber"]
    assert json.loads(json_path.read_text(encoding="utf-8"))["jobs"][0]["current_import_status"] == "missing"
    text = md_path.read_text(encoding="utf-8")
    assert "RunPod Operator Checklist" in text
    assert "Current Operator Phase" in text
    assert "RunPod Terminal Repair Commands" in text
    assert "Copy/Paste Run Sequence" in text
    assert "Local: start or discover RunPod ComfyUI" in text
    assert "RunPod ComfyUI: execute required v03 workflows" in text
    assert "mkdir -p /workspace/ComfyUI/custom_nodes" in text
    assert "start_runpod_environment" in text
    assert "Selected Pod ID" in text
    assert "Source contact sheet" in text
    assert "Environment Warning" in text
    assert "DenoLTXSequencer" in text
    assert "fetch_runpod_object_info.py" in text
    assert "discover_runpod_pods.py" in text
    assert "start_runpod_pod.py" in text
    assert "wait_for_runpod_comfyui.py" in text
    assert "runpod_custom_nodes.zip" in text
    assert "runpod_upload_pack.zip" in text
    assert "Required Output Blockers" in text
    assert "Download/Import Naming Rules" in text
    assert "bobber_bite, bobber" in text
    assert "import keywords: bobber_bite, bobber" in text
    assert "missing raw PNG frames" in text
    assert "Run/download bobber workflow." in text
    assert "Upload pack validation: PASS" in text
    assert "Upload pack size/sha256" in text
    assert "pack-sha" in text
    assert "export_runpod_custom_nodes_bundle.py" in text
    assert "export_runpod_upload_pack.py" in text
    assert "ltx_bobber_bite_i2v_v03_runpod_safe.json" in text
    assert "receive_runpod_assets.py" in text
    assert "Required Asset Status" in text
    assert "playtest_cycle.py --clean-instances --watch --review-note" in text
    assert "5 real-input sessions and 5 linked qualitative reviews" in text
    assert "manual_playtest_preflight.py --refresh" in text
    assert text.find("manual_playtest_preflight.py --refresh") < text.find("playtest_cycle.py --clean-instances --watch --review-note")


def test_build_runpod_operator_checklist_reports_environment_repair_phase() -> None:
    report = build_checklist(
        {"jobs": []},
        {"passed": True},
        {"import_summary": {"required_assets": []}},
        {"passed": False, "blocking_missing_node_types": ["DenoLTXSequencer"]},
        {"running_comfyui_urls": ["https://example.runpod.net"], "pods": [{"id": "pod2", "desired_status": "RUNNING", "running": True}]},
        {"passed": True, "zip": "nodes.zip"},
        {"passed": True, "output_zip": "upload.zip"},
        {"passed": True},
        {"items": []},
    )

    assert report["operator_phase"]["phase"] == "repair_runpod_environment"
    assert report["selected_pod_id"] == "pod2"
    assert "custom_nodes" in report["operator_phase"]["next_command"]


def test_build_runpod_operator_checklist_reports_generation_phase() -> None:
    report = build_checklist(
        {"jobs": [{"asset_key": "bobber", "workflow": "bobber.json", "expected_local_raw_dir": "outputs/ltx/raw/bobber", "min_final_sprite_frames": 4}]},
        {"passed": True, "jobs": [{"asset_key": "bobber", "passed": True}]},
        {"import_summary": {"required_assets": [{"asset_key": "bobber", "status": "missing", "matched": 0, "min_frames": 4}]}},
        {"passed": True, "blocking_missing_node_types": []},
        {"running_comfyui_urls": ["https://example.runpod.net"]},
        {"passed": True},
        {"passed": True},
        {"passed": True},
        {"items": [{"asset_key": "bobber", "required": True, "status": "missing", "matched": 0, "min_frames": 4}]},
    )

    assert report["operator_phase"]["phase"] == "generate_required_assets"
    assert "v03 RunPod-safe workflows" in report["operator_phase"]["next_command"]
    assert "receive_runpod_assets.py" in report["operator_phase"]["next_command"]
