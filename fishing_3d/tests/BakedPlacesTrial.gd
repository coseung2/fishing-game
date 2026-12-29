extends "res://tools/CheckedTree.gd"
## CI: (?m)^BAKED_PLACES_TRIAL: [1-9]\d* checks, 0 failures$
## Every place's baked file (maps/Baked.gd) is there, whole, and made from the
## sources as they are now. An exported game trusts these files.

const Baked := preload("res://maps/Baked.gd")
const MapCatalog := preload("res://maps/MapCatalog.gd")

# A current source key alone does not prove the expensive parts were recorded.
const ARRIVAL_PARTS := {
	"amazon_blackwater": ["bank_trees_0", "shrubs_0", "thicket_0", "floor_plants_0"],
	"casimbu_riffle": ["crevice_shrubs_0", "ridge_field_0", "rapids_bed_0"],
	"cypress_bayou": ["cypress_yoyo_0", "cypress_forest_floor_0", "cypress_duck_geometry_0"],
	"estuary_breakwater": ["harbour_letters_0", "harbour_forest_floor_0", "harbour_strand_foam_0", "harbour_strand_foam_1", "harbour_shop_preflight_0", "harbour_shop_plan_0"],
	"fuji_lake": ["island_cover_0", "wood_seats_0", "wood_cover_0", "headland_wood_0", "headland_seats_0", "headland_cover_0", "hill_wood_0"],
	"jeju_rocks": ["gap_floor_0", "jeju_field_grass_layout_0", "jeju_boundary_gravel_layout_0", "jeju_fracture_gravel_layout_0",
		"jeju_island_seated_trees_11_0", "jeju_island_seated_trees_23_0", "jeju_island_seated_trees_37_0"],
	"mist_valley": ["falls_massif_0", "falls_contacts_0", "pavilion_0", "log_bridge_0"],
	"tidal_flat": ["nets_0", "near_0", "worm_sites_0", "outer_layout_0", "spill_shades_0"],
}

var checks := 0
var failures := 0


func check(ok: bool, words: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", words)


func _initialize() -> void:
	var keys := Baked.keys()
	check(keys.size() == MapCatalog.PLACES.size(), "one valid fingerprint for each map")
	check(not FileAccess.file_exists(Baked.DIR + "keys.json"), "no legacy shared key manifest")
	for place: Dictionary in MapCatalog.PLACES:
		check(FileAccess.file_exists(Baked.key_path_of(place.id)), "%s has its own key" % place.id)
		check(Baked.stored_key(place.id) == keys.get(place.id, "") and keys.get(place.id, "") == Baked.key_of(place.id, place.script),
			"%s has changed since it was baked: run tools/BakePlaces.gd" % place.id)
		var parts := Baked.read(place.id)
		check(parts.has("ground_0") and (parts.get("ground_0", []) as Array).size() == Mesh.ARRAY_MAX
			and not (parts.ground_0[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty(), "%s keeps its ground" % place.id)
		for part: String in ARRIVAL_PARTS.get(place.id, []):
			check(parts.has(part), "%s is missing %s: run tools/BakePlaces.gd" % [place.id, part])
	var lake := Baked.read("sanbit_reservoir")
	check(lake.has("hills_0") and lake.has("stones_0"), "the reservoir keeps its hills and stones")
	for row: Array in lake.stones_0.rows:
		if (row[3] as PackedFloat32Array).size() != int(row[2]) * 16:
			check(false, "a tile of stones is cut short")
			break
	# Exercise the writer and loader on disposable tiny inputs, not real map files.
	_test_independent_keys()
	# What has not been baked is worked out, and a second one is another part.
	var bake := Baked.new()
	bake.parts = {"thing_0": 7}
	check(bake.keep("thing", func() -> int: return 1) == 7, "a baked part is read")
	check(bake.keep("thing", func() -> int: return 1) == 1, "the next of its name is worked out")
	print("BAKED_PLACES_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _test_independent_keys() -> void:
	var dir := "user://baked_key_trial_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	if DirAccess.dir_exists_absolute(dir):
		check(false, "refuse preexisting test directory")
		return
	var a := "key_trial_a"
	var b := "key_trial_b"
	var script_a := "res://tests/BakedPlacesTrial.gd"
	var script_b := "res://tools/BakePlaces.gd"
	var key_a := Baked.key_of(a, script_a)
	var key_b := Baked.key_of(b, script_b)
	check(key_a != key_b, "fixture uses distinguishable source keys")
	check(Baked.write(a, script_a, {"probe_0": 7}, dir) > 0, "write first map")
	var a_bin := FileAccess.get_file_as_bytes(Baked.path_of(a, dir))
	var a_key := FileAccess.get_file_as_bytes(Baked.key_path_of(a, dir))
	check(Baked.write(b, script_b, {"probe_0": 9}, dir) > 0, "write second map")
	check(FileAccess.get_file_as_bytes(Baked.path_of(a, dir)) == a_bin and FileAccess.get_file_as_bytes(Baked.key_path_of(a, dir)) == a_key, "second map keeps both first-map files")
	var b_bin := FileAccess.get_file_as_bytes(Baked.path_of(b, dir))
	var b_key := FileAccess.get_file_as_bytes(Baked.key_path_of(b, dir))
	check(Baked.keys(dir) == {a: key_a, b: key_b}, "independent keys inventoried")
	check(not FileAccess.file_exists(dir.path_join("keys.json")), "writing either map creates no shared manifest")
	check(Baked.for_place(a, script_a, dir).parts == {"probe_0": 7}, "matching key loads its own binary")
	check(Baked.for_place(a, script_b, dir).parts.is_empty(), "changed sources reject old binary")
	check(Baked.for_place(a, "res://absent_export_source.gd", dir).parts == {"probe_0": 7}, "packaged binary accepted with valid key and no source")
	check(Baked.write(a, script_b, {"probe_0": 11}, dir) > 0, "update only the first map")
	check(FileAccess.get_file_as_bytes(Baked.path_of(b, dir)) == b_bin and FileAccess.get_file_as_bytes(Baked.key_path_of(b, dir)) == b_key, "updating first map preserves second map bytes")
	check(Baked.for_place(a, script_b, dir).parts == {"probe_0": 11}, "updated matching key loads new binary")
	check(Baked.for_place(a, script_a, dir).parts.is_empty(), "old source fingerprint no longer accepted")
	Baked.recording = true
	check(Baked.for_place(a, script_b, dir).parts.is_empty(), "recording still builds from scratch")
	Baked.recording = false
	DirAccess.remove_absolute(Baked.key_path_of(a, dir))
	check(Baked.stored_key(a, dir).is_empty() and not Baked.keys(dir).has(a), "missing key excluded from inventory")
	check(Baked.for_place(a, script_b, dir).parts.is_empty(), "missing key rejects source bake")
	check(Baked.for_place(a, "res://absent_export_source.gd", dir).parts.is_empty(), "missing key rejects exported bake")
	var malformed := FileAccess.open(Baked.key_path_of(a, dir), FileAccess.WRITE)
	if malformed != null:
		malformed.store_line("-" + "f".repeat(63))
		malformed.close()
	check(Baked.stored_key(a, dir).is_empty() and Baked.for_place(a, script_b, dir).parts.is_empty(), "malformed digest rejected")
	check(Baked.for_place(b, script_b, dir).parts == {"probe_0": 9}, "second map still reads correctly")
	for filename: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(filename))
	DirAccess.remove_absolute(dir)
	check(not DirAccess.dir_exists_absolute(dir), "removed only the test fixture")
