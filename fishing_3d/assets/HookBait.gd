extends RefCounted
## Bait on a hook, at true size: a worm threaded round the bend, a shrimp
## hooked through the tail or a small live fish. Lies as HookRig does, the
## shank along Z from the origin.

const Props := preload("res://assets/Props.gd")
const HookRig := preload("res://assets/HookRig.gd")
## How long the bait fish is (m).
const MINNOW := .046


## A round body through points whose thickness changes along it.
static func _body(parent: Node3D, points: Array, thick: Callable, skin: Material, sides := 14) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var rings := []
	for i in points.size():
		var along: Vector3 = (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
		var side := along.cross(Vector3.UP).normalized()
		var up := side.cross(along)
		var r: float = thick.call(i / float(points.size() - 1))
		var ring := []
		for j in sides:
			var a := TAU * j / sides
			ring.append(points[i] + (side * cos(a) + up * sin(a)) * r)
		rings.append(ring)
	for i in rings.size() - 1:
		for j in sides:
			for c in [[0, 0], [0, 1], [1, 0], [1, 0], [0, 1], [1, 1]]:
				st.add_vertex(rings[i + c[0]][(j + c[1]) % sides])
	st.index()
	st.generate_normals()
	var one := MeshInstance3D.new()
	one.mesh = st.commit()
	one.material_override = skin
	parent.add_child(one)


static func _smooth(points: Array, step := .0006) -> Array:
	var curve := Curve3D.new()
	curve.bake_interval = step
	for i in points.size():
		var pull: Vector3 = (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]) * .18
		curve.add_point(points[i], -pull, pull)
	return Array(curve.get_baked_points())


static func _skin(hex: String, rough: float, clear: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(hex)
	m.roughness = rough
	m.clearcoat_enabled = true
	m.clearcoat = clear
	m.clearcoat_roughness = .18
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var grain := FastNoiseLite.new()
	grain.frequency = .035
	grain.seed = 3
	var relief := NoiseTexture2D.new()
	relief.width = 128
	relief.height = 128
	relief.seamless = true
	relief.as_normal_map = true
	relief.bump_strength = 2.5
	relief.noise = grain
	m.normal_enabled = true
	m.normal_texture = relief
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * 160.0
	m.rim_enabled = true
	m.rim = .35
	return m


## fish: makes a small fish, given its parent (Tackle.fish).
static func build(kind: String, size: int, fish: Callable) -> Node3D:
	var made := Node3D.new()
	made.name = "HookBait"
	var shape: Array = HookRig.SHAPE[size]
	var long: float = shape[0] * .001
	var gape: float = shape[1] * .001
	match kind:
		"minnow":
			var small: Node3D = fish.call(made)
			# Hooked through the back, lying on its side below the bend.
			small.rotation = Vector3.ZERO
			small.scale = Vector3.ONE
			var bounds := AABB()
			for mesh: MeshInstance3D in small.find_children("*", "MeshInstance3D", true, false):
				var way := mesh.transform
				var up: Node = mesh.get_parent()
				while up != small and up is Node3D:
					way = up.transform * way
					up = up.get_parent()
				var box := way * mesh.get_aabb()
				bounds = box if bounds.size == Vector3.ZERO else bounds.merge(box)
			var full := MINNOW / maxf(bounds.size[bounds.size.max_axis_index()], .001)
			small.scale = Vector3.ONE * full
			small.rotation = Vector3(-PI * .5, .9, 0)
			var mid: Vector3 = small.basis * bounds.get_center()
			small.position = Vector3(gape * .5, bounds.size[bounds.size.min_axis_index()] * .5 * full, long + gape * .5) - mid
		"shrimp":
			var shell := _skin("6e5a48", .34, .6)
			var back := []
			for i in 13:
				var a := -.55 + 2.5 * i / 12.0
				back.append(Vector3(gape * .5 - .001 + cos(a) * .0085, .0035, long + .0045 + sin(a) * .0105))
			# Moved so that the bend comes through the last rings of the tail.
			var through: Vector3 = Vector3(gape * .5, .0035, long + gape * .5) - _smooth(back, .0007)[-6]
			var spine := _smooth(back.map(func(at: Vector3) -> Vector3: return at + through), .0007)
			var heart := Vector3(gape * .5 - .001, .0035, long + .0045) + through
			_body(made, spine, func(u: float) -> float:
				# Head thick, tail thin, a ridge at each of the rings.
				return lerpf(.0036, .0013, pow(u, 1.2)) * (1.0 + .10 * absf(sin(u * PI * 7.0))) * smoothstep(-.10, .12, u), shell)
			var end: Vector3 = spine[-1]
			var out: Vector3 = (end - spine[-4]).normalized()
			for k in [-1, 0, 1]:
				var way := out.rotated(Vector3.UP, k * .45)
				_body(made, [end, end + way * .0022, end + way * .0045, end + way * .0056], func(u: float) -> float: return .0004 + .0009 * sin(PI * clampf(u, .05, .97)), shell, 8)
			var head: Vector3 = spine[0]
			var ahead: Vector3 = (head - spine[4]).normalized()
			var black: Material = Props.finish("120e0c", .15, 0.0)
			for k in [-1, 1]:
				var eye := MeshInstance3D.new()
				var ball := SphereMesh.new()
				ball.radius = .0007
				ball.height = .0014
				eye.mesh = ball
				eye.material_override = black
				eye.position = head + Vector3(0, .0016 * k + .0008, 0)
				made.add_child(eye)
				var bent := ahead.rotated(Vector3.UP, k * .5)
				Props.bar(made, _smooth([head, head + bent * .008 + Vector3(0, .002, 0), head + bent.rotated(Vector3.UP, k * .7) * .020 - Vector3(0, .002, 0)]), .00013, shell, 5)
			for k in 5:
				var at: Vector3 = spine[int(spine.size() * (.24 + .11 * k))]
				var inward := (heart - at).normalized()
				Props.bar(made, [at, at + inward * .0038 - Vector3(0, .0014, 0), at + inward * .0050 - Vector3(0, .0030, 0)], .00022, shell, 5)
		_:
			var meat := _skin("6b2f29", .46, .35)
			meat.normal_scale = 1.6
			meat.subsurf_scatter_enabled = true
			meat.subsurf_scatter_strength = .25
			# Up the shank, round the bend and over the point, the tail hanging loose.
			var way := [Vector3(-.006, .0022, long * .25), Vector3(-.0015, .0026, long * .42), Vector3(0, .0012, long * .75), Vector3(gape * .10, .0010, long + gape * .30),
				Vector3(gape * .5, .0010, long + gape * .56), Vector3(gape * .93, .0010, long + gape * .25), Vector3(gape + .003, .0022, long - gape * .1),
				Vector3(gape + .009, .0016, long + .003), Vector3(gape + .013, .0014, long + .012), Vector3(gape + .010, .0014, long + .021), Vector3(gape + .015, .0014, long + .029)]
			_body(made, _smooth(way, .00045), func(u: float) -> float:
				var ends := smoothstep(-.02, .07, u) * smoothstep(1.02, .84, u)
				var band := 1.18 if u > .20 and u < .29 else 1.0
				return .00155 * maxf(ends, .12) * band * (1.0 + .045 * sin(u * 260.0)), meat, 12)
	return made
