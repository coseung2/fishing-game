extends SceneTree

const WorldTileMapRendererScript := preload("res://scripts/world/WorldTileMapRenderer.gd")
const RegionMapScript := preload("res://scripts/world/RegionMap.gd")
const MAP_PATH := "res://assets/maps/lake_source_testmap_v01.json"


func _initialize() -> void:
	var renderer := WorldTileMapRendererScript.new()
	root.add_child(renderer)
	if not renderer.setup_for_path(MAP_PATH):
		push_error("VerifyLakeSourceTestmap: renderer failed to load %s" % MAP_PATH)
		quit(1)
		return
	var stats := renderer.stats()
	if int(stats.get("layers", 0)) < 4:
		push_error("VerifyLakeSourceTestmap: expected at least 4 layers, got %s" % stats)
		quit(1)
		return
	if int(stats.get("painted_cells", 0)) < 180:
		push_error("VerifyLakeSourceTestmap: expected enough painted cells, got %s" % stats)
		quit(1)
		return
	var data := renderer.get_map_data()
	if int(data.get("tile_size", 0)) != 64:
		push_error("VerifyLakeSourceTestmap: expected tile_size 64")
		quit(1)
		return
	if String(data.get("map_role", "")) != "visual_testmap":
		push_error("VerifyLakeSourceTestmap: expected visual_testmap role")
		quit(1)
		return

	var region_tile_renderer := WorldTileMapRendererScript.new()
	var region := RegionMapScript.new()
	region.inject_renderers(region_tile_renderer, null, null)
	root.add_child(region)
	if not region.setup_from_entry({"key": "lake_source_test", "map_path": MAP_PATH, "spawn": data.get("spawn", [0, 0])}):
		push_error("VerifyLakeSourceTestmap: RegionMap setup failed")
		quit(1)
		return
	var detector_stats: Dictionary = region.stats().get("detector", {})
	if int(detector_stats.get("water_cells", 0)) < 40:
		push_error("VerifyLakeSourceTestmap: expected enough water cells, got %s" % detector_stats)
		quit(1)
		return
	var spawn_array: Array = data.get("spawn", [0, 0])
	if not region.is_walkable(Vector2(float(spawn_array[0]), float(spawn_array[1]))):
		push_error("VerifyLakeSourceTestmap: spawn should be walkable")
		quit(1)
		return
	print("VerifyLakeSourceTestmap: PASS %s" % stats)
	region.free()
	region_tile_renderer.free()
	renderer.free()
	quit(0)
