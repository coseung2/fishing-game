#!/usr/bin/env python
"""Export missing LTX workflow jobs into a small RunPod handoff bundle."""

from __future__ import annotations

import argparse
import json
import shutil
import sys
from datetime import datetime
from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from tools.check_runpod_asset_readiness import build_report

DEFAULT_OUTPUT = ROOT / "runpod_jobs" / "vertical_slice_assets"
GODOT_ROOT = ROOT / "godot_fishing_aquarium"
ASSET_MANIFEST = GODOT_ROOT / "assets" / "sprites" / "ASSET_MANIFEST.json"

SOURCE_ASSET_BY_IMAGE = {
    "source_fish.png": "fish_golden_carp_swim",
    "source_bobber.png": "bobber_basic_bite",
    "source_aquarium_prop.png": "aquarium_plant_idle",
    "source_character.png": "char_player_cast",
}
REQUIRED_ASSETS = {"bobber_basic_bite", "aquarium_plant_idle", "char_player_cast"}
MIN_FINAL_FRAMES = {
    "bobber_basic_bite": 4,
    "aquarium_plant_idle": 4,
    "char_player_cast": 8,
    "fish_golden_carp_swim": 4,
}


def display_path(path: Path) -> str:
    try:
        return str(path.relative_to(ROOT))
    except ValueError:
        return str(path)


def resolve_res_path(path: str) -> Path:
    if path.startswith("res://"):
        return GODOT_ROOT / path.removeprefix("res://")
    return ROOT / path


def load_json(path: Path) -> dict:
    if not path.exists():
        return {}
    return json.loads(path.read_text(encoding="utf-8"))


def extract_source_from_asset(source_name: str, output_dir: Path, canvas_size: int = 512) -> dict:
    asset_key = SOURCE_ASSET_BY_IMAGE.get(source_name, "")
    if not asset_key:
        return {"source_image": source_name, "status": "missing_mapping", "path": "", "asset_key": ""}

    manifest = load_json(ASSET_MANIFEST)
    metadata_ref = manifest.get(asset_key, "")
    metadata_path = resolve_res_path(str(metadata_ref)) if metadata_ref else Path()
    metadata = load_json(metadata_path)
    png_ref = str(metadata.get("path", ""))
    png_path = resolve_res_path(png_ref) if png_ref else Path()
    if not metadata_path.exists() or not png_path.exists():
        return {
            "source_image": source_name,
            "status": "missing_asset",
            "path": "",
            "asset_key": asset_key,
            "metadata": display_path(metadata_path) if metadata_ref else "",
            "png": display_path(png_path) if png_ref else "",
        }

    cell_width = int(metadata.get("cell_width", 0) or 0)
    cell_height = int(metadata.get("cell_height", 0) or 0)
    if cell_width <= 0 or cell_height <= 0:
        return {"source_image": source_name, "status": "invalid_metadata", "path": "", "asset_key": asset_key}

    output_dir.mkdir(parents=True, exist_ok=True)
    destination = output_dir / source_name
    with Image.open(png_path) as loaded:
        sheet = loaded.convert("RGBA")
        frame = sheet.crop((0, 0, min(cell_width, sheet.width), min(cell_height, sheet.height)))
        frame = frame.crop(frame.getbbox() or (0, 0, frame.width, frame.height))
        max_subject = int(canvas_size * 0.72)
        scale = max(1, min(max_subject // max(1, frame.width), max_subject // max(1, frame.height)))
        scaled = frame.resize((frame.width * scale, frame.height * scale), Image.Resampling.NEAREST)
        canvas = Image.new("RGBA", (canvas_size, canvas_size), (0, 255, 0, 255))
        pos = ((canvas_size - scaled.width) // 2, (canvas_size - scaled.height) // 2)
        canvas.alpha_composite(scaled, pos)
        canvas.save(destination)

    return {
        "source_image": source_name,
        "status": "generated_from_godot_asset",
        "path": display_path(destination),
        "asset_key": asset_key,
        "metadata": display_path(metadata_path),
        "png": display_path(png_path),
    }


def selected_jobs(readiness: dict, include_ready: bool = False) -> list[dict]:
    jobs = []
    for item in readiness.get("jobs", []):
        if include_ready or not item.get("ready", False):
            jobs.append(item)
    if not jobs and not include_ready:
        jobs = [item for item in readiness.get("jobs", []) if item.get("name") in REQUIRED_ASSETS]
    return jobs


def bundle_manifest(readiness: dict, include_ready: bool = False) -> dict:
    jobs = selected_jobs(readiness, include_ready)
    return {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "purpose": "Run these ComfyUI LTX v03 RunPod-safe sprite workflows on RunPod, then copy raw PNG frames back into the listed local folders.",
        "include_ready": include_ready,
        "jobs": [
            {
                "asset_key": item["name"],
                "required_for_vertical_slice": item["name"] in REQUIRED_ASSETS,
                "workflow": item["workflow"],
                "workflow_exists": item["workflow_exists"],
                "source_image": item.get("source_image", ""),
                "source_image_bundle_path": "",
                "source_image_status": "not_prepared",
                "intended_frames": item.get("intended_frames", 0),
                "intended_fps": item.get("intended_fps", 0),
                "min_final_sprite_frames": MIN_FINAL_FRAMES.get(item["name"], 1),
                "expected_local_raw_dir": item["input"],
                "godot_output": item["output"],
                "preset": item["preset"],
                "status_before_export": "ready" if item["ready"] else "missing_raw_frames",
                "next_action_after_runpod": item["next_action"],
            }
            for item in jobs
        ],
    }


def write_readme(manifest: dict, output_dir: Path) -> Path:
    lines = [
        "# RunPod Vertical Slice Asset Jobs",
        "",
        "이 폴더는 Godot 낚시게임 1차 vertical slice에서 아직 RunPod raw frame이 필요한 LTX workflow 묶음입니다.",
        "",
        "## 순서",
        "",
        "1. `workflows/` 안의 JSON을 RunPod ComfyUI에 업로드한다.",
        "2. `source_images/` 안의 PNG를 RunPod ComfyUI input 폴더에 넣는다. 파일명은 아래 `source image`와 같아야 한다.",
        "3. MP4 preview가 아니라 raw PNG frames를 확인한다.",
        "4. 결과 PNG를 로컬 `expected_local_raw_dir` 위치로 복사한다.",
        "5. 로컬에서 `python tools\\runpod_to_godot_assets.py --source <download> --apply --strict`를 실행한다.",
        "6. `python tools\\run_verification.py --strict-assets --assert-targets`는 에셋 교체 뒤 실제 입력 로그까지 준비됐을 때 최종 확인에 사용한다.",
        "",
        "## Jobs",
        "",
        "| asset | required | workflow | source image | source status | LTX frames/fps | final min frames | copy raw frames to | Godot output |",
        "|---|---|---|---|---|---|---:|---|---|",
    ]
    for item in manifest["jobs"]:
        lines.append(
            f"| {item['asset_key']} | {'YES' if item.get('required_for_vertical_slice', True) else 'NO'} | "
            f"{Path(item['workflow']).name} | `{item.get('source_image', '') or '-'}` | "
            f"{item.get('source_image_status', 'not_prepared')} | "
            f"{item.get('intended_frames', 0)} / {item.get('intended_fps', 0)} | "
            f"{item.get('min_final_sprite_frames', 1)} | "
            f"`{item['expected_local_raw_dir']}` | `{item['godot_output']}` |"
        )
    lines.extend(
        [
            "",
            "## Source Images",
            "",
            "`source_images/`의 PNG는 현재 Godot sprite sheet 첫 프레임에서 자동 추출한 RunPod 입력 시드입니다. 품질이 마음에 들지 않으면 같은 파일명으로 더 좋은 원본 이미지를 덮어써도 됩니다.",
        ]
    )
    readme_path = output_dir / "README.md"
    readme_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return readme_path


def make_zip(output_dir: Path) -> Path:
    archive_base = output_dir.with_suffix("")
    archive_path = Path(shutil.make_archive(str(archive_base), "zip", root_dir=output_dir))
    return archive_path


def export_bundle(output_dir: Path, include_ready: bool = False, create_zip: bool = False) -> dict:
    readiness = build_report()
    manifest = bundle_manifest(readiness, include_ready)
    workflows_dir = output_dir / "workflows"
    source_images_dir = output_dir / "source_images"
    workflows_dir.mkdir(parents=True, exist_ok=True)
    source_images_dir.mkdir(parents=True, exist_ok=True)
    referenced_workflows = {
        (ROOT / str(item.get("workflow", ""))).resolve()
        for item in manifest["jobs"]
        if str(item.get("workflow", ""))
    }
    for stale_workflow in workflows_dir.glob("*.json"):
        if stale_workflow.resolve() not in referenced_workflows:
            stale_workflow.unlink()

    copied = []
    missing = []
    source_results = []
    for item in manifest["jobs"]:
        workflow_path = ROOT / item["workflow"]
        if workflow_path.exists():
            destination = workflows_dir / workflow_path.name
            if workflow_path.resolve() != destination.resolve():
                shutil.copy2(workflow_path, destination)
            copied.append(display_path(destination))
        else:
            missing.append(item["workflow"])
        source_name = str(item.get("source_image", ""))
        if source_name:
            result = extract_source_from_asset(source_name, source_images_dir)
            item["source_image_bundle_path"] = result.get("path", "")
            item["source_image_status"] = result.get("status", "not_prepared")
            source_results.append(result)
    manifest["copied_workflows"] = copied
    manifest["missing_workflows"] = missing
    manifest["source_images"] = source_results

    output_dir.mkdir(parents=True, exist_ok=True)
    manifest_path = output_dir / "RUNPOD_JOB_MANIFEST.json"
    manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
    readme_path = write_readme(manifest, output_dir)
    zip_path = make_zip(output_dir) if create_zip else None
    return {
        "output_dir": str(output_dir),
        "manifest": str(manifest_path),
        "readme": str(readme_path),
        "zip": str(zip_path) if zip_path is not None else "",
        "copied_count": len(copied),
        "missing_count": len(missing),
        "job_count": len(manifest["jobs"]),
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="Export missing RunPod LTX workflow jobs for vertical-slice assets.")
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT))
    parser.add_argument("--include-ready", action="store_true", help="Also include assets whose raw frames already exist.")
    parser.add_argument("--zip", action="store_true", help="Also create a .zip archive of the exported RunPod bundle.")
    args = parser.parse_args()

    result = export_bundle(Path(args.output), args.include_ready, args.zip)
    print(f"runpod_bundle_dir={result['output_dir']}")
    print(f"runpod_bundle_manifest={result['manifest']}")
    print(f"runpod_bundle_readme={result['readme']}")
    if result.get("zip"):
        print(f"runpod_bundle_zip={result['zip']}")
    if result["missing_count"]:
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
