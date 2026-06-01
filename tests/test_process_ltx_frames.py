from __future__ import annotations

import json
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageDraw


ROOT = Path(__file__).resolve().parents[1]


def make_frames(folder: Path, count: int = 8) -> None:
    folder.mkdir(parents=True, exist_ok=True)
    for index in range(count):
        image = Image.new("RGB", (40, 40), (0, 255, 0))
        draw = ImageDraw.Draw(image)
        draw.rectangle((12 + index % 3, 18, 24 + index % 3, 34), fill=(220, 40, 40))
        image.save(folder / f"frame_{index:03d}.png")


def run_process(input_dir: Path, output: Path, *extra: str) -> dict:
    command = [
        sys.executable,
        str(ROOT / "tools" / "process_ltx_frames.py"),
        "--input",
        str(input_dir),
        "--preset",
        "fish_small",
        "--output",
        str(output),
        *extra,
    ]
    subprocess.run(command, cwd=ROOT, check=True)
    return json.loads(output.with_suffix(".json").read_text(encoding="utf-8"))


def test_green_background_removed_and_1x4_sheet_created(tmp_path: Path) -> None:
    frames = tmp_path / "frames"
    make_frames(frames)
    output = tmp_path / "fish_sheet.png"

    metadata = run_process(frames, output, "--indices", "0,2,4,6")

    sheet = Image.open(output).convert("RGBA")
    assert sheet.size == (64 * 4, 32)
    assert metadata["frames"] == 4
    assert metadata["columns"] == 4
    assert sheet.getpixel((0, 0))[3] == 0
    assert "frame_002.png" in metadata["source_frames"][1]


def test_1x8_metadata_and_baseline_align(tmp_path: Path) -> None:
    frames = tmp_path / "frames"
    make_frames(frames)
    output = tmp_path / "walk_sheet.png"

    metadata = run_process(
        frames,
        output,
        "--preset",
        "character_walk",
        "--frame-count",
        "8",
        "--align",
        "baseline",
        "--baseline-offset",
        "4",
    )

    sheet = Image.open(output).convert("RGBA")
    assert sheet.size == (64 * 8, 64)
    assert metadata["frames"] == 8
    assert metadata["align"] == "baseline"

    processed = Image.open(output.with_name(output.stem + "_processed_frames") / "000.png").convert("RGBA")
    bbox = processed.getchannel("A").getbbox()
    assert bbox is not None
    assert bbox[3] == 60

