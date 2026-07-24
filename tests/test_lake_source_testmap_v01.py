from __future__ import annotations

import json
from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "art_sources" / "tileset_candidates" / "lake_tilemap_art_source_v01.png"
REVIEW = ROOT / "art_sources" / "tileset_candidates" / "lake_tilemap_art_source_v01.review.json"
ATLAS = ROOT / "godot_fishing_aquarium" / "assets" / "tilesets" / "lake_source_tiles_v01_64px.png"
ATLAS_META = ROOT / "godot_fishing_aquarium" / "assets" / "tilesets" / "lake_source_tiles_v01_64px.json"
MAP = ROOT / "godot_fishing_aquarium" / "assets" / "maps" / "lake_source_testmap_v01.json"
PREVIEW = ROOT / "reports" / "lake_source_testmap_preview_v01.png"
VISION = ROOT / "reports" / "lake_source_testmap_vision_review_v01.json"
BOARD = ROOT / "reports" / "lake_source_testmap_vision_board_v01.png"


def test_lake_source_art_is_approved_before_slicing() -> None:
    review = json.loads(REVIEW.read_text(encoding="utf-8"))
    assert review["status"] == "approved_source"
    assert review["source_path"] == "art_sources/tileset_candidates/lake_tilemap_art_source_v01.png"
    with Image.open(SOURCE) as image:
        assert image.size == (1536, 1024)


def test_lake_source_atlas_uses_exact_source_crops() -> None:
    meta = json.loads(ATLAS_META.read_text(encoding="utf-8"))
    assert meta["asset_key"] == "lake_source_tiles_v01_64px"
    assert meta["tile_size"] == 64
    assert meta["columns"] == 24
    assert meta["rows"] == 12
    assert "exact 64x64 crops" in meta["pixel_policy"]
    assert meta["visual_region"] == [0, 0, 1536, 704]
    with Image.open(ATLAS) as image:
        assert image.size == (1536, 768)
        assert image.mode == "RGBA"
    assert {"water_a", "deep_water_a", "shore_top", "dock_planks"} <= set(meta["marker_tiles"])
    assert "source_00_00" in meta["tiles"]
    assert "source_23_10" in meta["tiles"]


def test_lake_source_testmap_is_renderable_game_map_contract() -> None:
    data = json.loads(MAP.read_text(encoding="utf-8"))
    assert data["name"] == "lake_source_testmap_v01"
    assert data["map_role"] == "visual_testmap"
    assert data["tile_size"] == 64
    assert data["width"] == 24
    assert data["height"] == 11
    assert data["tileset"] == "res://assets/tilesets/lake_source_tiles_v01_64px.png"
    assert [layer["name"] for layer in data["layers"]] == ["water_base", "ground", "dock_layer", "visual_source"]
    assert len(data["water_zones"]) == 2
    assert len(data["fishing_edges"]) == 3
    assert data["source_art"]["slicing_policy"].startswith("top 1536x704 source region")
    water_ids = set(data["collision"]["water_tiles"])
    assert data["tile_index"]["water_a"] in water_ids
    assert data["tile_index"]["deep_water_a"] in water_ids


def test_lake_source_preview_and_vision_board_are_current() -> None:
    assert PREVIEW.exists()
    assert BOARD.exists()
    assert PREVIEW.stat().st_mtime >= MAP.stat().st_mtime
    assert BOARD.stat().st_mtime >= PREVIEW.stat().st_mtime
    with Image.open(PREVIEW) as image:
        assert image.size == (1536, 704)
    with Image.open(BOARD) as image:
        assert image.size == (1400, 1040)
    review = json.loads(VISION.read_text(encoding="utf-8"))
    assert review["result"] == "VISION_REVIEW_PASS"
    assert review["reviewer"] == "codex_visual_inspection"
    assert review["manual_review_required"] == []
    statuses = {check["key"]: check["status"] for check in review["checks"]}
    assert statuses["approved_source_used"] == "PASS"
    assert statuses["no_procedural_art_pixels"] == "PASS"
    assert statuses["godot_tilemap_contract"] == "PASS"
    assert statuses["source_sample_strip_excluded"] == "PASS"
    assert statuses["vision_lake_identity"] == "PASS"
    assert statuses["vision_gameplay_readability"] == "PASS"
    assert statuses["vision_polish_gate"] == "PASS"
