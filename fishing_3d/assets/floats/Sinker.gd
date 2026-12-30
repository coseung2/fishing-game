extends RefCounted
## The bottom rig's weight (docs/RIG_SHAPES.md): a drop of lead with a wire
## ring on top, true to life. Metres. The origin is the ring's hole, where the
## line is tied, and the weight hangs toward -Y.

const Finish := preload("res://assets/floats/Sinker.gdshader")
## The sizes below are those of this weight; others scale with the cube root.
const GRAMS := 75.0
const LONG := .037
const WIDE := .023
## The ring: from its middle to the middle of the wire, and the wire's radius.
const RING := .0032
const WIRE := .0009
## The drop from its round bottom to its neck: share of its length and of its
## widest radius.
const DROP := [[0.0, 0.0], [.015, .30], [.06, .57], [.14, .82], [.24, .97], [.32, 1.0], [.43, .89], [.55, .67], [.68, .45], [.84, .27], [1.0, .19]]
const SIDES := 40
const RING_SIDES := 32
const WIRE_SIDES := 10
const EASE := 4


static func build(grams: float) -> Node3D:
	var scale := pow(maxf(grams, 1.0) / GRAMS, 1.0 / 3.0)
	var finish := ShaderMaterial.new()
	finish.shader = Finish
	var made := Node3D.new()
	made.name = "Sinker"
	for part in [["Body", _drop(scale)], ["Ring", _ring(scale)]]:
		var piece := MeshInstance3D.new()
		piece.name = part[0]
		piece.mesh = part[1]
		piece.material_override = finish
		made.add_child(piece)
	return made


## The body, turned about the Y axis, its neck reaching up to the ring's foot.
static func _drop(scale: float) -> ArrayMesh:
	var neck := -RING
	var points := PackedVector2Array()
	for point in DROP:
		points.append(Vector2(WIDE * .5 * point[1], neck - LONG + LONG * point[0]) * scale)
	var line := PackedVector2Array()
	var last := points.size() - 1
	for i in last:
		for k in EASE:
			var at := points[i].cubic_interpolate(points[i + 1], points[maxi(i - 1, 0)], points[mini(i + 2, last)], k / float(EASE))
			line.append(Vector2(maxf(0.0, at.x), at.y))
	line.append(points[last])
	line.append(Vector2(0, points[last].y))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in line.size() - 1:
		var lean := []
		for k in [i, i + 1]:
			var way: Vector2 = line[mini(k + 1, line.size() - 1)] - line[maxi(k - 1, 0)]
			lean.append(Vector2(way.y, -way.x).normalized())
		for j in SIDES:
			for corner in [0, 1, 2, 2, 1, 3]:
				var angle: float = TAU * (j + int(corner) % 2) / SIDES
				var radial := Vector3(cos(angle), 0, sin(angle))
				var end := 0 if corner < 2 else 1
				var normal: Vector2 = lean[end]
				st.set_normal((radial * normal.x + Vector3.UP * normal.y).normalized())
				st.add_vertex(radial * line[i + end].x + Vector3.UP * line[i + end].y)
	st.index()
	return st.commit()


## The wire ring, standing in the XY plane about the origin.
static func _ring(scale: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in RING_SIDES:
		for j in WIRE_SIDES:
			for c: Vector2i in [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				var around := TAU * (i + c.x) / RING_SIDES
				var about := TAU * (j + c.y) / WIRE_SIDES
				var out := Vector3(cos(around), sin(around), 0)
				var normal := out * cos(about) + Vector3.BACK * sin(about)
				st.set_normal(normal)
				st.add_vertex((out * RING + normal * WIRE) * scale)
	st.index()
	return st.commit()
