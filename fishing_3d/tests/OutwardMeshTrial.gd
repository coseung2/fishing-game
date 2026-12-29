extends "res://tools/CheckedTree.gd"
## CI: (?m)^OUTWARD_MESH_TRIAL: [1-9]\d* checks, 0 failures$
## Meshes made in code show their outside: a closed one, summed face by face,
## holds a positive volume, and its normals stand on the side it shows. Wound
## the other way a post shows its far wall from within and is lit backwards.

const MapBase := preload("res://maps/MapBase.gd")
const Props := preload("res://assets/Props.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("OUTWARD_MESH_FAIL: ", description)


## Six times the volume the faces enclose, positive when they face out
## (Godot's front faces run clockwise).
static func held(mesh: Mesh) -> float:
	var v := mesh.get_faces()
	var sum := 0.0
	for i in range(0, v.size(), 3): sum -= v[i].dot(v[i + 1].cross(v[i + 2]))
	return sum


func outward(mesh: ArrayMesh, what: String) -> void:
	check(held(mesh) > 0.0, "%s faces out: %f" % [what, held(mesh)])
	var tool := MeshDataTool.new()
	tool.create_from_surface(mesh, 0)
	var against := 0
	for f in tool.get_face_count():
		var face := tool.get_face_normal(f)
		for k in 3:
			if face.length() > .5 and face.dot(tool.get_vertex_normal(tool.get_face_vertex(f, k))) < 0.0: against += 1
	check(against == 0, "%s is lit from the side it shows: %d against" % [what, against])


func run() -> void:
	check(held(BoxMesh.new()) > 0.0, "the engine's own box is the measure")
	var map: Node = MapBase.new()
	outward(map.lathe([Vector2(.3, 0), Vector2(.3, 1)], 16), "a post drawn from the foot up")
	outward(map.lathe([Vector2(.3, 1), Vector2(.3, 0)], 16), "a post drawn from the top down")
	outward(map.lathe([Vector2(0, 0), Vector2(.4, .1), Vector2(.5, .5), Vector2(.4, .9), Vector2(0, 1)], 16), "a float")
	outward(map.lathe([Vector2(.5, 0), Vector2(.2, .1), Vector2(.2, .8), Vector2(.3, 1), Vector2(0, 1)], 16), "a bollard")
	# A place never entered holds its mirror and eye loose.
	for row in map.get_property_list():
		if not int(row.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE: continue
		var part = map.get(row.name)
		if is_instance_valid(part) and part is Node and part.get_parent() == null: part.free()
	map.free()
	var turned := Node3D.new()
	Props.lathe(turned, Vector3.ZERO, [Vector2(0, 0), Vector2(.4, .1), Vector2(.5, .5), Vector2(.4, .9), Vector2(0, 1)], StandardMaterial3D.new())
	outward((turned.get_child(0) as MeshInstance3D).mesh, "a turned prop")
	turned.free()
	print("OUTWARD_MESH_TRIAL: %d checks, %d failures" % [checks, failures])
	for i in 3: await process_frame
	quit(1 if failures else 0)
