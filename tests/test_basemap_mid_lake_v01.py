import json
from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot_fishing_aquarium"
MAP = GODOT / "assets" / "maps" / "basemap_mid_lake_v01.json"
ATLAS = GODOT / "assets" / "tilesets" / "basemap_raw_atlas_v12_16px.png"
ATLAS_META = GODOT / "assets" / "tilesets" / "basemap_raw_atlas_v12_16px.json"
PROP_ATLAS = GODOT / "assets" / "props" / "basemap_props_v02.png"
PROP_META = GODOT / "assets" / "props" / "basemap_props_v02.json"
WATER_OVERLAY = GODOT / "assets" / "tilesets" / "basemap_water_overlay_v03.png"
GROUND_OVERLAY = GODOT / "assets" / "tilesets" / "basemap_ground_overlay_v01.png"
WATER_SHADER = GODOT / "assets" / "shaders" / "repeated_water_overlay.gdshader"
FISH_POOLS = GODOT / "assets" / "data" / "fish_pools_basemap_v01.json"
RENDERER = GODOT / "scripts" / "world" / "WorldTileMapRenderer.gd"
REGION_MAP = GODOT / "scripts" / "world" / "RegionMap.gd"
DATA_DB = GODOT / "scripts" / "data" / "DataDB.gd"
DEDICATED_SERVER = GODOT / "scripts" / "server" / "DedicatedServer.gd"
HOTSPOT_MANAGER = GODOT / "scripts" / "server" / "HotspotManager.gd"
SERVER_COLLISION = GODOT / "scripts" / "server" / "ServerCollision.gd"
MAIN = GODOT / "scripts" / "Main.gd"
RUNNER = ROOT / "tools" / "run_verification.py"
BASEMAP_RUNNER = ROOT / "tools" / "run_basemap_verification.py"
SHORELINE_QUALITY = ROOT / "tools" / "measure_shoreline_quality.py"
BASEMAP_REVIEW = ROOT / "tools" / "build_basemap_review_packet.py"
BASEMAP_REVIEW_REPORT = ROOT / "reports" / "basemap_review_packet.json"
BASEMAP_WINDOWED_SNAPSHOT_DIR = ROOT / "reports" / "basemap_windowed_snapshots"
SHORELINE_CANDIDATE = GODOT / "assets" / "tilesets" / "basemap_shoreline_transition_v01_16px.png"
SHORELINE_CANDIDATE_META = GODOT / "assets" / "tilesets" / "basemap_shoreline_transition_v01_16px.json"
SHORELINE_CANDIDATE_REPORT = ROOT / "reports" / "basemap_shoreline_transition_v01_report.json"
ATLAS_V12_REPORT = ROOT / "reports" / "basemap_raw_atlas_v12_report.json"
WATER_LIFE_REPORT = ROOT / "reports" / "basemap_water_life_report.json"
FISHING_ACCESS_REPORT = ROOT / "reports" / "basemap_fishing_access_report.json"
FISHING_ACCESS_OVERLAY = ROOT / "reports" / "basemap_fishing_access_overlay.png"
LANDMARK_PROPS_REPORT = ROOT / "reports" / "basemap_landmark_props_report.json"
FISHING_LANDMARKS_REPORT = ROOT / "reports" / "basemap_fishing_landmarks_report.json"
COMPLETION_AUDIT = ROOT / "reports" / "basemap_completion_audit.json"
VISUAL_REVIEW = ROOT / "reports" / "basemap_visual_review.json"
VISUAL_APPROVAL_TOOL = ROOT / "tools" / "record_basemap_visual_approval.py"
BASEMAP_RELEASE_MANIFEST = ROOT / "reports" / "basemap_release_manifest.json"
BASEMAP_VISUAL_APPROVAL_CHECKLIST = ROOT / "reports" / "basemap_visual_approval_checklist.json"
BASEMAP_VISUAL_APPROVAL_BOARD = ROOT / "reports" / "basemap_visual_approval_board.html"
BASEMAP_VISUAL_APPROVAL_BOARD_VALIDATION = ROOT / "reports" / "basemap_visual_approval_board_validation.json"


def test_promoted_basemap_contract() -> None:
    data = json.loads(MAP.read_text(encoding="utf-8"))
    assert data["map_role"] == "base_map"
    assert data["region"] == "base"
    assert data["tile_size"] == 16
    assert data["width"] >= 112
    assert data["height"] >= 64
    assert data["width"] * data["tile_size"] >= 1366
    assert data["height"] * data["tile_size"] >= 768
    assert data["tileset"] == "res://assets/tilesets/basemap_raw_atlas_v12_16px.png"
    assert [layer["name"] for layer in data["layers"]] == ["ground", "water_base", "shore_detail_overlay", "water_life_overlay"]
    assert len(data["water_zones"]) >= 2
    assert len(data["fishing_edges"]) >= 3
    assert data["props"]["atlas"] == "res://assets/props/basemap_props_v02.png"
    assert len(data["props"]["items"]) >= 60
    assert len(data["collision"]["solid_props"]) >= 40
    assert all(isinstance(item, dict) and {"x", "y"} <= set(item) for item in data["collision"]["solid_props"])


def test_basemap_atlas_is_godot_16px_raw_grid() -> None:
    atlas = Image.open(ATLAS)
    assert atlas.size == (256, 96)
    meta = json.loads(ATLAS_META.read_text(encoding="utf-8"))
    assert meta["tile_size"] == 16
    assert meta["columns"] == 16
    assert meta["rows"] == 6
    assert meta["margins"] == [0, 0]
    assert meta["separation"] == [0, 0]
    for name in ["grass_base", "path_base", "water_base_00", "grass_water_mask_15", "visible_fish_shadow"]:
        assert name in meta["tiles"]


def test_image_generated_shoreline_candidate_is_sliced_for_next_atlas_pass() -> None:
    atlas = Image.open(SHORELINE_CANDIDATE)
    assert atlas.size == (256, 16)
    meta = json.loads(SHORELINE_CANDIDATE_META.read_text(encoding="utf-8"))
    report = json.loads(SHORELINE_CANDIDATE_REPORT.read_text(encoding="utf-8"))
    assert meta["tile_size"] == 16
    assert meta["columns"] == 16
    assert meta["rows"] == 1
    assert len(meta["tiles"]) == 16
    assert meta["notes"].startswith("Candidate image-generated shoreline")
    assert report["tile_count"] == 16
    assert report["accepted_for_runtime"] is False


def test_v12_runtime_atlas_flattens_broad_fill_repetition() -> None:
    report = json.loads(ATLAS_V12_REPORT.read_text(encoding="utf-8"))
    assert report["output_atlas"] == "godot_fishing_aquarium/assets/tilesets/basemap_raw_atlas_v12_16px.png"
    assert report["accepted_for_runtime"] is True
    assert report["mean_seam_energy_after"] <= 0.05
    assert {"grass_base", "water_base_00", "water_base_07"} <= set(report["flattened_tiles"])


def test_basemap_ground_uses_conservative_raster_grass_variants() -> None:
    data = json.loads(MAP.read_text(encoding="utf-8"))
    tiles = json.loads(ATLAS_META.read_text(encoding="utf-8"))["tiles"]
    ground = next(layer["cells"] for layer in data["layers"] if layer["name"] == "ground")
    water = next(layer["cells"] for layer in data["layers"] if layer["name"] == "water_base")
    variant_ids = {
        tiles["grass_alt"],
        tiles["sparse_grass"],
        tiles["tall_grass"],
        tiles["flower_grass"],
        tiles["grass_var_08"],
        tiles["grass_var_09"],
        tiles["grass_var_10"],
    }
    painted_variants = 0
    for y, row in enumerate(ground):
        for x, value in enumerate(row):
            if int(water[y][x]) < 0 and int(value) in variant_ids:
                painted_variants += 1
    assert 400 <= painted_variants <= 1400


def test_basemap_tile_index_matches_fishing_detector_contract() -> None:
    data = json.loads(MAP.read_text(encoding="utf-8"))
    tiles = json.loads(ATLAS_META.read_text(encoding="utf-8"))["tiles"]
    tile_index = data["tile_index"]
    assert tile_index["water_a"] == tiles["water_base_00"]
    assert tile_index["water_b"] == tiles["water_base_01"]
    assert tile_index["shallow_water_base"] == tiles["water_base_00"]
    assert tile_index["deep_water_a"] == tiles["water_base_07"]
    assert tile_index["deep_water_base"] == tiles["water_base_07"]
    assert tile_index["shallow_water_transition"] == tiles["grass_water_mask_01"]
    assert tile_index["deep_water_transition"] == tiles["shallow_deep_mask_01"]
    water_tiles = set(data["collision"]["water_tiles"])
    assert {tiles[f"water_base_{i:02d}"] for i in range(16)} <= water_tiles
    assert {tiles[f"shallow_deep_mask_{i:02d}"] for i in range(16)} <= water_tiles


def test_basemap_water_layer_supports_overlay_material() -> None:
    data = json.loads(MAP.read_text(encoding="utf-8"))
    overlay = Image.open(WATER_OVERLAY)
    assert overlay.size == (256, 256)
    shader = WATER_SHADER.read_text(encoding="utf-8")
    assert "repeat_enable" in shader
    assert "overlay_strength" in shader
    assert "overlay_scroll_speed" in shader
    water_layer = next(layer for layer in data["layers"] if layer["name"] == "water_base")
    assert water_layer["material"] == "repeated_water_overlay"
    assert water_layer["overlay_texture"] == "res://assets/tilesets/basemap_water_overlay_v03.png"
    assert water_layer["overlay_world_scale"] == [256.0, 256.0]
    assert water_layer["overlay_scroll_speed"] == [0.003, 0.0015]
    water_tiles = set(data["collision"]["water_tiles"])
    painted_water = 0
    ground = next(layer for layer in data["layers"] if layer["name"] == "ground")
    for water_row, ground_row in zip(water_layer["cells"], ground["cells"]):
        for water_tile, ground_tile in zip(water_row, ground_row):
            if int(water_tile) >= 0:
                painted_water += 1
                assert int(water_tile) in water_tiles
                assert int(ground_tile) not in water_tiles
    assert painted_water >= 500


def test_basemap_ground_layer_uses_large_raster_overlay() -> None:
    data = json.loads(MAP.read_text(encoding="utf-8"))
    overlay = Image.open(GROUND_OVERLAY)
    assert overlay.size == (256, 256)
    ground_layer = next(layer for layer in data["layers"] if layer["name"] == "ground")
    assert ground_layer["material"] == "repeated_texture_overlay"
    assert ground_layer["overlay_texture"] == "res://assets/tilesets/basemap_ground_overlay_v01.png"
    assert ground_layer["overlay_world_scale"] == [256.0, 256.0]
    assert 0.18 <= float(ground_layer["overlay_strength"]) <= 0.35


def test_basemap_water_fill_stays_stable_while_overlay_carries_texture() -> None:
    data = json.loads(MAP.read_text(encoding="utf-8"))
    tiles = json.loads(ATLAS_META.read_text(encoding="utf-8"))["tiles"]
    water_layer = next(layer for layer in data["layers"] if layer["name"] == "water_base")
    painted = [int(value) for row in water_layer["cells"] for value in row if int(value) >= 0]
    counts = {tile_id: painted.count(tile_id) for tile_id in set(painted)}
    assert set(counts) == {tiles["water_base_00"], tiles["water_base_07"]}
    assert counts[tiles["water_base_00"]] >= 500
    assert counts[tiles["water_base_07"]] >= 100


def test_shore_detail_overlay_only_decorates_water_edges() -> None:
    data = json.loads(MAP.read_text(encoding="utf-8"))
    water = _water_cells(data)
    shore_overlay = next(layer["cells"] for layer in data["layers"] if layer["name"] == "shore_detail_overlay")
    decorated = set()
    for y, row in enumerate(shore_overlay):
        for x, value in enumerate(row):
            if int(value) >= 0:
                decorated.add((x, y))
    assert 90 <= len(decorated) <= 145
    assert decorated <= water
    for x, y in decorated:
        neighbors = {(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)}
        assert any(cell not in water for cell in neighbors)


def test_basemap_water_zones_resolve_to_fish_pools() -> None:
    data = json.loads(MAP.read_text(encoding="utf-8"))
    pools = json.loads(FISH_POOLS.read_text(encoding="utf-8"))["pools"]
    zone_pool_ids = {zone["fish_pool_id"] for zone in data["water_zones"]}
    assert zone_pool_ids <= set(pools)
    assert "base_lake_mixed" in zone_pool_ids
    assert "base_river_shallow" in zone_pool_ids
    for pool in zone_pool_ids:
        assert pools[pool]["visible_species"]
        assert pools[pool]["catch_species"]


def test_water_life_overlay_is_distributed_per_fish_pool_zone() -> None:
    data = json.loads(MAP.read_text(encoding="utf-8"))
    report = json.loads(WATER_LIFE_REPORT.read_text(encoding="utf-8"))
    overlay = next(layer["cells"] for layer in data["layers"] if layer["name"] == "water_life_overlay")
    total_visible = sum(1 for row in overlay for value in row if int(value) >= 0)
    assert total_visible == 26
    zones = {zone["zone_id"]: zone for zone in report["zones"]}
    assert set(zones) == {"base_lake_01", "base_river_01", "base_pond_01"}
    assert zones["base_lake_01"]["fish_pool_id"] == "base_lake_mixed"
    assert zones["base_river_01"]["fish_pool_id"] == "base_river_shallow"
    assert zones["base_pond_01"]["fish_pool_id"] == "base_pond_shallow"
    assert zones["base_lake_01"]["count"] >= 8
    assert zones["base_river_01"]["count"] >= 8
    assert zones["base_pond_01"]["count"] >= 8


def test_fishing_edges_match_water_zones_and_touch_water() -> None:
    data = json.loads(MAP.read_text(encoding="utf-8"))
    zones = {zone["id"]: zone for zone in data["water_zones"]}
    water = _water_cells(data)
    for edge in data["fishing_edges"]:
        zone = zones[edge["zone_id"]]
        bounds = zone["bounds_tiles"]
        for tile in edge["tiles"]:
            x, y = tile
            assert bounds["x"] <= x < bounds["x"] + bounds["w"] or zone["water_type"] == "river"
            assert bounds["y"] - 2 <= y < bounds["y"] + bounds["h"] + 3
            neighbors = {(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1), (x, y - 2), (x, y + 2)}
            assert neighbors & water, edge


def test_basemap_props_are_bottom_center_atlas_items() -> None:
    data = json.loads(MAP.read_text(encoding="utf-8"))
    atlas = Image.open(PROP_ATLAS)
    assert atlas.size == (208, 48)
    meta = json.loads(PROP_META.read_text(encoding="utf-8"))
    regions = data["props"]["atlas_regions"]
    assert regions == meta["atlas_regions"]
    for name in ["tree_round", "pine_small", "boulder", "dock_short", "reed_clump"]:
        assert name in regions
    assert data["prop_placement_contract"]["anchor"] == "bottom-center"
    assert data["prop_placement_contract"]["formula"] == "x = tile_x * 16 + 8; y = tile_y * 16 + 16; y_sort = y"
    for item in data["props"]["items"]:
        assert item["kind"] in regions
        assert item["position"][0] % 16 == 8
        assert item["position"][1] % 16 == 0
        assert item["y_sort"] == item["position"][1]


def test_field_prop_pass_uses_generated_prop_atlas_without_blocking_water_or_paths() -> None:
    data = json.loads(MAP.read_text(encoding="utf-8"))
    ground = next(layer["cells"] for layer in data["layers"] if layer["name"] == "ground")
    water = _water_cells(data)
    path_cells = {(x, y) for y, row in enumerate(ground) for x, value in enumerate(row) if 16 <= int(value) <= 31}
    field_items = [item for item in data["props"]["items"] if str(item.get("id", "")).startswith("field_prop_")]
    assert len(field_items) == 20
    for item in field_items:
        tile = (int(item["position"][0]) // 16, int(item["position"][1]) // 16 - 1)
        assert tile not in water
        assert tile not in path_cells


def test_landmark_prop_clusters_fill_lower_field_without_blocking_paths() -> None:
    data = json.loads(MAP.read_text(encoding="utf-8"))
    report = json.loads(LANDMARK_PROPS_REPORT.read_text(encoding="utf-8"))
    assert report["accepted_for_runtime"] is True
    assert report["added_props"] == 18
    assert report["added_solid_props"] >= 12
    assert {"southwest_grove", "southern_pine_line", "east_field_rocks"} <= set(report["clusters"])
    ground = next(layer["cells"] for layer in data["layers"] if layer["name"] == "ground")
    water = _water_cells(data)
    path_cells = {(x, y) for y, row in enumerate(ground) for x, value in enumerate(row) if 16 <= int(value) <= 31}
    landmark_items = [item for item in data["props"]["items"] if str(item.get("id", "")).startswith("landmark_prop_")]
    assert len(landmark_items) == 18
    assert max(int(item["position"][1]) for item in landmark_items) >= 800
    for item in landmark_items:
        tile = (int(item["position"][0]) // 16, int(item["position"][1]) // 16 - 1)
        assert tile not in water
        assert tile not in path_cells


def test_fishing_landmarks_mark_each_authored_fishing_edge() -> None:
    data = json.loads(MAP.read_text(encoding="utf-8"))
    report = json.loads(FISHING_LANDMARKS_REPORT.read_text(encoding="utf-8"))
    assert report["accepted_for_runtime"] is True
    assert report["added_props"] == 9
    assert report["added_solid_props"] == 3
    assert set(report["clusters"]) == {
        "east_pond_bank_marker",
        "south_lake_bank_marker",
        "south_river_bank_marker",
    }
    items = [item for item in data["props"]["items"] if str(item.get("id", "")).startswith("fishing_landmark_")]
    assert len(items) == 9
    by_cluster: dict[str, set[str]] = {}
    for item in items:
        by_cluster.setdefault(str(item["cluster"]), set()).add(str(item["kind"]))
    for cluster in report["clusters"]:
        assert by_cluster[cluster] == {"signpost", "dock_short", "reed_clump"}

    water = _water_cells(data)
    for item in items:
        tile = (int(item["position"][0]) // 16, int(item["position"][1]) // 16 - 1)
        if item["kind"] in {"dock_short", "reed_clump"}:
            assert tile in water
        else:
            assert tile not in water


def test_spawn_can_reach_every_fishing_edge() -> None:
    data = json.loads(MAP.read_text(encoding="utf-8"))
    tile_size = int(data["tile_size"])
    spawn = data["spawn"]
    start = (int(spawn[0] // tile_size), int(spawn[1] // tile_size))
    water = _water_cells(data)
    solid = {(int(item["x"]), int(item["y"])) for item in data["collision"]["solid_props"]}

    def walkable(cell: tuple[int, int]) -> bool:
        x, y = cell
        return 0 <= x < data["width"] and 0 <= y < data["height"] and cell not in water and cell not in solid

    reached = _flood(start, walkable)
    assert start in reached
    for edge in data["fishing_edges"]:
        targets = [tuple(tile) for tile in edge["tiles"]]
        assert any(target in reached for target in targets), edge


def test_fishing_access_report_covers_all_base_water_zones() -> None:
    report = json.loads(FISHING_ACCESS_REPORT.read_text(encoding="utf-8"))
    assert report["passed"] is True
    assert report["spawn_tile"] == [8, 34]
    assert FISHING_ACCESS_OVERLAY.exists()
    overlay = Image.open(FISHING_ACCESS_OVERLAY)
    assert overlay.size == (1792, 1024)
    edges = {edge["id"]: edge for edge in report["edges"]}
    assert set(edges) == {"south_lake_bank", "east_pond_bank", "south_river_bank"}
    assert edges["south_lake_bank"]["fish_pool_id"] == "base_lake_mixed"
    assert edges["east_pond_bank"]["fish_pool_id"] == "base_pond_shallow"
    assert edges["south_river_bank"]["fish_pool_id"] == "base_river_shallow"
    assert max(edge["distance_tiles"] for edge in edges.values()) <= 60


def _water_cells(data: dict) -> set[tuple[int, int]]:
    water_layer = next(layer["cells"] for layer in data["layers"] if layer["name"] == "water_base")
    meta = json.loads(ATLAS_META.read_text(encoding="utf-8"))
    tiles = meta["tiles"]
    water_ids = {tiles[f"water_base_{i:02d}"] for i in range(16)}
    water_ids |= {tiles[f"shallow_deep_mask_{i:02d}"] for i in range(16)}
    water = set()
    for y, row in enumerate(water_layer):
        for x, value in enumerate(row):
            if int(value) in water_ids:
                water.add((x, y))
    return water


def _flood(start: tuple[int, int], walkable) -> set[tuple[int, int]]:
    if not walkable(start):
        return set()
    seen = {start}
    frontier = [start]
    while frontier:
        x, y = frontier.pop()
        for next_cell in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
            if next_cell not in seen and walkable(next_cell):
                seen.add(next_cell)
                frontier.append(next_cell)
    return seen


def test_runtime_defaults_point_to_promoted_basemap() -> None:
    data = json.loads(MAP.read_text(encoding="utf-8"))
    main = MAIN.read_text(encoding="utf-8")
    renderer = RENDERER.read_text(encoding="utf-8")
    region_map = REGION_MAP.read_text(encoding="utf-8")
    data_db = DATA_DB.read_text(encoding="utf-8")
    dedicated_server = DEDICATED_SERVER.read_text(encoding="utf-8")
    hotspot_manager = HOTSPOT_MANAGER.read_text(encoding="utf-8")
    server_collision = SERVER_COLLISION.read_text(encoding="utf-8")
    assert 'const MAP_PATH := "res://assets/maps/basemap_mid_lake_v01.json"' in renderer
    assert '@export var map_path: String = "res://assets/maps/basemap_mid_lake_v01.json"' in region_map
    assert "fishery_overworld_tilemap_v26.json" not in region_map
    assert '"map_path": "res://assets/maps/basemap_mid_lake_v01.json"' in data_db
    assert f'"spawn": [{float(data["spawn"][0]):.1f}, {float(data["spawn"][1]):.1f}]' in data_db
    assert 'const SERVER_MAP_PATH := "res://assets/maps/basemap_mid_lake_v01.json"' in dedicated_server
    assert 'var map_path := "res://assets/maps/basemap_mid_lake_v01.json"' in hotspot_manager
    assert "basemap_mid_lake_v01.json" in server_collision
    assert "world tilemap should use the current image-generated basemap atlas" in main
    assert "basemap should render enough water_base cells" in main


def test_run_verification_tracks_basemap_gate() -> None:
    source = RUNNER.read_text(encoding="utf-8")
    assert "basemap_contract" in source
    assert "tests/test_basemap_mid_lake_v01.py" in source
    assert "basemap_preview_render" in source
    assert "render_dual_grid_map_preview.py" in source
    assert "basemap_shoreline_quality" in source
    assert "measure_shoreline_quality.py" in source
    assert "basemap_fishing_access" in source
    assert "build_basemap_fishing_access_report.py" in source
    assert "basemap_visual_review" in source
    assert "build_basemap_visual_review.py" in source
    assert "basemap_completion_audit" in source
    assert "build_basemap_completion_audit.py" in source
    assert "basemap_review_packet" in source
    assert "build_basemap_review_packet.py" in source


def test_basemap_verification_runner_is_dedicated_to_current_map_gate() -> None:
    source = BASEMAP_RUNNER.read_text(encoding="utf-8")
    assert "basemap_verification_summary.json" in source
    assert "tests/test_basemap_mid_lake_v01.py" in source
    assert "render_dual_grid_map_preview.py" in source
    assert "measure_shoreline_quality.py" in source
    assert "build_basemap_fishing_access_report.py" in source
    assert "build_basemap_visual_review.py" in source
    assert "build_basemap_completion_audit.py" in source
    assert "build_basemap_review_packet.py" in source
    assert "basemap_release_manifest" in source
    assert "build_basemap_release_manifest.py" in source
    assert "basemap_visual_approval_checklist" in source
    assert "build_basemap_visual_approval_checklist.py" in source
    assert "basemap_visual_approval_board" in source
    assert "build_basemap_visual_approval_board.py" in source
    assert "basemap_visual_approval_board_validation" in source
    assert "validate_basemap_visual_approval_board.py" in source
    assert "--tilemap-smoke" in source
    assert "--walkability-rule-smoke" in source
    assert "--fishing-hotspot-smoke" in source
    assert "--tilemap-region-snapshot-smoke" in source
    assert "VerifyDualGridPrototype.gd" in source
    assert "runpod_start_preflight" not in source
    assert "godot_region_map_runtime_smoke" not in source


def test_shoreline_quality_tool_targets_current_basemap() -> None:
    source = SHORELINE_QUALITY.read_text(encoding="utf-8")
    assert 'MAP_DIR / "basemap_mid_lake_v01.json"' in source
    assert "shore_detail_overlay" in source
    assert "fishery_overworld_tilemap_v31.json" not in source


def test_basemap_review_packet_summarizes_current_map() -> None:
    assert BASEMAP_REVIEW.exists()
    assert BASEMAP_REVIEW_REPORT.exists()
    report = json.loads(BASEMAP_REVIEW_REPORT.read_text(encoding="utf-8"))
    assert report["map"] == "godot_fishing_aquarium/assets/maps/basemap_mid_lake_v01.json"
    assert report["preview"] == "reports/basemap_mid_lake_preview_v01.png"
    assert "reports/basemap_windowed_snapshots/02_basemap_lake.png" in report["windowed_snapshots"]
    assert report["tileset"] == "res://assets/tilesets/basemap_raw_atlas_v12_16px.png"
    assert [layer["name"] for layer in report["layers"]] == ["ground", "water_base", "shore_detail_overlay", "water_life_overlay"]
    assert {zone["id"] for zone in report["water_zones"]} == {"base_lake_01", "base_river_01", "base_pond_01"}
    assert report["quality"]["shoreline"]["passed"] is True
    assert report["completion_audit"]["result"] == "REVIEW_READY"


def test_basemap_release_manifest_collects_current_release_candidate() -> None:
    report = json.loads(BASEMAP_RELEASE_MANIFEST.read_text(encoding="utf-8"))
    assert report["status"] == "REVIEW_READY"
    assert report["map"] == "godot_fishing_aquarium/assets/maps/basemap_mid_lake_v01.json"
    assert report["assets"]["terrain_atlas_file"] == "godot_fishing_aquarium/assets/tilesets/basemap_raw_atlas_v12_16px.png"
    assert report["assets"]["water_overlay"] == "godot_fishing_aquarium/assets/tilesets/basemap_water_overlay_v03.png"
    assert report["counts"]["props"] == 63
    assert report["counts"]["solid_props"] == 41
    assert report["counts"]["fishing_landmarks"] == 9
    assert report["quality"]["verification_passed"] is True
    assert report["quality"]["completion_result"] == "REVIEW_READY"
    assert report["quality"]["visual_approval"] == "REVIEW"
    assert "record_basemap_visual_approval.py" in report["approval_command"]
    assert report["reports"]["visual_approval_checklist"] == "reports/basemap_visual_approval_checklist.md"
    assert report["reports"]["visual_approval_board"] == "reports/basemap_visual_approval_board.html"
    assert report["reports"]["visual_approval_board_validation"] == "reports/basemap_visual_approval_board_validation.md"


def test_basemap_visual_approval_checklist_points_to_current_snapshots() -> None:
    report = json.loads(BASEMAP_VISUAL_APPROVAL_CHECKLIST.read_text(encoding="utf-8"))
    assert report["status"] == "READY"
    assert report["contact_sheet"] == "reports/basemap_visual_review_contact.png"
    keys = {item["key"] for item in report["checklist"]}
    assert {
        "overall_read",
        "water_and_shore",
        "fishing_points",
        "fish_zone_hint",
        "spawn_route",
        "hud_not_blocking",
    } <= keys
    assert report["missing"] == []
    assert "record_basemap_visual_approval.py --approve" in report["approve_command"]
    assert "record_basemap_visual_approval.py --reject" in report["reject_command"]


def test_basemap_visual_approval_board_embeds_review_images_and_commands() -> None:
    source = BASEMAP_VISUAL_APPROVAL_BOARD.read_text(encoding="utf-8")
    assert "Basemap Visual Approval Board" in source
    assert "basemap_visual_review_contact.png" in source
    assert "basemap_windowed_snapshots/02_basemap_full.png" in source
    assert "basemap_windowed_snapshots/02_basemap_lake.png" in source
    assert "basemap_windowed_snapshots/02_basemap_pond.png" in source
    assert "basemap_windowed_snapshots/02_basemap_spawn_path.png" in source
    assert "record_basemap_visual_approval.py --approve" in source
    assert "record_basemap_visual_approval.py --reject" in source


def test_basemap_visual_approval_board_validation_checks_images() -> None:
    report = json.loads(BASEMAP_VISUAL_APPROVAL_BOARD_VALIDATION.read_text(encoding="utf-8"))
    assert report["passed"] is True
    assert report["failures"] == []
    by_src = {item["src"]: item["size"] for item in report["images"]}
    assert by_src["basemap_visual_review_contact.png"][0] >= 1200
    assert by_src["basemap_windowed_snapshots/02_basemap_full.png"] == [1366, 768]
    assert by_src["basemap_windowed_snapshots/02_basemap_lake.png"] == [1366, 768]
    assert by_src["basemap_windowed_snapshots/02_basemap_pond.png"] == [1366, 768]
    assert by_src["basemap_windowed_snapshots/02_basemap_spawn_path.png"] == [1366, 768]


def test_basemap_completion_audit_is_review_ready_with_no_hard_failures() -> None:
    report = json.loads(COMPLETION_AUDIT.read_text(encoding="utf-8"))
    assert report["result"] == "REVIEW_READY"
    assert report["hard_failures"] == []
    statuses = {item["key"]: item["status"] for item in report["items"]}
    for key in [
        "runtime_map",
        "viewport_coverage",
        "layer_contract",
        "image_generated_atlas",
        "water_overlay",
        "shoreline_quality",
        "fish_pool_zones",
        "water_life",
        "fishing_access",
        "prop_dressing",
        "windowed_snapshots",
        "visual_review_packet",
    ]:
        assert statuses[key] == "PASS"
    assert statuses["visual_approval"] == "REVIEW"


def test_basemap_visual_approval_requires_explicit_fresh_record() -> None:
    source = VISUAL_APPROVAL_TOOL.read_text(encoding="utf-8")
    assert "--approve" in source
    assert "--reject" in source
    assert "--reviewer" in source
    assert "--note" in source
    assert "basemap_visual_approval.json" in source
    assert "VISUAL_REVIEW_READY" in source
    assert "stale snapshots" in source
    assert "refresh_reports" in source
    assert "build_basemap_completion_audit.py" in source
    assert "build_basemap_release_manifest.py" in source
    assert "build_basemap_visual_approval_board.py" in source
    assert "validate_basemap_visual_approval_board.py" in source


def test_windowed_basemap_snapshots_cover_default_viewport() -> None:
    assert BASEMAP_WINDOWED_SNAPSHOT_DIR.exists()
    expected = {
        "02_basemap_full.png",
        "02_basemap_lake.png",
        "02_basemap_pond.png",
        "02_basemap_spawn_path.png",
    }
    existing = {path.name for path in BASEMAP_WINDOWED_SNAPSHOT_DIR.glob("*.png")}
    assert expected <= existing
    for name in expected:
        image = Image.open(BASEMAP_WINDOWED_SNAPSHOT_DIR / name)
        assert image.size == (1366, 768)
        grey_void = 0
        for r, g, b, _a in image.convert("RGBA").getdata():
            if abs(r - g) <= 2 and abs(g - b) <= 2 and 70 <= r <= 100:
                grey_void += 1
        assert grey_void <= 2500


def test_visual_review_packet_has_no_off_map_void_failures() -> None:
    report = json.loads(VISUAL_REVIEW.read_text(encoding="utf-8"))
    assert report["result"] == "VISUAL_REVIEW_READY"
    assert report["hard_failures"] == []
    assert all(snapshot["mtime"] >= report["map_mtime"] for snapshot in report["snapshots"])
    statuses = {check["key"]: check["status"] for check in report["checks"]}
    assert statuses["snapshot_freshness"] == "PASS"
    assert statuses["no_off_map_void"] == "PASS"
