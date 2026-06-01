#!/usr/bin/env python
"""Postprocess ComfyUI sprite frames into Godot-ready pixel sprite sheets."""

from __future__ import annotations

import argparse
import json
import math
import re
import shutil
from dataclasses import dataclass
from pathlib import Path
from typing import Iterable

from PIL import Image


IMAGE_EXTENSIONS = {".png", ".jpg", ".jpeg", ".webp", ".bmp"}
DEFAULT_PRESETS = Path(__file__).with_name("sprite_presets.json")


@dataclass(frozen=True)
class SheetConfig:
    cell_width: int
    cell_height: int
    frames: int
    columns: int
    fps: int
    align: str
    baseline_offset: int = 0


def natural_key(path: Path) -> list[object]:
    parts = re.split(r"(\d+)", path.name.lower())
    return [int(part) if part.isdigit() else part for part in parts]


def discover_images(input_path: str) -> list[Path]:
    raw = Path(input_path)
    if any(char in input_path for char in "*?[]"):
        paths = sorted(Path().glob(input_path), key=natural_key)
    elif raw.is_dir():
        paths = sorted(
            [path for path in raw.iterdir() if path.suffix.lower() in IMAGE_EXTENSIONS],
            key=natural_key,
        )
    elif raw.is_file():
        paths = [raw]
    else:
        raise FileNotFoundError(f"Input path not found: {input_path}")
    if not paths:
        raise ValueError(f"No image frames found in {input_path}")
    return paths


def parse_indices(indices: str | None) -> list[int] | None:
    if not indices:
        return None
    parsed = []
    for value in indices.split(","):
        value = value.strip()
        if value:
            parsed.append(int(value))
    return parsed


def evenly_sample(items: list[Path], frame_count: int) -> list[Path]:
    if frame_count <= 0:
        raise ValueError("--frame-count must be positive")
    if frame_count >= len(items):
        return items
    if frame_count == 1:
        return [items[0]]
    last = len(items) - 1
    return [items[round(index * last / (frame_count - 1))] for index in range(frame_count)]


def select_frame_paths(
    paths: list[Path],
    start_frame: int | None = None,
    end_frame: int | None = None,
    frame_count: int | None = None,
    indices: str | None = None,
    stride: int = 1,
) -> list[Path]:
    explicit_indices = parse_indices(indices)
    if explicit_indices is not None:
        selected = []
        for index in explicit_indices:
            if index < 0 or index >= len(paths):
                raise IndexError(f"Frame index out of range: {index}")
            selected.append(paths[index])
        return selected

    start = 0 if start_frame is None else start_frame
    end = len(paths) - 1 if end_frame is None else end_frame
    if start < 0 or end < start:
        raise ValueError("Invalid start/end frame range")
    candidates = paths[start : min(end, len(paths) - 1) + 1 : max(1, stride)]
    if frame_count is not None:
        return evenly_sample(candidates, frame_count)
    return candidates


def remove_green_screen(
    image: Image.Image,
    green_threshold: int = 40,
    spill_cleanup: int = 24,
    alpha_threshold: int = 8,
) -> Image.Image:
    rgba = image.convert("RGBA")
    pixels = rgba.load()
    width, height = rgba.size
    for y in range(height):
        for x in range(width):
            r, g, b, a = pixels[x, y]
            if a <= alpha_threshold:
                pixels[x, y] = (r, g, b, 0)
                continue
            near_pure_green = abs(r) <= green_threshold and abs(g - 255) <= green_threshold and abs(b) <= green_threshold
            green_dominant = g >= 100 and (g - r) >= green_threshold and (g - b) >= green_threshold
            if near_pure_green or green_dominant:
                pixels[x, y] = (r, g, b, 0)
            elif spill_cleanup > 0 and g > max(r, b):
                cleaned_g = max(max(r, b), g - spill_cleanup)
                pixels[x, y] = (r, cleaned_g, b, a)
    return rgba


def nontransparent_bbox(image: Image.Image) -> tuple[int, int, int, int] | None:
    alpha = image.convert("RGBA").getchannel("A")
    return alpha.getbbox()


def quantize_rgba(image: Image.Image, max_colors: int | None) -> Image.Image:
    if not max_colors:
        return image
    rgba = image.convert("RGBA")
    alpha = rgba.getchannel("A")
    rgb = Image.new("RGB", rgba.size, (0, 0, 0))
    rgb.paste(rgba.convert("RGB"), mask=alpha)
    quantized = rgb.quantize(colors=max(2, max_colors), method=Image.Quantize.MEDIANCUT).convert("RGBA")
    quantized.putalpha(alpha)
    return quantized


def prepare_frame(
    source: Image.Image,
    cell_width: int,
    cell_height: int,
    align: str,
    baseline_offset: int,
    scale: float,
    green_threshold: int,
    spill_cleanup: int,
    alpha_threshold: int,
    max_colors: int | None,
) -> Image.Image:
    cleaned = remove_green_screen(source, green_threshold, spill_cleanup, alpha_threshold)
    bbox = nontransparent_bbox(cleaned)
    if bbox is None:
        return Image.new("RGBA", (cell_width, cell_height), (0, 0, 0, 0))

    cropped = cleaned.crop(bbox)
    target_width = max(1, round(cropped.width * scale))
    target_height = max(1, round(cropped.height * scale))
    fit_ratio = min(cell_width / target_width, cell_height / target_height, 1.0)
    final_size = (max(1, math.floor(target_width * fit_ratio)), max(1, math.floor(target_height * fit_ratio)))
    if final_size != cropped.size:
        cropped = cropped.resize(final_size, Image.Resampling.NEAREST)

    cropped = quantize_rgba(cropped, max_colors)
    cell = Image.new("RGBA", (cell_width, cell_height), (0, 0, 0, 0))
    x = (cell_width - cropped.width) // 2
    if align == "center":
        y = (cell_height - cropped.height) // 2
    elif align == "bottom":
        y = cell_height - cropped.height
    elif align == "baseline":
        y = cell_height - baseline_offset - cropped.height
    else:
        raise ValueError(f"Unsupported align mode: {align}")
    cell.alpha_composite(cropped, (max(0, x), max(0, y)))
    return cell


def load_presets(path: Path) -> dict:
    with path.open("r", encoding="utf-8") as handle:
        return json.load(handle)


def config_from_args(args: argparse.Namespace, presets: dict) -> SheetConfig:
    preset = presets.get(args.preset, {}) if args.preset else {}
    return SheetConfig(
        cell_width=args.cell_width or int(preset.get("cell_width", 64)),
        cell_height=args.cell_height or int(preset.get("cell_height", 64)),
        frames=args.frame_count or int(preset.get("frames", 4)),
        columns=args.columns or int(preset.get("columns", preset.get("frames", 4))),
        fps=args.fps or int(preset.get("fps", 8)),
        align=args.align or str(preset.get("align", "center")),
        baseline_offset=args.baseline_offset if args.baseline_offset is not None else int(preset.get("baseline_offset", 0)),
    )


def godot_res_path(output: Path, godot_root: Path) -> str:
    try:
        relative = output.resolve().relative_to(godot_root.resolve())
        return "res://" + relative.as_posix()
    except ValueError:
        return output.as_posix()


def write_metadata(
    output: Path,
    config: SheetConfig,
    selected_paths: list[Path],
    args: argparse.Namespace,
    rows: int,
) -> Path:
    metadata = {
        "name": args.name or output.stem,
        "path": godot_res_path(output, Path(args.godot_root)),
        "cell_width": config.cell_width,
        "cell_height": config.cell_height,
        "frames": len(selected_paths),
        "columns": config.columns,
        "rows": rows,
        "fps": config.fps,
        "align": config.align,
        "baseline_offset": config.baseline_offset,
        "padding": args.padding,
        "scale": args.scale,
        "preset": args.preset,
        "source_frames": [str(path) for path in selected_paths],
    }
    metadata_path = output.with_suffix(".json")
    metadata_path.write_text(json.dumps(metadata, ensure_ascii=False, indent=2), encoding="utf-8")
    return metadata_path


def export_frames(
    selected_paths: list[Path],
    processed_frames: list[Image.Image],
    output: Path,
) -> tuple[Path, Path]:
    raw_dir = output.with_name(output.stem + "_raw_selected")
    processed_dir = output.with_name(output.stem + "_processed_frames")
    raw_dir.mkdir(parents=True, exist_ok=True)
    processed_dir.mkdir(parents=True, exist_ok=True)
    for index, source in enumerate(selected_paths):
        raw_target = raw_dir / f"{index:03d}_{source.name}"
        shutil.copy2(source, raw_target)
        processed_frames[index].save(processed_dir / f"{index:03d}.png")
    return raw_dir, processed_dir


def build_sheet(frames: list[Image.Image], config: SheetConfig, padding: int) -> tuple[Image.Image, int]:
    columns = max(1, config.columns)
    rows = math.ceil(len(frames) / columns)
    width = columns * config.cell_width + (columns + 1) * padding
    height = rows * config.cell_height + (rows + 1) * padding
    sheet = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    for index, frame in enumerate(frames):
        col = index % columns
        row = index // columns
        x = padding + col * (config.cell_width + padding)
        y = padding + row * (config.cell_height + padding)
        sheet.alpha_composite(frame, (x, y))
    return sheet, rows


def process(args: argparse.Namespace) -> tuple[Path, Path]:
    presets = load_presets(Path(args.presets))
    config = config_from_args(args, presets)
    paths = discover_images(args.input)
    selected = select_frame_paths(
        paths,
        start_frame=args.start_frame,
        end_frame=args.end_frame,
        frame_count=config.frames,
        indices=args.indices,
        stride=args.stride,
    )
    if args.indices is None and len(selected) > config.frames:
        selected = evenly_sample(selected, config.frames)

    processed = [
        prepare_frame(
            Image.open(path),
            config.cell_width,
            config.cell_height,
            config.align,
            config.baseline_offset,
            args.scale,
            args.green_threshold,
            args.spill_cleanup,
            args.alpha_threshold,
            args.max_colors,
        )
        for path in selected
    ]

    output = Path(args.output)
    output.parent.mkdir(parents=True, exist_ok=True)
    sheet, rows = build_sheet(processed, config, args.padding)
    sheet.save(output)
    export_frames(selected, processed, output)
    metadata_path = write_metadata(output, config, selected, args, rows)
    return output, metadata_path


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description="Create Godot-ready pixel sprite sheets from ComfyUI frame outputs.")
    parser.add_argument("--input", required=True, help="Input frame folder, image file, or glob pattern.")
    parser.add_argument("--preset", default="character_run", help="Preset name from tools/sprite_presets.json.")
    parser.add_argument("--presets", default=str(DEFAULT_PRESETS), help="Preset JSON path.")
    parser.add_argument("--start-frame", type=int, default=None)
    parser.add_argument("--end-frame", type=int, default=None)
    parser.add_argument("--frame-count", type=int, default=None)
    parser.add_argument("--indices", default=None, help="Comma-separated 0-based frame indices, e.g. 0,6,12,18.")
    parser.add_argument("--stride", type=int, default=1)
    parser.add_argument("--green-threshold", type=int, default=40)
    parser.add_argument("--spill-cleanup", type=int, default=24)
    parser.add_argument("--alpha-threshold", type=int, default=8)
    parser.add_argument("--align", choices=["center", "bottom", "baseline"], default=None)
    parser.add_argument("--baseline-offset", type=int, default=None)
    parser.add_argument("--cell-width", type=int, default=None)
    parser.add_argument("--cell-height", type=int, default=None)
    parser.add_argument("--columns", type=int, default=None)
    parser.add_argument("--padding", type=int, default=0)
    parser.add_argument("--scale", type=float, default=1.0)
    parser.add_argument("--output", required=True)
    parser.add_argument("--fps", type=int, default=None)
    parser.add_argument("--name", default=None)
    parser.add_argument("--godot-root", default="godot_fishing_aquarium")
    parser.add_argument("--nearest", action="store_true", help="Accepted for explicit pixel-art intent; nearest is always used.")
    parser.add_argument("--no-antialias", action="store_true", help="Accepted for explicit pixel-art intent; antialiasing is not used.")
    parser.add_argument("--max-colors", type=int, default=None)
    return parser


def main(argv: Iterable[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    output, metadata = process(args)
    print(f"sprite_sheet={output}")
    print(f"metadata={metadata}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
