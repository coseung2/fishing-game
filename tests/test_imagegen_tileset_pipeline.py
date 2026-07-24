from __future__ import annotations

import json
from pathlib import Path

import pytest
from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
PIPELINE = ROOT / "tools" / "process_generated_overworld_tileset.py"
TILESET = ROOT / "godot_fishing_aquarium" / "assets" / "tilesets" / "imagegen_overworld_v01"


def test_imagegen_tileset_pipeline_records_chroma_cleanup_qc() -> None:
    if not (TILESET / "imagegen_overworld_tileset_v01.json").exists():
        pytest.skip("legacy imagegen overworld tileset artifact was removed during basemap reset")
    source = PIPELINE.read_text(encoding="utf-8")
    metadata = json.loads((TILESET / "imagegen_overworld_tileset_v01.json").read_text(encoding="utf-8"))

    assert "cleanup_chroma_noise" in source
    assert "repair_grid_edges" in source
    assert "magenta_noise_pixels" in source
    assert metadata["source_method"] == "image_gen_chroma_key_processed"
    assert metadata["qc"]["magenta_noise_pixels"] == 0
    assert metadata["qc"]["dark_edge_pixels"] == 0
    assert metadata["qc"]["failed_tiles"] == []


def test_imagegen_tileset_outputs_godot_ready_png_grid() -> None:
    if not (TILESET / "imagegen_overworld_tileset_v01.json").exists():
        pytest.skip("legacy imagegen overworld tileset artifact was removed during basemap reset")
    metadata = json.loads((TILESET / "imagegen_overworld_tileset_v01.json").read_text(encoding="utf-8"))
    atlas = Image.open(ROOT / metadata["atlas_path"].replace("res://", "godot_fishing_aquarium/"))

    assert metadata["tile_size"] == [32, 32]
    assert metadata["atlas_columns"] == 12
    assert metadata["atlas_rows"] == 8
    assert atlas.size == (384, 256)
    assert len(metadata["tiles"]) == 96
    for tile in metadata["tiles"]:
        image = Image.open(ROOT / tile["path"].replace("res://", "godot_fishing_aquarium/"))
        assert image.size == (32, 32)
        assert tile["qc"]["passes"] is True
