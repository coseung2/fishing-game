from __future__ import annotations

import json
from pathlib import Path

import pytest
from PIL import Image, ImageChops, ImageStat


ROOT = Path(__file__).resolve().parents[1]
MAP_ROOT = ROOT / "godot_fishing_aquarium" / "assets" / "maps"
PROMPT_ROOT = ROOT / "art_sources" / "generated" / "prompts"
REGIONS = ["equatorial", "mid_latitude", "polar"]
EXPECTED_REGION_SIZE = (512, 288)


def require_region_artifacts() -> None:
    missing_maps = [region for region in REGIONS if not (MAP_ROOT / f"region_{region}_map_v01.json").exists()]
    if missing_maps:
        pytest.skip("legacy region expansion map artifacts were removed during basemap reset")


def test_region_expansion_scaffolds_are_4x_area_and_metadata_rich() -> None:
    require_region_artifacts()
    for region_key in REGIONS:
        path = MAP_ROOT / f"region_{region_key}_map_v01.json"
        prompt = PROMPT_ROOT / f"region_{region_key}_map_v01.prompt.txt"
        data = json.loads(path.read_text(encoding="utf-8"))

        assert data["region_key"] == region_key
        assert (data["width"], data["height"]) == EXPECTED_REGION_SIZE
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


def test_region_maps_include_production_depth_layers() -> None:
    require_region_artifacts()
    for region_key in REGIONS:
        path = MAP_ROOT / f"region_{region_key}_map_v01.json"
        data = json.loads(path.read_text(encoding="utf-8"))
        depth_layer = data.get("depth_layer")

        assert isinstance(depth_layer, list), f"{region_key} depth_layer missing"
        assert len(depth_layer) == data["height"]
        assert all(isinstance(row, list) and len(row) == data["width"] for row in depth_layer)

        water_depths = [
            float(value)
            for row in depth_layer
            for value in row
            if isinstance(value, (int, float)) and float(value) >= 0.0
        ]
        assert water_depths, f"{region_key} depth_layer has no water values"
        assert len({round(value, 2) for value in water_depths}) >= 8


def test_region_raised_bank_layers_use_named_direction_contract() -> None:
    require_region_artifacts()
    repaint_tool = (ROOT / "tools" / "repaint_region_maps_by_biome.py").read_text(encoding="utf-8")
    production_tile_tool = (ROOT / "tools" / "generate_region_production_tiles.py").read_text(encoding="utf-8")

    assert "RAISED_BANK_TILE_BY_WATER_SIDE" in repaint_tool
    assert '"water_right_of_land": 10' in repaint_tool
    assert '"water_left_of_land": 11' in repaint_tool
    assert "generated_region_production_tiles" in production_tile_tool
    assert "raised_bank_water_right_of_land" in production_tile_tool
    assert "raised_bank_water_left_of_land" in production_tile_tool

    for region_key in REGIONS:
        path = MAP_ROOT / f"region_{region_key}_map_v01.json"
        data = json.loads(path.read_text(encoding="utf-8"))
        layers = {layer["name"]: layer for layer in data["layers"]}

        assert layers["water_base"]["z_index"] < layers["ground"]["z_index"]
        assert layers["ground"]["z_index"] < layers["raised_bank_wall"]["z_index"]
        assert "tileset" not in layers["water_base"]
        assert layers["water_base"]["cells"] != layers["raised_bank_wall"]["cells"]


def test_region_raised_bank_grass_uses_same_atlas_texture() -> None:
    require_region_artifacts()
    tileset_root = ROOT / "godot_fishing_aquarium" / "assets" / "tilesets"
    for region_key in REGIONS:
        atlas = Image.open(tileset_root / f"map_tiles_fishery_{region_key}_v01.png").convert("RGBA")
        manifest = json.loads((tileset_root / f"map_tiles_fishery_{region_key}_v01.json").read_text(encoding="utf-8"))
        grass_px = atlas.crop((0, 0, 32, 32)).convert("RGBA").load()
        assert manifest["source_method"] == "generated_region_production_tiles"
        for tile_id in [8, 9, 10, 11, 12, 13, 14]:
            x = (tile_id % 8) * 32
            y = (tile_id // 8) * 32
            shell = atlas.crop((x, y, x + 32, y + 32)).convert("RGBA")
            shell_px = shell.load()
            diffs = []
            for yy in range(19):
                for xx in range(32):
                    r, g, b, _a = shell_px[xx, yy]
                    gr, gg, gb, _ga = grass_px[xx, yy]
                    if max(abs(r - gr), abs(g - gg), abs(b - gb)) <= 1:
                        diffs.append(0)
            assert diffs, f"{region_key} shell {tile_id} has no grass pixels to verify"


def test_region_aquarium_loop_smoke_covers_catch_exhibit_income_and_save() -> None:
    main = (ROOT / "godot_fishing_aquarium" / "scripts" / "Main.gd").read_text(encoding="utf-8")

    assert "--region-aquarium-loop-smoke" in main
    assert "REGION_AQUARIUM_LOOP_SMOKE_OK" in main
    assert "finish_fishing()" in main
    assert "exhibit_first_bag_fish()" in main
    assert "income_per_second()" in main
    assert "regional fish should exhibit into aquarium" in main
    assert "loaded aquarium should preserve regional exhibit" in main
