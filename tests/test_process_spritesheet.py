from __future__ import annotations

import json
import sys
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

import process_spritesheet as sprites


def make_dummy_frames(folder: Path, count: int = 49) -> list[Path]:
    folder.mkdir(parents=True, exist_ok=True)
    paths = []
    for index in range(count):
        image = Image.new("RGBA", (48, 48), (0, 255, 0, 255))
        draw = ImageDraw.Draw(image)
        x = 8 + (index % 4)
        y = 10 + (index % 3)
        draw.rectangle((x, y, x + 16, y + 20), fill=(220, 40, 50, 255))
        path = folder / f"frame_{index:03d}.png"
        image.save(path)
        paths.append(path)
    return paths


def test_frame_indices_extraction(tmp_path: Path) -> None:
    frames = make_dummy_frames(tmp_path / "raw")
    selected = sprites.select_frame_paths(frames, indices="0,6,12,18")
    assert [path.name for path in selected] == ["frame_000.png", "frame_006.png", "frame_012.png", "frame_018.png"]


def test_green_screen_removed() -> None:
    image = Image.new("RGBA", (8, 8), (0, 255, 0, 255))
    draw = ImageDraw.Draw(image)
    draw.rectangle((2, 2, 5, 5), fill=(200, 10, 10, 255))
    cleaned = sprites.remove_green_screen(image, green_threshold=40, spill_cleanup=24, alpha_threshold=8)
    assert cleaned.getpixel((0, 0))[3] == 0
    assert cleaned.getpixel((3, 3))[3] == 255


def test_create_1x4_sheet_and_metadata(tmp_path: Path) -> None:
    raw = tmp_path / "raw"
    make_dummy_frames(raw)
    output = tmp_path / "godot_fishing_aquarium" / "assets" / "sprites" / "fish" / "fish_test_swim_64x32_4f_v01.png"
    args = sprites.build_parser().parse_args(
        [
            "--input",
            str(raw),
            "--preset",
            "fish_small",
            "--indices",
            "0,12,24,36",
            "--output",
            str(output),
            "--godot-root",
            str(tmp_path / "godot_fishing_aquarium"),
        ]
    )
    sheet_path, metadata_path = sprites.process(args)
    sheet = Image.open(sheet_path)
    assert sheet.size == (64 * 4, 32)
    data = json.loads(metadata_path.read_text(encoding="utf-8"))
    assert data["frames"] == 4
    assert data["columns"] == 4
    assert data["path"] == "res://assets/sprites/fish/fish_test_swim_64x32_4f_v01.png"
    assert output.with_name(output.stem + "_processed_frames").is_dir()


def test_create_1x8_sheet(tmp_path: Path) -> None:
    raw = tmp_path / "raw"
    make_dummy_frames(raw)
    output = tmp_path / "char_player_run_64x64_8f_v01.png"
    args = sprites.build_parser().parse_args(
        [
            "--input",
            str(raw),
            "--preset",
            "character_run",
            "--start-frame",
            "4",
            "--end-frame",
            "44",
            "--frame-count",
            "8",
            "--output",
            str(output),
        ]
    )
    sheet_path, metadata_path = sprites.process(args)
    assert Image.open(sheet_path).size == (64 * 8, 64)
    data = json.loads(metadata_path.read_text(encoding="utf-8"))
    assert data["frames"] == 8
    assert data["fps"] == 8
