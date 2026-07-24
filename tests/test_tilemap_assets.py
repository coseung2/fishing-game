from __future__ import annotations

import json
from pathlib import Path

import pytest
from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
MAIN = GODOT / "scripts" / "Main.gd"
TILESET = GODOT / "assets" / "tilesets" / "fishery_tileset_v01.png"
TILESET_V2 = GODOT / "assets" / "tilesets" / "fishery_tileset_v02.png"
GENERATED_TILESET = GODOT / "assets" / "tilesets" / "map_tiles_fishery_generated_v01.png"
GENERATED_TILESET_V2 = GODOT / "assets" / "tilesets" / "map_tiles_fishery_generated_v02.png"
GENERATED_TILESET_V3 = GODOT / "assets" / "tilesets" / "map_tiles_fishery_generated_v03.png"
GENERATED_TILESET_V4 = GODOT / "assets" / "tilesets" / "map_tiles_fishery_generated_v04.png"
GENERATED_TILESET_V5 = GODOT / "assets" / "tilesets" / "map_tiles_fishery_generated_v05.png"
GENERATED_TILESET_V6 = GODOT / "assets" / "tilesets" / "map_tiles_fishery_generated_v06.png"
GENERATED_TILESET_V7 = GODOT / "assets" / "tilesets" / "map_tiles_fishery_generated_v07.png"
WATER_OVERLAY = GODOT / "assets" / "tilesets" / "map_water_overlay_v01.png"
WATER_LARGE_OVERLAY = GODOT / "assets" / "tilesets" / "map_water_large_overlay_v01.png"
SHORE_TRANSITION_OVERLAY = GODOT / "assets" / "tilesets" / "map_shore_transition_overlay_v01.png"
SHORE_TRANSITION_TILES = GODOT / "assets" / "tilesets" / "map_shore_transition_tiles_v01.png"
SHORE_TRANSITION_TILES_V2 = GODOT / "assets" / "tilesets" / "map_shore_transition_tiles_v02.png"
PROP_ATLAS = GODOT / "assets" / "props" / "fishery_props_atlas_v01.png"
GENERATED_PROP_ATLAS = GODOT / "assets" / "props" / "map_props_fishery_generated_v01.png"
MAP = GODOT / "assets" / "maps" / "fishery_overworld_tilemap_v26.json"
RENDERER = GODOT / "scripts" / "world" / "WorldTileMapRenderer.gd"
PROP_RENDERER = GODOT / "scripts" / "world" / "WorldPropRenderer.gd"
OVERLAY_RENDERER = GODOT / "scripts" / "world" / "WorldMapOverlayRenderer.gd"
PROP_PLACEMENT_CURSOR = GODOT / "scripts" / "tools" / "PropPlacementCursor.gd"
PROP_PLACEMENT_TOOL = ROOT / "tools" / "prop_placement.py"


def max_horizontal_run(cells: list[list[int]], watched: set[int]) -> int:
    longest = 0
    for row in cells:
        previous = None
        length = 0
        for tile in row + [None]:
            if tile == previous:
                length += 1
            else:
                if previous in watched:
                    longest = max(longest, length)
                previous = tile
                length = 1
    return longest


def transition_ratio(cells: list[list[int]], watched: set[int]) -> float:
    checked = 0
    transitions = 0
    for y, row in enumerate(cells):
        for x, tile in enumerate(row):
            if tile not in watched:
                continue
            for dx, dy in [(1, 0), (0, 1)]:
                nx = x + dx
                ny = y + dy
                if 0 <= ny < len(cells) and 0 <= nx < len(cells[ny]) and cells[ny][nx] in watched:
                    checked += 1
                    if cells[ny][nx] != tile:
                        transitions += 1
    return 0.0 if checked == 0 else transitions / checked


def test_overworld_tileset_and_map_data_exist() -> None:
    if not TILESET.exists() or not MAP.exists():
        pytest.skip("legacy v26 overworld tilemap artifacts were removed during basemap reset")
    assert TILESET.exists()
    assert TILESET_V2.exists()
    assert GENERATED_TILESET.exists()
    assert GENERATED_TILESET_V2.exists()
    assert GENERATED_TILESET_V3.exists()
    assert GENERATED_TILESET_V4.exists()
    assert GENERATED_TILESET_V5.exists()
    assert GENERATED_TILESET_V6.exists()
    assert GENERATED_TILESET_V7.exists()
    assert WATER_OVERLAY.exists()
    assert WATER_LARGE_OVERLAY.exists()
    assert SHORE_TRANSITION_OVERLAY.exists()
    assert SHORE_TRANSITION_TILES.exists()
    assert SHORE_TRANSITION_TILES_V2.exists()
    assert PROP_ATLAS.exists()
    assert GENERATED_PROP_ATLAS.exists()
    assert MAP.exists()
    assert RENDERER.exists()
    assert PROP_RENDERER.exists()
    assert OVERLAY_RENDERER.exists()
    assert PROP_PLACEMENT_CURSOR.exists()
    assert PROP_PLACEMENT_TOOL.exists()

    with Image.open(TILESET) as image:
        assert image.size == (256, 64)
        assert image.mode == "RGBA"
    with Image.open(TILESET_V2) as image:
        assert image.size == (256, 96)
        assert image.mode == "RGBA"
    with Image.open(PROP_ATLAS) as image:
        assert image.size == (672, 96)
        assert image.mode == "RGBA"
    with Image.open(GENERATED_TILESET) as image:
        assert image.size == (256, 128)
        assert image.mode == "RGBA"
    with Image.open(GENERATED_TILESET_V2) as image:
        assert image.size == (256, 128)
        assert image.mode == "RGBA"
    with Image.open(GENERATED_TILESET_V3) as image:
        assert image.size == (256, 128)
        assert image.mode == "RGBA"
    with Image.open(GENERATED_TILESET_V4) as image:
        assert image.size == (256, 128)
        assert image.mode == "RGBA"
    with Image.open(GENERATED_TILESET_V5) as image:
        assert image.size == (256, 128)
        assert image.mode == "RGBA"
    with Image.open(GENERATED_TILESET_V6) as image:
        assert image.size == (256, 128)
        assert image.mode == "RGBA"
    with Image.open(GENERATED_TILESET_V7) as image:
        assert image.size == (256, 128)
        assert image.mode == "RGBA"
    with Image.open(WATER_OVERLAY) as image:
        assert image.size == (128, 64)
        assert image.mode == "RGBA"
    with Image.open(WATER_LARGE_OVERLAY) as image:
        assert image.size == (288, 128)
        assert image.mode == "RGBA"
    with Image.open(SHORE_TRANSITION_OVERLAY) as image:
        assert image.size == (256, 192)
        assert image.mode == "RGBA"
    with Image.open(SHORE_TRANSITION_TILES) as image:
        assert image.size == (128, 96)
        assert image.mode == "RGBA"
    with Image.open(SHORE_TRANSITION_TILES_V2) as image:
        assert image.size == (256, 128)
        assert image.mode == "RGBA"
    with Image.open(GENERATED_PROP_ATLAS) as image:
        assert image.size == (384, 384)
        assert image.mode == "RGBA"

    data = json.loads(MAP.read_text(encoding="utf-8"))
    assert data["name"] == "fishery_overworld_v26"
    assert data["tile_size"] == 32
    assert data["width"] == 72
    assert data["height"] == 29
    assert data["tileset"] == "res://assets/tilesets/map_tiles_fishery_generated_v07.png"
    assert [layer["name"] for layer in data["layers"]] == ["ground", "shore_transition_tiles", "transition_tiles", "detail_tiles"]
    assert data["layers"][1]["tileset"] == "res://assets/tilesets/map_shore_transition_tiles_v02.png"
    assert len(data["layers"][0]["cells"]) == data["height"]
    assert len(data["layers"][0]["cells"][0]) == data["width"]
    assert data["props"]["atlas"] == "res://assets/props/map_props_fishery_generated_v01.png"
    assert len(data["props"]["items"]) >= 30
    assert data["source_map"] == "fishery_overworld_tilemap_v25.json"
    assert data["source_tileset"] == "map_tiles_fishery_v07"
    assert data["legacy_fallback_tileset"] == "map_tiles_fishery_v06"
    assert data["map_quality"]["pass"] == "local_32px_shore_terrain_tiles_v26"
    assert data["map_quality"]["visual_source"]["asset_key"] == "map_tiles_fishery_v07"
    assert data["map_quality"]["changes"]["map_cells_changed"] == 0
    assert data["rejected_previous_map"]["path"] == "fishery_overworld_tilemap_v20.json"
    assert data["rejected_previous_overlay_map"]["path"] == "fishery_overworld_tilemap_v22.json"
    assert data["rejected_previous_tile_layer_map"]["path"] == "fishery_overworld_tilemap_v25.json"
    assert data["map_quality"]["targets"]["transition_tiles_min"] <= data["map_quality"]["changes"]["transition_tiles_added"] <= data["map_quality"]["targets"]["transition_tiles_max"]
    transition_tiles = [tile for row in data["layers"][2]["cells"] for tile in row if tile >= 0]
    assert len(transition_tiles) == data["map_quality"]["changes"]["transition_tiles_added"]
    assert {data["tile_index"]["wet_shore_corner"], data["tile_index"]["shoreline_foam_corner"], data["tile_index"]["shallow_water_transition"]} & set(transition_tiles)
    assert data["map_quality"]["overlay_source"]["asset_key"] == "map_water_overlay_v01"
    assert data["water_overlays"]["atlas"] == "res://assets/tilesets/map_water_overlay_v01.png"
    assert len(data["water_overlays"]["atlas_regions"]) == 8
    assert data["map_quality"]["targets"]["water_overlay_min"] <= len(data["water_overlays"]["items"]) <= data["map_quality"]["targets"]["water_overlay_max"]
    assert data["map_quality"]["large_overlay_source"]["asset_key"] == "map_water_large_overlay_v01"
    assert data["map_quality"]["shore_transition_tile_source"]["asset_key"] == "map_shore_transition_tiles_v02"
    shore_transition_tiles = [tile for row in data["layers"][1]["cells"] for tile in row if tile >= 0]
    assert data["map_quality"]["targets"]["shore_transition_tile_layer_min"] <= len(shore_transition_tiles) <= data["map_quality"]["targets"]["shore_transition_tile_layer_max"]
    assert len(shore_transition_tiles) == data["map_quality"]["changes"]["shore_transition_tile_layer_count"]
    assert len(data["water_overlay_groups"]) == 1
    groups_by_name = {group["name"]: group for group in data["water_overlay_groups"]}
    large_overlay = groups_by_name["WaterLargeOverlay"]
    assert large_overlay["atlas"] == "res://assets/tilesets/map_water_large_overlay_v01.png"
    assert len(large_overlay["atlas_regions"]) == 6
    assert data["map_quality"]["targets"]["large_water_overlay_min"] <= len(large_overlay["items"]) <= data["map_quality"]["targets"]["large_water_overlay_max"]
    overlay_kinds = {item["kind"] for item in data["water_overlays"]["items"]}
    assert "ripple_long" not in overlay_kinds
    assert "surface_ring" not in overlay_kinds
    assert {"foam_streak", "deep_shadow", "shore_wet_edge", "reed_edge_overlay", "dock_shadow_ripple"} & overlay_kinds
    assert data["map_quality"]["changes"]["ground_cells_repatterned"] > 0
    assert data["map_quality"]["changes"]["detail_tiles_added"] > 0
    ground_tiles = [tile for row in data["layers"][0]["cells"] for tile in row]
    detail_tiles = [tile for row in data["layers"][3]["cells"] for tile in row]
    assert ground_tiles.count(1) > 100
    assert ground_tiles.count(2) > 10
    assert 10 < ground_tiles.count(8) < 120
    assert 10 < ground_tiles.count(10) < 120
    assert detail_tiles.count(16) > 60


def test_overworld_v13_has_water_readability_quality_gate() -> None:
    if not MAP.exists():
        pytest.skip("legacy v26 overworld tilemap artifact was removed during basemap reset")
    data = json.loads(MAP.read_text(encoding="utf-8"))
    tile_index = data["tile_index"]
    ground = data["layers"][0]["cells"]
    detail_tiles = [tile for row in data["layers"][3]["cells"] for tile in row if tile >= 0]
    water_tiles = {
        tile_index["water_a"],
        tile_index["water_b"],
        tile_index["deep_water_a"],
        tile_index["deep_water_b"],
    }
    grass_tiles = {
        tile_index["grass_a"],
        tile_index["grass_b"],
        tile_index["grass_flower"],
        tile_index["dark_grass"],
    }

    assert max_horizontal_run(ground, grass_tiles) <= data["map_quality"]["targets"]["grass_max_horizontal_run"]
    assert transition_ratio(ground, water_tiles) <= data["map_quality"]["targets"]["water_transition_ratio_max"]
    assert max_horizontal_run(ground, water_tiles) <= data["map_quality"]["targets"]["water_max_horizontal_run"]
    assert len(detail_tiles) >= data["map_quality"]["targets"]["detail_tiles_min"]
    assert len(data["props"]["items"]) >= data["map_quality"]["targets"]["props_min"]
    assert (ROOT / "art_sources" / "generated" / "prompts" / "map_tiles_fishery_v06.prompt.txt").exists()
    assert (ROOT / "art_sources" / "generated" / "prompts" / "map_tiles_fishery_v07.prompt.txt").exists()
    assert (ROOT / "art_sources" / "generated" / "prompts" / "map_water_overlay_v01.prompt.txt").exists()
    assert (ROOT / "art_sources" / "generated" / "prompts" / "map_shore_transition_overlay_v01.prompt.txt").exists()
    assert (ROOT / "docs" / "PROP_PLACEMENT_WORKFLOW.md").exists()


def test_godot_uses_tilemap_layer_for_overworld() -> None:
    main = MAIN.read_text(encoding="utf-8")
    renderer = RENDERER.read_text(encoding="utf-8")

    assert "WorldTileMapRendererScript" in main
    assert "WorldPropRendererScript" in main
    assert "WorldMapOverlayRendererScript" in main
    assert "PropPlacementCursorScript" in main
    assert "_create_world_tilemap()" in main
    assert "--tilemap-smoke" in main
    assert "TILEMAP_SMOKE_OK" in main
    assert "TileMapLayer.new()" in renderer
    assert "TileSetAtlasSource.new()" in renderer
    assert "basemap_mid_lake_v01.json" in renderer
    assert "get_tile_set_info" in renderer
    assert "layer_data.get(\"tileset\"" in renderer
    assert "tilesets" in renderer
    assert "detail_tiles" in renderer
    assert "world props should build from PNG prop atlas" in main
    assert "world water overlay renderer missing" in main
    assert "world water overlay layer should load an atlas when overlay sprites are placed" in main
    assert "world tilemap should use the current image-generated basemap atlas" in main
    assert "region snapshot should render the current image-generated basemap atlas" in main
    assert "basemap should render enough water_base cells" in main
    assert "configure_from_map" in main

    prop_renderer = PROP_RENDERER.read_text(encoding="utf-8")
    assert "Sprite2D.new()" in prop_renderer
    assert "region_enabled = true" in prop_renderer
    assert "fishery_props_atlas" not in prop_renderer
    overlay_renderer = OVERLAY_RENDERER.read_text(encoding="utf-8")
    assert "map_data.get(\"water_overlays\"" in overlay_renderer
    assert "water_overlay_groups" in overlay_renderer
    assert "WaterOverlay" in overlay_renderer
    assert "atlas_loaded" in overlay_renderer
    assert "atlases" in overlay_renderer


def test_prop_placement_uses_bottom_center_tile_contract() -> None:
    import importlib.util

    spec = importlib.util.spec_from_file_location("prop_placement", PROP_PLACEMENT_TOOL)
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)

    item = module.prop_at("pine_tree", 10, 20, 1.0, "pine tree test")
    assert item["position"] == [336.0, 672.0]
    assert item["y_sort"] == 672.0
    assert item["label"] == "pine tree test"

    legacy_map = GODOT / "assets" / "maps" / "fishery_overworld_tilemap_v31.json"
    if not legacy_map.exists():
        pytest.skip("legacy v31 prop-placement map artifact was removed during basemap reset")
    data = json.loads(legacy_map.read_text(encoding="utf-8"))
    assert data["prop_placement_contract"]["anchor"] == "bottom-center"
    assert data["prop_placement_contract"]["formula"] == "x = tile_x * 32 + 16; y = tile_y * 32 + 32; y_sort = y"
    assert len(data["collision"]["solid_props"]) > 0

    cursor = PROP_PLACEMENT_CURSOR.read_text(encoding="utf-8")
    assert "DisplayServer.clipboard_set" in cursor
    assert "round(world_mouse.x / float(snap_size))" in cursor
    assert "tile=(%d, %d)" in cursor

