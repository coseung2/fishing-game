#!/usr/bin/env python
"""Inspect Godot sprite sheets for basic frame quality before accepting assets."""

from __future__ import annotations

import argparse
import json
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageStat


ROOT = Path(__file__).resolve().parents[1]
GODOT_ROOT = ROOT / "godot_fishing_aquarium"
DEFAULT_MANIFEST = GODOT_ROOT / "assets" / "sprites" / "ASSET_MANIFEST.json"
DEFAULT_OUTPUT = ROOT / "reports" / "sprite_quality_report.json"


def res_to_path(path: str) -> Path:
    if path.startswith("res://"):
        return GODOT_ROOT / path.removeprefix("res://")
    return Path(path)


def load_metadata(metadata_ref: str) -> tuple[Path, dict]:
    metadata_path = res_to_path(metadata_ref)
    if not metadata_path.exists():
        return metadata_path, {}
    return metadata_path, json.loads(metadata_path.read_text(encoding="utf-8"))


def alpha_coverage(frame: Image.Image) -> float:
    rgba = frame.convert("RGBA")
    alpha = rgba.getchannel("A")
    stat = ImageStat.Stat(alpha)
    return float(stat.mean[0]) / 255.0


def frame_difference(left: Image.Image, right: Image.Image) -> float:
    diff = ImageChops.difference(left.convert("RGBA"), right.convert("RGBA"))
    stat = ImageStat.Stat(diff)
    return sum(float(value) for value in stat.mean) / (255.0 * 4.0)


def inspect_asset(asset_key: str, metadata_ref: str) -> dict:
    metadata_path, metadata = load_metadata(metadata_ref)
    item = {
        "asset_key": asset_key,
        "metadata": str(metadata_path),
        "metadata_exists": metadata_path.exists(),
        "png_exists": False,
        "frames": 0,
        "cell_width": 0,
        "cell_height": 0,
        "columns": 0,
        "rows": 0,
        "source_type": "unknown",
        "alpha_coverage_min": 0.0,
        "alpha_coverage_max": 0.0,
        "avg_frame_difference": 0.0,
        "warnings": [],
        "passed": False,
        "png_path": "",
    }
    if not metadata:
        item["warnings"].append("missing metadata")
        return item

    sources = [str(source).replace("\\", "/").lower() for source in metadata.get("source_frames", [])]
    if any("generated_placeholder" in source for source in sources):
        item["source_type"] = "placeholder"
    elif any("outputs/ltx" in source or "outputs/runpod" in source for source in sources):
        item["source_type"] = "runpod_raw"
    elif sources:
        item["source_type"] = "raw_frames"

    png_path = res_to_path(str(metadata.get("path", "")))
    item["png_path"] = str(png_path)
    item["png_exists"] = png_path.exists()
    item["frames"] = int(metadata.get("frames", 0))
    item["cell_width"] = int(metadata.get("cell_width", 0))
    item["cell_height"] = int(metadata.get("cell_height", 0))
    item["columns"] = int(metadata.get("columns", max(1, item["frames"])))
    item["rows"] = int(metadata.get("rows", 1))
    if not png_path.exists():
        item["warnings"].append("missing png")
        return item
    if item["frames"] <= 0 or item["cell_width"] <= 0 or item["cell_height"] <= 0:
        item["warnings"].append("invalid frame metadata")
        return item

    with Image.open(png_path) as sheet:
        expected_size = (item["cell_width"] * item["columns"], item["cell_height"] * item["rows"])
        if sheet.size != expected_size:
            item["warnings"].append("sheet size does not match metadata")
        frames: list[Image.Image] = []
        for index in range(item["frames"]):
            column = index % max(1, item["columns"])
            row = index // max(1, item["columns"])
            box = (
                column * item["cell_width"],
                row * item["cell_height"],
                (column + 1) * item["cell_width"],
                (row + 1) * item["cell_height"],
            )
            frames.append(sheet.crop(box))

    coverages = [alpha_coverage(frame) for frame in frames]
    differences = [frame_difference(frames[index - 1], frames[index]) for index in range(1, len(frames))]
    item["alpha_coverage_min"] = min(coverages) if coverages else 0.0
    item["alpha_coverage_max"] = max(coverages) if coverages else 0.0
    item["avg_frame_difference"] = sum(differences) / len(differences) if differences else 0.0

    if item["alpha_coverage_max"] <= 0.01:
        item["warnings"].append("all frames are effectively transparent")
    if item["frames"] > 1 and item["avg_frame_difference"] <= 0.002:
        item["warnings"].append("frames appear static")
    if item["source_type"] == "placeholder":
        item["warnings"].append("placeholder source")
    item["passed"] = not item["warnings"]
    return item


def asset_frames(item: dict, max_frames: int = 8) -> list[Image.Image]:
    png_path = Path(str(item.get("png_path", "")))
    if not png_path.exists():
        return []
    frames = int(item.get("frames", 0) or 0)
    cell_width = int(item.get("cell_width", 0) or 0)
    cell_height = int(item.get("cell_height", 0) or 0)
    columns = max(1, int(item.get("columns", max(1, frames)) or 1))
    if frames <= 0 or cell_width <= 0 or cell_height <= 0:
        return []
    with Image.open(png_path) as sheet:
        rgba = sheet.convert("RGBA")
        output = []
        for index in range(min(frames, max_frames)):
            column = index % columns
            row = index // columns
            box = (
                column * cell_width,
                row * cell_height,
                (column + 1) * cell_width,
                (row + 1) * cell_height,
            )
            output.append(rgba.crop(box))
    return output


def checkerboard(size: tuple[int, int], cell: int = 8) -> Image.Image:
    image = Image.new("RGBA", size, (232, 232, 232, 255))
    draw = ImageDraw.Draw(image)
    for y in range(0, size[1], cell):
        for x in range(0, size[0], cell):
            if ((x // cell) + (y // cell)) % 2:
                draw.rectangle((x, y, x + cell - 1, y + cell - 1), fill=(204, 204, 204, 255))
    return image


def build_contact_sheet(report: dict, output: Path, scale: int = 3) -> Path | None:
    assets = report.get("assets", [])
    if not assets:
        return None
    row_height = 96
    label_width = 210
    padding = 10
    frame_gap = 6
    rows: list[tuple[dict, list[Image.Image]]] = [(item, asset_frames(item)) for item in assets]
    max_frames = max([len(frames) for _item, frames in rows] + [1])
    max_cell_width = max([int(item.get("cell_width", 0) or 0) for item, _frames in rows] + [16])
    max_cell_height = max([int(item.get("cell_height", 0) or 0) for item, _frames in rows] + [16])
    scaled_cell = (max(1, max_cell_width * scale), max(1, max_cell_height * scale))
    width = label_width + padding * 2 + max_frames * (scaled_cell[0] + frame_gap)
    height = padding + len(rows) * row_height
    sheet = Image.new("RGBA", (width, height), (248, 246, 239, 255))
    draw = ImageDraw.Draw(sheet)
    for row_index, (item, frames) in enumerate(rows):
        y = padding + row_index * row_height
        status = "PASS" if item.get("passed") else "REVIEW"
        label = f"{item.get('asset_key', '')}\n{item.get('source_type', '')} · {status}\n{item.get('frames', 0)}f {item.get('cell_width', 0)}x{item.get('cell_height', 0)}"
        draw.text((padding, y + 8), label, fill=(34, 42, 48, 255))
        for frame_index, frame in enumerate(frames):
            target_x = label_width + padding + frame_index * (scaled_cell[0] + frame_gap)
            target_y = y + max(0, (row_height - scaled_cell[1]) // 2)
            bg = checkerboard(scaled_cell)
            resized = frame.resize(scaled_cell, Image.Resampling.NEAREST)
            bg.alpha_composite(resized)
            sheet.alpha_composite(bg, (target_x, target_y))
            draw.rectangle((target_x, target_y, target_x + scaled_cell[0], target_y + scaled_cell[1]), outline=(128, 128, 128, 255))
    output.parent.mkdir(parents=True, exist_ok=True)
    sheet.convert("RGB").save(output)
    return output


def inspect_manifest(manifest_path: Path) -> dict:
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    assets = [inspect_asset(key, value) for key, value in manifest.items()]
    return {
        "passed": all(item["passed"] for item in assets),
        "manifest": str(manifest_path),
        "assets": assets,
    }


def write_reports(report: dict, output: Path, contact_sheet: Path | None = None) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    if contact_sheet is None:
        contact_sheet = output.with_name("sprite_contact_sheet.png")
    generated_contact_sheet = build_contact_sheet(report, contact_sheet)
    if generated_contact_sheet is not None:
        report["contact_sheet"] = str(generated_contact_sheet)
    output.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    lines = [
        "# Sprite Quality Report",
        "",
        f"- Overall: {'PASS' if report['passed'] else 'NEEDS REVIEW'}",
        f"- Contact sheet: `{report.get('contact_sheet', '')}`",
        "",
        "| asset | source | frames | alpha | avg diff | result | warnings |",
        "|---|---|---:|---:|---:|---|---|",
    ]
    for item in report["assets"]:
        warnings = "<br>".join(item["warnings"]) if item["warnings"] else "-"
        lines.append(
            f"| {item['asset_key']} | {item['source_type']} | {item['frames']} | "
            f"{item['alpha_coverage_min']:.3f}-{item['alpha_coverage_max']:.3f} | "
            f"{item['avg_frame_difference']:.4f} | {'PASS' if item['passed'] else 'REVIEW'} | {warnings} |"
        )
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Inspect sprite sheets for alpha, metadata, and frame motion quality.")
    parser.add_argument("--manifest", default=str(DEFAULT_MANIFEST))
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT))
    parser.add_argument("--contact-sheet", default="", help="Optional output PNG path for visual frame review.")
    parser.add_argument("--strict", action="store_true", help="Exit non-zero when any asset needs review.")
    args = parser.parse_args()

    report = inspect_manifest(Path(args.manifest))
    contact_sheet = Path(args.contact_sheet) if args.contact_sheet else None
    json_path, md_path = write_reports(report, Path(args.output), contact_sheet)
    print(f"sprite_quality_json={json_path}")
    print(f"sprite_quality_md={md_path}")
    if args.strict and not report["passed"]:
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
