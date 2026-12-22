extends RefCounted
## Bait on a hook, at true size: a worm threaded round the bend, a shrimp
## hooked through the tail or a small live fish. Lies as HookRig does, the
## shank along Z from the origin.

const Props := preload("res://assets/Props.gd")
const HookRig := preload("res://assets/HookRig.gd")
## How long the bait fish is (m).
const MINNOW := .046


## A round body through points whose thickness changes along it. flat: how
## thick it is across (Y) for its width; tint: its colour along the length.
static func _body(parent: Node3D, points: Array, thick: Callable, skin: Material, sides := 14, flat := 1.0, tint := Callable()) -> void:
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
			ring.append(points[i] + (side * cos(a) + up * sin(a) * flat) * r)
		rings.append(ring)
	for i in rings.size() - 1:
		for j in sides:
			for c in [[0, 0], [0, 1], [1, 0], [1, 0], [0, 1], [1, 1]]:
				if tint.is_valid(): st.set_color(tint.call((i + c[0]) / float(rings.size() - 1)))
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


## A closed lump: at: the skin's place for each way out from its middle;
## tint: its colour there.
static func _lump(parent: Node3D, at: Callable, tint: Callable, skin: Material, fine := 40) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var way := func(i: int, j: int) -> Vector3:
		var up := PI * i / fine
		var around := TAU * (j % (fine * 2)) / (fine * 2)
		return Vector3(sin(up) * cos(around), sin(up) * sin(around), -cos(up)) if i > 0 and i < fine else Vector3(0, 0, -1 if i == 0 else 1)
	for i in fine:
		for j in fine * 2:
			for c in [[0, 0], [1, 0], [0, 1], [1, 0], [1, 1], [0, 1]]:
				var out: Vector3 = way.call(i + c[0], j + c[1])
				st.set_color(tint.call(out))
				st.add_vertex(at.call(out))
	st.index()
	st.generate_normals()
	var one := MeshInstance3D.new()
	one.mesh = st.commit()
	one.material_override = skin
	parent.add_child(one)
	return one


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
			# Glassy shell with the flesh showing through.
			var shell := _skin("ffffff", .26, .9)
			shell.vertex_color_use_as_albedo = true
			shell.normal_scale = .35
			shell.backlight_enabled = true
			shell.backlight = Color("6b4a35")
			var fine := _skin("7a5b45", .30, .6)
			fine.normal_enabled = false
			var back := []
			for i in 13:
				var a := -.55 + 2.5 * i / 12.0
				back.append(Vector3(gape * .5 - .001 + cos(a) * .0085, .0035, long + .0045 + sin(a) * .0105))
			# Moved so that the bend comes through the last rings of the tail.
			var through: Vector3 = Vector3(gape * .5, .0035, long + gape * .5) - _smooth(back, .0007)[-6]
			var spine := _smooth(back.map(func(at: Vector3) -> Vector3: return at + through), .0007)
			var heart := Vector3(gape * .5 - .001, .0035, long + .0045) + through
			# The head's one shield, then six rings, each lapping over the next.
			var ring := func(u: float) -> float: return fposmod((u - .36) / .64 * 6.0, 1.0)
			_body(made, spine, func(u: float) -> float:
				var bulk := lerpf(.0036, .0012, pow(clampf((u - .15) / .85, 0.0, 1.0), 1.15))
				if u < .36: return bulk * sqrt(clampf(u / .20, .012, 1.0)) * (1.05 if u > .32 else 1.0)
				return bulk * lerpf(.90, 1.09, smoothstep(0.0, .85, ring.call(u))) , shell, 26, .82, func(u: float) -> Color:
				var base := Color("8d7a62").lerp(Color("a0703f"), smoothstep(.75, 1.0, u))
				var edge: float = smoothstep(.70, .95, ring.call(u)) if u >= .36 else smoothstep(.30, .36, u) * .8
				return base.lerp(Color("4a3527"), edge * .75).srgb_to_linear())
			var end: Vector3 = spine[-1]
			var out: Vector3 = (end - spine[-4]).normalized()
			for k in [-2, -1, 0, 1, 2]:
				var way := out.rotated(Vector3.UP, k * .30)
				var far := .0062 if k != 0 else .0050
				_body(made, _smooth([end - out * .0008, end + way * far * .4, end + way * far * .8, end + way * far], .0003), func(u: float) -> float: return .0002 + .0011 * sin(PI * clampf(u, .03, .985)), shell, 12, .22, func(u: float) -> Color: return Color("a0703f").lerp(Color("5a2d1c"), u).srgb_to_linear())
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
				eye.position = spine[4] + Vector3(0, .0017 * k, 0) + (spine[4] - heart).normalized() * .0011
				made.add_child(eye)
				var bent := ahead.rotated(Vector3.UP, k * .5)
				Props.bar(made, _smooth([head, head + bent * .008 + Vector3(0, .002, 0), head + bent.rotated(Vector3.UP, k * .7) * .020 - Vector3(0, .002, 0)]), .00009, fine, 6)
			# The spike over the eyes, five pairs of legs, and the swimming feet.
			var brow := (head - heart).normalized()
			_body(made, [spine[5] + brow * .0016, head + ahead * .0012 + brow * .0012, head + ahead * .0042 + brow * .0016], func(u: float) -> float: return lerpf(.00055, .00005, u), fine, 8)
			for side in [-1.0, 1.0]:
				for k in 5:
					var at: Vector3 = spine[int(spine.size() * (.13 + .045 * k))]
					var inward := (heart - at).normalized()
					var lean := inward.rotated(Vector3.UP, .55 - k * .22)
					at += inward * .0022 + Vector3(0, side * .0012, 0)
					Props.bar(made, _smooth([at, at + lean * .0026 + Vector3(0, side * .0016, 0), at + lean * .0050 + Vector3(0, side * .0010, 0), at + lean * .0068 + ahead * .0010], .0004), .00016, fine, 7)
				for k in 5:
					var at: Vector3 = spine[int(spine.size() * (.42 + .105 * k))]
					var inward := (heart - at).normalized()
					at += inward * (.0024 - .0003 * k) + Vector3(0, side * .0006, 0)
					_body(made, [at, at + inward * .0010, at + inward * .0021 + Vector3(0, side * .0004, 0), at + inward * .0028], func(u: float) -> float: return .0002 + .0005 * sin(PI * clampf(u, .05, .97)), fine, 8, .5)
		"paste":
			# Kneaded meal pressed on over the bend, with grains and finger dents.
			var dough := _skin("ffffff", .93, 0.0)
			dough.clearcoat_enabled = false
			dough.vertex_color_use_as_albedo = true
			dough.normal_scale = 1.5
			dough.uv1_scale = Vector3.ONE * 260.0
			dough.rim = .12
			var lumps := FastNoiseLite.new()
			lumps.seed = 11
			lumps.frequency = .9
			lumps.fractal_octaves = 4
			var meal := FastNoiseLite.new()
			meal.seed = 5
			meal.noise_type = FastNoiseLite.TYPE_CELLULAR
			meal.frequency = 7.0
			var mid := Vector3(gape * .5, 0, long - .0005)
			_lump(made, func(out: Vector3) -> Vector3:
				var r := .0066 * (1.0 + .16 * lumps.get_noise_3dv(out * 1.6) + .035 * meal.get_noise_3dv(out))
				# Drawn out a little up the shank.
				return mid + Vector3(out.x, out.y * .94, out.z * (1.0 + .28 * smoothstep(.2, 1.0, -out.z))) * r,
				func(out: Vector3) -> Color:
					var base := Color("7f5e35").lerp(Color("a5814f"), .5 + .5 * lumps.get_noise_3dv(out * 3.0))
					return base.lerp(Color("4a2f17"), smoothstep(-.25, .35, meal.get_noise_3dv(out * 1.7))).srgb_to_linear(), dough, 72)
		"maggot":
			var skin := _skin("ffffff", .34, .5)
			skin.vertex_color_use_as_albedo = true
			skin.normal_scale = .4
			skin.subsurf_scatter_enabled = true
			skin.subsurf_scatter_strength = .3
			# Three nicked through the blunt end, each curling its own way.
			for k in 3:
				var root := Vector3(gape * (.30 + .24 * k), .0002, long + gape * (.36 + .13 * (1 - absi(k - 1))))
				var lean := Vector3(sin((k - 1) * .75), [.25, -.35, .30][k], cos((k - 1) * .75)).normalized()
				var bend: Vector3 = lean.cross(Vector3.UP).normalized() * [.0022, -.0016, -.0024][k]
				var line := _smooth([root - lean * .0016, root + lean * .0022 + bend * .4, root + lean * .0060 + bend, root + lean * .0098 + bend * .3], .00012)
				_body(made, line, func(u: float) -> float:
					var ring := absf(sin(u * PI * 11.0))
					return .00165 * maxf(.10, sqrt(clampf(u / .10, .01, 1.0)) * (1.0 - .72 * pow(u, 2.4)) * smoothstep(1.03, .93, u)) * (.90 + .10 * pow(ring, .5)), skin, 22, .94, func(u: float) -> Color:
					var ring := absf(sin(u * PI * 11.0))
					return Color("b89f6a").lerp(Color("dccda3"), pow(ring, .6)).lerp(Color("5a3a20"), smoothstep(.95, .99, u) * .8).srgb_to_linear())
		"corn":
			var hull := _skin("ffffff", .24, .8)
			hull.vertex_color_use_as_albedo = true
			hull.normal_scale = .22
			hull.subsurf_scatter_enabled = true
			hull.subsurf_scatter_strength = .25
			# Two kernels: broad dented crown, pale tip where it left the cob.
			for k in 2:
				var kernel := _lump(made, func(out: Vector3) -> Vector3:
					var full := func(v: float) -> float: return signf(v) * pow(absf(v), .72)
					var wide := lerpf(.42, 1.0, smoothstep(-1.0, .15, out.z))
					var dent := .0011 * smoothstep(.55, 1.0, out.z) * (1.0 - .6 * absf(out.x))
					return Vector3(full.call(out.x) * .0040 * wide, full.call(out.y) * .0027 * lerpf(.7, 1.0, wide), full.call(out.z) * .0047 - dent),
					func(out: Vector3) -> Color:
						var base := Color("dc9608").lerp(Color("f2bf30"), smoothstep(.2, 1.0, out.z))
						return base.lerp(Color("d9c48e"), smoothstep(-.62, -.95, out.z)).srgb_to_linear(), hull)
				kernel.position = Vector3(gape * (.16 + .74 * k), .0003, long + gape * (.18 - .06 * k))
				kernel.rotation = Vector3([.10, -.18][k], [2.2, -2.5][k], [.25, -.4][k])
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
