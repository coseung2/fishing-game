#!/usr/bin/env python
"""Import downloaded RunPod/ComfyUI raw PNG outputs into the expected local raw folders."""

from __future__ import annotations

import argparse
import json
import shutil
import tempfile
import zipfile
from datetime import datetime
from pathlib import Path

from PIL import Image, ImageChops, ImageStat


ROOT = Path(__file__).resolve().parents[1]
DEFAULT_OUTPUT = ROOT / "reports" / "runpod_output_import.json"

VARIANTS = {
    "bobber_basic_bite": {
        "keywords": ["bobber_bite", "bobber"],
        "target": ROOT / "outputs" / "ltx" / "raw" / "bobber_bite",
        "min_frames": 4,
        "required": True,
        "workflow": "ltx_bobber_bite_i2v_v03_runpod_safe.json",
        "expected_output": "outputs/ltx/raw/bobber_bite/frame*.png",
    },
    "aquarium_plant_idle": {
        "keywords": ["aquarium_prop", "aquarium"],
        "target": ROOT / "outputs" / "ltx" / "raw" / "aquarium_prop",
        "min_frames": 4,
        "required": True,
        "workflow": "ltx_aquarium_prop_i2v_v03_runpod_safe.json",
        "expected_output": "outputs/ltx/raw/aquarium_prop/frame*.png",
    },
    "char_player_cast": {
        "keywords": ["character_cast", "cast"],
        "target": ROOT / "outputs" / "ltx" / "raw" / "character_cast",
        "min_frames": 8,
        "required": True,
        "workflow": "ltx_character_cast_i2v_v03_runpod_safe.json",
        "expected_output": "outputs/ltx/raw/character_cast/frame*.png",
    },
    "fish_golden_carp_swim": {
        "keywords": ["fish_swim", "fish"],
        "target": ROOT / "outputs" / "ltx" / "raw" / "fish_swim",
        "min_frames": 4,
        "required": False,
        "workflow": "ltx_fish_swim_i2v_v02_sprite.json",
        "expected_output": "outputs/ltx/raw/fish_swim/frame*.png",
    },
}


def display_path(path: Path) -> str:
    try:
        return str(path.relative_to(ROOT))
    except ValueError:
        return str(path)


def discover_pngs(source: Path, keywords: list[str]) -> list[Path]:
    if not source.exists():
        return []
    lowered_keywords = [item.lower() for item in keywords]
    candidates = []
    for png in source.rglob("*.png"):
        relative = str(png.relative_to(source)).replace("\\", "/").lower()
        if "/source_images/" in f"/{relative}" or Path(relative).name.startswith("source_"):
            continue
        if any(keyword in relative for keyword in lowered_keywords):
            candidates.append(png)
    return sorted(candidates)


def png_frame_quality(files: list[Path], sample_limit: int = 12) -> dict:
    stats = {
        "sampled": 0,
        "invalid_pngs": [],
        "dimensions": [],
        "visible_non_green_ratio_min": 0.0,
        "visible_non_green_ratio_max": 0.0,
        "alpha_min": 0.0,
        "alpha_max": 0.0,
        "green_dominance_max": 0.0,
        "avg_frame_difference": 0.0,
        "warnings": [],
        "quality_status": "pass",
    }
    frames = []
    coverages = []
    green_scores = []
    non_green_scores = []
    for path in files[:sample_limit]:
        try:
            with Image.open(path) as loaded:
                image = loaded.convert("RGBA")
        except Exception:
            stats["invalid_pngs"].append(display_path(path))
            continue
        frames.append(image)
        stats["dimensions"].append([image.width, image.height])
        alpha = image.getchannel("A")
        coverages.append(float(ImageStat.Stat(alpha).mean[0]) / 255.0)
        green_pixels = 0
        non_green_pixels = 0
        visible_pixels = 0
        pixels = image.load()
        for y in range(image.height):
            for x in range(image.width):
                r, g, b, a = pixels[x, y]
                if a <= 0:
                    continue
                visible_pixels += 1
                if g > 180 and g > r * 1.45 and g > b * 1.45:
                    green_pixels += 1
                else:
                    non_green_pixels += 1
        green_scores.append(float(green_pixels) / max(1.0, float(visible_pixels)))
        non_green_scores.append(float(non_green_pixels) / max(1.0, float(image.width * image.height)))
    differences = []
    for index in range(1, len(frames)):
        diff = ImageChops.difference(frames[index - 1], frames[index])
        stat = ImageStat.Stat(diff)
        differences.append(sum(float(value) for value in stat.mean) / (255.0 * 4.0))
    stats["sampled"] = len(frames)
    stats["alpha_min"] = min(coverages) if coverages else 0.0
    stats["alpha_max"] = max(coverages) if coverages else 0.0
    stats["green_dominance_max"] = max(green_scores) if green_scores else 0.0
    stats["visible_non_green_ratio_min"] = min(non_green_scores) if non_green_scores else 0.0
    stats["visible_non_green_ratio_max"] = max(non_green_scores) if non_green_scores else 0.0
    stats["avg_frame_difference"] = sum(differences) / len(differences) if differences else 0.0
    if stats["invalid_pngs"]:
        stats["warnings"].append("invalid png files")
    if files and stats["sampled"] == 0:
        stats["warnings"].append("no readable png samples")
    if len({tuple(size) for size in stats["dimensions"]}) > 1:
        stats["warnings"].append("frame dimensions are inconsistent")
    if stats["alpha_max"] <= 0.01 and stats["sampled"] > 0:
        stats["warnings"].append("frames are effectively transparent")
    if stats["green_dominance_max"] >= 0.92 and stats["visible_non_green_ratio_max"] <= 0.02:
        stats["warnings"].append("frames look mostly green-screen/background")
    if len(frames) > 1 and stats["avg_frame_difference"] <= 0.001:
        stats["warnings"].append("raw frames appear static")
    fail_warnings = {
        "invalid png files",
        "no readable png samples",
        "frames are effectively transparent",
        "frames look mostly green-screen/background",
    }
    if any(warning in fail_warnings for warning in stats["warnings"]):
        stats["quality_status"] = "fail"
    elif stats["warnings"]:
        stats["quality_status"] = "review"
    return stats


def source_diagnosis(source: Path) -> dict:
    if not source.exists():
        return {
            "status": "missing_source",
            "message": "Source path does not exist.",
            "action": "Check the downloaded RunPod zip/folder path and run the import command again.",
        }
    preview_files = [
        item
        for pattern in ("*.mp4", "*.webm", "*.mov", "*.avi", "*.gif")
        for item in source.rglob(pattern)
    ]
    has_upload_start = (source / "START_HERE.md").exists()
    has_upload_pack_parts = (source / "vertical_slice_assets.zip").exists() or (source / "runpod_custom_nodes.zip").exists()
    if has_upload_start and has_upload_pack_parts:
        return {
            "status": "upload_pack",
            "message": "This is the single-file RunPod upload pack, not a downloaded RunPod output folder.",
            "action": "Upload this pack to RunPod and run the workflows first, then import the downloaded ComfyUI output folder or zip.",
        }
    has_manifest = (source / "RUNPOD_JOB_MANIFEST.json").exists()
    has_source_images = (source / "source_images").exists()
    has_workflows = (source / "workflows").exists()
    generated_pngs = [
        png for png in source.rglob("*.png")
        if "/source_images/" not in f"/{str(png.relative_to(source)).replace('\\', '/').lower()}"
        and not png.name.lower().startswith("source_")
    ]
    has_generated_pngs = bool(generated_pngs)
    if (has_manifest or has_source_images or has_workflows) and not has_generated_pngs:
        return {
            "status": "handoff_bundle",
            "message": "This looks like the upload handoff bundle, not a downloaded RunPod output folder.",
            "action": "Upload/run this bundle on RunPod first, then import the downloaded ComfyUI output folder or zip.",
        }
    if has_manifest or has_source_images or has_workflows:
        return {
            "status": "mixed_handoff",
            "message": "This source contains handoff files. Source seed images are ignored; only generated output PNGs count.",
            "action": "If matches stay missing, import the RunPod download/output directory instead of the upload bundle.",
        }
    if not has_generated_pngs and preview_files:
        return {
            "status": "preview_only",
            "message": "Preview video files were found, but no generated raw PNG frames were found.",
            "action": "Download/export the ComfyUI raw PNG frame folder from RunPod. Do not import MP4 preview files for sprite production.",
            "preview_files": [display_path(path) for path in preview_files[:8]],
            "preview_file_count": len(preview_files),
        }
    if not has_generated_pngs:
        return {
            "status": "no_pngs",
            "message": "No PNG files were found under the source.",
            "action": "Download ComfyUI output/raw PNG frames from RunPod and pass that folder or zip as --source.",
            "preview_files": [display_path(path) for path in preview_files[:8]],
            "preview_file_count": len(preview_files),
        }
    return {
        "status": "scan_ready",
        "message": "PNG files were found; matching by variant keywords.",
        "action": "Review matched/min counts below.",
        "preview_files": [display_path(path) for path in preview_files[:8]],
        "preview_file_count": len(preview_files),
    }


def variant_next_action(asset_key: str, status: str, matched: int, min_frames: int) -> str:
    config = VARIANTS[asset_key]
    if status == "ready":
        return "Ready for finalize."
    if status == "quality_review":
        return "Review raw PNG quality before finalizing; rerun the workflow if frames are static, corrupt, or mostly background."
    if status == "quality_failed":
        return "Do not finalize this output. Regenerate/download valid raw PNG frames from RunPod."
    if status == "insufficient_frames":
        return f"Found {matched}/{min_frames}; rerun `{config.get('workflow', asset_key)}` or download the full raw PNG sequence from `{config.get('expected_output', 'raw frame output')}`."
    return f"Run/download `{config.get('workflow', asset_key)}` and include raw PNGs matching `{config.get('expected_output', 'raw frame output')}`."


def variant_blocking_reason(item: dict) -> str:
    status = str(item.get("status", "unknown"))
    if status == "missing":
        return "missing raw PNG frames"
    if status == "insufficient_frames":
        return f"insufficient raw PNG frames ({int(item.get('matched', 0))}/{int(item.get('min_frames', 1))})"
    if status == "quality_failed":
        warnings = ", ".join(item.get("quality_warnings", [])) or "failed raw PNG quality gate"
        return f"quality failed: {warnings}"
    if status == "quality_review":
        warnings = ", ".join(item.get("quality_warnings", [])) or "manual quality review required"
        return f"quality review: {warnings}"
    return ""


def copy_variant(asset_key: str, source: Path, apply: bool = False, limit: int = 0) -> dict:
    config = VARIANTS[asset_key]
    files = discover_pngs(source, config["keywords"])
    if limit > 0:
        files = files[:limit]
    target: Path = config["target"]
    min_frames = int(config.get("min_frames", 1))
    status = "ready"
    if len(files) == 0:
        status = "missing"
    elif len(files) < min_frames:
        status = "insufficient_frames"
    frame_quality = png_frame_quality(files)
    quality_status = str(frame_quality.get("quality_status", "pass"))
    if status == "ready" and quality_status == "fail":
        status = "quality_failed"
    elif status == "ready" and quality_status == "review":
        status = "quality_review"
    copied = []
    replaced_files = []
    if apply and status == "ready" and quality_status == "pass":
        target.mkdir(parents=True, exist_ok=True)
        for old_frame in sorted(target.glob("frame_*.png")):
            old_frame.unlink()
            replaced_files.append(display_path(old_frame))
        for index, png in enumerate(files):
            destination = target / f"frame_{index:04d}.png"
            shutil.copy2(png, destination)
            copied.append(display_path(destination))
    item = {
        "asset_key": asset_key,
        "source": str(source),
        "target": display_path(target),
        "keywords": list(config["keywords"]),
        "workflow": str(config.get("workflow", "")),
        "expected_output": str(config.get("expected_output", "")),
        "min_frames": min_frames,
        "required": bool(config.get("required", True)),
        "status": status,
        "next_action": variant_next_action(asset_key, status, len(files), min_frames),
        "matched": len(files),
        "quality_status": quality_status,
        "quality_warnings": list(frame_quality.get("warnings", [])),
        "frame_stats": frame_quality,
        "matched_files": [display_path(path) for path in files[:8]],
        "copied": len(copied),
        "copied_files": copied,
        "replaced_files": replaced_files,
        "ready_after_import": apply and status == "ready" and quality_status == "pass",
    }
    item["blocking_reason"] = variant_blocking_reason(item)
    return item


def import_outputs(source: Path, apply: bool = False, only: str = "", limit: int = 0) -> dict:
    if source.is_file() and source.suffix.lower() == ".zip":
        with tempfile.TemporaryDirectory(prefix="runpod_output_") as temp_dir:
            extract_dir = Path(temp_dir) / "extracted"
            with zipfile.ZipFile(source) as archive:
                archive.extractall(extract_dir)
            report = import_outputs(extract_dir, apply, only, limit)
            report["source"] = str(source)
            report["source_type"] = "zip"
            report["extracted_from"] = str(source)
            return report

    requested = {item.strip() for item in only.split(",") if item.strip()}
    items = []
    for asset_key in VARIANTS:
        if requested and asset_key not in requested:
            continue
        item = copy_variant(asset_key, source, apply, limit)
        if requested:
            item["required"] = True
        items.append(item)
    required_items = [item for item in items if item.get("required", True)]
    optional_items = [item for item in items if not item.get("required", True)]
    diagnosis = source_diagnosis(source)
    return {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "source": str(source),
        "source_type": "folder",
        "source_diagnosis": diagnosis,
        "applied": apply,
        "items": items,
        "imported_count": sum(1 for item in items if item["copied"] > 0),
        "missing_count": sum(1 for item in required_items if item["matched"] == 0),
        "optional_missing_count": sum(1 for item in optional_items if item["matched"] == 0),
        "insufficient_count": sum(1 for item in required_items if item["status"] == "insufficient_frames"),
        "quality_review_count": sum(1 for item in required_items if item["status"] == "quality_review"),
        "quality_failed_count": sum(1 for item in required_items if item["status"] == "quality_failed"),
        "optional_insufficient_count": sum(1 for item in optional_items if item["status"] == "insufficient_frames"),
        "optional_quality_review_count": sum(1 for item in optional_items if item["status"] == "quality_review"),
        "optional_quality_failed_count": sum(1 for item in optional_items if item["status"] == "quality_failed"),
        "ready_count": sum(1 for item in items if item["status"] == "ready"),
    }


def write_reports(report: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    lines = [
        "# RunPod Output Import",
        "",
        f"- Source: {report['source']}",
        f"- Source type: {report.get('source_type', 'folder')}",
        f"- Source diagnosis: {report.get('source_diagnosis', {}).get('status', 'unknown')}",
        f"- Diagnosis detail: {report.get('source_diagnosis', {}).get('message', '')}",
        f"- Preview video files: {report.get('source_diagnosis', {}).get('preview_file_count', 0)}",
        f"- Applied: {'YES' if report['applied'] else 'NO'}",
        f"- Ready variants: {report.get('ready_count', 0)}",
        f"- Imported variants: {report['imported_count']}",
        f"- Missing required variants: {report['missing_count']}",
        f"- Insufficient required variants: {report.get('insufficient_count', 0)}",
        f"- Quality review required variants: {report.get('quality_review_count', 0)}",
        f"- Quality failed required variants: {report.get('quality_failed_count', 0)}",
        f"- Missing optional variants: {report.get('optional_missing_count', 0)}",
        "",
        "## Required Blockers",
        "",
    ]
    blocking_items = [
        item for item in report["items"]
        if item.get("required", True) and item.get("blocking_reason")
    ]
    if blocking_items:
        for item in blocking_items:
            lines.append(f"- {item['asset_key']}: {item['blocking_reason']} -> {item.get('next_action', '')}")
    else:
        lines.append("- none")
    preview_files = report.get("source_diagnosis", {}).get("preview_files", [])
    if preview_files:
        lines.extend(["", "## Preview Files Ignored", ""])
        for path in preview_files:
            lines.append(f"- `{path}`")
        lines.append("- Preview videos are ignored for sprite production. Use raw PNG frames instead.")
    lines.extend([
        "",
        "| asset | scope | status | quality | matched/min | alpha | non-green | green | diff | copied | workflow | keywords | target |",
        "|---|---|---|---|---:|---:|---:|---:|---:|---:|---|---|---|",
    ])
    for item in report["items"]:
        keywords = ", ".join(item.get("keywords", []))
        scope = "required" if item.get("required", True) else "optional"
        workflow = item.get("workflow", "")
        frame_stats = item.get("frame_stats", {})
        alpha = f"{float(frame_stats.get('alpha_min', 0.0)):.2f}-{float(frame_stats.get('alpha_max', 0.0)):.2f}"
        non_green = f"{float(frame_stats.get('visible_non_green_ratio_min', 0.0)):.2f}-{float(frame_stats.get('visible_non_green_ratio_max', 0.0)):.2f}"
        green = f"{float(frame_stats.get('green_dominance_max', 0.0)):.2f}"
        diff = f"{float(frame_stats.get('avg_frame_difference', 0.0)):.4f}"
        lines.append(f"| {item['asset_key']} | {scope} | {item.get('status', 'unknown')} | {item.get('quality_status', 'unknown')} | {item['matched']}/{item.get('min_frames', 1)} | {alpha} | {non_green} | {green} | {diff} | {item['copied']} | `{workflow}` | {keywords} | `{item['target']}` |")
    if report.get("applied"):
        protected_items = [
            item for item in report["items"]
            if item.get("matched", 0) > 0 and item.get("copied", 0) == 0 and item.get("status") != "missing"
        ]
        if protected_items:
            lines.extend(["", "## Protected Existing Targets", ""])
            lines.append(
                "The importer did not replace local raw-frame folders for these items because the downloaded frames were not ready and quality-passed."
            )
            for item in protected_items:
                lines.append(
                    f"- {item['asset_key']}: {item.get('status', 'unknown')} / {item.get('quality_status', 'unknown')} -> {item.get('next_action', '')}"
                )
        replaced_items = [item for item in report["items"] if item.get("replaced_files")]
        if replaced_items:
            lines.extend(["", "## Replaced Local Raw Frames", ""])
            for item in replaced_items:
                lines.append(f"- {item['asset_key']}: removed {len(item.get('replaced_files', []))} old `frame_*.png` file(s) before copying.")
    lines.extend(["", "## Matched Files", ""])
    for item in report["items"]:
        lines.append(f"### {item['asset_key']}")
        if item.get("matched_files"):
            for path in item["matched_files"]:
                lines.append(f"- `{path}`")
        else:
            lines.append("- none")
        if item.get("frame_stats", {}).get("warnings"):
            lines.append("- warnings: " + ", ".join(item["frame_stats"]["warnings"]))
        lines.append(f"- next: {item.get('next_action', '')}")
    lines.extend(["", "## Next Action", ""])
    if report["missing_count"] or report.get("insufficient_count", 0) or report.get("quality_review_count", 0) or report.get("quality_failed_count", 0):
        diagnosis_action = report.get("source_diagnosis", {}).get("action", "")
        if diagnosis_action:
            lines.append(f"- {diagnosis_action}")
        lines.append("- Run, download, or visually review the missing/insufficient/quality-blocked required RunPod outputs, then import again.")
    elif report.get("optional_missing_count", 0) or report.get("optional_insufficient_count", 0):
        lines.append("- Required outputs are ready. Optional outputs can be ignored unless you intentionally want to replace them.")
    else:
        lines.append("- Run `python tools\\finalize_runpod_assets.py --apply --strict`.")
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Import downloaded RunPod output PNGs into expected local raw folders.")
    parser.add_argument("--source", required=True, help="Downloaded RunPod/ComfyUI output folder to scan.")
    parser.add_argument("--apply", action="store_true", help="Actually copy files. Without this, dry-run only.")
    parser.add_argument("--only", default="", help="Comma-separated asset keys to import.")
    parser.add_argument("--limit", type=int, default=0, help="Maximum PNGs per variant to copy. 0 means all.")
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT))
    parser.add_argument("--strict", action="store_true", help="Fail when any requested variant has no PNG matches.")
    args = parser.parse_args()

    report = import_outputs(Path(args.source), args.apply, args.only, args.limit)
    json_path, md_path = write_reports(report, Path(args.output))
    print(f"runpod_output_import_json={json_path}")
    print(f"runpod_output_import_md={md_path}")
    if args.strict and (
        report["missing_count"]
        or report.get("insufficient_count", 0)
        or report.get("quality_review_count", 0)
        or report.get("quality_failed_count", 0)
    ):
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
