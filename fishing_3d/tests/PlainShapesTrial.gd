extends "res://tools/CheckedTree.gd"
## CI: (?m)^PLAIN_SHAPES_TRIAL checks=[1-9]\d*, failures=0$
## Kept boxes and balls are those the engine makes, and one caller's changes do
## not reach the next.
const Plain := preload("res://maps/PlainShapes.gd")
var checks := 0
var failures := 0


func check(ok: bool, what: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	printerr("FAIL ", what)


func _initialize() -> void:
	for size: Vector3 in [Vector3(.022, .04, .03), Vector3(1, 2, 3)]:
		for parts: int in [0, 6]:
			var src := BoxMesh.new()
			src.size = size
			src.subdivide_width = parts
			src.subdivide_height = parts
			src.subdivide_depth = parts
			for turn in 2: check(Plain.box(size, parts) == src.get_mesh_arrays(), "box %s %d, turn %d" % [size, parts, turn])
	for detail: int in [2, 3, 4]:
		var src := SphereMesh.new()
		src.radius = .5
		src.height = 1.0
		src.radial_segments = 8 * detail
		src.rings = 4 * detail
		for turn in 2: check(Plain.ball(8 * detail, 4 * detail) == src.get_mesh_arrays(), "ball %d, turn %d" % [detail, turn])
	var mine := Plain.box(Vector3.ONE, 6)
	var points: PackedVector3Array = mine[Mesh.ARRAY_VERTEX]
	var first := points[0]
	points[0] = Vector3.ONE * 99.0
	mine[Mesh.ARRAY_VERTEX] = points
	mine[Mesh.ARRAY_NORMAL] = null
	var next := Plain.box(Vector3.ONE, 6)
	check(next[Mesh.ARRAY_VERTEX][0] == first and next[Mesh.ARRAY_NORMAL] != null, "one caller's changes reach the next")
	check(Plain._kept.size() == 8, "kept %d shapes, not 8" % Plain._kept.size())
	print("PLAIN_SHAPES_TRIAL checks=%d, failures=%d" % [checks, failures])
	quit(1 if failures else 0)
