from __future__ import annotations

import argparse
import json
import shutil
from dataclasses import dataclass
from pathlib import Path
from typing import Any

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
PLAN_PATH = ROOT / "art_sources" / "PRODUCTION_ASSET_PLAN.json"
REPORT_PATH = ROOT / "outputs" / "generated_assets" / "reports" / "static_asset_report.json"
MD_REPORT_PATH = ROOT / "outputs" / "generated_assets" / "reports" / "static_asset_report.md"


@dataclass
class AssetResult:
    key: str
    category: str
    status: str
    source_path: str
    output_path: str
    warnings: list[str]

    def as_dict(self) -> dict[str, Any]:
        return {
            "key": self.key,
            "category": self.category,
            "status": self.status,
            "source_path": self.source_path,
            "output_path": self.output_path,
            "warnings": self.warnings,
        }


def repo_path(path_text: str) -> Path:
    path = Path(path_text)
    if path.is_absolute():
        return path
    return ROOT / path


def load_plan(path: Path = PLAN_PATH) -> dict[str, Any]:
    return json.loads(path.read_text(encoding="utf-8"))


def ensure_parent(path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)


def resize_nearest(image: Image.Image, size: tuple[int, int]) -> Image.Image:
    return image.resize(size, Image.Resampling.NEAREST)


def remove_magenta_background(image: Image.Image, threshold: int = 84) -> Image.Image:
    cleaned = image.convert("RGBA")
    pixels = cleaned.load()
    for y in range(cleaned.height):
        for x in range(cleaned.width):
            r, g, b, a = pixels[x, y]
            if a == 0:
                continue
            if r >= 255 - threshold and g <= threshold and b >= 255 - threshold:
                pixels[x, y] = (r, g, b, 0)
    return cleaned


def alpha_bbox(image: Image.Image) -> tuple[int, int, int, int] | None:
    alpha = image.getchannel("A")
    return alpha.getbbox()


def trim_transparent_edges(image: Image.Image, padding: int = 0) -> Image.Image:
    bbox = alpha_bbox(image)
    if bbox is None:
        return image
    left = max(0, bbox[0] - padding)
    top = max(0, bbox[1] - padding)
    right = min(image.width, bbox[2] + padding)
    bottom = min(image.height, bbox[3] + padding)
    return image.crop((left, top, right, bottom))


def process_cell(crop: Image.Image, output_size: tuple[int, int], trim: bool, preserve_aspect: bool = False, fit_scale: float = 1.0) -> Image.Image:
    cleaned = remove_magenta_background(crop)
    if trim:
        cleaned = trim_transparent_edges(cleaned)
    if not preserve_aspect:
        return resize_nearest(cleaned, output_size)
    if cleaned.width <= 0 or cleaned.height <= 0:
        return Image.new("RGBA", output_size, (0, 0, 0, 0))
    scale = min(output_size[0] / cleaned.width, output_size[1] / cleaned.height) * max(0.05, min(1.0, fit_scale))
    resized_size = (max(1, int(cleaned.width * scale)), max(1, int(cleaned.height * scale)))
    resized = resize_nearest(cleaned, resized_size)
    canvas = Image.new("RGBA", output_size, (0, 0, 0, 0))
    canvas.alpha_composite(resized, ((output_size[0] - resized.width) // 2, (output_size[1] - resized.height) // 2))
    return canvas


def process_grid_asset(key: str, spec: dict[str, Any], apply: bool) -> AssetResult:
    source = repo_path(str(spec["source_path"]))
    output = repo_path(str(spec["godot_output"]))
    metadata_output = repo_path(str(spec.get("metadata_output", output.with_suffix(".json"))))
    warnings: list[str] = []
    if not source.exists():
        return AssetResult(key, str(spec["category"]), "missing_source", str(source), str(output), warnings)

    cell_width = int(spec["cell_width"])
    cell_height = int(spec["cell_height"])
    columns = int(spec["columns"])
    rows = int(spec["rows"])
    cell_inset = int(spec.get("cell_inset", 2 if spec["category"] in {"prop_atlas", "icon_sheet"} else 0))

    trim_cells = bool(spec.get("trim_cells", spec["category"] in {"tileset", "prop_atlas"}))
    preserve_aspect = bool(spec.get("preserve_aspect", False))
    fit_scale = float(spec.get("fit_scale", 1.0))
    with Image.open(source) as raw:
        image = raw.convert("RGBA")
        src_cell_w = image.width // columns
        src_cell_h = image.height // rows
        if image.width % columns != 0 or image.height % rows != 0:
            warnings.append("source dimensions are not evenly divisible by grid; edge pixels will be ignored")
        sheet = Image.new("RGBA", (columns * cell_width, rows * cell_height), (0, 0, 0, 0))
        for row in range(rows):
            for column in range(columns):
                crop = image.crop(
                    (
                        column * src_cell_w + cell_inset,
                        row * src_cell_h + cell_inset,
                        (column + 1) * src_cell_w - cell_inset,
                        (row + 1) * src_cell_h - cell_inset,
                    )
                )
                tile = process_cell(crop, (cell_width, cell_height), trim_cells, preserve_aspect, fit_scale)
                sheet.alpha_composite(tile, (column * cell_width, row * cell_height))

    metadata = {
        "asset_key": key,
        "category": spec["category"],
        "source": source.as_posix(),
        "path": to_res_path(output),
        "cell_width": cell_width,
        "cell_height": cell_height,
        "frames": int(spec.get("frames", columns * rows)),
        "columns": columns,
        "rows": rows,
        "fps": int(spec.get("fps", 1)),
        "contexts": spec.get("contexts", []),
        "source_method": spec.get("source_method", "image_gen"),
        "warnings": warnings,
    }
    if "cells" in spec:
        metadata["cells"] = spec["cells"]
    if apply:
        ensure_parent(output)
        sheet.save(output)
        ensure_parent(metadata_output)
        metadata_output.write_text(json.dumps(metadata, ensure_ascii=False, indent=2), encoding="utf-8")
    return AssetResult(key, str(spec["category"]), "processed" if apply else "ready", str(source), str(output), warnings)


def process_copy_asset(key: str, spec: dict[str, Any], apply: bool) -> AssetResult:
    source = repo_path(str(spec["source_path"]))
    output = repo_path(str(spec["godot_output"]))
    warnings: list[str] = []
    if not source.exists():
        return AssetResult(key, str(spec["category"]), "missing_source", str(source), str(output), warnings)
    if apply:
        ensure_parent(output)
        shutil.copy2(source, output)
    return AssetResult(key, str(spec["category"]), "processed" if apply else "ready", str(source), str(output), warnings)


def to_res_path(path: Path) -> str:
    godot_root = ROOT / "godot_fishing_aquarium"
    try:
        return "res://" + path.resolve().relative_to(godot_root.resolve()).as_posix()
    except ValueError:
        return path.as_posix()


def process_asset(key: str, spec: dict[str, Any], apply: bool) -> AssetResult:
    category = str(spec["category"])
    if category in {"tileset", "prop_atlas", "icon_sheet", "ui_grid", "vfx_sheet"}:
        return process_grid_asset(key, spec, apply)
    return process_copy_asset(key, spec, apply)


def write_reports(results: list[AssetResult], apply: bool) -> None:
    REPORT_PATH.parent.mkdir(parents=True, exist_ok=True)
    data = {
        "apply": apply,
        "results": [result.as_dict() for result in results],
    }
    REPORT_PATH.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")
    lines = ["# Static Generated Asset Report", ""]
    for result in results:
        lines.append(f"- `{result.key}`: {result.status}")
        if result.warnings:
            for warning in result.warnings:
                lines.append(f"  - warning: {warning}")
    MD_REPORT_PATH.write_text("\n".join(lines) + "\n", encoding="utf-8")


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description="Postprocess image_gen static assets for the Godot fishing game.")
    parser.add_argument("--plan", default=str(PLAN_PATH), help="Production asset plan JSON.")
    parser.add_argument("--only", default="", help="Comma-separated asset keys to process.")
    parser.add_argument("--apply", action="store_true", help="Write processed files into Godot assets.")
    return parser


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    plan = load_plan(Path(args.plan))
    wanted = {item.strip() for item in args.only.split(",") if item.strip()}
    results: list[AssetResult] = []
    for key, spec in plan.get("static_assets", {}).items():
        if wanted and key not in wanted:
            continue
        results.append(process_asset(key, spec, args.apply))
    write_reports(results, args.apply)
    missing = [result.key for result in results if result.status == "missing_source"]
    if missing:
        print("STATIC_ASSETS_MISSING: " + ", ".join(missing))
    else:
        print("STATIC_ASSETS_OK")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

