from __future__ import annotations

import json
import zipfile
from pathlib import Path

from tools.validate_runpod_upload_pack import validate_pack, write_reports


def make_upload_pack(path: Path) -> None:
    asset_zip = path.parent / "vertical_slice_assets.zip"
    custom_zip = path.parent / "runpod_custom_nodes.zip"
    with zipfile.ZipFile(asset_zip, "w") as archive:
        archive.writestr("RUNPOD_JOB_MANIFEST.json", "{}")
        archive.writestr("README.md", "readme")
        archive.writestr("workflows/ltx_bobber_bite_i2v_v03_runpod_safe.json", "{}")
        archive.writestr("source_images/source_bobber.png", "fake-png")
    with zipfile.ZipFile(custom_zip, "w") as archive:
        archive.writestr("comfyui-deno-custom-nodes/__init__.py", "")
    with zipfile.ZipFile(path, "w") as archive:
        archive.write(asset_zip, "vertical_slice_assets.zip")
        archive.write(custom_zip, "runpod_custom_nodes.zip")
        archive.writestr(
            "START_HERE.md",
            "Open RUNPOD_TERMINAL_COMMANDS.md. Extract runpod_custom_nodes.zip into custom_nodes/ first. Then use workflows/*_v03_runpod_safe.json. Download raw PNG frames, not MP4. Then run tools/receive_runpod_assets.py and tools/manual_playtest_preflight.py --refresh.\n\n## File Fingerprints\n- `vertical_slice_assets.zip`: 123 bytes, sha256 `abc`\n- `runpod_custom_nodes.zip`: 456 bytes, sha256 `def`\n\n## Required Workflow Checklist\n- [ ] `bobber_basic_bite`: run `ltx_bobber_bite_i2v_v03_runpod_safe.json`, input `source_bobber.png`, download `outputs/ltx/raw/bobber_bite/frame*.png`, need at least 4 usable PNG frames.\n\nPreview MP4에서 프레임을 다시 추출하지 마세요.\n\n## Required Raw Outputs\n- `bobber_basic_bite`: run `ltx_bobber_bite_i2v_v03_runpod_safe.json`, input `source_bobber.png`, download `outputs/ltx/raw/bobber_bite/frame*.png`, need at least 4 usable PNG frames.",
        )
        archive.writestr(
            "RUNPOD_OPERATOR_CHECKLIST.md",
            "# RunPod Operator Checklist\n\n"
            "## Copy/Paste Run Sequence\n\n"
            "### 1. Local: start or discover RunPod ComfyUI\n"
            "python tools\\runpod_goal_orchestrator.py --pod-id pod1 --apply-start --confirm-cost\n\n"
            "### 4. RunPod ComfyUI: execute required v03 workflows\n"
            "bobber_basic_bite: ltx_bobber_bite_i2v_v03_runpod_safe.json -> outputs/ltx/raw/bobber_bite/frame*.png\n\n"
            "python tools\\receive_runpod_assets.py --source <downloaded_runpod_zip_or_folder> --apply --strict\n"
            "python tools\\manual_playtest_preflight.py --refresh\n"
            "python tools\\run_manual_playtest.py --require-review-before-launch --assert-new\n",
        )
        archive.writestr(
            "RUNPOD_TERMINAL_COMMANDS.md",
            "mkdir -p /workspace/ComfyUI/custom_nodes\nunzip -o runpod_custom_nodes.zip -d /workspace/ComfyUI/custom_nodes\nfind /workspace/fishing_asset_job/vertical_slice_assets/workflows -name '*_v03_runpod_safe.json'\npython tools\\fetch_runpod_object_info.py --base-url <active_comfyui_url> --strict\n",
        )


def test_validate_pack_passes_complete_upload_pack(tmp_path: Path) -> None:
    pack = tmp_path / "runpod_upload_pack.zip"
    make_upload_pack(pack)

    report = validate_pack(pack)

    assert report["passed"] is True
    assert report["checks"]["asset_zip_has_manifest"] is True
    assert report["checks"]["start_here_warns_raw_png"] is True
    assert report["checks"]["start_here_lists_required_raw_outputs"] is True
    assert report["checks"]["start_here_has_receiver_command"] is True
    assert report["checks"]["start_here_runs_preflight_after_receive"] is True
    assert report["checks"]["start_here_lists_required_workflow_checklist"] is True
    assert report["checks"]["start_here_lists_file_fingerprints"] is True
    assert report["checks"]["start_here_mentions_terminal_commands"] is True
    assert report["checks"]["operator_checklist_has_copy_sequence"] is True
    assert report["checks"]["operator_checklist_runs_preflight_before_manual_playtest"] is True
    assert report["pack_info"]["sha256"]
    assert report["nested_zip_info"]["vertical_slice_assets.zip"]["sha256"]
    assert report["checks"]["start_here_installs_custom_nodes_before_workflows"] is True
    assert report["checks"]["terminal_commands_install_custom_nodes"] is True
    assert report["checks"]["terminal_commands_list_v03_workflows"] is True
    assert report["checks"]["custom_nodes_zip_not_empty"] is True
    assert report["checks"]["asset_zip_has_no_doubled_runpod_safe_workflows"] is True


def test_validate_pack_fails_missing_entries(tmp_path: Path) -> None:
    pack = tmp_path / "runpod_upload_pack.zip"
    with zipfile.ZipFile(pack, "w") as archive:
        archive.writestr("START_HERE.md", "incomplete")

    report = validate_pack(pack)

    assert report["passed"] is False
    assert "vertical_slice_assets.zip" in report["missing_entries"]


def test_write_upload_pack_validation_report(tmp_path: Path) -> None:
    report = {
        "generated_at": "2026-05-26T00:00:00",
        "pack": "runpod_upload_pack.zip",
        "pack_exists": True,
        "pack_info": {"size_bytes": 300, "sha256": "pack-sha"},
        "entries": ["START_HERE.md"],
        "missing_entries": [],
        "checks": {"pack_exists": True},
        "nested_zip_info": {"vertical_slice_assets.zip": {"size_bytes": 100, "sha256": "asset-sha"}},
        "nested": {"vertical_slice_assets.zip": ["README.md"]},
        "passed": True,
    }

    json_path, md_path = write_reports(report, tmp_path / "validation.json")

    assert json.loads(json_path.read_text(encoding="utf-8"))["passed"] is True
    text = md_path.read_text(encoding="utf-8")
    assert "RunPod Upload Pack Validation" in text
    assert "START_HERE.md" in text
    assert "size/sha256" in text
    assert "asset-sha" in text
