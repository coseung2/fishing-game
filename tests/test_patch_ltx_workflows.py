from __future__ import annotations

import json
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


def mini_workflow() -> dict:
    return {
        "last_node_id": 4,
        "last_link_id": 2,
        "nodes": [
            {
                "id": 1,
                "type": "DenoMultiImageLoader",
                "inputs": [{"name": "image_paths", "type": "STRING", "widget": {"name": "image_paths"}, "link": None}],
                "outputs": [{"name": "IMAGE", "type": "IMAGE", "links": []}],
                "widgets_values": [""],
            },
            {
                "id": 2,
                "type": "EmptyLTXVLatentVideo",
                "inputs": [
                    {"name": "width", "type": "INT", "widget": {"name": "width"}, "link": None},
                    {"name": "height", "type": "INT", "widget": {"name": "height"}, "link": None},
                    {"name": "length", "type": "INT", "widget": {"name": "length"}, "link": 1},
                    {"name": "batch_size", "type": "INT", "widget": {"name": "batch_size"}, "link": None},
                ],
                "outputs": [{"name": "LATENT", "type": "LATENT", "links": []}],
                "widgets_values": [512, 512, 97, 1],
            },
            {
                "id": 3,
                "type": "DenoLTXSequencer",
                "inputs": [{"name": "frame_rate", "type": "INT", "widget": {"name": "frame_rate"}, "link": None}],
                "outputs": [{"name": "IMAGE", "type": "IMAGE", "links": [2]}],
                "widgets_values": [10],
            },
            {
                "id": 4,
                "type": "VHS_VideoCombine",
                "inputs": [
                    {"name": "images", "type": "IMAGE", "link": 2},
                    {"name": "audio", "type": "AUDIO", "link": None},
                    {"name": "frame_rate", "type": "FLOAT", "widget": {"name": "frame_rate"}, "link": None},
                    {"name": "filename_prefix", "type": "STRING", "widget": {"name": "filename_prefix"}, "link": None},
                ],
                "outputs": [],
                "widgets_values": {"frame_rate": 24, "filename_prefix": "preview"},
            },
        ],
        "links": [
            [1, 99, 0, 2, 2, "INT"],
            [2, 3, 0, 4, 0, "IMAGE"],
        ],
    }


def write_manifest(tmp_path: Path) -> Path:
    manifest = {
        "variants": {
            "ltx_fish_swim_i2v_v01.json": {
                "id": "test-fish",
                "input": "source_fish.png",
                "fps": 6,
                "frames": 17,
            }
        }
    }
    (tmp_path / "MANIFEST.json").write_text(json.dumps(manifest), encoding="utf-8")
    (tmp_path / "ltx_fish_swim_i2v_v01.json").write_text(json.dumps(mini_workflow()), encoding="utf-8")
    return tmp_path / "MANIFEST.json"


def test_manifest_variants_and_dry_run_preserves_original(tmp_path: Path) -> None:
    manifest = write_manifest(tmp_path)
    source = tmp_path / "ltx_fish_swim_i2v_v01.json"
    before = source.read_text(encoding="utf-8")

    subprocess.run(
        [sys.executable, str(ROOT / "tools" / "patch_ltx_workflows.py"), "--manifest", str(manifest), "--dry-run"],
        cwd=ROOT,
        check=True,
    )

    assert source.read_text(encoding="utf-8") == before
    assert not (tmp_path / "ltx_fish_swim_i2v_v02_sprite.json").exists()


def test_apply_creates_v02_with_fixed_length_and_raw_save(tmp_path: Path) -> None:
    manifest = write_manifest(tmp_path)

    subprocess.run(
        [sys.executable, str(ROOT / "tools" / "patch_ltx_workflows.py"), "--manifest", str(manifest), "--apply"],
        cwd=ROOT,
        check=True,
    )

    output = tmp_path / "ltx_fish_swim_i2v_v02_sprite.json"
    data = json.loads(output.read_text(encoding="utf-8"))
    latent = next(node for node in data["nodes"] if node["type"] == "EmptyLTXVLatentVideo")
    loader = next(node for node in data["nodes"] if node["type"] == "DenoMultiImageLoader")

    assert latent["widgets_values"][2] == 17
    assert latent["inputs"][2]["link"] is None
    assert loader["widgets_values"][0] == "source_fish.png"
    assert any(node["type"] == "SaveImage" for node in data["nodes"])

