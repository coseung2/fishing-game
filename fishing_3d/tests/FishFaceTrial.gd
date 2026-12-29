extends "res://tools/CheckedTree.gd"
## CI: (?m)^Fish faces: 34 species, \d+ checks, 0 failures$
## A fish with a jaw breathes, fights and gasps in its own way, leaves the
## line where it is tied, and never touches the random numbers.
## Headless: --script tests/FishFaceTrial.gd
const Specimen := preload("res://Specimen.gd")
## The reservoir's own are the first rows of the catalog, up to this one.
const JAWED := 34
const LAST := "sarcocheilichthys_variegatus_wakiyae"
## Two joints to a barbel, on both sides. Kept here, not read from the
## measurements, so that a barbel lost from both is noticed.
const BARBELS := {"mid_latitude_carp": 8, "mid_latitude_catfish": 8, "julmolgae": 4, "nuchi": 4, "chammolgai": 4,
	"tanakia_lanceolata": 4, "tanakia_koreensis": 4, "acheilognathus_yamatsutae": 4, "dongjagae": 16,
	"misgurnus_anguillicaudatus": 20, "misgurnus_mizolepis": 20, "hemibarbus_longirostris": 4, "beodeulmaechi": 4,
	"pseudogobio_esocinus": 4, "sarcocheilichthys_variegatus_wakiyae": 4}
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FISH_FACE_FAIL: " + what)


func _turn(fish: Specimen, bone: String) -> float:
	var at := fish._skeleton.find_bone(bone)
	return fish._skeleton.get_bone_rest(at).basis.get_rotation_quaternion().angle_to(fish._skeleton.get_bone_pose_rotation(at))


## The widest each part goes in four seconds of one temper.
func _widest(fish: Specimen, temper: StringName) -> Dictionary:
	fish.feel(temper)
	for i in 120: fish.face.live(1. / 60.)
	var most := {"jaw": 0.0, "gill_L": 0.0, "gill_R": 0.0, "slip": 0.0, "together": 0.0}
	for i in 240:
		fish.face.live(1. / 60.)
		fish._player.advance(1. / 60.)
		for part in ["jaw", "gill_L", "gill_R"]: most[part] = maxf(most[part], _turn(fish, part))
		most.together = maxf(most.together, absf(_turn(fish, "gill_L") - _turn(fish, "gill_R")))
		var lip: Vector3 = fish._model.transform * (fish._skeleton.transform * fish._skeleton.get_bone_global_pose(fish._lip).origin)
		most.slip = maxf(most.slip, lip.distance_to(Specimen.HOOK))
	return most


func _run() -> void:
	var catalog: Array = JSON.parse_string(FileAccess.get_file_as_string("res://catalog.json"))
	_check(catalog[JAWED - 1].species_id == LAST, "the catalog's first rows are the reservoir's")
	var found := 0
	var plain := 0
	for id in catalog.size():
		var species: String = catalog[id].species_id
		if id >= JAWED and plain >= 3: continue
		var fish := Specimen.new()
		root.add_child(fish)
		seed(77)
		var expected := randi()
		seed(77)
		fish.setup(id, float(catalog[id].nominal_cm))
		if id >= JAWED:
			plain += 1
			_check(fish.face == null and not fish.is_processing(), species + " has no jaw and costs nothing")
			fish.feel(&"held") # Must be harmless.
			fish.free()
			continue
		found += 1
		_check(fish.face != null, species + " has a face")
		_check(fish.face._barbels.size() == BARBELS.get(species, 0), species + " barbels")
		var calm := _widest(fish, &"calm")
		var fight := _widest(fish, &"fight")
		var held := _widest(fish, &"held")
		_check(randi() == expected, species + " draws no random number")
		_check(calm.jaw > .04 and calm.jaw < .16, species + " breathes quietly in the water")
		_check(calm.gill_L > .06 and calm.gill_L < .16, species + " opens its gill covers a little")
		_check(fight.jaw > calm.jaw, species + " fights with its mouth open")
		_check(held.jaw > calm.jaw * 2.0 and held.gill_L > calm.gill_L * 1.4, species + " gasps in the air")
		_check(held.jaw < .7 and held.gill_L < .45, species + " never gapes past what the model bears")
		for state in [calm, fight, held]:
			_check(state.together < .001, species + " covers open together")
			_check(state.slip < .001, species + " line leaves the mouth")
		var body: MeshInstance3D = fish._skeleton.find_child("Body", true, false)
		var inside := {}
		var marks: PackedVector2Array = body.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
		for mark in marks: inside[snappedf(mark.x, .5)] = true
		_check(inside.has(0.) and inside.has(.5) and inside.has(1.), species + " has skin, a mouth and gills")
		fish.free()
	_check(found == JAWED, "every fish of the reservoir has a face")
	for id in JAWED: # The young of two kinds are models of their own.
		if not catalog[id].has("young_model"): continue
		var young := Specimen.new()
		root.add_child(young)
		young.setup(id, float(catalog[id].nominal_cm) * .6)
		_check(young.face != null, catalog[id].species_id + " young has a face")
		young.free()
	print("Fish faces: %d species, %d checks, %d failures" % [found, checks, failures])
	quit(0 if failures == 0 else 1)
