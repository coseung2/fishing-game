from __future__ import annotations

import json
import subprocess
import sys
from pathlib import Path

import pytest


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
MAP = GODOT / "assets" / "maps" / "tile_quality_testmap_v01.json"
ART_DIRECTION = ROOT / "docs" / "TILESET_ART_DIRECTION.md"
VISION_DOC = ROOT / "docs" / "TILESET_VISION_VERIFICATION.md"
BUILDER = ROOT / "tools" / "build_tile_quality_testmap.py"
DEBUG_EDITOR = GODOT / "scripts" / "world" / "debug" / "WorldMapDebugEditor.gd"
RUN_VERIFICATION = ROOT / "tools" / "run_verification.py"


def test_tile_quality_docs_define_non_ai_slop_gate() -> None:
    art_direction = ART_DIRECTION.read_text(encoding="utf-8")
    vision_doc = VISION_DOC.read_text(encoding="utf-8")

    assert "AI-generated tile art is treated as draft material only" in art_direction
    assert "Reject the tileset" in art_direction
    assert "Cohesion" in art_direction
    assert "Transition quality" in art_direction
    assert "Gameplay readability" in art_direction
    assert "tile_quality_testmap_v01.json" in art_direction
    assert "Vision verification judges rendered screenshots" in vision_doc
    assert "--debug-editor-snapshot-smoke" in vision_doc
    assert "tile_quality_testmap.png" in vision_doc
    assert "Return PASS only if every category meets the thresholds" in vision_doc


def test_tile_quality_testmap_contract() -> None:
    if not MAP.exists():
        pytest.skip("legacy tile quality testmap artifact was removed during basemap reset")
    data = json.loads(MAP.read_text(encoding="utf-8"))

    assert data["name"] == "tile_quality_testmap_v01"
    assert data["tile_size"] == 32
    assert data["width"] == 40
    assert data["height"] == 24
    assert data["tileset"] == "res://assets/tilesets/map_tiles_fishery_raised_bank_v10.png"
    assert data["vision_test_contract"]["rubric"] == "docs/TILESET_ART_DIRECTION.md"

    layer_names = [layer["name"] for layer in data["layers"]]
    assert layer_names == [
        "water_base",
        "underwater_detail",
        "shore_transition_tiles",
        "ground",
        "raised_bank_wall",
        "water_fill_overlay",
        "detail_tiles",
    ]

    populated = {
        layer["name"]: sum(1 for row in layer["cells"] for tile in row if tile >= 0)
        for layer in data["layers"]
    }
    assert populated["water_base"] >= 100
    assert populated["shore_transition_tiles"] >= 80
    assert populated["ground"] >= 700
    assert populated["raised_bank_wall"] >= 25
    assert populated["detail_tiles"] >= 40
    assert {"large_lake", "thin_river", "small_pond", "dirt_path_crossing", "raised_bank_rectangle"} <= set(
        data["vision_test_contract"]["required_zones"]
    )


def test_tile_quality_builder_is_reproducible() -> None:
    if not MAP.exists():
        pytest.skip("legacy tile quality testmap artifact was removed during basemap reset")
    before = MAP.read_text(encoding="utf-8")
    completed = subprocess.run([sys.executable, str(BUILDER)], cwd=ROOT, text=True, capture_output=True)
    after = MAP.read_text(encoding="utf-8")

    assert completed.returncode == 0, completed.stderr
    assert before == after


def test_debug_editor_exposes_tile_quality_snapshot_smoke() -> None:
    if not DEBUG_EDITOR.exists():
        pytest.skip("legacy WorldMapDebugEditor was removed during basemap reset")
    source = DEBUG_EDITOR.read_text(encoding="utf-8")

    assert "--debug-editor-snapshot-smoke" in source
    assert "vision_test_contract" in source
    assert "tile_quality_testmap.png" in source
    assert "DEBUG_EDITOR_SNAPSHOT_SMOKE_OK" in source


def test_verification_runs_tile_quality_before_region_snapshots() -> None:
    source = RUN_VERIFICATION.read_text(encoding="utf-8")

    assert "godot_tile_quality_testmap_smoke" in source
    assert "--debug-map=res://assets/maps/tile_quality_testmap_v01.json" in source
    assert source.find("godot_tilemap_smoke") < source.find("godot_tile_quality_testmap_smoke")
    assert source.find("godot_tile_quality_testmap_smoke") < source.find("godot_tilemap_region_snapshot_smoke")
