#!/usr/bin/env python
"""Validate the RunPod handoff bundle before uploading it."""

from __future__ import annotations

import argparse
import json
import zipfile
from pathlib import Path

from PIL import Image, ImageDraw


ROOT = Path(__file__).resolve().parents[1]
DEFAULT_BUNDLE = ROOT / "runpod_jobs" / "vertical_slice_assets"
DEFAULT_REPORT = ROOT / "reports" / "runpod_bundle_validation.json"


def display_path(path: Path) -> str:
    try:
        return str(path.relative_to(ROOT))
    except ValueError:
        return str(path)


def load_json(path: Path) -> dict:
    if not path.exists():
        return {}
    return json.loads(path.read_text(encoding="utf-8"))


def image_status(path: Path) -> dict:
    if not path.exists():
        return {"exists": False, "size": [], "non_green_pixels": 0, "passed": False}
    with Image.open(path) as loaded:
        image = loaded.convert("RGBA")
        raw = image.tobytes()
        non_green = 0
        for index in range(0, len(raw), 4):
            r, g, b, a = raw[index], raw[index + 1], raw[index + 2], raw[index + 3]
            if a > 0 and not (g > 220 and r < 40 and b < 40):
                non_green += 1
        return {
            "exists": True,
            "size": [image.width, image.height],
            "non_green_pixels": non_green,
            "passed": image.size == (512, 512) and non_green > 0,
        }


def zip_entries(zip_path: Path) -> set[str]:
    if not zip_path.exists():
        return set()
    with zipfile.ZipFile(zip_path) as archive:
        return set(archive.namelist())


def zip_json(zip_path: Path, name: str) -> dict:
    if not zip_path.exists():
        return {}
    with zipfile.ZipFile(zip_path) as archive:
        if name not in archive.namelist():
            return {}
        try:
            parsed = json.loads(archive.read(name).decode("utf-8"))
        except (json.JSONDecodeError, UnicodeDecodeError):
            return {}
    return parsed if isinstance(parsed, dict) else {}


def read_text(path: Path) -> str:
    if not path.exists():
        return ""
    return path.read_text(encoding="utf-8", errors="ignore")


def resolve_display_path(path_text: str) -> Path:
    path = Path(path_text)
    if path.is_absolute():
        return path
    return ROOT / path


def build_source_contact_sheet(report: dict, output: Path) -> str:
    jobs = report.get("jobs", [])
    if not jobs:
        return ""
    cell_w = 180
    cell_h = 220
    thumb = 160
    sheet = Image.new("RGBA", (cell_w * len(jobs), cell_h), (245, 242, 234, 255))
    draw = ImageDraw.Draw(sheet)
    for index, job in enumerate(jobs):
        x = index * cell_w
        source_path = resolve_display_path(str(job.get("source_image", "")))
        if source_path.exists():
            with Image.open(source_path) as loaded:
                image = loaded.convert("RGBA")
                image.thumbnail((thumb, thumb), Image.Resampling.NEAREST)
                px = x + (cell_w - image.width) // 2
                py = 12 + (thumb - image.height) // 2
                sheet.alpha_composite(image, (px, py))
        else:
            draw.rectangle((x + 10, 12, x + cell_w - 10, 12 + thumb), outline=(190, 80, 80, 255), width=2)
            draw.text((x + 18, 70), "missing", fill=(120, 40, 40, 255))
        label = str(job.get("asset_key", "asset"))[:24]
        draw.text((x + 10, 180), label, fill=(32, 38, 44, 255))
        status = "PASS" if job.get("source_image_valid") else "REVIEW"
        draw.text((x + 10, 198), status, fill=(32, 90, 56, 255) if status == "PASS" else (150, 80, 20, 255))
    sheet_path = output.with_name("runpod_source_contact_sheet.png")
    sheet.convert("RGB").save(sheet_path)
    return str(sheet_path)


def zip_text(zip_path: Path, name: str) -> str:
    if not zip_path.exists():
        return ""
    with zipfile.ZipFile(zip_path) as archive:
        if name not in archive.namelist():
            return ""
        return archive.read(name).decode("utf-8", errors="ignore")


def normalized_contains(haystack: str, needle: str) -> bool:
    if not needle:
        return False
    normalized_haystack = haystack.replace("\\", "/").lower()
    normalized_needle = needle.replace("\\", "/").lower()
    return normalized_needle in normalized_haystack


def validate_bundle(bundle_dir: Path = DEFAULT_BUNDLE, zip_path: Path | None = None) -> dict:
    manifest_path = bundle_dir / "RUNPOD_JOB_MANIFEST.json"
    readme_path = bundle_dir / "README.md"
    zip_path = zip_path or bundle_dir.with_suffix(".zip")
    manifest = load_json(manifest_path)
    jobs = manifest.get("jobs", []) if isinstance(manifest.get("jobs", []), list) else []
    entries = zip_entries(zip_path)
    zipped_manifest = zip_json(zip_path, "RUNPOD_JOB_MANIFEST.json")
    zipped_jobs = zipped_manifest.get("jobs", []) if isinstance(zipped_manifest.get("jobs", []), list) else []
    zipped_jobs_by_asset = {str(item.get("asset_key", "")): item for item in zipped_jobs}

    job_results = []
    for job in jobs:
        asset_key = str(job.get("asset_key", ""))
        workflow_name = Path(str(job.get("workflow", ""))).name
        source_name = str(job.get("source_image", ""))
        workflow_path = bundle_dir / "workflows" / workflow_name
        source_path = bundle_dir / "source_images" / source_name
        expected_raw_dir = str(job.get("expected_local_raw_dir", ""))
        expected_raw_prefix = f"{expected_raw_dir.rstrip('/').rstrip(chr(92))}/frame" if expected_raw_dir else ""
        workflow_text = read_text(workflow_path)
        source_check = image_status(source_path)
        workflow_zip_name = f"workflows/{workflow_name}"
        source_zip_name = f"source_images/{source_name}"
        zipped_workflow_text = zip_text(zip_path, workflow_zip_name)
        result = {
            "asset_key": job.get("asset_key", ""),
            "required_for_vertical_slice": job.get("required_for_vertical_slice"),
            "required_valid": isinstance(job.get("required_for_vertical_slice"), bool),
            "min_final_sprite_frames": int(job.get("min_final_sprite_frames", 0) or 0),
            "min_final_frames_valid": int(job.get("min_final_sprite_frames", 0) or 0) > 0,
            "workflow": display_path(workflow_path),
            "workflow_exists": workflow_path.exists(),
            "workflow_in_zip": workflow_zip_name in entries,
            "source_image": display_path(source_path),
            "source_image_exists": source_check["exists"],
            "source_image_size": source_check["size"],
            "source_image_non_green_pixels": source_check["non_green_pixels"],
            "source_image_valid": source_check["passed"],
            "source_image_in_zip": source_zip_name in entries,
            "expected_raw_prefix": expected_raw_prefix,
            "workflow_mentions_source_image": normalized_contains(workflow_text, source_name),
            "workflow_mentions_raw_prefix": normalized_contains(workflow_text, expected_raw_prefix),
            "zipped_workflow_mentions_source_image": normalized_contains(zipped_workflow_text, source_name),
            "zipped_workflow_mentions_raw_prefix": normalized_contains(zipped_workflow_text, expected_raw_prefix),
            "manifest_fields_in_zip": (
                asset_key in zipped_jobs_by_asset
                and zipped_jobs_by_asset[asset_key].get("required_for_vertical_slice") == job.get("required_for_vertical_slice")
                and zipped_jobs_by_asset[asset_key].get("min_final_sprite_frames") == job.get("min_final_sprite_frames")
                and zipped_jobs_by_asset[asset_key].get("expected_local_raw_dir") == job.get("expected_local_raw_dir")
            ),
        }
        result["passed"] = all(
            [
                result["required_valid"],
                result["min_final_frames_valid"],
                result["workflow_exists"],
                result["workflow_in_zip"],
                result["source_image_exists"],
                result["source_image_valid"],
                result["source_image_in_zip"],
                result["workflow_mentions_source_image"],
                result["workflow_mentions_raw_prefix"],
                result["zipped_workflow_mentions_source_image"],
                result["zipped_workflow_mentions_raw_prefix"],
                result["manifest_fields_in_zip"],
            ]
        )
        job_results.append(result)

    checks = {
        "bundle_dir_exists": bundle_dir.exists(),
        "manifest_exists": manifest_path.exists(),
        "readme_exists": readme_path.exists(),
        "zip_exists": zip_path.exists(),
        "manifest_in_zip": "RUNPOD_JOB_MANIFEST.json" in entries,
        "readme_in_zip": "README.md" in entries,
        "has_jobs": bool(jobs),
    }
    passed = all(checks.values()) and bool(job_results) and all(item["passed"] for item in job_results)
    return {
        "bundle_dir": display_path(bundle_dir),
        "zip": display_path(zip_path),
        "passed": passed,
        "checks": checks,
        "jobs": job_results,
    }


def write_reports(report: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    report["source_contact_sheet"] = build_source_contact_sheet(report, output)
    output.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    lines = [
        "# RunPod Bundle Validation",
        "",
        f"- Bundle: `{report['bundle_dir']}`",
        f"- Zip: `{report['zip']}`",
        f"- Overall: {'PASS' if report['passed'] else 'FAIL'}",
        f"- Source contact sheet: `{report.get('source_contact_sheet', '')}`",
        "",
        "## Checks",
        "",
    ]
    for name, passed in report["checks"].items():
        lines.append(f"- {'PASS' if passed else 'FAIL'} {name}")
    lines.extend(["", "## Jobs", "", "| asset | required | min frames | workflow | source image | raw prefix | size | source pixels | zip | workflow refs | manifest fields | result |", "|---|---|---:|---|---|---|---|---:|---|---|---|---|"])
    for job in report["jobs"]:
        zip_ok = job["workflow_in_zip"] and job["source_image_in_zip"]
        workflow_refs_ok = (
            job.get("workflow_mentions_source_image")
            and job.get("workflow_mentions_raw_prefix")
            and job.get("zipped_workflow_mentions_source_image")
            and job.get("zipped_workflow_mentions_raw_prefix")
        )
        lines.append(
            f"| {job['asset_key']} | {job.get('required_for_vertical_slice')} | "
            f"{job.get('min_final_sprite_frames', 0)} | "
            f"{'YES' if job['workflow_exists'] else 'NO'} | "
            f"{'YES' if job['source_image_exists'] else 'NO'} | `{job.get('expected_raw_prefix', '')}` | {job['source_image_size']} | "
            f"{job['source_image_non_green_pixels']} | {'YES' if zip_ok else 'NO'} | "
            f"{'YES' if workflow_refs_ok else 'NO'} | "
            f"{'YES' if job.get('manifest_fields_in_zip') else 'NO'} | "
            f"{'PASS' if job['passed'] else 'FAIL'} |"
        )
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Validate RunPod workflow/source-image handoff bundle.")
    parser.add_argument("--bundle", default=str(DEFAULT_BUNDLE))
    parser.add_argument("--zip", default="")
    parser.add_argument("--output", default=str(DEFAULT_REPORT))
    args = parser.parse_args()

    zip_path = Path(args.zip) if args.zip else None
    report = validate_bundle(Path(args.bundle), zip_path)
    json_path, md_path = write_reports(report, Path(args.output))
    print(f"runpod_bundle_validation_json={json_path}")
    print(f"runpod_bundle_validation_md={md_path}")
    return 0 if report["passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
