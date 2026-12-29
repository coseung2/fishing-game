extends RefCounted
## Photoreal tier: waterside plants modelled as real geometry, not cards.
## Reed clumps with cattails, reed clumps with plumes and sedge tussocks, each
## leaf a tapered ribbon folded along its midrib, each stem, cattail head and
## plume a round tube, coloured per vertex. Built in code at load, so there is
## no texture and no alpha cut-out; the web exports leave this file out.
##
## The shapes port the clump generators of forest-kit (vendored in
## @threenative/procedural-environment 0.1.28, MIT, Copyright (c) the
## forest-kit authors; see Credits.txt): blade count, height, lean, curve,
## droop, twist, palette and dry tips are theirs. Where forest-kit draws a
## stem or seed head as two crossed quads and a leaf as a flat strip under a
## blade scan, these are tubes and folded ribbons instead.
##
## NatureKit.mesh() hands these out under the kit's own ids, so the places'
## "kit" cover rows (reeds, reeds_b, tussock) and their placement by shore
## distance stay as they are.

const NatureKit := preload('res://maps/photoreal/NatureKit.gd')
const SHADER := 'res://maps/photoreal/NatureFoliage.gdshader'
const IDS := ['reeds', 'reeds_b', 'tussock', 'grass']

static var _meshes := {}


static func has(id: String) -> bool:
	return id in IDS


## [mesh, placement] like NatureKit.mesh(); the mesh's base is at y 0.
static func mesh(id: String, middle := false) -> Array:
	if not has(id):
		return []
	var key := id + (':mid' if middle else '')
	if not _meshes.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		match id:
			'reeds': _reed_clump(st, 4, true, false, middle)
			'reeds_b': _reed_clump(st, 11, false, true, middle)
			'tussock': _tussock(st, 7, middle)
			'grass': _meadow(st, 3, middle)
		var m := st.commit()
		# The wind bends by height over the piece's own top (as NatureKit's
		# pieces use their baked height), so measure it from the mesh.
		m.surface_set_material(0, _material(maxf(m.get_aabb().end.y, 0.1)))
		_meshes[key] = m
	return [_meshes[key], Transform3D.IDENTITY]


## Keep every leaf and seed head on the same random stream. Reduce only
## longitudinal subdivisions and tube sides. Cull whole cells outside the
## shader overlap, allowing for the distance from batch centre to each root.
static func batch_cover(place, id: String, poses: Array, limit: float) -> void:
	var cells := {}
	for pose in poses:
		var cell := Vector2i(floori(pose.origin.x / 20.0), floori(pose.origin.z / 20.0))
		if not cells.has(cell):
			cells[cell] = []
		cells[cell].append(pose)
	var split := minf(36.0, limit * 0.5)
	for group in cells.values():
		for middle in [false, true]:
			var node: MultiMeshInstance3D = place.batch(mesh(id, middle)[0], group, null)
			node.set_meta(&'laid_poses', group)
			if id == 'grass':
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# The engine's own box for these, worked out here: asking for it waits.
			var shape := node.multimesh.mesh.get_aabb()
			var first: Transform3D = group[0]
			var box: AABB = first * shape
			for pose: Transform3D in group: box = box.merge(pose * shape)
			var centre := box.get_center()
			var pad := 1.0
			for pose in group:
				pad = maxf(pad, centre.distance_to(pose.origin) + 1.0)
			# Zero hysteresis. The shader owns the complementary 8 m dither.
			if middle:
				node.set_meta('wetland_middle', true)
				node.visibility_range_begin = maxf(0.0, split - 4.0 - pad)
			node.visibility_range_end = (limit if middle else split + 4.0) + pad
			node.set_instance_shader_parameter('cover_lod', Vector3(split, limit, 1.0 if middle else -1.0))


## One leaf for MapBase.reeds() in the photoreal tier, in place of its
## three-sided cone: height 1 centred on its origin (Blade.gdshader bends
## and shades by VERTEX.y + 0.5), base as wide as the cone, tapering to a
## point, arching a little to +x and folded along its midrib, so it reads as
## a blade of grass from every side. Cached per width.
static func blade(width: float) -> Mesh:
	var key := 'blade:%.4f' % width
	if _meshes.has(key):
		return _meshes[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# A small tuft, not a lone spike: the full leaf and two shorter ones
	# splaying the other ways from the same foot. [yaw, length, arch]
	for leaf in [[0.0, 1.0, 0.14], [2.3, 0.72, 0.32], [-2.1, 0.58, 0.42]]:
		_tuft_leaf(st, width, leaf[0], leaf[1], leaf[2])
	var m := st.commit()
	_meshes[key] = m
	return m


static func _tuft_leaf(st: SurfaceTool, width: float, yaw: float, length: float, arch: float) -> void:
	var segs := 6
	var prev := []
	var turn := Basis(Vector3.UP, yaw)
	for i in segs + 1:
		var t := float(i) / segs
		# Arches out toward its tip, the curve steepening.
		var c := turn * Vector3(arch * t * t * length, 0.0, 0.0) + Vector3(0.0, t * length - 0.5, 0.0)
		var along := (turn * Vector3(2.0 * arch * t, 1.0, 0.0)).normalized()
		var twist := 0.5 * t
		var side := turn * Vector3(0.0, 0.0, 1.0).rotated(Vector3.UP, twist)
		var n := side.cross(along).normalized()
		# Face the leaf's upper side out over its arch.
		if n.dot(turn * Vector3.RIGHT) < 0.0:
			n = -n
		var w := width * (1.0 - pow(t, 1.6))
		var ring := []
		if i == segs:
			ring = [[c, n, Color.WHITE]]
		else:
			ring = [[c - side * w, (n - side * 0.4).normalized(), Color.WHITE],
				[c + n * w * 0.5, n, Color.WHITE],
				[c + side * w, (n + side * 0.4).normalized(), Color.WHITE]]
		if i > 0:
			if ring.size() == 1:
				_tri(st, prev[0], prev[1], ring[0])
				_tri(st, prev[1], prev[2], ring[0])
			else:
				_quad(st, prev[0], prev[1], ring[1], ring[0])
				_quad(st, prev[1], prev[2], ring[2], ring[1])
		prev = ring


## A piece as its own node, for NatureKit.piece() (the nature preview sheet).
static func piece(id: String) -> Node3D:
	var m := mesh(id)
	if m.is_empty():
		return null
	var node := MeshInstance3D.new()
	node.mesh = m[0]
	return node


static func _material(tall: float) -> ShaderMaterial:
	var f := ShaderMaterial.new()
	f.shader = load(SHADER)
	f.set_shader_parameter('roughness', 0.72)
	# forest-kit's palettes are meant under a mid-grey blade scan; with no
	# scan here, take them down to the kit's baked reeds' value.
	f.set_shader_parameter('tint', Color(0.46, 0.56, 0.38))
	f.set_shader_parameter('cutoff', 0.0)
	f.set_shader_parameter('backlight', NatureKit.LEAF_BACKLIGHT)
	f.set_shader_parameter('piece_height', tall)
	f.set_shader_parameter('stiffness', NatureKit.SWAY.cover[0])
	f.set_shader_parameter('flutter', NatureKit.SWAY.cover[1])
	# MapBase.windy() bends every foliage material NatureKit has made.
	NatureKit.foliage_materials().append(f)
	return f


# --- Palettes (forest-kit grass.js, sRGB hex; vertex colours are linear) ---

static func _lin(hex: String) -> Color:
	return Color(hex).srgb_to_linear()

const REED := ['2a3312', '4b8026', '83ad42']
const SEDGE := ['141f09', '466d24', '9db050']
const STRAW := ['2c2613', '786d3e', 'b5a569']
const MEADOW := ['15210a', '4a7224', '91ab48']


static func _range(rng: RandomNumberGenerator, a: float, b: float) -> float:
	return a + (b - a) * rng.randf()


static func _smooth(t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


# --- Clumps (forest-kit grassClump / reedClump / tussock) ---

static func _grass_clump(st: SurfaceTool, rng: RandomNumberGenerator, o: Dictionary) -> void:
	var radius: float = o.radius
	for i in int(o.blades):
		var a := rng.randf() * TAU
		var r := radius * sqrt(rng.randf())
		var yaw: float = a + _range(rng, -0.7, 0.7) if rng.randf() < o.outward else rng.randf() * TAU
		var h: float = _range(rng, o.height[0], o.height[1]) * (1.0 - 0.25 * (r / maxf(radius, 0.001)) * rng.randf())
		_blade(st, {
			'at': Vector3(cos(a) * r, 0, sin(a) * r), 'yaw': yaw, 'height': h,
			'width': _range(rng, o.width[0], o.width[1]),
			'lean': _range(rng, o.lean[0], o.lean[1]),
			'curve': _range(rng, o.curve[0], o.curve[1]),
			'droop': _range(rng, o.droop[0], o.droop[1]),
			'twist': _range(rng, -o.twist, o.twist), 'segs': int(o.segs), 'pal': o.pal,
			'bright': _range(rng, o.bright[0], o.bright[1]), 'up_bias': o.up_bias,
			'dry': rng.randf() < o.dry_tips,
		})


static func _reed_clump(st: SurfaceTool, seed_value: int, cattails: bool, plumes: bool, middle: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	_grass_clump(st, rng, {'blades': 12, 'radius': 0.11, 'height': [1.2, 2.3], 'width': [0.014, 0.024],
		'lean': [0.03, 0.28], 'curve': [2.0, 3.4], 'droop': [0.0, 0.16], 'outward': 0.6, 'pal': REED,
		'twist': 1.1, 'up_bias': 0.3, 'dry_tips': 0.55, 'bright': [0.6, 1.15], 'segs': 3 if middle else 6})
	# Old leaves gone to straw, bent over at the foot of the clump.
	_grass_clump(st, rng, {'blades': 4, 'radius': 0.12, 'height': [0.5, 1.2], 'width': [0.014, 0.024],
		'lean': [0.8, 1.4], 'curve': [1.4, 2.0], 'droop': [0.3, 0.55], 'outward': 1.0, 'pal': STRAW,
		'twist': 0.7, 'up_bias': 0.4, 'dry_tips': 0.2, 'bright': [0.72, 1.18], 'segs': 2 if middle else 4})
	var stem := _lin('6b8a35')
	if cattails:
		var brown := _lin('4a2f1b')
		for i in 3:
			var a := rng.randf() * TAU
			var r := 0.03 + rng.randf() * 0.07
			var h := _range(rng, 1.4, 2.0)
			var foot := Vector3(cos(a) * r, 0, sin(a) * r)
			var top := foot + Vector3(_range(rng, -0.08, 0.08), h, _range(rng, -0.08, 0.08))
			_tube(st, [[foot, 0.006, stem], [foot.lerp(top, 0.5), 0.005, stem], [top, 0.004, stem]], 3 if middle else 6)
			# The brown head: swells over 3 cm, runs 11 cm, closes at the top,
			# then a thin spike carries on above it.
			_tube(st, [[top, 0.004, brown], [top + Vector3(0, 0.025, 0), 0.015, brown],
				[top + Vector3(0, 0.17, 0), 0.016, brown], [top + Vector3(0, 0.2, 0), 0.004, brown],
				[top + Vector3(0, 0.34, 0), 0.0015, stem]], 3 if middle else 8)
	if plumes:
		# Common reed panicles: tan to purplish brown, nodding.
		var cream := _lin('7a6a4e')
		var cream2 := _lin('a8956c')
		for s in 2:
			var a := rng.randf() * TAU
			var r := rng.randf() * 0.1
			var h := _range(rng, 1.7, 2.3)
			var foot := Vector3(cos(a) * r, 0, sin(a) * r)
			var top := foot + Vector3(_range(rng, -0.12, 0.12) * h, h, _range(rng, -0.12, 0.12) * h)
			_tube(st, [[foot, 0.006, stem], [foot.lerp(top, 0.5) + Vector3(0.02, 0, 0), 0.005, stem], [top, 0.004, cream]], 3 if middle else 6)
			# A nodding panicle: a dozen thin branches from the last 25 cm of
			# the stem, each arching out and hanging over to one side.
			var lean := Vector3(cos(a), 0, sin(a))
			for k in 12:
				var u := k / 11.0
				var fa := k * 2.4
				var base := top + Vector3(0, -0.25 + u * 0.25, 0)
				var out := (Vector3(cos(fa), 0, sin(fa)) * 0.35 + lean * 0.65).normalized()
				var length := _range(rng, 0.14, 0.26) * (1.0 - u * 0.35)
				var w := _range(rng, 0.005, 0.009)
				var mid_pt := base + out * length * 0.5 + Vector3(0, length * 0.25, 0)
				var end_pt := base + out * length - Vector3(0, length * 0.2, 0)
				_tube(st, [[base, 0.0015, cream], [mid_pt, w, cream2], [end_pt, 0.001, cream2]], 3 if middle else 5)


static func _tussock(st: SurfaceTool, seed_value: int, middle: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	_grass_clump(st, rng, {'blades': 64, 'radius': 0.16, 'height': [0.45, 0.95], 'width': [0.008, 0.014],
		'lean': [0.45, 1.2], 'curve': [1.7, 2.4], 'droop': [0.12, 0.4], 'outward': 0.95, 'pal': SEDGE,
		'twist': 0.7, 'up_bias': 0.5, 'dry_tips': 0.2, 'bright': [0.72, 1.18], 'segs': 2 if middle else 4})


## A meadow grass tuft: forest-kit grassClump's defaults, doubled in blades.
static func _meadow(st: SurfaceTool, seed_value: int, middle: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	_grass_clump(st, rng, {'blades': 22, 'radius': 0.12, 'height': [0.25, 0.55], 'width': [0.012, 0.02],
		'lean': [0.15, 0.6], 'curve': [1.6, 2.6], 'droop': [0.0, 0.12], 'outward': 0.7, 'pal': MEADOW,
		'twist': 0.7, 'up_bias': 0.5, 'dry_tips': 0.2, 'bright': [0.72, 1.18], 'segs': 2 if middle else 3})


# --- Parts ---

## One leaf: forest-kit addBlade's centre line, width taper, colour ramp and
## up-biased normal, but with a raised midrib, so the leaf is a shallow V in
## section and catches light on two faces instead of being a flat strip.
static func _blade(st: SurfaceTool, o: Dictionary) -> void:
	var at: Vector3 = o.at
	var yaw: float = o.yaw
	var height: float = o.height
	var lean: float = o.lean
	var curve: float = o.curve
	var droop: float = o.droop
	var segs: int = o.segs
	var pal: Array = o.pal
	var root := _lin(pal[0])
	var mid := _lin(pal[1])
	var tip := _lin(pal[2])
	var dry := _lin(STRAW[2])
	var d := Vector3(cos(yaw), 0, sin(yaw))
	var prev := []
	for i in segs + 1:
		var t := float(i) / segs
		var tc := maxf(t, 0.001)
		var reach := lean * height * pow(t, curve)
		var c := at + d * reach + Vector3(0, height * (t - droop * t * t * t), 0)
		var along := (d * (lean * height * curve * pow(tc, curve - 1.0)) + Vector3(0, height * (1.0 - 3.0 * droop * t * t), 0)).normalized()
		var a: float = yaw + PI / 2.0 + o.twist * t
		var side := Vector3(cos(a), 0, sin(a))
		var n := side.cross(along)
		if n.y < 0.0:
			n = -n
		n = Vector3(n.x * 0.5, n.y * 0.5 + o.up_bias, n.z * 0.5).normalized()
		var col := root.lerp(mid, _smooth((t - 0.06) / 0.44)) if t < 0.5 else mid.lerp(tip, _smooth((t - 0.5) / 0.5))
		if o.dry and t > 0.7:
			col = col.lerp(dry, (t - 0.7) / 0.3)
		col = Color(col.r * o.bright, col.g * o.bright, col.b * o.bright)
		var w: float = o.width * (1.0 - pow(t, 1.8)) * 0.5
		var ring := []
		if i == segs:
			ring = [[c, n, col]]
		else:
			ring = [[c - side * w, (n - side * 0.35).normalized(), col],
				[c + n * w * 0.45, n, col],
				[c + side * w, (n + side * 0.35).normalized(), col]]
		if i > 0:
			if ring.size() == 1:
				_tri(st, prev[0], prev[1], ring[0])
				_tri(st, prev[1], prev[2], ring[0])
			else:
				_quad(st, prev[0], prev[1], ring[1], ring[0])
				_quad(st, prev[1], prev[2], ring[2], ring[1])
		prev = ring


## A round tube through [point, radius, colour] rows, closed at both ends
## when the end radius is small; normals point out from the centre line.
static func _tube(st: SurfaceTool, pts: Array, sides: int) -> void:
	var rings := []
	var ref := Vector3(0.13, 0.21, 0.97).normalized()
	for i in pts.size():
		var p: Vector3 = pts[i][0]
		var ahead: Vector3 = (pts[mini(i + 1, pts.size() - 1)][0] - pts[maxi(i - 1, 0)][0]).normalized()
		var u := (ref - ahead * ref.dot(ahead))
		if u.length() < 0.0001:
			u = ahead.cross(Vector3.RIGHT)
		u = u.normalized()
		ref = u
		var v := ahead.cross(u).normalized()
		var ring := []
		for s in sides:
			var ang := TAU * s / sides
			var out := (u * cos(ang) + v * sin(ang))
			ring.append([p + out * float(pts[i][1]), out, pts[i][2]])
		rings.append(ring)
	for i in rings.size() - 1:
		for s in sides:
			var n := (s + 1) % sides
			_quad(st, rings[i][s], rings[i][n], rings[i + 1][n], rings[i + 1][s])


static func _tri(st: SurfaceTool, a: Array, b: Array, c: Array) -> void:
	for v in [a, b, c]:
		st.set_normal(v[1])
		st.set_color(v[2])
		st.set_uv(Vector2(0.5, 0.5))
		st.add_vertex(v[0])


static func _quad(st: SurfaceTool, a: Array, b: Array, c: Array, d: Array) -> void:
	_tri(st, a, b, c)
	_tri(st, a, c, d)
