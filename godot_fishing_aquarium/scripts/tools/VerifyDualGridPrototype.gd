extends SceneTree

const WorldTileMapRendererScript := preload("res://scripts/world/WorldTileMapRenderer.gd")
const WorldPropRendererScript := preload("res://scripts/world/WorldPropRenderer.gd")
const RegionMapScript := preload("res://scripts/world/RegionMap.gd")
const MAP_PATH := "res://assets/maps/basemap_mid_lake_v01.json"


func _initialize() -> void:
	var renderer := WorldTileMapRendererScript.new()
	root.add_child(renderer)
	var ok := renderer.setup_for_path(MAP_PATH)
	if not ok:
		push_error("VerifyDualGridPrototype: renderer failed to load %s" % MAP_PATH)
		quit(1)
		return
	var stats := renderer.stats()
	if int(stats.get("layers", 0)) < 2:
		push_error("VerifyDualGridPrototype: expected at least 2 layers, got %s" % stats)
		quit(1)
		return
	if int(stats.get("painted_cells", 0)) <= 0:
		push_error("VerifyDualGridPrototype: no painted cells, got %s" % stats)
		quit(1)
		return
	var water_layer := renderer.get_node_or_null("water_base")
	if water_layer == null:
		push_error("VerifyDualGridPrototype: expected water_base TileMapLayer")
		quit(1)
		return
	if water_layer.material == null:
		push_error("VerifyDualGridPrototype: expected repeated water overlay material on water_base")
		quit(1)
		return
	var data := renderer.get_map_data()
	if int(data.get("tile_size", 0)) != 16:
		push_error("VerifyDualGridPrototype: expected tile_size 16, got %s" % data.get("tile_size", null))
		quit(1)
		return
	if data.get("water_zones", []).size() < 2:
		push_error("VerifyDualGridPrototype: expected water zone data")
		quit(1)
		return
	if String(data.get("map_role", "")) != "base_map":
		push_error("VerifyDualGridPrototype: expected promoted base_map role")
		quit(1)
		return
	var props := WorldPropRendererScript.new()
	root.add_child(props)
	if not props.setup(data):
		push_error("VerifyDualGridPrototype: prop renderer failed to load base map props")
		quit(1)
		return
	var prop_stats := props.stats()
	if int(prop_stats.get("props", 0)) < 12:
		push_error("VerifyDualGridPrototype: expected at least 12 props, got %s" % prop_stats)
		quit(1)
		return
	var region_tile_renderer := WorldTileMapRendererScript.new()
	var region_prop_renderer := WorldPropRendererScript.new()
	var region := RegionMapScript.new()
	region.inject_renderers(region_tile_renderer, region_prop_renderer, null)
	root.add_child(region)
	if not region.setup_from_entry({"key": "base", "map_path": MAP_PATH, "spawn": data.get("spawn", [0, 0])}):
		push_error("VerifyDualGridPrototype: RegionMap failed to setup")
		quit(1)
		return
	var collision_stats: Dictionary = region.collision_stats()
	var region_stats: Dictionary = region.stats()
	var detector_stats: Dictionary = region_stats.get("detector", {})
	if int(detector_stats.get("water_cells", 0)) < 100:
		push_error("VerifyDualGridPrototype: FishingDetector did not index enough water cells: %s" % detector_stats)
		quit(1)
		return
	if int(collision_stats.get("water_cells", 0)) < 100:
		push_error("VerifyDualGridPrototype: RegionMap collision water index is too small: %s" % collision_stats)
		quit(1)
		return
	if int(collision_stats.get("solid_props", 0)) < 10:
		push_error("VerifyDualGridPrototype: RegionMap did not index solid props: %s" % collision_stats)
		quit(1)
		return
	var spawn_array: Array = data.get("spawn", [0, 0])
	if not region.is_walkable(Vector2(float(spawn_array[0]), float(spawn_array[1]))):
		push_error("VerifyDualGridPrototype: spawn should be walkable")
		quit(1)
		return
	print("VerifyDualGridPrototype: PASS %s" % stats)
	region_tile_renderer.free()
	region_prop_renderer.free()
	region.free()
	props.free()
	renderer.free()
	quit(0)
