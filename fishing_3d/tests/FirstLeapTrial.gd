extends "res://tools/CheckedTree.gd"
## CI: (?m)^FIRST_LEAP: \d+ checks, 0 failures$
## The fish that leaps is made before its first leap, once, and stays unseen;
## and plants made for the water's mirror leave the player's view alone.

const Splash := preload("res://maps/photoreal/Splash.gd")
const MirrorOnly := preload("res://maps/MirrorOnly.gd")
const LEAF := preload("res://maps/photoreal/TreeScan.gdshader")
var checks := 0
var failures := 0


func _initialize() -> void: run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FIRST_LEAP_FAIL ", what)


func driver() -> MeshInstance3D:
	var one := MeshInstance3D.new()
	one.mesh = SphereMesh.new()
	one.scale = Vector3(.1, .12, .3)
	one.visible = false
	one.add_child(Splash.make_rise_fish())
	root.add_child(one)
	return one


func bodies(under: Node) -> Array: return under.find_children("Body", "MeshInstance3D", true, false)


func leap() -> void:
	var early := driver()
	var fish: Node3D = early.get_child(0)
	await process_frame
	check(fish.leaper() >= 0, "a fish is chosen before anything is made")
	check(bodies(early).is_empty(), "nothing is made by being asked")
	fish.make_ready()
	check(bodies(early).size() == 1, "the fish is made ahead of the leap")
	check(not bodies(early)[0].is_visible_in_tree(), "and stays unseen")
	check(fish.leaper() == -1, "no second fish is asked for")
	fish.make_ready()
	early.visible = true
	await process_frame
	await process_frame
	check(bodies(early).size() == 1 and bodies(early)[0].is_visible_in_tree(), "the leap shows that one fish")
	# A leap before the files are in makes its own, as it always did.
	var late := driver()
	late.visible = true
	await process_frame
	await process_frame
	check(bodies(late).size() == 1, "an early leap still makes its fish")
	late.get_child(0).make_ready()
	check(bodies(late).size() == 1, "and it is not made twice")
	early.queue_free()
	late.queue_free()


func plant(place: Node3D, only: bool, layer: int) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	node.multimesh = MultiMesh.new()
	node.multimesh.mesh = QuadMesh.new()
	node.material_override = ShaderMaterial.new()
	node.material_override.shader = LEAF
	if only: node.material_override.set_shader_parameter("mirror_only", true)
	node.layers = layer
	place.add_child(node)
	return node


func mirror() -> void:
	var place := Node3D.new()
	root.add_child(place)
	var water := Camera3D.new()
	water.cull_mask = 1
	var eye := Camera3D.new()
	place.add_child(water)
	place.add_child(eye)
	var shared := plant(place, false, 1)
	var before := eye.cull_mask
	check(MirrorOnly.part(place, water, eye) == 0 and water.cull_mask == 1 and eye.cull_mask == before, "a place without such plants is left alone")
	var below := plant(place, true, 1)
	var near := plant(place, true, 4)
	var bare := MeshInstance3D.new()
	place.add_child(bare)
	check(MirrorOnly.part(place, water, eye) == 1, "only what stands for the mirror moves")
	check(water.cull_mask & below.layers != 0 and eye.cull_mask & below.layers == 0, "the mirror sees it, the eye does not")
	check(water.cull_mask & shared.layers != 0 and eye.cull_mask & shared.layers != 0, "both still see the rest")
	check(near.layers == 4 and bare.layers == 1, "other layers are kept")
	check(MirrorOnly.part(place, water, eye) == 0 and water.cull_mask & below.layers != 0, "a second pass changes nothing")
	place.queue_free()


func run() -> void:
	await leap()
	mirror()
	await process_frame
	print("FIRST_LEAP: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
