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


static func _soft(kind: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://maps/photoreal/BaitSkin.gdshader")
	m.set_shader_parameter(&"kind", kind)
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
			# Kneaded meal pressed on over the bend, flattened where the fingers were.
			var dough := _soft(0)
			var lumps := FastNoiseLite.new()
			lumps.seed = 11
			lumps.frequency = .9
			lumps.fractal_octaves = 3
			var press := [Vector3(.2, .95, .25), Vector3(-.75, .45, -.4), Vector3(.8, -.3, .45), Vector3(-.3, -.8, .5)]
			var ball := func(r: float, seed_at: float) -> Callable: return func(out: Vector3) -> Vector3:
				var far := 1.0 + .13 * lumps.get_noise_3dv(out * .9 + Vector3.ONE * seed_at)
				for way: Vector3 in press: far = lerpf(far, minf(far, .88 / maxf(out.dot(way.normalized()), .01)), .75)
				# Drawn out a little up the shank.
				return Vector3(out.x, out.y * .94, out.z * (1.0 + .24 * smoothstep(.2, 1.0, -out.z))) * r * far
			_lump(made, ball.call(.0068, 0.0), func(_out: Vector3) -> Color: return Color.WHITE, dough, 44).position = Vector3(gape * .5, 0, long - .0005)
		"maggot":
			var skin := _soft(1)
			# Four nicked through the blunt end, each curling its own way.
			for k in 4:
				var root := Vector3(gape * (.28 + .15 * k), [.0002, .0013, -.0009, .0004][k], long + gape * [.30, .50, .52, .26][k])
				var turn: float = [-1.15, -.30, .42, 1.20][k]
				var lean := Vector3(sin(turn), [.22, .10, -.30, .18][k], cos(turn)).normalized()
				var bend: Vector3 = lean.cross(Vector3.UP).normalized() * [.0030, -.0014, .0010, -.0026][k]
				var size_k: float = [1.0, .92, 1.08, .86][k]
				var line := _smooth([root - lean * .0016, root + lean * .0022 * size_k + bend * .35, root + lean * .0058 * size_k + bend, root + lean * .0092 * size_k + bend * [.2, 1.7, .4, 1.5][k]], .00012)
				# Rings crowd toward the head and never quite match.
				var ring := func(u: float) -> float: return absf(sin(PI * (11.0 * pow(u, .88) + .35 * sin(u * 7.0 + k * 2.0))))
				_body(made, line, func(u: float) -> float:
					return .00170 * size_k * maxf(.10, sqrt(clampf(u / .10, .01, 1.0)) * (1.0 - .74 * pow(u, 2.2)) * smoothstep(1.03, .93, u)) * (.93 + .07 * pow(ring.call(u), .6)) * (1.0 + .05 * sin(u * 9.0 + k)), skin, 22, .92, func(u: float) -> Color:
					var c := Color("a98f5e").lerp(Color("d3c294"), pow(ring.call(u), .5)).lerp(Color("4a2c14"), smoothstep(.95, .99, u) * .9).srgb_to_linear()
					c.a = smoothstep(.12, .26, u) * smoothstep(.72, .50, u)
					return c)
		"chum": load("res://assets/Krill.gd").heap(made)
		"corn":
			var hull := _soft(2)
			# Three kernels side by side: a flat wedge, dented at the crown, the
			# pale germ sunk in one face, a dry tip where it left the cob.
			for k in 3:
				var germ := func(out: Vector3) -> float:
					return smoothstep(1.0, .55, Vector2(out.x / .48, (out.z + .22) / .62).length()) * smoothstep(.1, .5, out.y)
				var kernel := _lump(made, func(out: Vector3) -> Vector3:
					var full := func(v: float, how: float) -> float: return signf(v) * pow(absf(v), how)
					var wide := lerpf(.34, 1.0, smoothstep(-1.05, .30, out.z))
					var crown := .0009 * smoothstep(.50, 1.0, out.z) * smoothstep(.85, .0, absf(out.x))
					var thick: float = .0033 * lerpf(.62, 1.0, wide) - (.00022 * germ.call(out) if out.y > 0.0 else 0.0)
					return Vector3(full.call(out.x, .74) * .0042 * wide * (1.0 + .06 * sin(k * 2.0 + out.z * 2.0)), full.call(out.y, .80) * thick, full.call(out.z, .74) * .0050 - crown),
					func(out: Vector3) -> Color:
						var c := Color("c98800").lerp(Color("e0ac0c"), smoothstep(.1, 1.0, out.z)).lerp(Color("c9ae72"), smoothstep(-.70, -.93, out.z)).srgb_to_linear()
						c.a = germ.call(out)
						return c, hull, 44)
				kernel.position = Vector3(gape * .5, 0, long + gape * .2) + [Vector3(-.0050, 0, -.0006), Vector3(.0049, .0004, .0018), Vector3(-.0006, -.0002, .0104)][k]
				kernel.rotation = Vector3([.10, -.16, .12][k], [.35, -.28, 2.75][k], [.12, 3.0, -.10][k])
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
