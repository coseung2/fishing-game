@tool
extends EditorScenePostImport
## Shapes a catch model as it is imported (import_script/path of
## catch/models/*.glb). The builder draws every cross-section as a full oval and
## guesses the width, so from the front a fish was a balloon with its eyes on
## its face. Here the back and the belly draw in to an edge and the head
## narrows toward the lips; seen from the side nothing moves. Broad, low heads
## (catfish, eels, gobies) keep theirs, and plate-thin fish get some body.
## z is sideways, x runs from tail to nose.
##
## Godot does not import again when only this script changes: delete the
## models' entries in .godot/imported, or change something in their .import.

## Of the half width: how much is gone at the very back, belly and lips.
const BACK := .38
const BELLY := .26
const LIPS := .50
## No body is thinner than this share of its height.
const THINNEST := .28
const BINS := 96
var x0 := 0.0; var x1 := 1.0; var hi := PackedFloat32Array(); var lo := PackedFloat32Array(); var wide := PackedFloat32Array()
var eye := Vector3(); var much := 1.0
var fuller := 1.0


func _post_import(scene: Node) -> Object:
	var part := {}
	for n in scene.find_children("*", "MeshInstance3D", true, false): part[str(n.name)] = n
	if not (part.has("Body") and part.has("Eyes") and part.has("Fins")):
		push_error("Not a catch model: " + get_source_file())
		return scene
	measure(part.Body.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX], part.Eyes.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX])
	part.Body.mesh = body(part.Body.mesh)
	part.Eyes.mesh = eyes(part.Eyes.mesh)
	part.Fins.mesh = fins(part.Fins.mesh)
	return scene


func measure(body: PackedVector3Array, eyes: PackedVector3Array) -> void:
	hi.resize(BINS); lo.resize(BINS); wide.resize(BINS); hi.fill(-9); lo.fill(9)
	x0 = 9; x1 = -9
	for v in body: x0 = minf(x0, v.x); x1 = maxf(x1, v.x)
	for v in body:
		var i := clampi(roundi((v.x - x0) / (x1 - x0) * (BINS - 1)), 0, BINS - 1)
		hi[i] = maxf(hi[i], v.y); lo[i] = minf(lo[i], v.y); wide[i] = maxf(wide[i], absf(v.z))
	var last := -1
	for i in BINS:
		if hi[i] < -8: continue
		if last >= 0:
			for k in range(last + 1, i):
				var t := float(k - last) / (i - last); hi[k] = lerpf(hi[last], hi[i], t); lo[k] = lerpf(lo[last], lo[i], t); wide[k] = lerpf(wide[last], wide[i], t)
		last = i
	for v in eyes: eye += v.abs() if v.x >= 0 else Vector3(v.x, v.y, absf(v.z))
	eye /= maxi(1, eyes.size()); eye.y = 0.0
	for v in eyes: eye.y += v.y / eyes.size()
	var tall := 0.0; var broad := 0.0
	for i in BINS: tall = maxf(tall, hi[i] - lo[i]); broad = maxf(broad, 2.0 * wide[i])
	fuller = maxf(1.0, THINNEST * tall / broad)
	var e := at(eye.x); much = clampf((1.05 - 2.0 * e.z / maxf(.001, e.x - e.y)) / .35, 0.0, 1.0)
func at(x: float) -> Vector3:
	var p := clampf((x - x0) / (x1 - x0), 0, 1) * (BINS - 1); var i := mini(int(p), BINS - 2); var t := p - i
	return Vector3(lerpf(hi[i], hi[i + 1], t), lerpf(lo[i], lo[i + 1], t), lerpf(wide[i], wide[i + 1], t))
func f(x: float, y: float) -> float:
	var a := at(x); var h := maxf(.002, a.x - a.y); var t := clampf(2.0 * (y - (a.x + a.y) * .5) / h, -1, 1)
	var wedge := 1.0 - BACK * pow(maxf(t, 0), 1.5) - BELLY * pow(maxf(-t, 0), 1.6)
	var s := smoothstep(eye.x - .06, x1, x) # a head is broader for its height than the body
	return lerpf(1.0, wedge * lerpf(1.0, 1.0 - LIPS, s), much) * fuller
func body(m: ArrayMesh) -> ArrayMesh: return _each(m, func(v: Vector3) -> float: return v.z * f(v.x, v.y), true)
func eyes(m: ArrayMesh) -> ArrayMesh:
	var d := eye.z * (1.0 - f(eye.x, eye.y))
	return _each(m, func(v: Vector3) -> float: return v.z - signf(v.z) * d, false)
func fins(m: ArrayMesh) -> ArrayMesh:
	return _each(m, func(v: Vector3) -> float:
		var a := at(v.x); var t := 2.0 * (v.y - (a.x + a.y) * .5) / maxf(.002, a.x - a.y)
		var skin := a.z * sqrt(maxf(0, 1 - t * t))
		return v.z - signf(v.z) * minf(absf(v.z), skin) * (1.0 - f(v.x, v.y)), false)
func _each(m: ArrayMesh, z: Callable, turn: bool) -> ArrayMesh:
	var out := ImporterMesh.new()
	for s in m.get_surface_count():
		var a := m.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var along: PackedFloat32Array = a[Mesh.ARRAY_TANGENT] if a[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
		for i in v.size():
			var p := v[i]
			if turn:
				# The slope of the new skin: the inverse transpose of the change.
				var k := f(p.x, p.y)
				var fx := (f(p.x + .004, p.y) - f(p.x - .004, p.y)) / .008
				var fy := (f(p.x, p.y + .004) - f(p.x, p.y - .004)) / .008
				n[i] = Vector3(n[i].x - p.z * fx / k * n[i].z, n[i].y - p.z * fy / k * n[i].z, n[i].z / k).normalized()
				if not along.is_empty():
					# The scales' relief is lit along this: it turns with the skin.
					var t := Vector3(along[i * 4], along[i * 4 + 1], 0)
					t.z = p.z * (fx * t.x + fy * t.y) + k * along[i * 4 + 2]
					t = (t - n[i] * n[i].dot(t)).normalized()
					for axis in 3: along[i * 4 + axis] = t[axis]
			v[i].z = z.call(p)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		if not along.is_empty(): a[Mesh.ARRAY_TANGENT] = along
		out.add_surface(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, m.surface_get_material(s), m.surface_get_name(s), m.surface_get_format(s) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	out.generate_lods(25.0, 60.0, [])
	var made := out.get_mesh()
	made.resource_name = m.resource_name
	return made
