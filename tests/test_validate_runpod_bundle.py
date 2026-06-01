from __future__ import annotations

import json
import zipfile
from pathlib import Path

from PIL import Image

from tools.validate_runpod_bundle import validate_bundle, write_reports


def test_validate_runpod_bundle_passes_complete_bundle(tmp_path: Path) -> None:
    bundle = tmp_path / "bundle"
    workflows = bundle / "workflows"
    sources = bundle / "source_images"
    workflows.mkdir(parents=True)
    sources.mkdir(parents=True)
    (bundle / "README.md").write_text("readme", encoding="utf-8")
    (workflows / "workflow.json").write_text('{"image": "source_bobber.png", "prefix": "outputs/ltx/raw/bobber_bite/frame"}', encoding="utf-8")
    Image.new("RGBA", (512, 512), (0, 255, 0, 255)).save(sources / "source_bobber.png")
    image = Image.open(sources / "source_bobber.png").convert("RGBA")
    image.putpixel((256, 256), (255, 0, 0, 255))
    image.save(sources / "source_bobber.png")
    manifest = {
        "jobs": [
            {
                "asset_key": "bobber_basic_bite",
                "required_for_vertical_slice": True,
                "min_final_sprite_frames": 4,
                "workflow": "comfyui_workflows/ltx/workflow.json",
                "source_image": "source_bobber.png",
                "expected_local_raw_dir": "outputs/ltx/raw/bobber_bite",
            }
        ]
    }
    (bundle / "RUNPOD_JOB_MANIFEST.json").write_text(json.dumps(manifest), encoding="utf-8")
    zip_path = tmp_path / "bundle.zip"
    with zipfile.ZipFile(zip_path, "w") as archive:
        archive.write(bundle / "README.md", "README.md")
        archive.write(bundle / "RUNPOD_JOB_MANIFEST.json", "RUNPOD_JOB_MANIFEST.json")
        archive.write(workflows / "workflow.json", "workflows/workflow.json")
        archive.write(sources / "source_bobber.png", "source_images/source_bobber.png")

    report = validate_bundle(bundle, zip_path)

    assert report["passed"] is True
    assert report["jobs"][0]["required_valid"] is True
    assert report["jobs"][0]["min_final_frames_valid"] is True
    assert report["jobs"][0]["workflow_mentions_source_image"] is True
    assert report["jobs"][0]["workflow_mentions_raw_prefix"] is True
    assert report["jobs"][0]["manifest_fields_in_zip"] is True
    json_path, md_path = write_reports(report, tmp_path / "report.json")
    assert json_path.exists()
    parsed = json.loads(json_path.read_text(encoding="utf-8"))
    assert Path(parsed["source_contact_sheet"]).exists()
    text = md_path.read_text(encoding="utf-8")
    assert "Overall: PASS" in text
    assert "Source contact sheet" in text
    assert "manifest fields" in text


def test_validate_runpod_bundle_fails_missing_source(tmp_path: Path) -> None:
    bundle = tmp_path / "bundle"
    workflows = bundle / "workflows"
    workflows.mkdir(parents=True)
    (bundle / "README.md").write_text("readme", encoding="utf-8")
    (bundle / "RUNPOD_JOB_MANIFEST.json").write_text(
        json.dumps({"jobs": [{"asset_key": "bobber", "workflow": "workflow.json", "source_image": "source_bobber.png"}]}),
        encoding="utf-8",
    )
    (workflows / "workflow.json").write_text('{"image": "source_bobber.png", "prefix": "outputs/ltx/raw/bobber_bite/frame"}', encoding="utf-8")

    report = validate_bundle(bundle, tmp_path / "missing.zip")

    assert report["passed"] is False
    assert report["jobs"][0]["source_image_exists"] is False


def test_validate_runpod_bundle_fails_missing_required_fields(tmp_path: Path) -> None:
    bundle = tmp_path / "bundle"
    workflows = bundle / "workflows"
    sources = bundle / "source_images"
    workflows.mkdir(parents=True)
    sources.mkdir(parents=True)
    (bundle / "README.md").write_text("readme", encoding="utf-8")
    (workflows / "workflow.json").write_text('{"image": "source_bobber.png", "prefix": "outputs/ltx/raw/bobber_bite/frame"}', encoding="utf-8")
    image = Image.new("RGBA", (512, 512), (0, 255, 0, 255))
    image.putpixel((256, 256), (255, 0, 0, 255))
    image.save(sources / "source_bobber.png")
    manifest = {
        "jobs": [
            {
                "asset_key": "bobber_basic_bite",
                "workflow": "comfyui_workflows/ltx/workflow.json",
                "source_image": "source_bobber.png",
            }
        ]
    }
    (bundle / "RUNPOD_JOB_MANIFEST.json").write_text(json.dumps(manifest), encoding="utf-8")
    zip_path = tmp_path / "bundle.zip"
    with zipfile.ZipFile(zip_path, "w") as archive:
        archive.write(bundle / "README.md", "README.md")
        archive.write(bundle / "RUNPOD_JOB_MANIFEST.json", "RUNPOD_JOB_MANIFEST.json")
        archive.write(workflows / "workflow.json", "workflows/workflow.json")
        archive.write(sources / "source_bobber.png", "source_images/source_bobber.png")

    report = validate_bundle(bundle, zip_path)

    assert report["passed"] is False
    assert report["jobs"][0]["required_valid"] is False
    assert report["jobs"][0]["min_final_frames_valid"] is False


def test_validate_runpod_bundle_fails_when_workflow_missing_raw_prefix(tmp_path: Path) -> None:
    bundle = tmp_path / "bundle"
    workflows = bundle / "workflows"
    sources = bundle / "source_images"
    workflows.mkdir(parents=True)
    sources.mkdir(parents=True)
    (bundle / "README.md").write_text("readme", encoding="utf-8")
    (workflows / "workflow.json").write_text('{"image": "source_bobber.png"}', encoding="utf-8")
    image = Image.new("RGBA", (512, 512), (0, 255, 0, 255))
    image.putpixel((256, 256), (255, 0, 0, 255))
    image.save(sources / "source_bobber.png")
    manifest = {
        "jobs": [
            {
                "asset_key": "bobber_basic_bite",
                "required_for_vertical_slice": True,
                "min_final_sprite_frames": 4,
                "workflow": "comfyui_workflows/ltx/workflow.json",
                "source_image": "source_bobber.png",
                "expected_local_raw_dir": "outputs/ltx/raw/bobber_bite",
            }
        ]
    }
    (bundle / "RUNPOD_JOB_MANIFEST.json").write_text(json.dumps(manifest), encoding="utf-8")
    zip_path = tmp_path / "bundle.zip"
    with zipfile.ZipFile(zip_path, "w") as archive:
        archive.write(bundle / "README.md", "README.md")
        archive.write(bundle / "RUNPOD_JOB_MANIFEST.json", "RUNPOD_JOB_MANIFEST.json")
        archive.write(workflows / "workflow.json", "workflows/workflow.json")
        archive.write(sources / "source_bobber.png", "source_images/source_bobber.png")

    report = validate_bundle(bundle, zip_path)

    assert report["passed"] is False
    assert report["jobs"][0]["workflow_mentions_source_image"] is True
    assert report["jobs"][0]["workflow_mentions_raw_prefix"] is False
