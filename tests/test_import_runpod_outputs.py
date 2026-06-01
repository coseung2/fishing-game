from __future__ import annotations

import json
import zipfile
from pathlib import Path

from PIL import Image

from tools.import_runpod_outputs import copy_variant, discover_pngs, import_outputs, write_reports


def make_png(path: Path, color: tuple[int, int, int, int] = (255, 0, 0, 255)) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    Image.new("RGBA", (8, 8), color).save(path)


def make_motion_png(path: Path, index: int) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    image = Image.new("RGBA", (16, 16), (0, 255, 0, 255))
    for x in range(4):
        for y in range(4):
            image.putpixel((index + x, 6 + y), (220, 80, 40, 255))
    image.save(path)


def test_discover_pngs_matches_keywords(tmp_path: Path) -> None:
    make_png(tmp_path / "ComfyUI" / "output" / "ltx" / "bobber_bite" / "frame_0001.png")
    make_png(tmp_path / "ComfyUI" / "output" / "misc" / "other.png")
    make_png(tmp_path / "ComfyUI" / "output" / "source_images" / "source_bobber.png")

    found = discover_pngs(tmp_path, ["bobber_bite"])

    assert len(found) == 1
    assert found[0].name == "frame_0001.png"


def test_import_outputs_dry_run_and_report(tmp_path: Path) -> None:
    make_png(tmp_path / "download" / "ltx" / "character_cast" / "frame_0001.png")

    report = import_outputs(tmp_path / "download", apply=False, only="char_player_cast")

    assert report["items"][0]["matched"] == 1
    assert report["items"][0]["status"] == "insufficient_frames"
    assert report["insufficient_count"] == 1
    assert report["items"][0]["copied"] == 0
    json_path, md_path = write_reports(report, tmp_path / "import.json")
    assert json.loads(json_path.read_text(encoding="utf-8"))["missing_count"] == 0
    text = md_path.read_text(encoding="utf-8")
    assert "RunPod Output Import" in text
    assert "insufficient_frames" in text
    assert "Required Blockers" in text
    assert "insufficient raw PNG frames (1/8)" in text
    assert "required" in text
    assert "matched/min" in text
    assert "ltx_character_cast_i2v_v03_runpod_safe.json" in text
    assert "Found 1/8" in text


def test_import_outputs_accepts_zip_source(tmp_path: Path) -> None:
    source_dir = tmp_path / "download"
    make_png(source_dir / "ltx" / "bobber_bite" / "frame_0001.png")
    zip_path = tmp_path / "download.zip"
    with zipfile.ZipFile(zip_path, "w") as archive:
        archive.write(source_dir / "ltx" / "bobber_bite" / "frame_0001.png", "ltx/bobber_bite/frame_0001.png")

    report = import_outputs(zip_path, apply=False, only="bobber_basic_bite")

    assert report["source_type"] == "zip"
    assert report["items"][0]["matched"] == 1
    assert report["items"][0]["status"] == "insufficient_frames"


def test_import_outputs_ignores_runpod_handoff_source_images(tmp_path: Path) -> None:
    zip_path = tmp_path / "handoff.zip"
    with zipfile.ZipFile(zip_path, "w") as archive:
        archive.writestr("source_images/source_bobber.png", "not a raw output")

    report = import_outputs(zip_path, apply=False, only="bobber_basic_bite")

    assert report["source_type"] == "zip"
    assert report["items"][0]["matched"] == 0
    assert report["source_diagnosis"]["status"] == "handoff_bundle"


def test_import_outputs_reports_handoff_bundle_diagnosis(tmp_path: Path) -> None:
    handoff = tmp_path / "vertical_slice_assets"
    (handoff / "source_images").mkdir(parents=True)
    (handoff / "workflows").mkdir()
    (handoff / "RUNPOD_JOB_MANIFEST.json").write_text("{}", encoding="utf-8")

    report = import_outputs(handoff, apply=False)
    _, md_path = write_reports(report, tmp_path / "import.json")
    text = md_path.read_text(encoding="utf-8")

    assert report["source_diagnosis"]["status"] == "handoff_bundle"
    assert "upload handoff bundle" in text
    assert "Upload/run this bundle on RunPod first" in text


def test_import_outputs_reports_upload_pack_diagnosis(tmp_path: Path) -> None:
    upload_pack = tmp_path / "upload_pack"
    upload_pack.mkdir()
    (upload_pack / "START_HERE.md").write_text("start here", encoding="utf-8")
    (upload_pack / "vertical_slice_assets.zip").write_text("asset zip placeholder", encoding="utf-8")
    (upload_pack / "runpod_custom_nodes.zip").write_text("nodes zip placeholder", encoding="utf-8")

    report = import_outputs(upload_pack, apply=False)
    _, md_path = write_reports(report, tmp_path / "import.json")
    text = md_path.read_text(encoding="utf-8")

    assert report["source_diagnosis"]["status"] == "upload_pack"
    assert "single-file RunPod upload pack" in text
    assert "Upload this pack to RunPod" in text


def test_import_outputs_reports_preview_only_diagnosis(tmp_path: Path) -> None:
    preview = tmp_path / "download"
    preview.mkdir()
    (preview / "bobber_bite_preview.mp4").write_bytes(b"fake mp4")

    report = import_outputs(preview, apply=False, only="bobber_basic_bite")
    _, md_path = write_reports(report, tmp_path / "import.json")
    text = md_path.read_text(encoding="utf-8")

    assert report["source_diagnosis"]["status"] == "preview_only"
    assert report["source_diagnosis"]["preview_file_count"] == 1
    assert report["items"][0]["matched"] == 0
    assert "Preview video files were found" in text
    assert "Preview Files Ignored" in text
    assert "raw PNG frames instead" in text


def test_import_outputs_scan_ready_reports_preview_files_but_uses_pngs(tmp_path: Path) -> None:
    source = tmp_path / "download"
    (source / "preview").mkdir(parents=True)
    (source / "preview" / "bobber_bite.mp4").write_bytes(b"fake mp4")
    for index in range(4):
        make_motion_png(source / "ltx" / "bobber_bite" / f"frame_{index:04d}.png", index)

    report = import_outputs(source, apply=False, only="bobber_basic_bite")
    _, md_path = write_reports(report, tmp_path / "import.json")
    text = md_path.read_text(encoding="utf-8")

    assert report["source_diagnosis"]["status"] == "scan_ready"
    assert report["source_diagnosis"]["preview_file_count"] == 1
    assert report["items"][0]["status"] == "ready"
    assert "Preview video files: 1" in text
    assert "Preview videos are ignored" in text


def test_copy_variant_apply_copies_to_expected_target(tmp_path: Path, monkeypatch) -> None:
    source = tmp_path / "download"
    make_png(source / "ltx" / "bobber_bite" / "a.png")
    target = tmp_path / "raw" / "bobber_bite"
    monkeypatch.setitem(
        __import__("tools.import_runpod_outputs", fromlist=["VARIANTS"]).VARIANTS,
        "bobber_basic_bite",
        {"keywords": ["bobber_bite"], "target": target},
    )

    item = copy_variant("bobber_basic_bite", source, apply=True)

    assert item["copied"] == 1
    assert item["status"] == "ready"
    assert (target / "frame_0000.png").exists()


def test_copy_variant_apply_replaces_old_frames_only_after_quality_pass(tmp_path: Path, monkeypatch) -> None:
    source = tmp_path / "download"
    for index in range(4):
        make_motion_png(source / "ltx" / "bobber_bite" / f"frame_{index:04d}.png", index)
    target = tmp_path / "raw" / "bobber_bite"
    make_png(target / "frame_0000.png", (0, 0, 255, 255))
    make_png(target / "frame_9999.png", (0, 0, 255, 255))
    monkeypatch.setitem(
        __import__("tools.import_runpod_outputs", fromlist=["VARIANTS"]).VARIANTS,
        "bobber_basic_bite",
        {"keywords": ["bobber_bite"], "target": target, "min_frames": 4},
    )

    item = copy_variant("bobber_basic_bite", source, apply=True)

    assert item["status"] == "ready"
    assert item["copied"] == 4
    assert len(item["replaced_files"]) == 2
    assert not (target / "frame_9999.png").exists()
    assert sorted(path.name for path in target.glob("frame_*.png")) == [
        "frame_0000.png",
        "frame_0001.png",
        "frame_0002.png",
        "frame_0003.png",
    ]


def test_copy_variant_apply_does_not_replace_target_when_quality_fails(tmp_path: Path, monkeypatch) -> None:
    source = tmp_path / "download"
    for index in range(4):
        make_png(source / "ltx" / "bobber_bite" / f"frame_{index:04d}.png", (0, 255, 0, 255))
    target = tmp_path / "raw" / "bobber_bite"
    make_png(target / "frame_0000.png", (0, 0, 255, 255))
    monkeypatch.setitem(
        __import__("tools.import_runpod_outputs", fromlist=["VARIANTS"]).VARIANTS,
        "bobber_basic_bite",
        {"keywords": ["bobber_bite"], "target": target, "min_frames": 4},
    )

    item = copy_variant("bobber_basic_bite", source, apply=True)

    assert item["status"] == "quality_failed"
    assert item["copied"] == 0
    assert item["replaced_files"] == []
    assert (target / "frame_0000.png").exists()
    assert len(list(target.glob("frame_*.png"))) == 1


def test_copy_variant_apply_does_not_replace_target_when_frames_are_insufficient(tmp_path: Path, monkeypatch) -> None:
    source = tmp_path / "download"
    make_motion_png(source / "ltx" / "character_cast" / "frame_0000.png", 0)
    target = tmp_path / "raw" / "character_cast"
    make_png(target / "frame_0000.png", (0, 0, 255, 255))
    monkeypatch.setitem(
        __import__("tools.import_runpod_outputs", fromlist=["VARIANTS"]).VARIANTS,
        "char_player_cast",
        {"keywords": ["character_cast"], "target": target, "min_frames": 8},
    )

    item = copy_variant("char_player_cast", source, apply=True)

    assert item["status"] == "insufficient_frames"
    assert item["copied"] == 0
    assert item["replaced_files"] == []
    assert (target / "frame_0000.png").exists()


def test_import_outputs_ready_when_min_frames_met(tmp_path: Path) -> None:
    source = tmp_path / "download"
    for index in range(4):
        make_motion_png(source / "ltx" / "bobber_bite" / f"frame_{index:04d}.png", index)

    report = import_outputs(source, apply=False, only="bobber_basic_bite")

    assert report["ready_count"] == 1
    assert report["missing_count"] == 0
    assert report["insufficient_count"] == 0
    assert report["items"][0]["status"] == "ready"
    assert report["items"][0]["quality_status"] == "pass"


def test_import_outputs_treats_ready_fish_as_optional_by_default(tmp_path: Path) -> None:
    report = import_outputs(tmp_path / "download", apply=False)

    assert report["missing_count"] == 3
    assert report["optional_missing_count"] == 1
    fish = [item for item in report["items"] if item["asset_key"] == "fish_golden_carp_swim"][0]
    assert fish["required"] is False


def test_import_outputs_only_makes_optional_variant_required(tmp_path: Path) -> None:
    report = import_outputs(tmp_path / "download", apply=False, only="fish_golden_carp_swim")

    assert report["missing_count"] == 1
    assert report["optional_missing_count"] == 0
    assert report["items"][0]["required"] is True


def test_import_outputs_flags_static_ready_frames_for_review(tmp_path: Path) -> None:
    source = tmp_path / "download"
    for index in range(4):
        make_png(source / "ltx" / "bobber_bite" / f"frame_{index:04d}.png")

    report = import_outputs(source, apply=False, only="bobber_basic_bite")

    assert report["items"][0]["status"] == "quality_review"
    assert report["items"][0]["quality_status"] == "review"
    assert "raw frames appear static" in report["items"][0]["quality_warnings"]
    assert "quality review: raw frames appear static" == report["items"][0]["blocking_reason"]
    assert report["quality_review_count"] == 1


def test_import_outputs_flags_green_only_frames_as_failed(tmp_path: Path) -> None:
    source = tmp_path / "download"
    for index in range(4):
        make_png(source / "ltx" / "bobber_bite" / f"frame_{index:04d}.png", (0, 255, 0, 255))

    report = import_outputs(source, apply=False, only="bobber_basic_bite")

    assert report["items"][0]["status"] == "quality_failed"
    assert report["items"][0]["quality_status"] == "fail"
    assert report["items"][0]["blocking_reason"].startswith("quality failed:")
    assert report["quality_failed_count"] == 1


def test_write_reports_shows_protected_targets_when_apply_skips_bad_frames(tmp_path: Path) -> None:
    report = {
        "source": str(tmp_path / "download"),
        "source_type": "folder",
        "source_diagnosis": {"status": "scan_ready", "message": "PNG files were found."},
        "applied": True,
        "ready_count": 0,
        "imported_count": 0,
        "missing_count": 0,
        "insufficient_count": 0,
        "quality_review_count": 1,
        "quality_failed_count": 0,
        "optional_missing_count": 0,
        "items": [
            {
                "asset_key": "bobber_basic_bite",
                "required": True,
                "status": "quality_review",
                "quality_status": "review",
                "matched": 4,
                "min_frames": 4,
                "frame_stats": {
                    "alpha_min": 1.0,
                    "alpha_max": 1.0,
                    "visible_non_green_ratio_min": 0.2,
                    "visible_non_green_ratio_max": 0.2,
                    "green_dominance_max": 0.7,
                    "avg_frame_difference": 0.0,
                },
                "copied": 0,
                "copied_files": [],
                "replaced_files": [],
                "workflow": "ltx_bobber_bite_i2v_v03_runpod_safe.json",
                "keywords": ["bobber_bite"],
                "target": "outputs/ltx/raw/bobber_bite",
                "matched_files": [],
                "next_action": "Review raw PNG quality before finalizing.",
            }
        ],
    }

    _, md_path = write_reports(report, tmp_path / "import.json")

    text = md_path.read_text(encoding="utf-8")
    assert "Protected Existing Targets" in text
    assert "did not replace local raw-frame folders" in text
    assert "bobber_basic_bite" in text
