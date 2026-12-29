extends RefCounted
## What people have built round the creek: the sluice and its apron, the dike
## with its broken-stone face and road, stakes and nets out on the mud, a plank
## walk, boats left by the ebb, and the poles and pines behind.

const Timber := preload('res://maps/photoreal/Timber.gd')
const Mesher := preload('res://assets/AquariumMeshes.gd')
const Shape := preload('res://maps/photoreal/TidalShape.gd')
const Cover := preload('res://maps/photoreal/ScanCover.gd')
const Mud := preload('res://maps/photoreal/TidalMud.gd')
const Sluice := preload('res://maps/photoreal/TidalSluice.gd')
const NetMotor := preload('res://maps/photoreal/TidalNetMotor.gd')
const APRON_TOP := 1.1
const FRONT := 17.0
## Where the plank walk runs: x at z 0, and how far it leans east per metre.
const WALK_X := 24.0
const WALK_LEAN := .12


static func build(w) -> void:
	_sluice(w)
	_dike(w)
	_stakes(w)
	_boats(w)
	_walk(w)
	if w.scanned: _inland(w)


# --- Materials -------------------------------------------------------------------

static var _coats := {}


## Something the sea has been at (TidalCoat.gdshader). `more` sets its uniforms.
static func coat(w, scan: String, tint: Color, more := {}) -> ShaderMaterial:
	var key := '%s%s%s' % [scan, tint.to_html(), more]
	if not w.scanned: return null
	if not _coats.has(key):
		var m := ShaderMaterial.new()
		m.shader = load('res://maps/photoreal/TidalCoat.gdshader')
		if scan != '':
			for pair in [['scan', '_diff'], ['scan_normal', '_nor'], ['scan_arm', '_arm']]:
				m.set_shader_parameter(pair[0], load('res://assets/photoreal/' + scan + pair[1] + '.webp'))
		m.set_shader_parameter('tint', tint)
		for k in more: m.set_shader_parameter(k, more[k])
		_coats[key] = m
	return _coats[key]


static func _concrete(w) -> ShaderMaterial:
	return coat(w, 'concrete_wall_006', Color('90949a'), {'scale': .42, 'painted': .72, 'panels': 1.8, 'weed_top': .34, 'silt': .55, 'silt_top': .62, 'rough': .95, 'shine': .16, 'relief': 1.4})


static func _steel(w, colour: Color, rust := .35, painted := .96) -> ShaderMaterial:
	return coat(w, 'rusty_metal_02', colour, {'scale': 1.6, 'painted': painted, 'rust': rust, 'rough': .52, 'shine': .42, 'relief': .5})


static func _wood(w, scan := 'weathered_brown_planks', tint := Color('b4aca0'), more := {}) -> ShaderMaterial:
	var all := {'scale': .8, 'grained': 1.0, 'painted': .60, 'rough': 1.0, 'shine': .12}
	all.merge(more, true)
	return coat(w, scan, tint, all)


static func _put(w, tool: SurfaceTool, mat: Material, at := Transform3D.IDENTITY, far := 0.0, under: Node3D = null) -> MeshInstance3D:
	return Timber.put(under if under != null else w, tool, mat, at, far)


static func _many(w, mesh: Mesh, poses: Array, mat: Material, far := 0.0) -> MultiMeshInstance3D:
	if poses.is_empty(): return null
	var o: MultiMeshInstance3D = w.batch(mesh, poses, mat)
	if far > 0.0: o.visibility_range_end = far
	return o


## A pipe through points, its bends rounded.
static func _pipe(tool: SurfaceTool, points: Array, radius: float, sides := 10, bend := .12) -> void:
	var path := PackedVector3Array()
	for i in points.size():
		var p: Vector3 = points[i]
		if i == 0 or i == points.size() - 1:
			path.append(p)
			continue
		var from: Vector3 = p + (points[i - 1] - p).normalized() * bend
		var to: Vector3 = p + (points[i + 1] - p).normalized() * bend
		for k in 5:
			var t := k / 4.0
			path.append(from.lerp(p, t).lerp(p.lerp(to, t), t))
	Mesher.rod(tool, path, radius, sides)


# --- The sluice --------------------------------------------------------------------

static func _sluice(w) -> void:
	var concrete := Sluice.concrete() if w.scanned else _concrete(w)
	var walls := Mesher.surface()
	# The apron: a solid block standing in the creek's head, its top to walk on.
	var length := 28.0 - FRONT
	Timber.piece(walls, Transform3D(Basis(), Vector3(0, APRON_TOP - 2.6, FRONT + length * .5)), Vector3(7.2, 5.2, length), .035)
	w.solid_at(Transform3D(Basis(), Vector3(0, APRON_TOP - .1, FRONT + length * .5)), Vector3(7.2, .2, length))
	# Kerbs along its sides, where the rails stand.
	for side: float in [-1.0, 1.0]:
		Timber.piece(walls, Transform3D(Basis(), Vector3(side * 3.46, APRON_TOP + .06, 20.6)), Vector3(.26, .14, 7.2), .02)
		# Piers with a slot for the gate, and the wing walls that hold the dike back.
		Timber.piece(walls, Transform3D(Basis(), Vector3(side * 3.0, APRON_TOP + 1.28, 25.10)), Vector3(1.0, 2.6, .62), .03)
		Timber.piece(walls, Transform3D(Basis(), Vector3(side * 3.0, APRON_TOP + 1.28, 26.08)), Vector3(1.0, 2.6, .66), .03)
		Timber.piece(walls, Transform3D(Basis(), Vector3(side * 3.2, APRON_TOP + 1.28, 25.58)), Vector3(.60, 2.6, .5), .01)
		w.solid(Vector3(side * 3.0, APRON_TOP + 1.3, 25.6), Vector3(1.0, 2.6, 1.6))
		# Wing walls that hold the dike back: solid up at the pier and sloping
		# down out into the riprap, which buries their outer ends.
		Timber.piece(walls, Transform3D(Basis(Vector3.BACK, -side * .20) * Basis(Vector3.UP, side * -.10), Vector3(side * 6.35, .06, 26.0)), Vector3(5.9, 3.8, 1.3), .035)
		w.solid(Vector3(side * 6.05, .9, 26.2), Vector3(5.2, 2.2, 1.5))
	# The working deck across the piers, with its own rail and the hoist.
	Timber.piece(walls, Transform3D(Basis(), Vector3(0, APRON_TOP + 2.74, 25.6)), Vector3(7.3, .34, 2.1), .03)
	# The breast wall over the leaf's head, and a plinth poured later on one side.
	Timber.piece(walls, Transform3D(Basis(), Vector3(0, APRON_TOP + 2.38, 25.94)), Vector3(5.2, .62, .30), .02)
	Timber.piece(walls, Transform3D(Basis(), Vector3(-2.35, APRON_TOP + 3.0, 25.55)), Vector3(1.05, .22, .8), .025)
	_put(w, walls, concrete)
	w.solid(Vector3(0, APRON_TOP + 2.75, 25.6), Vector3(7.0, .5, 1.8))
	w.solid(Vector3(0, APRON_TOP + 1.2, 26.3), Vector3(5.0, 2.4, .12))
	if not w.scanned:
		# The gate: a ribbed steel leaf on its wheels, hung from one screw.
		var leaf := Mesher.surface()
		Timber.piece(leaf, Transform3D(Basis(), Vector3(0, APRON_TOP + 1.18, 25.62)), Vector3(5.5, 2.36, .03), .004)
		for y: float in [.10, .66, 1.22, 1.78, 2.28]:
			Timber.piece(leaf, Transform3D(Basis(), Vector3(0, APRON_TOP + y, 25.53)), Vector3(5.1, .022, .16), .003)
			Timber.piece(leaf, Transform3D(Basis(), Vector3(0, APRON_TOP + y, 25.455)), Vector3(5.1, .11, .018), .003)
		for i in 7: Timber.piece(leaf, Transform3D(Basis(), Vector3(-2.4 + i * .8, APRON_TOP + 1.18, 25.55)), Vector3(.018, 2.3, .12), .003)
		_put(w, leaf, _steel(w, Color('7d9794'), .10, .86))
		var hoist := Mesher.surface()
		Timber.piece(hoist, Transform3D(Basis(), Vector3(0, APRON_TOP + 3.23, 25.6)), Vector3(.62, .64, .52), .05)
		Timber.piece(hoist, Transform3D(Basis(), Vector3(.46, APRON_TOP + 3.30, 25.6)), Vector3(.34, .30, .30), .04)
		Mesher.lathe(hoist, Vector3(0, APRON_TOP + 3.52, 25.6), PackedVector2Array([Vector2(.17, 0), Vector2(.17, .05), Vector2(.10, .08), Vector2(.085, .30), Vector2(.05, .34), Vector2(.05, 1.35), Vector2(.034, 1.40), Vector2(.001, 1.41)]), 18)
		for x: float in [-1.9, 1.9]:
			Timber.piece(hoist, Transform3D(Basis(), Vector3(x, APRON_TOP + 3.02, 25.6)), Vector3(.30, .22, .34), .02)
		Mesher.rod(hoist, PackedVector3Array([Vector3(-1.9, APRON_TOP + 3.09, 25.6), Vector3(1.9, APRON_TOP + 3.09, 25.6)]), .035, 10)
		_put(w, hoist, _steel(w, Color('738c7e'), .12))
		# A hand wheel on the gearbox and the screw below the deck.
		var iron := Mesher.surface()
		var ring := PackedVector3Array()
		for i in 25: ring.append(Vector3(.70, APRON_TOP + 3.30 + .24 * sin(TAU * i / 24.0), 25.6 + .24 * cos(TAU * i / 24.0)))
		Mesher.rod(iron, ring, .014, 8)
		for i in 3: Mesher.rod(iron, PackedVector3Array([ring[i * 4], ring[i * 4 + 12]]), .010, 6)
		Mesher.rod(iron, PackedVector3Array([Vector3(0, APRON_TOP + 2.2, 25.56), Vector3(0, APRON_TOP + 2.6, 25.56)]), .04, 10)
		_put(w, iron, _steel(w, Color('3a3836'), .5))
	else: Sluice.build(w)
	_rails(w)
	_weir_steps(w)
	_apron_things(w)
	_sluice_gear(w)


static func _rails(w) -> void:
	var pipes := Mesher.surface()
	for side: float in [-1.0, 1.0]:
		var x := side * 3.46
		var z0 := FRONT + .32
		# The east rail stops short of the pier: the way down to the stone weir.
		var z1 := 24.62 if side < 0.0 else 23.30
		_pipe(pipes, [Vector3(x, APRON_TOP + .10, z0), Vector3(x, APRON_TOP + 1.12, z0), Vector3(x, APRON_TOP + 1.12, z1), Vector3(x, APRON_TOP + .10, z1)], .024, 12, .14)
		Mesher.rod(pipes, PackedVector3Array([Vector3(x, APRON_TOP + .62, z0), Vector3(x, APRON_TOP + .62, z1)]), .017, 10)
		for i in 6:
			var z := lerpf(z0, z1, (i + (0.0 if i == 0 else 0.0)) / 5.0)
			if i > 0 and i < 5: Mesher.rod(pipes, PackedVector3Array([Vector3(x, APRON_TOP + .10, z), Vector3(x, APRON_TOP + 1.12, z)]), .021, 10)
			Mesher.lathe(pipes, Vector3(x, APRON_TOP + .125, z), PackedVector2Array([Vector2(.075, 0), Vector2(.075, .010), Vector2(.036, .014), Vector2(.030, .05), Vector2(.022, .055)]), 14)
		var solid_end := 24.50 if side < 0.0 else z1 - .12
		w.solid(Vector3(x, APRON_TOP + .55, (FRONT + solid_end) * .5), Vector3(.1, 1.1, solid_end - FRONT))
	# The rail round the hoist's deck, and rungs up the pier to it.
	for z: float in [24.66, 26.54]:
		_pipe(pipes, [Vector3(-3.5, APRON_TOP + 2.9, z), Vector3(-3.5, APRON_TOP + 3.95, z), Vector3(3.5, APRON_TOP + 3.95, z), Vector3(3.5, APRON_TOP + 2.9, z)], .021, 10, .10)
		Mesher.rod(pipes, PackedVector3Array([Vector3(-3.5, APRON_TOP + 3.42, z), Vector3(3.5, APRON_TOP + 3.42, z)]), .014, 8)
		for x: float in [-1.75, 0.0, 1.75]: Mesher.rod(pipes, PackedVector3Array([Vector3(x, APRON_TOP + 2.9, z), Vector3(x, APRON_TOP + 3.95, z)]), .018, 8)
	for i in 8: _pipe(pipes, [Vector3(2.76, APRON_TOP + .35 + i * .33, 24.80), Vector3(2.76, APRON_TOP + .35 + i * .33, 24.66), Vector3(3.22, APRON_TOP + .35 + i * .33, 24.66), Vector3(3.22, APRON_TOP + .35 + i * .33, 24.80)], .011, 8, .03)
	_put(w, pipes, _steel(w, Color('8d8d87'), .24))
	# A ladder over the apron's lip on the left, down into the creek.
	var ladder := Mesher.surface()
	for x: float in [-3.02, -2.58]: _pipe(ladder, [Vector3(x, APRON_TOP, FRONT + .42), Vector3(x, APRON_TOP + .52, FRONT + .32), Vector3(x, APRON_TOP + .50, FRONT - .10), Vector3(x, -1.6, FRONT - .10)], .020, 10, .10)
	for i in 8: Mesher.rod(ladder, PackedVector3Array([Vector3(-3.02, APRON_TOP + .10 - i * .30, FRONT - .10), Vector3(-2.58, APRON_TOP + .10 - i * .30, FRONT - .10)]), .013, 8)
	_put(w, ladder, coat(w, 'rusty_metal_02', Color('a8a49a'), {'scale': 1.6, 'painted': .9, 'rust': .5, 'rough': .6, 'shine': .4, 'weed_top': .30}))


## A short plank gangway off the apron's east side down to the dike foot,
## through the gap in that rail: the way on foot to the stone weir.
static func _weir_steps(w) -> void:
	var top := Vector3(3.38, APRON_TOP, 24.05)
	var foot := Vector3(4.95, Shape.height(4.95, 24.05), 24.05)
	var run := foot - top
	var along := Basis.looking_at(run.normalized(), Vector3.UP)
	var mid := (top + foot) * .5
	var thickness := .12
	w.solid_at(Transform3D(along, mid - along.y * (thickness * .5)), Vector3(1.24, thickness, run.length() + .10))
	if not w.scanned: return
	var wood := Mesher.surface()
	for i in 5:
		var u := (float(i) + .5) / 5.0
		var at := top.lerp(foot, u) - along.y * .022
		Timber.piece(wood, Transform3D(along, at), Vector3(1.18, .045, run.length() / 5.0 * .86), .012)
	for side: float in [-.55, .55]:
		Timber.piece(wood, Transform3D(along, mid - along.y * .105 + along.x * side), Vector3(.085, .15, run.length() + .04), .018)
	_put(w, wood, _wood(w, 'weathered_brown_planks', Color('6f5c48'), {'scale': .9, 'painted': .5}))


## What has been added to the sluice over the years, on no plan: a switch
## cabinet with its conduit, stop logs stacked against one pier, a tide staff
## bolted to the other.
static func _sluice_gear(w) -> void:
	if not w.scanned: return
	var box := Mesher.surface()
	Timber.piece(box, Transform3D(Basis(), Vector3(-2.35, APRON_TOP + 3.62, 25.55)), Vector3(.70, 1.02, .34), .02)
	Timber.piece(box, Transform3D(Basis(), Vector3(-2.35, APRON_TOP + 3.61, 25.37)), Vector3(.60, .90, .02), .006)
	Timber.piece(box, Transform3D(Basis(Vector3.RIGHT, .10), Vector3(-2.35, APRON_TOP + 4.17, 25.50)), Vector3(.84, .035, .54), .008)
	_put(w, box, _steel(w, Color('a7aaa2'), .22))
	var pipe := Mesher.surface()
	_pipe(pipe, [Vector3(-2.05, APRON_TOP + 3.20, 25.55), Vector3(-1.75, APRON_TOP + 3.0, 25.45), Vector3(-.50, APRON_TOP + 3.0, 25.42), Vector3(-.28, APRON_TOP + 3.2, 25.5)], .022, 10, .10)
	_pipe(pipe, [Vector3(-2.62, APRON_TOP + 3.2, 25.4), Vector3(-2.62, APRON_TOP + 3.0, 24.60), Vector3(-2.62, APRON_TOP + 1.2, 24.74), Vector3(-2.62, APRON_TOP + .02, 24.75)], .020, 10, .10)
	for y: float in [.5, 1.3, 2.1]: Timber.piece(pipe, Transform3D(Basis(), Vector3(-2.62, APRON_TOP + y, 24.775)), Vector3(.10, .035, .02), .004)
	_put(w, pipe, _steel(w, Color('77787a'), .62))
	# Stop logs, tarred once, one fallen from the stack.
	var logs := Mesher.surface()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5230
	for i in 7:
		var row := i / 3
		Timber.piece(logs, Transform3D(Basis(Vector3.UP, .02 * rng.randfn()) * Basis(Vector3.BACK, .004 * rng.randfn()), Vector3(1.50 + .05 * rng.randfn(), APRON_TOP + .075 + row * .152, 24.62 - (i % 3) * .165 + .010 * rng.randfn())), Vector3(1.9 + .06 * rng.randfn(), .145, .155), .012)
	Timber.piece(logs, Transform3D(Basis(Vector3.UP, .34), Vector3(.75, APRON_TOP + .075, 23.72)), Vector3(1.86, .145, .155), .012)
	_put(w, logs, _wood(w, 'rough_wood', Color('8a8378'), {'scale': .62, 'turned': 1.0, 'painted': 0.0, 'relief': 1.5, 'worn': .6}))
	w.solid(Vector3(1.5, APRON_TOP + .2, 24.45), Vector3(1.9, .45, .5))
	# The staff the keeper reads the tide by: boards of white and faded red.
	var staff := [Mesher.surface(), Mesher.surface()]
	for i in 14: Timber.piece(staff[i % 2], Transform3D(Basis(), Vector3(3.37, APRON_TOP + .20 + i * .10, 24.775)), Vector3(.13, .10, .018), .002)
	_put(w, staff[0], coat(w, 'wood_peeling_paint_weathered', Color('8f8d85'), {'scale': 1.4, 'painted': .45, 'rough': .85, 'shine': .15, 'rust': .35}))
	_put(w, staff[1], coat(w, 'wood_peeling_paint_weathered', Color('4a3a36'), {'scale': 1.4, 'painted': .45, 'rough': .85, 'shine': .15, 'rust': .35}))


static func _apron_things(w) -> void:
	w.prop('bucket', Vector3(-2.4, APRON_TOP, 20.6), .5)
	# scenery() lets things down to the ground, which here is the creek's bed.
	w.scenery('plastic_crate_01', Vector3(2.5, 0, 21.4), .55, .3, 60).position.y = APRON_TOP
	var ring: Node3D = w.scenery('lifebuoy', Vector3(-3.36, 0, 23.9), .70, 0.0, 60)
	ring.position.y = APRON_TOP + .34
	if not w.scanned: return
	# A coil of old rope and two bollards nobody has tied to for years.
	var iron := Mesher.surface()
	for x: float in [-1.75]:
		Mesher.lathe(iron, Vector3(x, APRON_TOP - .005, 22.9), PackedVector2Array([Vector2(.17, 0), Vector2(.17, .025), Vector2(.10, .04), Vector2(.085, .10), Vector2(.082, .23), Vector2(.12, .27), Vector2(.135, .30), Vector2(.12, .335), Vector2(.05, .355), Vector2(.001, .357)]), 24)
	_put(w, iron, _steel(w, Color('4c4844'), .75))
	var rope := Mesher.surface()
	var path := PackedVector3Array()
	for i in 200:
		var a := i * .16
		var lay := floorf(a / TAU / 2.2)
		var r := .20 + .03 * sin(a * .37) + .028 * fposmod(a / TAU, 2.2)
		path.append(Vector3(2.55 + cos(a) * r, APRON_TOP + .018 + lay * .026 + .006 * sin(a * 2.3), 23.35 + sin(a) * r))
	for i in 14: path.append(Vector3(2.55 - i * .06, APRON_TOP + .014, 23.10 - .10 * sin(i * .4) - i * .03))
	Mesher.rod(rope, path, .013, 7)
	_put(w, rope, coat(w, 'rough_wood', Color('7a766a'), {'scale': 6.0, 'painted': .7, 'rough': 1.0, 'shine': .05}), Transform3D.IDENTITY, 40.0)


# --- The dike ----------------------------------------------------------------------

## Where nothing lies on the dike's face: the sluice, and the walk's landing.
static func _face_clear(x: float, z: float) -> bool:
	if absf(x) < 8.7 and z > 25.3 and z < 27.0: return false
	if absf(x) < 3.9 and z < 27.0: return false
	return absf(x - WALK_X - WALK_LEAN * z) > (1.35 if z < 25.6 else 1.28) or z < 21.0


static func _dike(w) -> void:
	var steel := Mesher.surface()
	var fence: Array = []
	# The rail along the road's sea side, open at the sluice and at the walk.
	for run: Array in [[-112.0, -9.0], [9.0, 24.2], [29.2, 112.0]]:
		for y: float in [1.02, .56]:
			var path := PackedVector3Array()
			var x: float = run[0]
			while x < run[1]:
				path.append(Vector3(x, 3.2 + y + .012 * sin(x * .7), 30.6 + .02 * sin(x * .31)))
				x += 4.0
			path.append(Vector3(run[1], 3.2 + y, 30.6))
			Mesher.rod(steel, path, .024 if y > 1.0 else .018, 8)
		var n := int((run[1] - run[0]) / 2.0)
		for i in n + 1: fence.append(Vector3(lerpf(run[0], run[1], i / float(n)), 3.2, 30.6))
		w.solid(Vector3((run[0] + run[1]) * .5, 3.75, 30.6), Vector3(run[1] - run[0], 1.1, .1))
	var paint := _steel(w, Color('8f908a'), .26)
	_put(w, steel, paint)
	var post := Mesher.surface()
	Mesher.lathe(post, Vector3.ZERO, PackedVector2Array([Vector2(.030, -.35), Vector2(.030, 1.0), Vector2(.024, 1.04), Vector2(.001, 1.05)]), 10)
	Mesher.lathe(post, Vector3.ZERO, PackedVector2Array([Vector2(.12, -.05), Vector2(.12, .03), Vector2(.10, .05), Vector2(.031, .06)]), 10)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5211
	_many(w, Mesher.finish(post), fence.map(func(p: Vector3) -> Transform3D: return Transform3D(Basis(Vector3(rng.randfn(), 0, rng.randfn()).normalized(), rng.randfn(0.0, .012)), p)), paint)
	if not w.scanned: return
	# The road along the crest: old concrete in slabs, silt blown on its edges.
	var rows := []
	for j in 9:
		var row := []
		for i in 241:
			var x := lerpf(-240.0, 240.0, i / 240.0)
			var z := lerpf(31.3, 35.2, j / 8.0) + (.10 * sin(x * .43) + .06 * sin(x * 1.7) if j == 0 or j == 8 else 0.0)
			row.append(Vector3(x, 3.2 + .045 - .02 * absf(j - 4) * .25 - (.12 if j == 0 or j == 8 else 0.0), z))
		rows.append(row)
	var road := MeshInstance3D.new()
	road.mesh = Timber.skin(rows)
	road.material_override = coat(w, 'concrete_floor_02', Color('9b978d'), {'scale': .30, 'painted': .6, 'panels': 3.9, 'rough': 1.0, 'shine': .12, 'silt': .5, 'silt_top': 3.0})
	road.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	w.add_child(road)
	# Steps up the face from the walk's landing to the road: a solid flight of
	# deep risers between two cheek walls, their sides buried in the stone.
	var steps := Mesher.surface()
	const COUNT := 13
	var y0 := Shape.height(WALK_X + WALK_LEAN * 24.75, 24.75) + .05
	var y1 := 3.24
	var rise := (y1 - y0) / COUNT
	var depth := .47
	for i in COUNT:
		var zc := 24.62 + (i + .5) * depth
		var sx := WALK_X + WALK_LEAN * zc
		var top := y0 + (i + 1) * rise
		Timber.piece(steps, Transform3D(Basis(Vector3.UP, .118), Vector3(sx, top - .75, zc)), Vector3(1.95, 1.50, depth + .06), .022)
	_put(w, steps, _concrete(w))
	_riprap(w)


## One angular piece of broken stone, its facets all unlike, a metre across
## before it is scaled into the wall.
static func _broken_stone(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var pts: Array[Vector3] = []
	for i in 14:
		var dir := Vector3(rng.randfn(), rng.randfn() * .60, rng.randfn() * .80).normalized()
		pts.append(dir * rng.randf_range(.30, .50))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in pts.size():
		for j in range(i + 1, pts.size()):
			for k in range(j + 1, pts.size()):
				var a := pts[i]
				var b := pts[j]
				var c := pts[k]
				var n := (b - a).cross(c - a)
				var l := n.length()
				if l < 1e-6: continue
				n /= l
				var d := n.dot(a)
				var pos := 0
				var neg := 0
				for p: Vector3 in pts:
					var s := n.dot(p) - d
					if s > 1e-4: pos += 1
					elif s < -1e-4: neg += 1
				if pos > 0 and neg > 0: continue
				var out := n
				if pos > 0:
					out = -n
				else:
					var t := b
					b = c
					c = t
				var u := Vector3(1.0, 0.0, 0.0) if absf(out.x) < .8 else Vector3(0.0, 0.0, 1.0)
				u = (u - out * u.dot(out)).normalized()
				var v := out.cross(u)
				for q: Vector3 in [a, b, c]:
					st.set_normal(out)
					st.set_uv(Vector2(.5 + q.dot(u) * 2.0, .5 + q.dot(v) * 2.0))
					st.add_vertex(q)
	return st.commit()


## Broken stone tipped down the dike's sea face: angular grey pieces 0.3 to
## 0.8 m packed so that they lock together, small chips in the joints, some
## rolled out on the mud, the lowest course sunk in wet silt.
static func _riprap(w) -> void:
	var stones: PackedFloat32Array = w.keep('riprap', func() -> PackedFloat32Array:
		var rng := RandomNumberGenerator.new()
		rng.seed = 5212
		var out := PackedFloat32Array()
		for i in 24000:
			# Closer round the sluice, where one stands among them, and small
			# chips packed in the joints.
			var x := rng.randf_range(-116.0, 116.0) if i < 18800 else rng.randf_range(-32.0, 32.0)
			var z := rng.randf_range(21.35, 30.2)
			if i % 13 == 0: z = 21.9 - absf(rng.randfn(0.0, 1.2))
			if Shape.shore(x, z) < -.7 or not _face_clear(x, z): continue
			var big := rng.randf() < .72
			var s := rng.randf_range(.42, .82) if big else rng.randf_range(.24, .42)
			if i >= 21000: s = rng.randf_range(.14, .30)
			if z < 21.7: s *= rng.randf_range(.45, .85)
			var up := Vector3(0, 1, -.42 if z > 22.5 else 0.0).normalized()
			var b := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3(rng.randfn(), rng.randfn() * .5, rng.randfn()).normalized(), rng.randfn(0.0, .55)) * Basis(Vector3.UP, rng.randf() * TAU)
			b = b.scaled_local(Vector3(s, s * rng.randf_range(.62, .95), s * rng.randf_range(.72, 1.05)))
			# The foot of the slope lies in the mud: stones settle deeper the nearer the flat.
			var sunk := lerpf(.34, .02, smoothstep(21.4, 23.6, z))
			var p := Vector3(x, Shape.height(x, z) + s * rng.randf_range(-.18, .05) - sunk * (.6 + .4 * s), z)
			out.append_array([b.x.x, b.y.x, b.z.x, p.x, b.x.y, b.y.y, b.z.y, p.y, b.x.z, b.y.z, b.z.z, p.z])
		return out)
	for k in 3:
		var rock := _broken_stone(9100 + k * 37)
		var skin: ShaderMaterial = (Cover.skin(w, 'grey_a') as ShaderMaterial).duplicate()
		skin.set_shader_parameter('tint', Color('b2b8b9'))
		skin.set_shader_parameter('saturation', .02)
		skin.set_shader_parameter('water_y', 0.0)
		skin.set_shader_parameter('soak', .48)
		var poses := []
		for i in range(k * 12, stones.size(), 36):
			var basis := Basis(Vector3(stones[i], stones[i + 4], stones[i + 8]), Vector3(stones[i + 1], stones[i + 5], stones[i + 9]), Vector3(stones[i + 2], stones[i + 6], stones[i + 10]))
			poses.append(Transform3D(basis, Vector3(stones[i + 3], stones[i + 7], stones[i + 11])))
		field(w, [rock], [320.0], poses, skin, 14.0)


## The same mesh in at most about `most` triangles.
static func thinned(mesh: Mesh, most: int) -> ArrayMesh:
	var from := ImporterMesh.new()
	var read := mesh.surface_get_arrays(0) # Once: each reading waits.
	from.add_surface(Mesh.PRIMITIVE_TRIANGLES, read)
	from.generate_lods(80.0, 60.0, [])
	var arrays := read.duplicate()
	for i in from.get_surface_lod_count(0):
		arrays[Mesh.ARRAY_INDEX] = from.get_surface_lod_indices(0, i)
		if arrays[Mesh.ARRAY_INDEX].size() / 3 <= most: break
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


## Many of one thing in tiles, a lighter mesh taking over at each of `ends`.
## Only the nearer ones cast shadows, by the lightest mesh.
static func field(w, levels: Array, ends: Array, poses: Array, mat: Material, tile: float, shade := true, layers := 1) -> void:
	var cells := {}
	for t: Transform3D in poses:
		var c := Vector2i(floori(t.origin.x / tile), floori(t.origin.z / tile))
		if not cells.has(c): cells[c] = []
		cells[c].append(t)
	for c: Vector2i in cells:
		var at := Vector3((c.x + .5) * tile, cells[c][0].origin.y, (c.y + .5) * tile)
		for level in levels.size() + int(shade):
			var ghost := level == levels.size()
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = levels[-1 if ghost else level]
			mm.instance_count = cells[c].size()
			var keep_laid := level==0 and preload("res://maps/WaterBlocks.gd").hard(mat if mat!=null else mm.mesh.surface_get_material(0))
			var laid_poses: Array[Transform3D] = []
			for i in cells[c].size():
				var pose := Transform3D(cells[c][i].basis, cells[c][i].origin - at)
				mm.set_instance_transform(i, pose)
				if keep_laid: laid_poses.append(pose)
			var node := MultiMeshInstance3D.new()
			if keep_laid: preload("res://maps/WaterBlocks.gd").laid(node, laid_poses)
			node.multimesh = mm
			node.position = at
			node.material_override = mat
			node.layers = layers
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if ghost else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if level > 0 and not ghost: node.visibility_range_begin = ends[level - 1]
			node.visibility_range_end = 40.0 if ghost else ends[level]
			w.add_child(node)


# --- Out on the mud ----------------------------------------------------------------

## Rows of old laver stakes, crooked poles cut from the hill, weedy to where
## the flood reaches; torn netting still hangs between some of them.
static func _stakes(w) -> void:
	if not w.scanned: return
	var rng := RandomNumberGenerator.new()
	rng.seed = 52101
	var kinds := []
	var leans: Array[Vector3] = []
	for k in 5:
		var tool := Mesher.surface()
		var lean := Vector3(rng.randf_range(-.09, .09), 0, rng.randf_range(-.09, .09))
		leans.append(lean)
		Timber.pole(tool, PackedVector3Array([Vector3(0, -.45, 0), Vector3(0, .5, 0) + lean, Vector3(0, 1.35, 0) + lean * 2.6 + Vector3(lean.z, 0, lean.x), Vector3(0, 2.05, 0) + lean * 3.0]), .052, .030, 700 + k * 11, 9, .9)
		kinds.append(Mesher.finish(tool))
	var pairs: Array = []
	var poles := [[], [], [], [], []]
	for row in 8:
		var side := -1.0 if row % 2 == 0 else 1.0
		var z0 := -20.0 - row * 12.5
		var x0 := Shape.cx(z0) + side * (Shape.half_width(z0) + 7.0 + rng.randf_range(0.0, 9.0))
		var bow := rng.randf_range(-.010, .010)
		var last := Vector3.INF
		var last_anchor := Vector3.INF
		var last_radius := 0.0
		for k in 30:
			var step := 1.4
			var x := x0 + side * k * step + rng.randfn(0.0, .07)
			var z := z0 + bow * k * k + rng.randfn(0.0, .10)
			# Rows still fished are whole and netted from end to end; the rest
			# are given up, bare and gapped.
			var kept := row in [0, 1, 4, 5]
			var gone := rng.randf() < (.0 if kept else .16)
			var broken := rng.randf() < (.03 if kept else .24)
			var tall := rng.randf_range(.34, .60) if broken else rng.randf_range(.78, 1.08)
			if Shape.creek(x, z) < 1.5 or absf(x) > 117.0 or gone:
				last = Vector3.INF
				last_anchor = Vector3.INF
				last_radius = 0.0
				continue
			var tilt := Basis(Vector3(rng.randfn(), 0, rng.randfn()).normalized(), absf(rng.randfn(0.0, .075)))
			var foot := Vector3(x, Shape.height(x, z), z)
			Mud.stand(x, z, .30, .55)
			var pose := Transform3D((tilt * Basis(Vector3.UP, rng.randf() * TAU)).scaled_local(Vector3(rng.randf_range(.8, 1.25), tall, rng.randf_range(.8, 1.25))), foot)
			var kind := rng.randi() % 5
			poles[kind].append(pose)
			var lean: Vector3 = leans[kind]
			var attach := NetMotor.pole_attachment(lean, pose, kind)
			var anchor: Vector3 = attach[0]
			var radius: float = attach[1]
			if last.is_finite() and not broken and kept:
				rng.randf_range(.85, 1.1) # preserve the original span's height roll
				var net_kind := rng.randi() % 4
				pairs.append([last_anchor, anchor, row * 120 + k * 4 + net_kind, last_radius, radius])
			last = Vector3.INF if broken else foot
			last_anchor = Vector3.INF if broken else anchor
			last_radius = 0.0 if broken else radius
	var wood := _wood(w, 'rough_wood', Color('6f685e'), {'scale': 1.2, 'silt': .95, 'silt_top': 1.42, 'relief': 1.6})
	for k in 5: _many(w, kinds[k], poles[k], wood)
	NetMotor.spans(w, pairs)


static func _hull_half(t: float) -> float:
	return (.90 + .10 * sin(clampf(t * 1.7, 0.0, 1.0) * PI * .5)) * (1.0 - pow(clampf((t - .46) / .54, 0.0, 1.0), 2.35))


## One side to the other over a hull `t` of the way from stern (0) to bow (1),
## v -1 to 1. `inset` draws the inner skin.
static func _hull_at(t: float, v: float, long: float, beam: float, deep: float, inset := 0.0) -> Vector3:
	var half := maxf(_hull_half(t) * beam * .5 - inset, 0.0)
	var sheer := deep * (1.0 + .42 * pow(t, 2.8) + .05 * pow(1.0 - t, 2.0))
	var keel := deep * (.02 + .78 * pow(clampf((t - .74) / .26, 0.0, 1.0), 2.1)) + inset
	var a := absf(v)
	# A flat run of bottom, a hard chine, then flaring topsides.
	var out := a / .52 * .80 if a < .52 else .80 + .20 * pow((a - .52) / .48, .8)
	var up := pow(a / .52, 1.5) * .20 if a < .52 else .20 + .80 * (a - .52) / .48
	return Vector3(signf(v) * half * out, lerpf(keel, sheer, up), lerpf(long * .5, -long * .5, t + .035 * up * smoothstep(.7, 1.0, t)))


static func _hull_arrays(long: float, beam: float, deep: float, inset: float) -> Array:
	# The outer skin faces out and down, the inner one in and up.
	var rows := []
	for i in 49:
		var row := []
		for j in 41: row.append(_hull_at(i / 48.0, j / 20.0 - 1.0, long, beam, deep, inset))
		rows.append(row)
	return Timber._skin_arrays(rows, false, inset <= 0.0)


static func _boat(w, at: Vector3, turn: Vector3, long: float, beam: float, deep: float, skin: Material, inner: Material, trim: Material, rail: float) -> Node3D:
	var root := Node3D.new()
	root.position = at
	root.rotation = turn
	w.add_child(root)
	for shell: Array in [[0.0, skin], [.045, inner]]:
		var o := MeshInstance3D.new()
		o.mesh = Timber._mesh(w.keep('works_boat_hull', _hull_arrays.bind(long, beam, deep, shell[0])))
		o.material_override = shell[1]
		root.add_child(o)
	# The gunwale and its rubbing strake, closed round the transom.
	var edge := Mesher.surface()
	for side: float in [-1.0, 1.0]:
		var top := PackedVector3Array()
		var strake := PackedVector3Array()
		for i in 41:
			var p := _hull_at(i / 40.0, side, long, beam, deep)
			top.append(p + Vector3(-side * .02, .005, 0))
			strake.append(_hull_at(i / 40.0, side * .90, long, beam, deep) + Vector3(side * .012, 0, 0))
		Mesher.rod(edge, top, rail, 10)
		Mesher.rod(edge, strake, rail * .62, 8)
	var stern := _hull_at(0.0, 1.0, long, beam, deep)
	Mesher.rod(edge, PackedVector3Array([Vector3(-stern.x, stern.y, stern.z), stern]), rail, 10)
	_put(w, edge, trim, Transform3D.IDENTITY, 0.0, root)
	# The transom, and a floor laid over the bottom.
	var ends := Mesher.surface()
	Timber.piece(ends, Transform3D(Basis(), Vector3(0, stern.y * .56, stern.z - .03)), Vector3(stern.x * 1.93, stern.y * .86, .05), .01)
	_put(w, ends, skin, Transform3D.IDENTITY, 0.0, root)
	var rows := []
	for i in 25:
		var t := .01 + i / 24.0 * .86
		var row := []
		for j in 9:
			var x := j / 4.0 - 1.0
			row.append(Vector3(x * maxf(_hull_half(t) * beam * .5 * .84 - .05, .02), deep * .30, lerpf(long * .5, -long * .5, t)))
		rows.append(row)
	var sole := MeshInstance3D.new()
	sole.mesh = Timber.skin(rows)
	sole.material_override = inner
	root.add_child(sole)
	return root


## An outboard tipped up out of the mud on its bracket.
## How a hull comes to lie: sunk by `bury` under the lowest mud beneath it.
static func _aground(x: float, z: float, yaw: float, long: float, bury: float) -> Vector3:
	var way := Basis(Vector3.UP, yaw) * Vector3.FORWARD
	var low := INF
	for t: float in [-.42, -.2, 0.0, .15, .3]:
		for s: float in [-.09, 0.0, .09]: low = minf(low, Shape.height(x + (way.x * t - way.z * s) * long, z + (way.z * t + way.x * s) * long))
	return Vector3(x, low - bury, z)


static func _boats(w) -> void:
	var x := Shape.berth(0).x
	var z := Shape.berth(0).y
	w.solid(Vector3(x, Shape.height(x, z) + .8, z), Vector3(3.0, 1.6, 7.6))
	if not w.scanned: return
	# Each hull shades the mud it lies in.
	for k in Shape.BERTHS.size():
		var b: Array = Shape.BERTHS[k]
		var way := Vector2(-sin(b[4]), -cos(b[4]))
		for i in 15:
			var on: Vector2 = Shape.berth(k) + way * b[5] * (i / 14.0 - .5) * .92
			Mud.stand(on.x, on.y, b[6] * .78, .75)
	var gel := func(colour: Color, stripe: Color, y: float) -> ShaderMaterial:
		return coat(w, 'concrete_wall_007', colour, {'scale': .9, 'painted': .94, 'rough': .46, 'shine': .42, 'relief': .25, 'band': Vector2(y - .13, y + .02), 'band_colour': stripe, 'boot': y * .62, 'silt': .55, 'silt_top': .92, 'rust': .06})
	# A coastal boat of glass fibre with a small wheelhouse, waiting for the flood.
	var white: ShaderMaterial = gel.call(Color('d9d6cc'), Color('2f5d86'), .72)
	var grey := coat(w, 'concrete_wall_007', Color('9aa39f'), {'scale': 1.2, 'painted': .85, 'rough': .75, 'shine': .25, 'relief': .4, 'silt': .35, 'silt_top': 1.3})
	var rubber := coat(w, '', Color('2b2b2a'), {'painted': 1.0, 'rough': .8, 'shine': .2, 'silt': .4, 'silt_top': 1.2})
	var big := _boat(w, _aground(x, z, .6, 7.4, .20), Vector3(0, .6, .11), 7.4, 2.25, 1.02, white, grey, rubber, .042)
	big.set_meta('tide_stays', true)
	_wheelhouse(w, big, white)
	NetMotor.outboard(w, big, Vector3(0, 1.02, 3.80), 1.071, 3.7)
	_gear(w, big)
	# Two skiffs farther down, one old and of wood, one of glass fibre.
	var wx := Shape.berth(1).x
	var wz := Shape.berth(1).y
	# Only the visual child at berth 1 changes. The approved heel and mud contact stay exact.
	var wooden := preload('res://assets/photoreal/nature/tidal_wooden_skiff.glb').instantiate() as Node3D
	wooden.name = 'TidalOldWoodenSkiff'
	wooden.position = _aground(wx, wz, 1.2, 4.6, .13)
	wooden.rotation = Vector3(.03, 1.2, .14)
	# Authored closed tier meshes share one scanned material. No collider or gameplay RNG.
	for i in 3:
		var g := wooden.get_node('TidalWoodenSkiff/BoatLOD%d' % i) as MeshInstance3D
		g.visibility_range_begin = [0.0, 17.0, 40.0][i]
		g.visibility_range_end = [17.0, 40.0, 0.0][i]
		g.visibility_range_begin_margin = 0.0
		g.visibility_range_end_margin = 0.0
	w.add_child(wooden)
	wooden.set_meta('tide_stays', true)
	var fx := Shape.berth(2).x
	var fz := Shape.berth(2).y
	var blue: ShaderMaterial = gel.call(Color('5f8793'), Color('d8d4c6'), .46)
	var skiff := _boat(w, _aground(fx, fz, 2.9, 5.2, .13), Vector3(-.03, 2.9, -.10), 5.2, 1.65, .66, blue, grey, rubber, .032)
	skiff.set_meta('tide_stays', true)
	NetMotor.outboard(w, skiff, Vector3(0, .68, 2.68), .693, 2.6)
	# Anchor warps run out from the bows and slack on the mud.
	var lines := Mesher.surface()
	for b: Array in [[big, 7.4, 1.38], [skiff, 5.2, .90]]:
		var bow: Vector3 = b[0].transform * Vector3(0, b[2], -b[1] * .5)
		var way: Vector3 = b[0].transform.basis * Vector3(-.35, 0, -1)
		var path := PackedVector3Array()
		for i in 40:
			var t := i / 39.0
			var p := bow + Vector3(way.x, 0, way.z).normalized() * t * 11.0 + Vector3(sin(t * 9.0), 0, cos(t * 7.0)) * .35 * t
			p.y = maxf(Shape.height(p.x, p.z) + .015, bow.y - 5.2 * t)
			path.append(p)
		Mesher.rod(lines, path, .011, 6)
		var end := path[-1]
		Mesher.rod(lines, PackedVector3Array([end, end + Vector3(way.x, .06, way.z).normalized() * .7]), .022, 8)
		Mesher.rod(lines, PackedVector3Array([end + Vector3(.25, .30, 0), end + Vector3(way.x, 0, way.z).normalized() * .6 + Vector3(0, -.03, 0), end + Vector3(-.25, .24, 0)]), .02, 8)
	_put(w, lines, coat(w, 'rough_wood', Color('8d8672'), {'scale': 5.0, 'rough': 1.0, 'shine': .08}))


static func _wheelhouse(w, root: Node3D, skin: Material) -> void:
	var house := Mesher.surface()
	# Corner posts, sills and heads round real openings.
	const Y := .46
	var box := Vector3(1.24, 1.62, 1.34)
	var at := Vector3(0, Y, 1.05)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]: Timber.piece(house, Transform3D(Basis(Vector3.RIGHT, .10 if sz < 0.0 else 0.0), at + Vector3(sx * (box.x * .5 - .05), box.y * .5, sz * (box.z * .5 - .05))), Vector3(.10, box.y, .10), .03)
		Timber.piece(house, Transform3D(Basis(), at + Vector3(sx * (box.x * .5 - .025), .46, 0)), Vector3(.05, .92, box.z - .04), .015)
		Timber.piece(house, Transform3D(Basis(), at + Vector3(sx * (box.x * .5 - .025), box.y - .06, 0)), Vector3(.05, .14, box.z - .04), .015)
	Timber.piece(house, Transform3D(Basis(), at + Vector3(0, .46, -box.z * .5 + .03)), Vector3(box.x - .04, .92, .05), .015)
	Timber.piece(house, Transform3D(Basis(), at + Vector3(0, box.y - .06, -box.z * .5 + .11)), Vector3(box.x - .04, .14, .05), .015)
	Timber.piece(house, Transform3D(Basis(), at + Vector3(0, box.y + .03, .06)), Vector3(box.x + .22, .07, box.z + .34), .03)
	Timber.piece(house, Transform3D(Basis(), at + Vector3(0, .36, .52)), Vector3(box.x - .1, .72, .05), .015)
	# The after bulkhead, with its doorway to one side and a window beside it.
	var aft := box.z * .5 - .03
	Timber.piece(house, Transform3D(Basis(), at + Vector3(-.36, .46, aft)), Vector3(.50, .92, .05), .012)
	Timber.piece(house, Transform3D(Basis(), at + Vector3(0, box.y - .10, aft)), Vector3(box.x - .06, .22, .05), .012)
	Timber.piece(house, Transform3D(Basis(), at + Vector3(-.10, 1.20, aft)), Vector3(.07, .62, .05), .012)
	Timber.piece(house, Transform3D(Basis(), at + Vector3(0, 1.20, -box.z * .5 + .08)), Vector3(.05, .62, .04), .01)
	_put(w, house, skin, Transform3D.IDENTITY, 0.0, root)
	_helm(w, root, at)
	# Rubber round every light, black against the white.
	var seal := Mesher.surface()
	var frames := [[Vector3(-.29, 1.20, -box.z * .5 + .075), .50, .60, 0.0, .10], [Vector3(.29, 1.20, -box.z * .5 + .075), .50, .60, 0.0, .10], [Vector3(-.35, 1.17, aft), .42, .50, 0.0, 0.0]]
	for sx: float in [-1.0, 1.0]: frames.append([Vector3(sx * (box.x * .5 - .03), 1.20, .02), box.z - .24, .56, PI * .5, 0.0])
	for f: Array in frames:
		var turn := Basis(Vector3.UP, f[3]) * Basis(Vector3.RIGHT, f[4])
		var ring := PackedVector3Array()
		for k in 33:
			var a := TAU * k / 32.0
			ring.append(at + f[0] + turn * Vector3(signf(cos(a)) * pow(absf(cos(a)), .35) * f[1] * .5, signf(sin(a)) * pow(absf(sin(a)), .35) * f[2] * .5, 0))
		Mesher.rod(seal, ring, .013, 6)
	_put(w, seal, coat(w, '', Color('161718'), {'painted': 1.0, 'rough': .7, 'shine': .3}), Transform3D.IDENTITY, 0.0, root)
	var pane := Mesher.surface()
	Timber.piece(pane, Transform3D(Basis(), at + Vector3(-.35, 1.17, aft)), Vector3(.42, .50, .008), .002)
	Timber.piece(pane, Transform3D(Basis(Vector3.RIGHT, .10), at + Vector3(0, 1.20, -box.z * .5 + .08)), Vector3(box.x - .2, .60, .008), .002)
	for sx: float in [-1.0, 1.0]: Timber.piece(pane, Transform3D(Basis(), at + Vector3(sx * (box.x * .5 - .03), 1.20, .02)), Vector3(.008, .58, box.z - .22), .002)
	var glass := ShaderMaterial.new()
	glass.shader = load('res://maps/photoreal/TidalGlass.gdshader')
	_put(w, pane, glass, Transform3D.IDENTITY, 0.0, root)
	var steel := Mesher.surface()
	Mesher.rod(steel, PackedVector3Array([at + Vector3(0, box.y, .35), at + Vector3(0, box.y + 1.7, .42)]), .024, 10)
	Mesher.rod(steel, PackedVector3Array([at + Vector3(-.45, box.y + 1.15, .40), at + Vector3(.45, box.y + 1.15, .40)]), .014, 8)
	Mesher.lathe(steel, at + Vector3(0, box.y + 1.7, .42), PackedVector2Array([Vector2(.03, 0), Vector2(.045, .02), Vector2(.045, .11), Vector2(.03, .14), Vector2(.001, .15)]), 12)
	for sx: float in [-1.0, 1.0]: Mesher.lathe(steel, at + Vector3(sx * .45, box.y + 1.02, .40), PackedVector2Array([Vector2(.001, -.02), Vector2(.05, 0), Vector2(.05, .07), Vector2(.02, .11), Vector2(.001, .12)]), 12)
	# A low bow rail and the roller the nets come in over.
	for sx: float in [-1.0, 1.0]: _pipe(steel, [Vector3(sx * 1.02, 1.06, -.6), Vector3(sx * .98, 1.45, -.8), Vector3(sx * .62, 1.62, -2.6), Vector3(sx * .05, 1.72, -3.5)], .016, 8, .15)
	Mesher.rod(steel, PackedVector3Array([Vector3(-.36, 1.42, -3.42), Vector3(.36, 1.42, -3.42)]), .055, 14)
	_put(w, steel, _steel(w, Color('b4b4ae'), .25), Transform3D.IDENTITY, 0.0, root)


## Inside the wheelhouse: a console with its wheel, throttle and sounder, a
## shelf of odds and ends, a stool, an oilskin on its hook.
static func _helm(w, root: Node3D, at: Vector3) -> void:
	var wood := Mesher.surface()
	Timber.piece(wood, Transform3D(Basis(), at + Vector3(0, .42, -.40)), Vector3(1.08, .84, .38), .02)
	Timber.piece(wood, Transform3D(Basis(Vector3.RIGHT, -.35), at + Vector3(0, .88, -.36)), Vector3(1.10, .04, .46), .012)
	Timber.piece(wood, Transform3D(Basis(), at + Vector3(-.32, .52, .20)), Vector3(.34, .05, .32), .02)
	Timber.piece(wood, Transform3D(Basis(), at + Vector3(-.32, .27, .20)), Vector3(.08, .48, .08), .01)
	_put(w, wood, _wood(w, 'weathered_brown_planks', Color('6f5c48'), {'scale': .9, 'painted': .5}), Transform3D.IDENTITY, 0.0, root)
	var dark := Mesher.surface()
	var wheel := Basis(Vector3.RIGHT, -.45)
	var ring := PackedVector3Array()
	for i in 29: ring.append(at + Vector3(-.22, .98, -.13) + wheel * Vector3(.17 * cos(TAU * i / 28.0), .17 * sin(TAU * i / 28.0), 0))
	Mesher.rod(dark, ring, .013, 8)
	for i in 3: Mesher.rod(dark, PackedVector3Array([ring[i * 28 / 6], ring[i * 28 / 6 + 14]]), .008, 6)
	Timber.piece(dark, Transform3D(Basis(Vector3.UP, -.25), at + Vector3(.28, 1.05, -.38)), Vector3(.30, .22, .12), .02)
	Timber.piece(dark, Transform3D(Basis(Vector3.RIGHT, .3), at + Vector3(.10, 1.02, -.24)), Vector3(.03, .18, .03), .008)
	Timber.piece(dark, Transform3D(Basis(), at + Vector3(.10, 1.13, -.27)), Vector3(.05, .05, .05), .015)
	_put(w, dark, coat(w, '', Color('1c1e20'), {'painted': 1.0, 'rough': .5, 'shine': .4}), Transform3D.IDENTITY, 0.0, root)
	var skin := Mesher.surface()
	var folds := [[Vector3(.50, 1.34, -.05), .05], [Vector3(.50, 1.16, -.02), .11], [Vector3(.49, .92, .02), .13], [Vector3(.50, .72, .0), .12]]
	for i in 3: Timber.piece(skin, Transform3D(Basis(Vector3.RIGHT, .08 * (i - 1)), at + (folds[i][0] + folds[i + 1][0]) * .5), Vector3(.09, .28, folds[i][1] * 2.0 + .06), .035)
	_put(w, skin, coat(w, '', Color('b8742c'), {'painted': 1.0, 'rough': .55, 'shine': .35}), Transform3D.IDENTITY, 0.0, root)


## What lies in an old working boat: crates, a heap of net with its floats.
static func _gear(w, root: Node3D) -> void:
	var tubs := Mesher.surface()
	for t: Array in [[Vector3(-.45, .32, -1.0), .25], [Vector3(.35, .32, -1.35), .22]]:
		Mesher.lathe(tubs, t[0], PackedVector2Array([Vector2(.001, .01), Vector2(t[1] * .86, .01), Vector2(t[1], .34), Vector2(t[1] + .022, .345), Vector2(t[1] + .022, .37), Vector2(t[1] - .012, .37), Vector2(t[1] * .84, .04), Vector2(.001, .04)]), 26)
	_put(w, tubs, coat(w, '', Color('8a3626'), {'painted': 1.0, 'rough': .6, 'shine': .35, 'silt': .4, 'silt_top': 1.5}), Transform3D.IDENTITY, 0.0, root)
	NetMotor.gear(w, root)


# --- The plank walk ----------------------------------------------------------------

static func _walk(w) -> void:
	var dir := Vector3(WALK_LEAN, 0, 1).normalized()
	const LONG := 52.0
	var mid := Vector3(WALK_X - 4.0 * WALK_LEAN, 1.15, -4.0)
	var turn := Basis(Vector3.UP, atan2(dir.x, dir.z))
	w.solid_at(Transform3D(turn, mid), Vector3(1.8, .08, LONG))
	for side: float in [-.85, .85]: w.solid_at(Transform3D(turn, mid + turn * Vector3(side, .5, 0)), Vector3(.08, 1.0, LONG))
	var ramps := []
	for end: float in [-1.0, 1.0]:
		var top := mid + dir * (LONG * .5 * end)
		var foot := top + dir * (3.0 * end)
		foot.y = Shape.height(foot.x, foot.z)
		top.y = mid.y + .04
		var run := foot - top
		var along := Basis.looking_at(run.normalized(), Vector3.UP)
		w.solid_at(Transform3D(along, (top + foot) * .5 - along.y * .04), Vector3(1.6, .08, run.length() + .1))
		ramps.append([top, foot, along])
	if not w.scanned: return
	var rng := RandomNumberGenerator.new()
	rng.seed = 5219
	# Deck boards across, each cut and weathered on its own; a few are newer.
	var boards := []
	for k in 5:
		var tool := Mesher.surface()
		var wide := .138 + k * .005
		Timber.piece(tool, Transform3D(Basis(Vector3.UP, PI * .5) * Basis(Vector3.RIGHT, 0.0), Vector3.ZERO), Vector3(wide, .038, 1.74), .006)
		boards.append(Mesher.finish(tool))
	var laid := [[], [], [], [], []]
	var t := -LONG * .5
	while t < LONG * .5:
		laid[rng.randi() % 5].append(Transform3D(turn * Basis(Vector3.UP, rng.randfn(0.0, .008)) * Basis(Vector3.BACK, rng.randfn(0.0, .004)), mid + turn * Vector3(rng.randfn(0.0, .0025), .019 + rng.randfn(0.0, .0025), t)))
		t += .163
	for r: Array in ramps:
		var steps := 19
		for i in steps:
			var p: Vector3 = (r[0] as Vector3).lerp(r[1], (i + .5) / steps)
			laid[rng.randi() % 5].append(Transform3D(r[2] * Basis(Vector3.UP, rng.randfn(0.0, .01)), p - r[2].y * .015))
	var deck := _wood(w, 'rough_wood', Color('b3aca2'), {'scale': .50, 'turned': 1.0, 'painted': 0.0, 'relief': 1.4, 'worn': 1.0, 'silt': .45, 'silt_top': 1.25})
	for k in 5: _many(w, boards[k], laid[k], deck)
	# Only immutable geometry is kept. The mud occlusion is per world, so
	# every arrival lays the foot marks back in their original order.
	var structure: Array = w.keep('works_walk_structure', _walk_structure.bind(mid, turn, LONG, rng))
	for foot: Vector2 in structure[2]:
		Mud.stand(foot.x, foot.y, .36, .65)
	Timber.stand(w, structure[0], _wood(w, 'rough_wood', Color('6f6a62'), {'scale': 1.1, 'painted': .7, 'relief': 1.6, 'silt': .9, 'silt_top': 1.0}))
	Timber.stand(w, structure[1], _wood(w, 'rough_wood', Color('a39c92'), {'scale': .62, 'turned': 1.0, 'painted': 0.0, 'relief': 1.4, 'worn': 1.0, 'silt': .8, 'silt_top': .98}))


static func _walk_structure(mid: Vector3, turn: Basis, long: float, rng: RandomNumberGenerator) -> Array:
	# Bearers under the deck on driven posts, tied across every other bay.
	var frame := Mesher.surface()
	for side: float in [-.62, .62]:
		var at := -long * .5
		while at < long * .5 - .1:
			Timber.piece(frame, Transform3D(turn, mid + turn * Vector3(side + rng.randfn(0.0, .008), -.075, at + 2.0)), Vector3(.075, .15, 4.02), .008)
			at += 4.0
	var posts := Mesher.surface()
	var mud_feet := PackedVector2Array()
	var bay := 0
	var t := -long * .5 + .3
	while t < long * .5:
		var feet := []
		for side: float in [-.74, .74]:
			var p := mid + turn * Vector3(side, 0, t)
			var ground := Shape.height(p.x, p.z)
			mud_feet.append(Vector2(p.x, p.z))
			var lean := Vector3(rng.randfn(0.0, .02), 0, rng.randfn(0.0, .02))
			Timber.pole(posts, PackedVector3Array([Vector3(p.x, ground - .5, p.z) - lean, Vector3(p.x, 1.10, p.z) + lean]), .072, .060, 1200 + bay * 2 + int(side > 0.0), 12, .3)
			feet.append([p, ground])
		var a: Array = feet[0]
		var b: Array = feet[1]
		Timber.piece(frame, Transform3D(turn, (a[0] + b[0]) * .5 + Vector3(0, -.20, 0) + turn.z * .085), Vector3(1.72, .12, .045), .007)
		bay += 1
		t += 2.52
	# The handrail: posts let into the edge, a cap you can lean on, one rail below.
	# At the dike lookout (26, 9) the rail on the near side opens for 2.5 m
	# ahead; the opening closes on dressed posts with a slanted brace down to
	# the deck, so no plank or bar ends in mid-air.
	var look_local: Vector3 = turn.inverse() * (Vector3(26.0, 0.0, 9.0) - mid)
	var gap_side: float = signf(look_local.x)
	var gap_t: float = look_local.z
	var gap_half: float = sqrt(maxf(0.25, 4.7 * 4.7 - pow(absf(look_local.x) - .90, 2.0)))
	for side: float in [-1.0, 1.0]:
		var opened: bool = side == gap_side
		t = -long * .5 + .1
		while t <= long * .5:
			if not opened or t < gap_t - gap_half + .2 or t > gap_t + gap_half - .2:
				var p := mid + turn * Vector3(side * .90, .36, t)
				Timber.piece(frame, Transform3D(turn * Basis(Vector3.RIGHT, rng.randfn(0.0, .012)) * Basis(Vector3.BACK, rng.randfn(0.0, .014)), p), Vector3(.075, 1.12, .075), .008)
			t += 2.036
		if opened:
			for end_t: float in [gap_t - gap_half, gap_t + gap_half]:
				var ep := mid + turn * Vector3(side * .90, .36, end_t)
				Timber.piece(frame, Transform3D(turn, ep), Vector3(.10, 1.24, .10), .010)
				var inward: float = 1.45 if end_t < gap_t else -1.45
				var high := mid + turn * Vector3(side * .90, .86, end_t)
				var low := mid + turn * Vector3(side * .84, .10, end_t + inward)
				var run := low - high
				var along := Basis.looking_at(run.normalized(), Vector3.UP)
				Timber.piece(frame, Transform3D(along, (low + high) * .5), Vector3(.065, .070, run.length()), .007)
		var at := -long * .5
		while at < long * .5 - .1:
			var c0 := at
			var c1 := at + 4.0725
			var in_gap: bool = opened and c1 > gap_t - gap_half - .3 and c0 < gap_t + gap_half + .3
			if not in_gap:
				var sag := rng.randfn(0.0, .006)
				Timber.piece(frame, Transform3D(turn * Basis(Vector3.RIGHT, sag * .5), mid + turn * Vector3(side * .90, .935, at + 2.036)), Vector3(.115, .036, 4.06), .008)
				Timber.piece(frame, Transform3D(turn * Basis(Vector3.RIGHT, -sag), mid + turn * Vector3(side * .855, .50, at + 2.036)), Vector3(.030, .088, 4.06), .006)
			at += 4.0725
	return [Timber.done(posts), Timber.done(frame), mud_feet]


# --- Behind the dike ---------------------------------------------------------------

## Power poles along the road with their slack wires, and black pines in a
## broken windbreak at the edge of the reclaimed fields.
static func _inland(w) -> void:
	var poles := Mesher.surface()
	var irons := Mesher.surface()
	var tops := []
	for i in 7:
		var x := -132.0 + i * 41.0 + 7.0 * sin(i * 2.1)
		var z := 39.4
		var y := Shape.height(x, z)
		var lean := .02 * sin(i * 3.7)
		var head := Vector3(x + lean * 9.0, y + 9.2, z)
		Mesher.lathe(poles, Vector3(x, y - .3, z), PackedVector2Array([Vector2(.17, 0), Vector2(.165, 1.5), Vector2(.105, 9.3), Vector2(.09, 9.5), Vector2(.001, 9.52)]), 16, Basis(Vector3.BACK, -lean))
		Timber.piece(irons, Transform3D(Basis(Vector3.UP, PI * .5), head + Vector3(0, -.35, 0)), Vector3(1.8, .09, .09), .006)
		Timber.piece(irons, Transform3D(Basis(Vector3.UP, PI * .5), head + Vector3(0, -1.55, 0)), Vector3(.9, .07, .07), .006)
		var own := []
		for q: Vector3 in [Vector3(0, -.20, -.82), Vector3(0, -.20, .05), Vector3(0, -.20, .82), Vector3(0, -1.45, .38)]:
			Mesher.lathe(poles, head + q + Vector3(0, -.10, 0), PackedVector2Array([Vector2(.02, 0), Vector2(.055, .03), Vector2(.03, .06), Vector2(.05, .09), Vector2(.022, .13), Vector2(.001, .14)]), 10)
			own.append(head + q)
		tops.append(own)
	_put(w, poles, coat(w, 'concrete_wall_006', Color('8f8c85'), {'scale': .5, 'painted': .7, 'rough': .95, 'shine': .12}))
	_put(w, irons, _steel(w, Color('8b8d8a'), .4))
	# Power wires sag between the poles. TidalWire draws them in the alpha pass
	# so they stay in the sky but never shine back from the wet mud.
	var wires := Mesher.surface()
	for i in tops.size() - 1:
		for k in 4:
			var path := PackedVector3Array()
			for s in 15:
				var t := s / 14.0
				path.append((tops[i][k] as Vector3).lerp(tops[i + 1][k], t) - Vector3(0, (.75 + .12 * k) * 4.0 * t * (1.0 - t), 0))
			Mesher.rod(wires, path, .009, 6)
	var wire_mat := ShaderMaterial.new()
	wire_mat.shader = load('res://maps/photoreal/TidalWire.gdshader')
	var cables := _put(w, wires, wire_mat)
	cables.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Not on the water mirror's layer: its camera draws layer 1, so the wires
	# stay in the sky without being mirrored as bright threads on the mud.
	cables.layers = 2
	load('res://maps/photoreal/TidalPlants.gd').windbreak(w, windbreak_poses())


## CPU placements shared by the windbreak and its headless layout trial.
static func windbreak_poses() -> Array:
	var pines := [[], [], []]
	var rng := RandomNumberGenerator.new()
	rng.seed = 5220
	for i in 420:
		var x := rng.randf_range(-118.0, 118.0)
		var z := rng.randf_range(45.0, 104.0)
		var clump := Shape.n(x * .045 + 5.0, z * .06)
		if clump < lerpf(.56, .46, smoothstep(55.0, 95.0, z)) or (absf(x + 4.0) < 9.0 and z < 62.0): continue
		var crowded := false
		for own: Array in pines:
			for t: Transform3D in own: crowded = crowded or Vector2(t.origin.x - x, t.origin.z - z).length() < 2.6
		if crowded: continue
		var tall := rng.randf_range(.78, 1.35)
		pines[rng.randi() % 3].append(Transform3D(Basis(Vector3.UP, rng.randf_range(-.7, .7)).scaled(Vector3(tall * rng.randf_range(.9, 1.15), tall, tall * rng.randf_range(.9, 1.15))), Vector3(x, Shape.height(x, z) - .15, z)))
	return pines


## A far ridge, `long` metres across the view and `high` at its best: worn old
## hills, one shoulder running into the next.
static func ridge(long: float, high: float, seed_value: int) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 1.0
	noise.fractal_octaves = 5
	noise.fractal_gain = .46
	const WIDE := 220
	const DEEP := 14
	var rows := []
	for j in DEEP + 1:
		var row := []
		var v := j / float(DEEP)
		for i in WIDE + 1:
			var u := i / float(WIDE) * 2.0 - 1.0
			var x := u * long * .5
			# Tapers unevenly to both ends; the crest wanders to and fro.
			var ends := smoothstep(0.0, .62, 1.0 - absf(u))
			var crest := (.62 + .55 * noise.get_noise_2d(x / long * 2.2, 3.0) + .20 * noise.get_noise_2d(x / long * 7.0, 9.0)) * ends
			var across := sin(minf(v * 1.12, 1.0) * PI * .5)
			var spur := .20 * noise.get_noise_2d(x / long * 16.0, v * 1.4 + 20.0) * (1.0 - v)
			# Forest canopy and rocky knolls roughen the nearer ridges.
			var tree := .052 * noise.get_noise_2d(x / long * 70.0, v * 5.0) + .030 * noise.get_noise_2d(x / long * 180.0, v * 11.0)
			row.append(Vector3(x, high * maxf(crest * clampf(across + spur, 0.0, 1.1) + tree * ends, 0.0) * 1.35, (1.0 - v) * long * .16))
		rows.append(row)
	return Timber.skin(rows)
