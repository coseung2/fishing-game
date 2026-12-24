extends RefCounted
## Krill, and the chum it is mixed into: breadcrumb and green laver kneaded wet
## with the krill in it. heap() is what the tackle page and the shop's picture
## show; mesh() and crumb() are the grains that sink in the water (ChumDrift).
## A krill lies along X, head at +X, at true size.

const HookBait := preload("res://assets/HookBait.gd")
const LONG := .038


static func _shell() -> StandardMaterial3D:
	var m := HookBait._skin("ffffff", .24, .9)
	m.vertex_color_use_as_albedo = true
	m.normal_scale = .3
	m.backlight_enabled = true
	m.backlight = Color("7a3a30")
	return m


## The back's line, from the head to the root of the tail, arched by `bow`.
static func _back(bow: float, steps: int) -> Array:
	var out := []
	for i in steps:
		var u := i / float(steps - 1)
		out.append(Vector3(.017 - .031 * u, bow * (sin(PI * (.15 + .80 * u)) - .45) * .010, 0))
	return out


## A big shield for the head, then six rings growing thin toward the tail.
static func _bulk(u: float) -> float:
	var head := .0034 * sqrt(clampf(u / .16, .02, 1.0))
	if u < .38: return head
	var ring := fposmod((u - .38) / .62 * 6.0, 1.0)
	return lerpf(.0030, .0011, (u - .38) / .62) * lerpf(.90, 1.10, smoothstep(0.0, .85, ring))


static func _tint(u: float) -> Color:
	var c := Color("c9705c").lerp(Color("b84a38"), smoothstep(.45, 1.0, u))
	# The full stomach shows dark through the shield, red flecks along the rings.
	c = c.lerp(Color("5e2a1c"), smoothstep(.10, .20, u) * smoothstep(.38, .28, u) * .8)
	if u > .38: c = c.lerp(Color("8a2418"), smoothstep(.72, .96, fposmod((u - .38) / .62 * 6.0, 1.0)) * .6)
	return c.srgb_to_linear()


## One krill in full, for looking at closely.
static func one(parent: Node3D, bow: float) -> Node3D:
	var made := Node3D.new()
	parent.add_child(made)
	var shell := _shell()
	var fine := HookBait._skin("c9705c", .30, .6)
	fine.normal_enabled = false
	var spine := HookBait._smooth(_back(bow, 9), .0008)
	HookBait._body(made, spine, _bulk, shell, 20, .86, _tint)
	var tail: Vector3 = spine[-1]
	var out: Vector3 = (tail - spine[-4]).normalized()
	for k in [-1, 0, 1]:
		var way := out.rotated(Vector3.BACK, .10).rotated(Vector3.UP, k * .34)
		HookBait._body(made, HookBait._smooth([tail - out * .0008, tail + way * .003, tail + way * .0062], .0004), func(u: float) -> float: return .0002 + .0010 * sin(PI * clampf(u, .03, .985)), shell, 10, .25, func(u: float) -> Color: return Color("b84a38").lerp(Color("7e2418"), u).srgb_to_linear())
	var ball := SphereMesh.new()
	ball.radius = .00115
	ball.height = .0023
	var black: Material = HookBait.Props.finish("100c0b", .12, 0.0)
	for side in [-1.0, 1.0]:
		var eye := MeshInstance3D.new()
		eye.mesh = ball
		eye.material_override = black
		eye.position = spine[2] + Vector3(.0006, -.0003, side * .0026)
		made.add_child(eye)
		var nose: Vector3 = spine[0]
		HookBait.Props.bar(made, HookBait._smooth([nose, nose + Vector3(.006, .001, side * .002), nose + Vector3(.015, -.002, side * .006)]), .00010, fine, 6)
		# The basket of feathery legs under the shield, and the swimming feet.
		for k in 6:
			var root: Vector3 = spine[int(spine.size() * (.12 + .045 * k))] + Vector3(0, -.0024, side * .0010)
			HookBait.Props.bar(made, HookBait._smooth([root, root + Vector3(.0016, -.0030, side * .0012), root + Vector3(.0036, -.0052, side * .0004)], .0005), .00017, fine, 6)
		for k in 5:
			var root: Vector3 = spine[int(spine.size() * (.44 + .10 * k))] + Vector3(0, -.0018 + .0002 * k, side * .0006)
			HookBait._body(made, [root, root + Vector3(-.0004, -.0012, 0), root + Vector3(-.0012, -.0026, 0), root + Vector3(-.0018, -.0032, 0)], func(u: float) -> float: return .0002 + .0005 * sin(PI * clampf(u, .05, .97)), fine, 7, .5)
	return made


## A handful of chum with krill in it and lying about it.
static func heap(parent: Node3D) -> void:
	var lumps := FastNoiseLite.new()
	lumps.seed = 29
	lumps.frequency = 1.0
	lumps.fractal_octaves = 4
	var skin: ShaderMaterial = HookBait._soft(3)
	var shape := func(out: Vector3) -> Vector3:
		var far := 1.0 + .24 * lumps.get_noise_3dv(out * 1.1) + .10 * lumps.get_noise_3dv(out * 4.2)
		# Flat below, where it lies.
		return Vector3(out.x * 1.18, maxf(out.y, -.42) * .74, out.z) * .021 * far
	HookBait._lump(parent, shape, func(_out: Vector3) -> Color: return Color.WHITE, skin, 60)
	for k in 9:
		var a := k * 2.4
		var bit := HookBait._lump(parent, func(out: Vector3) -> Vector3: return out * (.0016 + .0011 * fposmod(k * .37, 1.0)) * (1.0 + .5 * lumps.get_noise_3dv(out * 1.6 + Vector3.ONE * k)), func(_out: Vector3) -> Color: return Color.WHITE, skin, 10)
		bit.position = Vector3(cos(a) * (.0265 + .004 * sin(k * 1.7)), -.0075, sin(a) * (.024 + .004 * cos(k * 2.1)))
	# Lying on the top and the sides, half sunk in.
	for row: Array in [[Vector3(-.006, .0155, .003), Vector3(1.35, .35, .10), 1.0], [Vector3(.010, .0130, -.010), Vector3(-1.2, 2.3, -.35), .8],
			[Vector3(-.016, .0085, -.009), Vector3(1.5, 4.3, .30), 1.2], [Vector3(.017, .0065, .010), Vector3(1.7, 5.6, -.25), .9], [Vector3(-.011, .0045, .019), Vector3(-1.4, .9, .15), 1.1],
			[Vector3(.004, .0125, .013), Vector3(1.3, 3.5, -.10), .7], [Vector3(-.024, -.0050, .012), Vector3(1.5, 1.7, .05), 1.0]]:
		var krill := one(parent, row[2])
		krill.transform = Transform3D((Basis.from_euler(Vector3(0, row[1].y, row[1].z)) * Basis(Vector3.RIGHT, row[1].x)).scaled(Vector3.ONE * .66), row[0])


## The whole krill in one light piece, for the many that sink with a cast.
static func mesh() -> ArrayMesh:
	var made := Node3D.new()
	HookBait._body(made, _back(1.0, 9), _bulk, null, 7, .86, _tint)
	HookBait._body(made, [Vector3(-.0135, -.0030, 0), Vector3(-.0165, -.0042, 0), Vector3(-.0200, -.0052, 0)], func(u: float) -> float: return .0004 + .0024 * u, null, 6, .2, func(_u: float) -> Color: return Color("b34a38").srgb_to_linear())
	# The dark eyes are what is seen of one far off.
	HookBait._body(made, [Vector3(.0145, .0008, -.0036), Vector3(.0145, .0008, 0), Vector3(.0145, .0008, .0036)], func(u: float) -> float: return .0012 * (1.0 - .5 * sin(PI * u)), null, 6, 1.0, func(_u: float) -> Color: return Color("120d0c").srgb_to_linear())
	var out := ArrayMesh.new()
	var st := SurfaceTool.new()
	for part: MeshInstance3D in made.get_children(): st.append_from(part.mesh, 0, Transform3D.IDENTITY)
	st.commit(out)
	made.free()
	return out


## A soft clot of wet crumb.
static func crumb() -> Mesh:
	var lumps := FastNoiseLite.new()
	lumps.seed = 5
	lumps.frequency = 1.3
	var made := Node3D.new()
	var part := HookBait._lump(made, func(out: Vector3) -> Vector3: return Vector3(out.x, out.y * .7, out.z * .85) * .0075 * (1.0 + .55 * lumps.get_noise_3dv(out)), func(out: Vector3) -> Color:
		return Color("a88a5c").lerp(Color("4f5a2c"), smoothstep(.10, .35, lumps.get_noise_3dv(out * 2.3 + Vector3.ONE * 9.0))).srgb_to_linear(), null, 6)
	var out: Mesh = part.mesh
	made.free()
	return out
