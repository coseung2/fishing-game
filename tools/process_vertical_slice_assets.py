#!/usr/bin/env python
"""Batch-process RunPod/LTX raw frames into the Godot vertical-slice assets."""

from __future__ import annotations

import argparse
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]

ASSET_JOBS = [
    {
        "name": "fish_golden_carp_swim",
        "input": "outputs/ltx/raw/fish_swim",
        "fallback_input": "outputs/runpod_ltx_fish_v02/raw_frame",
        "preset": "fish_large",
        "indices": "0,10,20,30",
        "output": "godot_fishing_aquarium/assets/sprites/fish/fish_golden_carp_swim_ltx_96x48_4f_v03.png",
    },
    {
        "name": "bobber_basic_bite",
        "input": "outputs/ltx/raw/bobber_bite",
        "preset": "bobber_bite",
        "frame_count": "4",
        "output": "godot_fishing_aquarium/assets/sprites/bobber/bobber_basic_bite_32x32_4f_v01.png",
    },
    {
        "name": "aquarium_plant_idle",
        "input": "outputs/ltx/raw/aquarium_prop",
        "preset": "aquarium_prop_animated",
        "frame_count": "4",
        "output": "godot_fishing_aquarium/assets/sprites/aquarium/aquarium_plant_idle_48x48_4f_v01.png",
    },
    {
        "name": "char_player_cast",
        "input": "outputs/ltx/raw/character_cast",
        "preset": "character_cast",
        "frame_count": "8",
        "output": "godot_fishing_aquarium/assets/sprites/character/char_player_cast_64x64_8f_v01.png",
    },
]


def existing_input(job: dict) -> Path | None:
    candidates = [ROOT / str(job["input"])]
    if job.get("fallback_input"):
        candidates.append(ROOT / str(job["fallback_input"]))
    for candidate in candidates:
        if candidate.exists() and any(candidate.glob("*.png")):
            return candidate
    return None


def build_command(job: dict, input_path: Path) -> list[str]:
    command = [
        sys.executable,
        str(ROOT / "tools" / "process_ltx_frames.py"),
        "--input",
        str(input_path),
        "--preset",
        str(job["preset"]),
        "--output",
        str(ROOT / str(job["output"])),
        "--nearest",
        "--no-antialias",
    ]
    if job.get("indices"):
        command.extend(["--indices", str(job["indices"])])
    if job.get("frame_count"):
        command.extend(["--frame-count", str(job["frame_count"])])
    return command


def main() -> int:
    parser = argparse.ArgumentParser(description="Process known vertical-slice RunPod raw frame folders.")
    parser.add_argument("--apply", action="store_true", help="Actually run processing. Without this, commands are printed only.")
    parser.add_argument("--only", default="", help="Comma-separated asset job names to include.")
    args = parser.parse_args()

    only = {item.strip() for item in args.only.split(",") if item.strip()}
    missing = []
    for job in ASSET_JOBS:
        if only and job["name"] not in only:
            continue
        input_path = existing_input(job)
        if input_path is None:
            missing.append(job["name"])
            print(f"missing_input={job['name']} expected={job['input']}")
            continue
        command = build_command(job, input_path)
        print(" ".join(f'"{part}"' if " " in part else part for part in command))
        if args.apply:
            subprocess.run(command, cwd=ROOT, check=True)

    if missing and args.apply:
        print("warning=some assets were not processed because raw frames are missing")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
