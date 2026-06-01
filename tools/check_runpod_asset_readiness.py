#!/usr/bin/env python
"""Report which RunPod/LTX raw frame outputs are ready for Godot asset replacement."""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from tools.process_vertical_slice_assets import ASSET_JOBS, build_command, existing_input

WORKFLOW_DIR = ROOT / "comfyui_workflows" / "ltx"
RUNPOD_WORKFLOW_DIR = ROOT / "runpod_jobs" / "vertical_slice_assets" / "workflows"
DEFAULT_REPORT = ROOT / "reports" / "runpod_asset_readiness.json"

WORKFLOW_PATH_BY_JOB = {
    "fish_golden_carp_swim": WORKFLOW_DIR / "ltx_fish_swim_i2v_v02_sprite.json",
    "bobber_basic_bite": RUNPOD_WORKFLOW_DIR / "ltx_bobber_bite_i2v_v03_runpod_safe.json",
    "aquarium_plant_idle": RUNPOD_WORKFLOW_DIR / "ltx_aquarium_prop_i2v_v03_runpod_safe.json",
    "char_player_cast": RUNPOD_WORKFLOW_DIR / "ltx_character_cast_i2v_v03_runpod_safe.json",
}

MANIFEST_VARIANT_BY_JOB = {
    "fish_golden_carp_swim": "ltx_fish_swim_i2v_v01.json",
    "bobber_basic_bite": "ltx_bobber_bite_i2v_v01.json",
    "aquarium_plant_idle": "ltx_aquarium_prop_i2v_v01.json",
    "char_player_cast": "ltx_character_cast_i2v_v01.json",
}


def load_manifest_variants() -> dict:
    manifest_path = WORKFLOW_DIR / "MANIFEST.json"
    if not manifest_path.exists():
        return {}
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    variants = manifest.get("variants", {})
    return variants if isinstance(variants, dict) else {}


def png_count(path: Path | None) -> int:
    if path is None or not path.exists():
        return 0
    return len(list(path.glob("*.png")))


def build_report() -> dict:
    jobs = []
    variants = load_manifest_variants()
    for job in ASSET_JOBS:
        input_path = existing_input(job)
        workflow_path = WORKFLOW_PATH_BY_JOB.get(str(job["name"]))
        manifest_variant = variants.get(MANIFEST_VARIANT_BY_JOB.get(str(job["name"]), ""), {})
        ready = input_path is not None
        command = build_command(job, input_path) if input_path is not None else []
        source_image = str(manifest_variant.get("input", ""))
        jobs.append(
            {
                "name": job["name"],
                "ready": ready,
                "input": str(input_path.relative_to(ROOT)) if input_path is not None else str(job["input"]),
                "raw_png_count": png_count(input_path),
                "source_image": source_image,
                "intended_frames": int(manifest_variant.get("frames", 0) or 0),
                "intended_fps": int(manifest_variant.get("fps", 0) or 0),
                "workflow": str(workflow_path.relative_to(ROOT)) if workflow_path is not None else "",
                "workflow_exists": bool(workflow_path and workflow_path.exists()),
                "output": str(job["output"]),
                "preset": str(job["preset"]),
                "process_command": command,
                "next_action": "Run process_vertical_slice_assets.py --apply --only %s" % job["name"]
                if ready
                else "Run the listed v03 RunPod-safe workflow on RunPod and copy raw PNG frames into %s" % job["input"],
            }
        )
    missing = [item["name"] for item in jobs if not item["ready"]]
    ready = [item["name"] for item in jobs if item["ready"]]
    return {
        "ready_count": len(ready),
        "missing_count": len(missing),
        "ready_assets": ready,
        "missing_assets": missing,
        "jobs": jobs,
    }


def write_reports(report: dict, output: Path) -> tuple[Path, Path]:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    md_path = output.with_suffix(".md")
    lines = [
        "# RunPod Asset Readiness",
        "",
        f"- Ready: {report['ready_count']}",
        f"- Missing: {report['missing_count']}",
        "",
        "| asset | ready | raw PNGs | source image | frames/fps | workflow | next action |",
        "|---|---|---:|---|---|---|---|",
    ]
    for item in report["jobs"]:
        workflow = item["workflow"] if item["workflow_exists"] else "%s (missing)" % item["workflow"]
        lines.append(
            f"| {item['name']} | {'YES' if item['ready'] else 'NO'} | {item['raw_png_count']} | "
            f"{item.get('source_image', '') or '-'} | {item.get('intended_frames', 0)} / {item.get('intended_fps', 0)} | "
            f"{workflow} | {item['next_action']} |"
        )
    lines.extend(
        [
            "",
            "## RunPod Input Reminder",
            "",
            "- Put each source image in the RunPod ComfyUI input folder with the exact `source image` filename shown above.",
            "- For missing required assets, use the listed `*_v03_runpod_safe.json` workflow from `runpod_jobs/vertical_slice_assets/workflows`; MP4 is preview only, and raw PNG frames are the game source.",
            "- Copy downloaded PNG frames into the listed local raw folder, then run the ready command or `python tools\\runpod_to_godot_assets.py --source <download> --apply --strict`.",
        ]
    )
    lines.extend(["", "## Ready Commands", ""])
    for item in report["jobs"]:
        if item["ready"] and item["process_command"]:
            lines.append("```powershell")
            lines.append(" ".join(f'"{part}"' if " " in str(part) else str(part) for part in item["process_command"]))
            lines.append("```")
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return output, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="Check RunPod raw frame readiness for vertical-slice assets.")
    parser.add_argument("--output", default=str(DEFAULT_REPORT))
    parser.add_argument("--fail-on-missing", action="store_true")
    args = parser.parse_args()

    report = build_report()
    json_path, md_path = write_reports(report, Path(args.output))
    print(f"runpod_readiness_json={json_path}")
    print(f"runpod_readiness_md={md_path}")
    if args.fail_on_missing and report["missing_count"]:
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
