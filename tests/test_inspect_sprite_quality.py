from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageDraw

from tools.inspect_sprite_quality import build_contact_sheet, inspect_manifest, write_reports


def make_sheet(path: Path, moving: bool = True) -> None:
    sheet = Image.new("RGBA", (64, 16), (0, 0, 0, 0))
    draw = ImageDraw.Draw(sheet)
    for index in range(4):
        x = 2 + index * 16 + (index if moving else 0)
        draw.rectangle((x, 4, x + 6, 11), fill=(255, 100, 50, 255))
    path.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(path)


def make_metadata(tmp_path: Path, key: str, moving: bool = True, source: str = "outputs/ltx/raw/test/frame_0001.png") -> str:
    image_path = tmp_path / f"{key}.png"
    make_sheet(image_path, moving)
    metadata_path = tmp_path / f"{key}.json"
    metadata_path.write_text(
        json.dumps(
            {
                "path": str(image_path),
                "cell_width": 16,
                "cell_height": 16,
                "frames": 4,
                "columns": 4,
                "rows": 1,
                "fps": 6,
                "source_frames": [source],
            }
        ),
        encoding="utf-8",
    )
    return str(metadata_path)


def test_inspect_sprite_quality_detects_placeholder_and_static(tmp_path: Path) -> None:
    manifest = tmp_path / "manifest.json"
    manifest.write_text(
        json.dumps(
            {
                "moving": make_metadata(tmp_path, "moving", moving=True),
                "placeholder": make_metadata(tmp_path, "placeholder", moving=False, source="generated_placeholder"),
            }
        ),
        encoding="utf-8",
    )

    report = inspect_manifest(manifest)

    assert report["passed"] is False
    assert report["assets"][0]["passed"] is True
    assert "placeholder source" in report["assets"][1]["warnings"]
    assert "frames appear static" in report["assets"][1]["warnings"]


def test_write_sprite_quality_report(tmp_path: Path) -> None:
    image_path = tmp_path / "bobber.png"
    make_sheet(image_path)
    report = {
        "passed": False,
        "assets": [
            {
                "asset_key": "bobber",
                "png_path": str(image_path),
                "source_type": "placeholder",
                "frames": 4,
                "cell_width": 16,
                "cell_height": 16,
                "columns": 4,
                "alpha_coverage_min": 0.1,
                "alpha_coverage_max": 0.2,
                "avg_frame_difference": 0.0,
                "passed": False,
                "warnings": ["frames appear static"],
            }
        ],
    }

    json_path, md_path = write_reports(report, tmp_path / "quality.json")

    assert json.loads(json_path.read_text(encoding="utf-8"))["passed"] is False
    text = md_path.read_text(encoding="utf-8")
    assert "Sprite Quality Report" in text
    assert "sprite_contact_sheet.png" in text
    assert (tmp_path / "sprite_contact_sheet.png").exists()


def test_build_contact_sheet_creates_png(tmp_path: Path) -> None:
    image_path = tmp_path / "moving.png"
    make_sheet(image_path)
    report = {
        "assets": [
            {
                "asset_key": "moving",
                "png_path": str(image_path),
                "source_type": "runpod_raw",
                "frames": 4,
                "cell_width": 16,
                "cell_height": 16,
                "columns": 4,
                "passed": True,
            }
        ]
    }

    output = build_contact_sheet(report, tmp_path / "contact.png", scale=2)

    assert output == tmp_path / "contact.png"
    assert output.exists()
