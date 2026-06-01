from __future__ import annotations

import json
from pathlib import Path

from PIL import Image

from tools.verify_vertical_slice_assets import verify_assets, write_reports


def make_asset(tmp_path: Path, key: str, source_frame: str) -> str:
    image_path = tmp_path / f"{key}.png"
    Image.new("RGBA", (64, 32), (255, 255, 255, 255)).save(image_path)
    metadata_path = tmp_path / f"{key}.json"
    metadata_path.write_text(
        json.dumps(
            {
                "path": str(image_path),
                "cell_width": 16,
                "cell_height": 32,
                "frames": 4,
                "columns": 4,
                "rows": 1,
                "fps": 6,
                "source_frames": [source_frame],
            }
        ),
        encoding="utf-8",
    )
    return str(metadata_path)


def test_verify_vertical_slice_assets_detects_placeholder(tmp_path: Path) -> None:
    manifest = tmp_path / "manifest.json"
    manifest.write_text(
        json.dumps(
            {
                "fish_golden_carp_swim": make_asset(tmp_path, "fish", "outputs/ltx/raw/fish/frame_0001.png"),
                "bobber_basic_bite": make_asset(tmp_path, "bobber", "generated_placeholder"),
            }
        ),
        encoding="utf-8",
    )

    report = verify_assets(manifest, ["fish_golden_carp_swim", "bobber_basic_bite"])

    assert report["passed"] is False
    assert report["checks"][0]["passed"] is True
    assert report["checks"][1]["source_type"] == "placeholder"


def test_write_vertical_slice_asset_verification_report(tmp_path: Path) -> None:
    report = {
        "passed": False,
        "checks": [
            {
                "asset_key": "bobber",
                "passed": False,
                "status": "warning",
                "source_type": "placeholder",
                "frames": 4,
                "warnings": ["placeholder asset"],
            }
        ],
    }

    json_path, md_path = write_reports(report, tmp_path / "vertical.json")

    assert json_path.exists()
    text = md_path.read_text(encoding="utf-8")
    assert "Vertical Slice Asset Verification" in text
    assert "placeholder asset" in text
