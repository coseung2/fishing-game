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
	"cypress_bayou": ["cypress_yoyo_0", "cypress_forest_floor_0"],
	"estuary_breakwater": ["harbour_letters_0", "harbour_forest_floor_0", "harbour_fishery_AuctionHall_0"],
	"jeju_rocks": ["gap_floor_0"],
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
	for place: Dictionary in MapCatalog.PLACES:
		check(keys.get(place.id, "") == Baked.key_of(place.id, place.script),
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
	# What has not been baked is worked out, and a second one is another part.
	var bake := Baked.new()
	bake.parts = {"thing_0": 7}
	check(bake.keep("thing", func() -> int: return 1) == 7, "a baked part is read")
	check(bake.keep("thing", func() -> int: return 1) == 1, "the next of its name is worked out")
	print("BAKED_PLACES_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
