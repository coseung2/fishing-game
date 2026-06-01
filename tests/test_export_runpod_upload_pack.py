from __future__ import annotations

import json
import zipfile
from pathlib import Path

from tools.export_runpod_upload_pack import export_pack, write_reports


def test_export_pack_contains_asset_and_custom_node_zips(tmp_path: Path) -> None:
    asset_zip = tmp_path / "vertical_slice_assets.zip"
    custom_zip = tmp_path / "runpod_custom_nodes.zip"
    with zipfile.ZipFile(asset_zip, "w") as archive:
        archive.writestr("asset.txt", "asset")
        archive.writestr(
            "RUNPOD_JOB_MANIFEST.json",
            json.dumps(
                {
                    "jobs": [
                        {
                            "asset_key": "bobber_basic_bite",
                            "workflow": "workflows/ltx_bobber_bite_i2v_v03_runpod_safe.json",
                            "source_image": "source_bobber.png",
                            "expected_local_raw_dir": "outputs/ltx/raw/bobber_bite",
                            "min_final_sprite_frames": 4,
                            "required": True,
                        }
                    ]
                }
            ),
        )
    with zipfile.ZipFile(custom_zip, "w") as archive:
        archive.writestr("node.txt", "node")

    report = export_pack(asset_zip, custom_zip, tmp_path / "out")

    assert report["passed"] is True
    assert report["asset_zip_info"]["sha256"]
    assert report["custom_nodes_zip_info"]["sha256"]
    assert report["output_zip_info"]["sha256"]
    assert "vertical_slice_assets.zip" in report["entries"]
    assert "runpod_custom_nodes.zip" in report["entries"]
    assert "START_HERE.md" in report["entries"]
    assert "RUNPOD_TERMINAL_COMMANDS.md" in report["entries"]
    with zipfile.ZipFile(report["output_zip"]) as archive:
        start_here = archive.read("START_HERE.md").decode("utf-8")
        terminal_commands = archive.read("RUNPOD_TERMINAL_COMMANDS.md").decode("utf-8")
        assert "File Fingerprints" in start_here
        assert "sha256" in start_here
        assert "v03_runpod_safe" in start_here
        assert start_here.find("runpod_custom_nodes.zip") < start_here.find("workflows/*_v03_runpod_safe.json")
        assert "receive_runpod_assets.py --source" in start_here
        assert "manual_playtest_preflight.py --refresh" in start_here
        assert start_here.find("receive_runpod_assets.py --source") < start_here.find("manual_playtest_preflight.py --refresh")
        assert "runpod_to_godot_assets.py --source" not in start_here
        assert "RUNPOD_TERMINAL_COMMANDS.md" in start_here
        assert "mkdir -p /workspace/ComfyUI/custom_nodes" in terminal_commands
        assert "unzip -o runpod_custom_nodes.zip" in terminal_commands
        assert "*_v03_runpod_safe.json" in terminal_commands
        assert "Required Workflow Checklist" in start_here
        assert "- [ ] `bobber_basic_bite`" in start_here
        assert "Preview MP4" in start_here
        assert "Required Raw Outputs" in start_here
        assert "bobber_basic_bite" in start_here
        assert "outputs/ltx/raw/bobber_bite/frame*.png" in start_here
        assert "need at least 4" in start_here


def test_write_upload_pack_report(tmp_path: Path) -> None:
    report = {
        "generated_at": "2026-05-26T00:00:00",
        "asset_zip": "vertical_slice_assets.zip",
        "asset_zip_exists": True,
        "asset_zip_info": {"size_bytes": 100, "sha256": "asset-sha"},
        "custom_nodes_zip": "runpod_custom_nodes.zip",
        "custom_nodes_zip_exists": True,
        "custom_nodes_zip_info": {"size_bytes": 200, "sha256": "custom-sha"},
        "output_zip": "runpod_upload_pack.zip",
        "output_zip_info": {"size_bytes": 300, "sha256": "pack-sha"},
        "entries": ["START_HERE.md"],
        "passed": True,
    }

    json_path, md_path = write_reports(report, tmp_path / "upload_pack.json")

    assert json.loads(json_path.read_text(encoding="utf-8"))["passed"] is True
    text = md_path.read_text(encoding="utf-8")
    assert "RunPod Upload Pack" in text
    assert "START_HERE.md" in text
    assert "size/sha256" in text
    assert "pack-sha" in text
