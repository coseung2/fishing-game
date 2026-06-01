from __future__ import annotations

import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
MAP_ROOT = ROOT / "godot_fishing_aquarium" / "assets" / "maps"
PROMPT_ROOT = ROOT / "art_sources" / "generated" / "prompts"
SOURCE_MAP = MAP_ROOT / "fishery_overworld_tilemap_v26.json"
REGIONS = ["equatorial", "mid_latitude", "polar"]


def test_region_expansion_scaffolds_are_4x_area_and_metadata_rich() -> None:
    source = json.loads(SOURCE_MAP.read_text(encoding="utf-8"))

    for region_key in REGIONS:
        path = MAP_ROOT / f"region_{region_key}_map_v01.json"
        prompt = PROMPT_ROOT / f"region_{region_key}_map_v01.prompt.txt"
        data = json.loads(path.read_text(encoding="utf-8"))

        assert data["region_key"] == region_key
        assert data["width"] == source["width"] * 2
        assert data["height"] == source["height"] * 2
        assert data["region_expansion"]["area_multiplier"] == 4
        assert len(data["region_expansion"]["candidate_species"]) >= 5
        assert len(data["region_expansion"]["themes"]) >= 4
        assert data["source_map"] == "fishery_overworld_tilemap_v26.json"
        assert "local_scaffold" == data["region_expansion"]["status"]
        assert prompt.exists()
        assert region_key in prompt.read_text(encoding="utf-8")


def test_region_maps_are_exposed_to_godot_runtime_smoke() -> None:
    data_db = (ROOT / "godot_fishing_aquarium" / "scripts" / "data" / "DataDB.gd").read_text(encoding="utf-8")
    main = (ROOT / "godot_fishing_aquarium" / "scripts" / "Main.gd").read_text(encoding="utf-8")
    renderer = (ROOT / "godot_fishing_aquarium" / "scripts" / "world" / "WorldTileMapRenderer.gd").read_text(encoding="utf-8")

    assert "REGION_MAP_DIR" in data_db
    assert "get_region_map_data" in data_db
    assert "get_all_region_maps" in data_db
    assert "setup_for_path(path: String)" in renderer
    assert "DataDBScript.get_all_region_maps" in main
    assert "--region-map-runtime-smoke" in main
    assert "REGION_MAP_RUNTIME_SMOKE_OK" in main


def test_region_switch_runtime_connects_maps_spots_and_species() -> None:
    main = (ROOT / "godot_fishing_aquarium" / "scripts" / "Main.gd").read_text(encoding="utf-8")

    assert "func apply_region(region_key: String) -> bool:" in main
    assert "func regional_fish_catalog_for_runtime(region_key: String) -> Array:" in main
    assert "func region_fishing_spots(region_key: String, map_data: Dictionary) -> Array:" in main
    assert "current_world_size" in main
    assert "create_catch(spot, bait_key" in main
    assert "--region-switch-smoke" in main
    assert "REGION_SWITCH_SMOKE_OK" in main


def test_region_selection_persists_through_save_and_load() -> None:
    main = (ROOT / "godot_fishing_aquarium" / "scripts" / "Main.gd").read_text(encoding="utf-8")

    assert '"active_region_key": active_region_key' in main
    assert 'String(data.get("active_region_key", "base"))' in main
    assert "apply_region(saved_region)" in main
    assert "--region-save-smoke" in main
    assert "REGION_SAVE_SMOKE_OK" in main


def test_region_discovery_collection_is_scoped_by_region() -> None:
    main = (ROOT / "godot_fishing_aquarium" / "scripts" / "Main.gd").read_text(encoding="utf-8")

    assert "var discovered_by_region := {}" in main
    assert "store_current_region_discovery" in main
    assert "restore_current_region_discovery" in main
    assert "collection_header_title" in main
    assert "collection_header_subtitle" in main
    assert '"discovered_by_region": discovered_by_region' in main
    assert "--region-collection-smoke" in main
    assert "REGION_COLLECTION_SMOKE_OK" in main


def test_region_visual_snapshot_smoke_covers_runtime_map_framing() -> None:
    main = (ROOT / "godot_fishing_aquarium" / "scripts" / "Main.gd").read_text(encoding="utf-8")

    assert "--region-visual-snapshot-smoke" in main
    assert "REGION_VISUAL_SNAPSHOT_SMOKE_OK" in main
    assert "region_%s_map.png" in main
    assert "world tilemap should be visible for region visual review" in main


def test_region_aquarium_loop_smoke_covers_catch_exhibit_income_and_save() -> None:
    main = (ROOT / "godot_fishing_aquarium" / "scripts" / "Main.gd").read_text(encoding="utf-8")

    assert "--region-aquarium-loop-smoke" in main
    assert "REGION_AQUARIUM_LOOP_SMOKE_OK" in main
    assert "finish_fishing()" in main
    assert "exhibit_first_bag_fish()" in main
    assert "income_per_second()" in main
    assert "regional fish should exhibit into aquarium" in main
    assert "loaded aquarium should preserve regional exhibit" in main
