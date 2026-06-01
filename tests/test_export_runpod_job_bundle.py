from __future__ import annotations

import json
import zipfile
from pathlib import Path

from PIL import Image

import tools.export_runpod_job_bundle as bundle_tool
from tools.export_runpod_job_bundle import bundle_manifest, export_bundle, selected_jobs, write_readme


def test_selected_jobs_defaults_to_missing_only() -> None:
    readiness = {
        "jobs": [
            {"name": "ready", "ready": True},
            {"name": "missing", "ready": False},
        ]
    }

    assert [item["name"] for item in selected_jobs(readiness)] == ["missing"]
    assert [item["name"] for item in selected_jobs(readiness, include_ready=True)] == ["ready", "missing"]


def test_bundle_manifest_contains_handoff_fields() -> None:
    readiness = {
        "jobs": [
            {
                "name": "bobber",
                "ready": False,
                "workflow": "comfyui_workflows/ltx/bobber.json",
                "workflow_exists": True,
                "source_image": "source_bobber.png",
                "intended_frames": 17,
                "intended_fps": 10,
                "input": "outputs/ltx/raw/bobber_bite",
                "output": "godot/assets/bobber.png",
                "preset": "bobber_bite",
                "next_action": "process bobber",
            }
        ]
    }

    manifest = bundle_manifest(readiness)

    assert "v03 RunPod-safe" in manifest["purpose"]
    assert manifest["jobs"][0]["asset_key"] == "bobber"
    assert manifest["jobs"][0]["source_image"] == "source_bobber.png"
    assert manifest["jobs"][0]["source_image_status"] == "not_prepared"
    assert manifest["jobs"][0]["intended_frames"] == 17
    assert manifest["jobs"][0]["required_for_vertical_slice"] is False
    assert manifest["jobs"][0]["min_final_sprite_frames"] == 1
    assert manifest["jobs"][0]["expected_local_raw_dir"] == "outputs/ltx/raw/bobber_bite"
    assert manifest["jobs"][0]["status_before_export"] == "missing_raw_frames"


def test_bundle_manifest_marks_known_required_assets() -> None:
    readiness = {
        "jobs": [
            {
                "name": "char_player_cast",
                "ready": False,
                "workflow": "comfyui_workflows/ltx/cast.json",
                "workflow_exists": True,
                "source_image": "source_character.png",
                "intended_frames": 25,
                "intended_fps": 10,
                "input": "outputs/ltx/raw/character_cast",
                "output": "godot/assets/cast.png",
                "preset": "character_cast",
                "next_action": "process cast",
            }
        ]
    }

    manifest = bundle_manifest(readiness)

    assert manifest["jobs"][0]["required_for_vertical_slice"] is True
    assert manifest["jobs"][0]["min_final_sprite_frames"] == 8


def test_write_readme_and_export_bundle(tmp_path: Path) -> None:
    manifest = {
        "jobs": [
            {
                "asset_key": "bobber",
                "workflow": "comfyui_workflows/ltx/bobber.json",
                "source_image": "source_bobber.png",
                "source_image_status": "generated_from_godot_asset",
                "required_for_vertical_slice": True,
                "intended_frames": 17,
                "intended_fps": 10,
                "min_final_sprite_frames": 4,
                "expected_local_raw_dir": "outputs/ltx/raw/bobber_bite",
                "godot_output": "godot/assets/bobber.png",
            }
        ]
    }
    readme = write_readme(manifest, tmp_path)
    text = readme.read_text(encoding="utf-8")
    assert "RunPod Vertical Slice Asset Jobs" in text
    assert "source_bobber.png" in text
    assert "final min frames" in text
    assert "Source Images" in text

    result = export_bundle(tmp_path / "bundle", include_ready=True, create_zip=True)
    manifest_path = Path(result["manifest"])
    assert manifest_path.exists()
    zip_path = Path(result["zip"])
    assert zip_path.exists()
    exported = json.loads(manifest_path.read_text(encoding="utf-8"))
    assert exported["jobs"]
    assert exported["source_images"]
    assert (tmp_path / "bundle" / "source_images").exists()
    for item in exported["source_images"]:
        image_path = Path(item["path"])
        if not image_path.is_absolute():
            image_path = Path.cwd() / image_path
        assert image_path.exists()
        with Image.open(image_path) as image:
            assert image.size == (512, 512)
    with zipfile.ZipFile(zip_path) as archive:
        names = set(archive.namelist())
        assert "README.md" in names
        assert "RUNPOD_JOB_MANIFEST.json" in names
        assert any(name.startswith("workflows/") for name in names)
        assert any(name.startswith("source_images/") for name in names)
    assert result["copied_count"] >= 1


def test_export_bundle_skips_same_file_workflow_copy(tmp_path: Path, monkeypatch) -> None:
    output = tmp_path / "bundle"
    workflows = output / "workflows"
    workflows.mkdir(parents=True)
    stale = workflows / "ltx_bobber_bite_i2v_v03_runpod_safe_v03_runpod_safe.json"
    stale.write_text("{}", encoding="utf-8")
    workflow = workflows / "ltx_bobber_bite_i2v_v03_runpod_safe.json"
    workflow.write_text("{}", encoding="utf-8")
    monkeypatch.setattr(
        bundle_tool,
        "build_report",
        lambda: {
            "jobs": [
                {
                    "name": "bobber_basic_bite",
                    "ready": False,
                    "workflow": str(workflow),
                    "workflow_exists": True,
                    "source_image": "",
                    "intended_frames": 17,
                    "intended_fps": 10,
                    "input": "outputs/ltx/raw/bobber_bite",
                    "output": "godot/assets/bobber.png",
                    "preset": "bobber_bite",
                    "next_action": "process bobber",
                }
            ]
        },
    )

    result = export_bundle(output, create_zip=False)

    assert Path(result["manifest"]).exists()
    assert result["missing_count"] == 0
    assert not stale.exists()
