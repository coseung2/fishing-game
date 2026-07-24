from __future__ import annotations

import json
from pathlib import Path

import pytest
from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
TILESET_ROOT = ROOT / "godot_fishing_aquarium" / "assets" / "tilesets" / "production_overworld_v01"
REQUIRED_TILES = """
grass_base_01 grass_base_02 grass_base_03 grass_dark_01 grass_light_01 grass_detail_small grass_flower_small dirt_patch_small
dirt_path_center dirt_path_edge_top dirt_path_edge_bottom dirt_path_edge_left dirt_path_edge_right dirt_path_corner_tl dirt_path_corner_tr dirt_path_corner_bl dirt_path_corner_br
sand_base_01 sand_base_02 wet_sand_01 wet_sand_02 sand_to_grass_transition_top sand_to_grass_transition_bottom sand_to_grass_transition_left sand_to_grass_transition_right
shallow_water_01 shallow_water_02 shallow_water_03 deep_water_01 deep_water_02 water_detail_ripple water_detail_wave water_foam_small
shore_top shore_bottom shore_left shore_right shore_inner_tl shore_inner_tr shore_inner_bl shore_inner_br shore_outer_tl shore_outer_tr shore_outer_bl shore_outer_br
wet_edge_top wet_edge_bottom wet_edge_left wet_edge_right foam_edge_top foam_edge_bottom foam_edge_left foam_edge_right
shallow_to_deep_top shallow_to_deep_bottom shallow_to_deep_left shallow_to_deep_right shallow_to_deep_inner_tl shallow_to_deep_inner_tr shallow_to_deep_inner_bl shallow_to_deep_inner_br shallow_to_deep_outer_tl shallow_to_deep_outer_tr shallow_to_deep_outer_bl shallow_to_deep_outer_br
cliff_top cliff_face cliff_bottom_shadow cliff_corner_outer_tl cliff_corner_outer_tr cliff_corner_outer_bl cliff_corner_outer_br cliff_corner_inner_tl cliff_corner_inner_tr cliff_corner_inner_bl cliff_corner_inner_br
dock_plank_center dock_edge_top dock_edge_bottom dock_edge_left dock_edge_right dock_end bridge_horizontal bridge_vertical bridge_corner_connection pier_post_tile dock_shadow_tile
pebble_overlay reed_edge_overlay shoreline_grass_overlay lily_pad_tile small_rock_water_edge mud_edge_overlay
""".split()


def test_complete_overworld_tileset_contains_all_required_png_tiles() -> None:
    if not (TILESET_ROOT / "overworld_tileset_complete_v01.json").exists():
        pytest.skip("legacy complete overworld tileset artifact was removed during basemap reset")
    metadata = json.loads((TILESET_ROOT / "overworld_tileset_complete_v01.json").read_text(encoding="utf-8"))
    names = {tile["name"] for tile in metadata["tiles"]}

    assert metadata["tile_size"] == [32, 32]
    assert metadata["godot_import"]["tilemap_ready"] is True
    assert names == set(REQUIRED_TILES)
    assert len(metadata["tiles"]) == 93

    for tile in metadata["tiles"]:
        path = ROOT / str(tile["path"]).replace("res://", "godot_fishing_aquarium/")
        assert path.exists(), tile["name"]
        assert Image.open(path).size == (32, 32)


def test_complete_overworld_tileset_atlas_is_godot_grid_aligned() -> None:
    if not (TILESET_ROOT / "overworld_tileset_complete_v01.json").exists():
        pytest.skip("legacy complete overworld tileset artifact was removed during basemap reset")
    metadata = json.loads((TILESET_ROOT / "overworld_tileset_complete_v01.json").read_text(encoding="utf-8"))
    atlas = ROOT / str(metadata["atlas_path"]).replace("res://", "godot_fishing_aquarium/")
    image = Image.open(atlas)

    assert image.size[0] == metadata["atlas_columns"] * 32
    assert image.size[1] % 32 == 0
    assert "shoreline_grass_sand_water" in metadata["terrain_sets"]
    assert "shallow_to_deep" in metadata["terrain_sets"]
    assert "cliff_high_wall" in metadata["terrain_sets"]
    assert "dock_bridge" in metadata["terrain_sets"]
