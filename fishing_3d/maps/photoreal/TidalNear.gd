extends RefCounted
## Ground clutter within reach of the eye on the mudflat: crab burrow mouths
## (1-4 cm), pellets thrown round them and half-buried shells. Clusters are
## grown on a 2 m grid from a position hash, in low-frequency crab colony
## zones on firm mud, seepweed edges and the low banks of the creek and
## runnels, never in standing water. Real MultiMesh geometry, never shader dots.

const Shape := preload('res://maps/photoreal/TidalShape.gd')
const Weir := preload('res://scripts/fishing/Weir.gd')

const CELL := 2.0
const BOUND := 60.0 # TidalFlat.walk_radius: the mud the angler can reach.
const LAND_Z := 21.0 # Foot of the dike; above it is turf and concrete.
const TILE := 6.0
const RANGES := [14.0, 7.0, 15.0, 15.0, 9.0, 15.0] # burrows, pellets, clams, oysters, shards, shell mud rims: metres from the tile centre.
const FADES := [1.4, 0.9, 1.8, 1.8, 1.2, 1.8]


static func _mat(tint: Color, wet := .05, gain := .5) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load('res://maps/photoreal/TidalNear.gdshader')
	m.set_shader_parameter('wet', wet)
	m.set_shader_parameter('gain', gain)
	m.set_shader_parameter('tint', Vector3(tint.r, tint.g, tint.b))
	return m


static func _hole() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim := Color(.30, .25, .21)
	var dark := Color(.055, .045, .036)
	var seg := 12
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var o0 := Vector3(cos(a0), 0, sin(a0))
		var o1 := Vector3(cos(a1), 0, sin(a1))
		var i0 := Vector3(cos(a0) * .56, -.22, sin(a0) * .56)
		var i1 := Vector3(cos(a1) * .56, -.22, sin(a1) * .56)
		for tri in [[o0, i0, o1, rim, dark], [o1, i0, i1, rim, dark]]:
			for q in 3:
				st.set_color(tri[3 + int(q == 2)])
				st.add_vertex(tri[q])
		st.set_color(dark)
		st.add_vertex(Vector3(0, -.38, 0))
		st.set_color(dark)
		st.add_vertex(i1)
		st.set_color(dark)
		st.add_vertex(i0)
	st.generate_normals()
	return st.commit()


static func _pellet() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c := Color(.22, .185, .145)
	var seg := 6
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		for tri in [[Vector3(0, .9, 0), Vector3(cos(a0), 0, sin(a0)), Vector3(cos(a1), 0, sin(a1))],
				[Vector3(0, -.7, 0), Vector3(cos(a1), 0, sin(a1)), Vector3(cos(a0), 0, sin(a0))]]:
			for q in tri:
				st.set_color(c * (1.0 if q.y > -0.1 else .8))
				st.add_vertex(q)
	st.generate_normals()
	return st.commit()


static func _clam() -> ArrayMesh:
	# A half-buried clam valve (바지락, 동죽): 3.4-4 cm long when placed. A
	# curved oval fan with nine ribs radiating from the hinge, concentric
	# growth bands, mud-stained at the hinge and in the grooves, worn pale on
	# the crests. Colours are albedo after the material's half gain.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 26
	var rings := [.08, .24, .44, .64, .82, .94, 1.0]
	var ribs := 9.0
	var hinge := Vector3(0, .02, .42)
	var pt := func(a: float, r: float) -> Vector3:
		var wob := 1.0 + .035 * sin(a * 7.0 + .6) + .018 * sin(a * 13.0)
		var x := sin(a) * r * .78 * wob
		var z := .42 - cos(a) * r * 1.42
		var rib := .5 + .5 * cos(a * ribs)
		var y := .32 * sin(r * PI * .5) * (.86 + .14 * cos(a * 2.0)) + .095 * rib * r + .024 * cos(r * 19.0) * r
		return Vector3(x, y, z)
	var shade := func(a: float, r: float) -> Color:
		var rib := .5 + .5 * cos(a * ribs)
		var crest := Color(.26, .225, .165)
		var trough := Color(.115, .098, .072)
		var stain := Color(.062, .052, .040)
		var c := trough.lerp(crest, smoothstep(.40, .82, rib) * (.58 + .42 * r))
		var mud := smoothstep(.58, 1.0, 1.0 - r) * .60 + smoothstep(.82, 1.0, r) * .55
		c = c.lerp(stain, clamp(mud, 0.0, 1.0))
		# Growth lines: a faint pale band every few millimetres of the valve.
		return c * (.90 + .12 * sin(r * 21.0 + .4))
	var a0 := -1.42
	for i in seg:
		var a1: float = lerpf(-1.42, 1.42, float(i + 1) / seg)
		var q0: Vector3 = pt.call(a0, rings[0])
		var q1: Vector3 = pt.call(a1, rings[0])
		for q: Vector3 in [hinge, q0, q1]:
			st.set_color(shade.call(a0, .1))
			st.add_vertex(q)
		for j in rings.size() - 1:
			var p00: Vector3 = pt.call(a0, rings[j])
			var p01: Vector3 = pt.call(a1, rings[j])
			var p10: Vector3 = pt.call(a0, rings[j + 1])
			var p11: Vector3 = pt.call(a1, rings[j + 1])
			var c0: Color = shade.call(a0, rings[j])
			var c1: Color = shade.call(a1, rings[j])
			var c2: Color = shade.call(a0, rings[j + 1])
			var c3: Color = shade.call(a1, rings[j + 1])
			for q: Array in [[p00, c0], [p10, c2], [p01, c1], [p10, c2], [p11, c3], [p01, c1]]:
				st.set_color(q[1])
				st.add_vertex(q[0])
		a0 = a1
	st.generate_normals()
	return st.commit()


static func _oyster() -> ArrayMesh:
	# An oyster valve (굴): 6-7 cm long, rough and fluted, thin at the rim and
	# thicker/whiter at the hinge, grey-brown with mud lodged between the
	# five flutes. Curved, so only a tilted, half-buried part shows above mud.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 24
	var rings := [.10, .28, .50, .72, .89, 1.0]
	var flutes := 5.0
	var hinge := Vector3(0, .02, .34)
	var pt := func(a: float, r: float) -> Vector3:
		var wob := 1.0 + .17 * sin(a * 5.0 + .4) + .08 * sin(a * 9.0 + 1.1)
		var x := sin(a) * r * .60 * wob
		var z := .34 - cos(a) * r * 1.16 * wob
		var flute := .5 + .5 * cos(a * flutes + .4)
		var y := .28 * sin(r * PI * .5) * (.80 + .20 * cos(a * 2.2)) + .125 * flute * r + .030 * cos(r * 15.0) * r
		return Vector3(x, y, z)
	var shade := func(a: float, r: float) -> Color:
		var flute := .5 + .5 * cos(a * flutes + .4)
		var crest := Color(.215, .185, .140)
		var trough := Color(.105, .090, .070)
		var stain := Color(.055, .046, .036)
		var c := trough.lerp(crest, smoothstep(.34, .78, flute) * (.52 + .48 * r))
		var mud := smoothstep(.55, 1.0, 1.0 - r) * .62 + smoothstep(.84, 1.0, r) * .58
		c = c.lerp(stain, clamp(mud, 0.0, 1.0))
		return c * (.86 + .18 * sin(r * 13.0 + a * 2.0))
	var a0 := -1.36
	for i in seg:
		var a1: float = lerpf(-1.36, 1.36, float(i + 1) / seg)
		var q0: Vector3 = pt.call(a0, rings[0])
		var q1: Vector3 = pt.call(a1, rings[0])
		for q: Vector3 in [hinge, q0, q1]:
			st.set_color(shade.call(a0, .1))
			st.add_vertex(q)
		for j in rings.size() - 1:
			var p00: Vector3 = pt.call(a0, rings[j])
			var p01: Vector3 = pt.call(a1, rings[j])
			var p10: Vector3 = pt.call(a0, rings[j + 1])
			var p11: Vector3 = pt.call(a1, rings[j + 1])
			var c0: Color = shade.call(a0, rings[j])
			var c1: Color = shade.call(a1, rings[j])
			var c2: Color = shade.call(a0, rings[j + 1])
			var c3: Color = shade.call(a1, rings[j + 1])
			for q: Array in [[p00, c0], [p10, c2], [p01, c1], [p10, c2], [p11, c3], [p01, c1]]:
				st.set_color(q[1])
				st.add_vertex(q[0])
		a0 = a1
	st.generate_normals()
	return st.commit()


static func _shell_rim() -> ArrayMesh:
	# The mud the shell pressed up as it settled: a low, broken collar darker
	# and wetter than the ground around it, so the valve sits in the mud rather
	# than on it. Radius 1.3, about 0.3 high before the flat placement.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var prof := [[1.28, -.10], [1.10, .03], [.94, .17], [.78, .28], [.62, .25], [.50, .12], [.42, -.04]]
	var cols := [Color(.060, .051, .041), Color(.082, .070, .057), Color(.112, .097, .080), Color(.124, .108, .090), Color(.110, .096, .080), Color(.078, .068, .056), Color(.056, .048, .040)]
	var seg := 14
	var rows := []
	for j in prof.size():
		var row := []
		var rr: float = prof[j][0]
		var yy: float = prof[j][1]
		for i in seg + 1:
			var a := TAU * i / seg
			var wob := 1.0 + .17 * sin(a * 2.0 + .8) + .10 * sin(a * 5.0 + 2.3)
			row.append([Vector3(cos(a) * rr * wob, yy + .035 * sin(a * 3.0 + 1.1) * rr, sin(a) * rr * wob * .84), cols[j]])
		rows.append(row)
	for j in prof.size() - 1:
		for i in seg:
			for k: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var v: Array = rows[j + k.y][i + k.x]
				st.set_color(v[1])
				st.add_vertex(v[0])
	st.generate_normals()
	return st.commit()


static func _shard() -> ArrayMesh:
	# A broken shell chip: an irregular fan, thin and a little domed, with a
	# jagged rim; grey and mud-stained rather than a white flake.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pale := Color(.195, .168, .128)
	var inner := Color(.105, .090, .070)
	var seg := 7
	var pts: Array = []
	for i in seg:
		var a := TAU * i / seg + .3
		var r := .70 + .30 * sin(i * 2.3 + .7)
		pts.append([Vector3(cos(a) * r, .04 * (1.0 - r * .5), sin(a) * r * (.64 + .18 * cos(i * 1.7))), a])
	for i in seg:
		var p0: Array = pts[i]
		var p1: Array = pts[(i + 1) % seg]
		var tone := .78 + .22 * cos(float(p0[1]) * 3.0 + .5)
		for q: Array in [[Vector3(0, .16, 0), pale * tone, 1], [p1[0], pale * tone * .78, 1], [p0[0], pale * tone * .78, 1],
				[Vector3(0, -.05, 0), inner, 0], [p0[0], inner * 1.0, 0], [p1[0], inner, 0]]:
			st.set_color(q[1])
			st.add_vertex(q[0])
	st.generate_normals()
	return st.commit()


static func _clod() -> ArrayMesh:
	# A lump of mud the ebb left: uneven, rounded, flattened, damp and darker
	# underneath, a drier crust on top. Radius 1, about 0.8 high; scaled down
	# to 8-26 cm across when placed.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var prof := [[.72, -.16], [.94, -.05], [1.0, .10], [.90, .28], [.68, .44], [.42, .555], [.22, .585]]
	var cols := [Color(.070, .064, .057), Color(.086, .079, .070), Color(.102, .094, .083), Color(.114, .105, .092), Color(.120, .110, .096), Color(.124, .114, .099), Color(.124, .114, .099)]
	var seg := 12
	var rings := []
	for j in prof.size():
		var row := []
		var rr: float = prof[j][0]
		var yy: float = prof[j][1]
		for i in seg + 1:
			var a := TAU * i / seg
			var wob := 1.0 + .15 * sin(a * 3.0 + .7) + .09 * sin(a * 5.0 + 2.1) * rr + .05 * sin(a * 2.0 + 4.0)
			var x := cos(a) * rr * wob
			var z := sin(a) * rr * wob * (.82 + .10 * sin(a * 2.0 + 1.3))
			var y := yy + .045 * sin(a * 2.0 + .9) * rr
			row.append([Vector3(x, y, z), cols[j]])
		rings.append(row)
	for j in prof.size() - 1:
		for i in seg:
			for k: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var v: Array = rings[j + k.y][i + k.x]
				st.set_color(v[1])
				st.add_vertex(v[0])
	var top := Vector3(.05, .63, -.04)
	for i in seg:
		var v0: Array = rings[prof.size() - 1][i]
		var v1: Array = rings[prof.size() - 1][i + 1]
		for q: Array in [[v0[0], cols[6]], [v1[0], cols[6]], [top, cols[6]]]:
			st.set_color(q[1])
			st.add_vertex(q[0])
	st.generate_normals()
	return st.commit()


## A deterministic value in [0, 1) for a grid cell and salt.
static func _rnd(ix: int, iz: int, salt: int) -> float:
	return Shape.h(float(ix) * .731 + float(salt) * 3.71, float(iz) * .917 + float(salt) * 5.13)


## Metres of dry mud between this spot and the nearest standing water in the
## baked pool field; large off the field, so far corners are open mud.
static func _dry_margin(x: float, z: float) -> float:
	if Shape.pool_field.is_empty() or Shape.ground_field.is_empty(): return 1.0
	if x < Shape.RILL_AT.x or x >= Shape.RILL_AT.x + Shape.RILL_SPAN.x or z < Shape.RILL_AT.y or z >= Shape.RILL_AT.y + Shape.RILL_SPAN.y: return 1.0
	var i := clampi(int((x - Shape.RILL_AT.x) / .10), 0, 1039)
	var j := clampi(int((z - Shape.RILL_AT.y) / .10), 0, 779)
	var k := j * 1040 + i
	return Shape.ground_field[k] - Shape.pool_field[k]


static func _firm(x: float, z: float) -> bool:
	if Shape.height(x, z) < .085: return false
	if Shape.cut(x, z) > .022: return false
	return _dry_margin(x, z) >= .006


static func _particle_ok(x: float, z: float) -> bool:
	if Weir.in_pool(x, z, .25): return false
	if Shape.height(x, z) < .065: return false
	if Shape.cut(x, z) > .028: return false
	return _dry_margin(x, z) >= .004


static func _spot_ok(x: float, z: float) -> bool:
	if Weir.in_pool(x, z, .35): return false
	if x * x + z * z > BOUND * BOUND: return false
	if z > LAND_Z: return false
	# Concrete apron and its landing, the plank walk, and the grounded hulls.
	if absf(x) < 9.2 and z > 13.0: return false
	if z > -34.0 and z < 24.0 and absf(x - (24.0 + z * .12)) <= 1.35: return false
	for k in Shape.BERTHS.size():
		var b: Array = Shape.BERTHS[k]
		var at := Shape.berth(k)
		var way := Vector2(-sin(b[4]), -cos(b[4]))
		var off := Vector2(x - at.x, z - at.y)
		if absf(off.dot(way)) < b[5] * .62 + 1.3 and absf(off.cross(way)) < b[6] * .5 + .9: return false
	if Shape.shore(x, z) < .5: return false
	return _firm(x, z)


## How well a spot suits a crab colony: patches of low-frequency noise leave
## wide empty stretches; inside the patches, firm crowns, the dry banks of the
## creek and runnels and the fringes of seepweed get the most.
static func _chance(x: float, z: float) -> float:
	var zone := Shape.n(x * .07 + 31.0, z * .07 + 7.0) * .58 + Shape.n(x * .19 + 13.0, z * .19 + 5.0) * .42
	var patch := smoothstep(.42, .51, zone)
	if patch <= 0.0: return 0.0
	var around := (Shape.height(x + 1.7, z) + Shape.height(x - 1.7, z) + Shape.height(x, z + 1.7) + Shape.height(x, z - 1.7)) * .25
	var crown := smoothstep(.002, .026, Shape.height(x, z) - around)
	var d := Shape.shore(x, z)
	var bank := smoothstep(1.0, 3.5, d) * (1.0 - smoothstep(6.0, 12.0, d))
	var m := Shape.marsh(x, z)
	var edge := 0.0
	if m > .015:
		var stand := Shape.n(x * .12 + 7.0, z * .12 + 3.0) * .42 + Shape.n(x * .37 + 21.0, z * .37 + 11.0) * .30 + Shape.n(x * 1.25 + 3.0, z * 1.25) * .20 + Shape.n(x * 2.3 + 11.0, z * 2.3 + 5.0) * .08 + .09 * (m - .6)
		edge = smoothstep(.24, .34, stand) * (1.0 - smoothstep(.44, .54, stand))
	var pref := clampf(.78 + .32 * bank + .38 * edge + .32 * crown, 0.0, 1.2)
	return clampf(patch * pref, 0.0, 1.0)


## Cluster centre in cell (ix, iz), or Vector2.INF when that cell is empty.
static func center_at(ix: int, iz: int) -> Vector2:
	var cx := (float(ix) + .15 + .70 * _rnd(ix, iz, 1)) * CELL
	var cz := (float(iz) + .15 + .70 * _rnd(ix, iz, 2)) * CELL
	if not _spot_ok(cx, cz): return Vector2.INF
	if _rnd(ix, iz, 3) > _chance(cx, cz): return Vector2.INF
	return Vector2(cx, cz)


static func cluster_centers() -> PackedVector2Array:
	var out := PackedVector2Array()
	var x0 := int(floor(-BOUND / CELL))
	var x1 := int(ceil(BOUND / CELL))
	var z0 := int(floor(-BOUND / CELL))
	var z1 := int(ceil(LAND_Z / CELL))
	for iz in range(z0, z1):
		for ix in range(x0, x1):
			var c := center_at(ix, iz)
			if c.is_finite(): out.append(c)
	return out


## High-tide strandline: near the creek or sea waterline and at the wet margin
## of the pools and runnels; shells are commoner here.
static func _tide(x: float, z: float) -> float:
	var d := Shape.shore(x, z)
	var band := 1.0 - smoothstep(.5, 3.8, absf(d - 1.1))
	var pool := 1.0 - smoothstep(.012, .085, _dry_margin(x, z))
	var c := Shape.cut(x, z)
	var rill := 0.0
	if c > .004: rill = 1.0 - smoothstep(.008, .048, c)
	return clampf(maxf(band, maxf(pool, rill)), 0.0, 1.0)


static func _put(tiles: Dictionary, kind: int, pos: Vector3, turn: float, s: float, tilt := 0.0, wide := 1.0, squash := 1.0) -> void:
	var key := Vector2i(floori(pos.x / TILE), floori(pos.z / TILE))
	if not tiles.has(key):
		var blank := []
		for k in 6: blank.append([])
		tiles[key] = blank
	var flat := .45 if kind == 0 else (.80 if kind == 1 else 1.0)
	var bucket: Array = tiles[key]
	var lean := Basis.from_euler(Vector3(tilt * sin(turn * 1.7 + .3), turn, tilt * cos(turn * 2.3 + .7)))
	bucket[kind].append(Transform3D(lean.scaled(Vector3(s * wide, s * flat * squash, s)), pos))


static func _grow(ix: int, iz: int, cx: float, cz: float, tiles: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(_rnd(ix, iz, 4) * 2147483647.0)
	var reach := rng.randf_range(.52, .88)
	var tide := _tide(cx, cz)
	var want := rng.randi_range(8, 16)
	var holes: Array = []
	for h in want:
		for attempt in 8:
			var a := rng.randf() * TAU
			var r := sqrt(rng.randf()) * reach
			var hx := cx + cos(a) * r
			var hz := cz + sin(a) * r
			if not _particle_ok(hx, hz): continue
			holes.append(Vector2(hx, hz))
			break
	if holes.size() < 6: return
	for hi in holes.size():
		var hp: Vector2 = holes[hi]
		var hy := Shape.height(hp.x, hp.y)
		# 2-4 cm mouths read as burrows standing on the mud, not specks.
		var hr := .011 if hi % 2 == 0 else .020
		_put(tiles, 0, Vector3(hp.x, hy + .0015, hp.y), rng.randf() * TAU, hr)
		var pn := rng.randi_range(14, 24)
		for p in pn:
			var pa := rng.randf() * TAU
			var pr := rng.randf_range(.055, .24)
			var px := hp.x + cos(pa) * pr
			var pz := hp.y + sin(pa) * pr
			if not _particle_ok(px, pz) or _dry_margin(px, pz) < .002: continue
			var ps := rng.randf_range(.0034, .0074)
			# Each pellet sits on its own ground; never reuse another hole's height.
			_put(tiles, 1, Vector3(px, Shape.height(px, pz) + ps * .55, pz), rng.randf() * TAU, ps)
	# Whole shells, fewer with distance: clams 3.4-4.2 cm, oysters 6-7.5 cm,
	# half buried, tilted and sitting in the mud each pressed up around itself.
	var sh := 0
	if rng.randf() < .30: sh += 1
	if tide > .40 and rng.randf() < .62: sh += rng.randi_range(1, 2)
	sh = mini(sh, 4)
	for s in sh:
		for attempt in 12:
			var sa := rng.randf() * TAU
			var sr := rng.randf_range(.12, .62)
			var sx := cx + cos(sa) * sr
			var sz := cz + sin(sa) * sr
			if not _particle_ok(sx, sz): continue
			var kind := 2
			var sc := 0.0
			var tilt := 0.0
			var wide := 1.0
			if rng.randf() < clampf(.18 + .34 * tide, 0.0, .55):
				kind = 3
				sc = rng.randf_range(.031, .038)
				tilt = rng.randf_range(.14, .52)
				wide = rng.randf_range(.88, 1.12)
			else:
				sc = rng.randf_range(.0185, .0225)
				tilt = rng.randf_range(.08, .40)
				wide = rng.randf_range(.90, 1.10)
			var gy := Shape.height(sx, sz)
			# The value leans out of the mud, its lower rim below the surface;
			# the collar of pushed-up mud sits under it.
			_put(tiles, kind, Vector3(sx, gy - sc * .15, sz), rng.randf() * TAU, sc, tilt, wide)
			_put(tiles, 5, Vector3(sx, gy - .0015, sz), rng.randf() * TAU, sc * 1.42, 0.0, rng.randf_range(.85, 1.18), .78)
			break
	# Broken shell chips collect at the same tide line and round the clusters.
	var fr := 0
	if tide > .26 and rng.randf() < .45: fr = 1
	for f in fr:
		for attempt in 8:
			var fa := rng.randf() * TAU
			var fd := rng.randf_range(.08, .58)
			var fx := cx + cos(fa) * fd
			var fz := cz + sin(fa) * fd
			if not _particle_ok(fx, fz): continue
			_put(tiles, 4, Vector3(fx, Shape.height(fx, fz) - .0012, fz), rng.randf() * TAU, rng.randf_range(.0055, .014), rng.randf_range(.04, .22))
			break


## Mud clods 8 to 26 cm across, left where the ebb drained: along runnel and
## pool rims and the creek bank, in patches by terrain noise, over all the
## walkable mud and never by view. Real MultiMesh lumps in 6 m tiles; the
## shader's clod relief carries the same ground farther off.
static func _clod_berths() -> Array:
	var out := []
	for k in Shape.BERTHS.size():
		var b: Array = Shape.BERTHS[k]
		out.append([Shape.berth(k),Vector2(-sin(b[4]), -cos(b[4])), b[5] * .62 + 1.3,b[6] * .5 + .9])
	return out


static func _clod_ok(x: float, z: float, berths := []) -> bool:
	if Weir.in_pool(x, z, .3): return false
	if x * x + z * z > BOUND * BOUND: return false
	if z > LAND_Z: return false
	if absf(x) < 9.2 and z > 13.0: return false
	if z > -34.0 and z < 24.0 and absf(x - (24.0 + z * .12)) <= 1.35: return false
	for b: Array in (_clod_berths() if berths.is_empty() else berths):
		var at: Vector2 = b[0]
		var way: Vector2 = b[1]
		var off := Vector2(x - at.x, z - at.y)
		if absf(off.dot(way)) < b[2] and absf(off.cross(way)) < b[3]: return false
	if Shape.shore(x, z) < .45: return false
	if Shape.marsh(x, z) > .55: return false
	if Shape.height(x, z) < .06 or Shape.cut(x, z) > .11: return false
	return _dry_margin(x, z) >= .002


static func _clod_chance(x: float, z: float) -> float:
	var zone := Shape.n(x * .10 + 41.0, z * .10 + 9.0) * .55 + Shape.n(x * .27 + 7.0, z * .27 + 23.0) * .30 + Shape.n(x * .83 + 3.0, z * .83 + 17.0) * .15
	var patch := smoothstep(.40, .64, zone)
	if patch <= 0.0: return 0.0
	# Left where the water has just gone: rill banks, pool rims, creek bank.
	var cut := Shape.cut(x, z)
	var drain := _dry_margin(x, z)
	var d := Shape.shore(x, z)
	var edge := (1.0 - smoothstep(.006, .036, cut)) if cut > .002 else 0.0
	edge = maxf(edge, 1.0 - smoothstep(.012, .090, drain))
	edge = maxf(edge, (1.0 - smoothstep(.6, 2.8, absf(d - 1.2))) * .8)
	return clampf(patch * (.30 + .55 * edge), 0.0, .82)


static func _clods(life) -> void:
	var tiles := {}
	var berths := _clod_berths()
	var x0 := int(floor(-BOUND / CELL))
	var x1 := int(ceil(BOUND / CELL))
	var z0 := int(floor(-BOUND / CELL))
	var z1 := int(ceil(LAND_Z / CELL))
	for iz in range(z0, z1):
		for ix in range(x0, x1):
			var cx := (float(ix) + .12 + .76 * _rnd(ix, iz, 21)) * CELL
			var cz := (float(iz) + .12 + .76 * _rnd(ix, iz, 22)) * CELL
			if _rnd(ix, iz, 23) > _clod_chance(cx, cz): continue
			if not _clod_ok(cx, cz, berths): continue
			var count := 1 + (1 if _rnd(ix, iz, 24) < .45 else 0) + (1 if _rnd(ix, iz, 25) < .22 else 0)
			for k in count:
				var a := _rnd(ix, iz, 26 + k) * TAU
				var r := _rnd(ix, iz, 30 + k) * .52
				var x := cx + cos(a) * r
				var z := cz + sin(a) * r
				if not _clod_ok(x, z, berths): continue
				var s := .038 + .075 * _rnd(ix, iz, 34 + k)
				var squash := .44 + .34 * _rnd(ix, iz, 38 + k)
				var wide := .82 + .40 * _rnd(ix, iz, 42 + k)
				var xf := Transform3D(Basis(Vector3.UP, _rnd(ix, iz, 46 + k) * TAU).scaled(Vector3(s * wide, s * squash, s)), Vector3(x, Shape.height(x, z) - s * .15, z))
				var key := Vector2i(floori(x / TILE), floori(z / TILE))
				if not tiles.has(key): tiles[key] = []
				(tiles[key] as Array).append(xf)
	if tiles.is_empty(): return
	var mesh := _clod()
	var mat := _mat(Color(.45, .43, .40), .62, 1.0)
	mesh.surface_set_material(0, mat)
	for key: Vector2i in tiles:
		var poses: Array = tiles[key]
		var centre := Vector3((key.x + .5) * TILE, 0.0, (key.y + .5) * TILE)
		var ysum := 0.0
		for xf: Transform3D in poses: ysum += xf.origin.y
		centre.y = ysum / float(poses.size())
		var node: MultiMeshInstance3D = life._many(mesh, poses.size(), 0.0, 2)
		node.name = 'TidalNear_clod_%d_%d' % [key.x, key.y]
		var mm := node.multimesh
		for i in poses.size():
			var xf: Transform3D = poses[i]
			xf.origin -= centre
			mm.set_instance_transform(i, xf)
			mm.set_instance_custom_data(i, Color(fposmod(i * .173, 1.0), 0, 0, 0))
		node.position = centre
		node.material_override = mat
		node.custom_aabb = AABB(Vector3(-TILE * .5 - .2, -2.0, -TILE * .5 - .2), Vector3(TILE + .4, 4.0, TILE + .4))
		node.visibility_range_end = RANGES[4]
		node.visibility_range_end_margin = FADES[4]
		node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


## Where every burrow, pellet and shell lies: tile -> six lists of poses.
static func _strewn() -> Dictionary:
	var tiles := {}
	var x0 := int(floor(-BOUND / CELL))
	var x1 := int(ceil(BOUND / CELL))
	var z0 := int(floor(-BOUND / CELL))
	var z1 := int(ceil(LAND_Z / CELL))
	for iz in range(z0, z1):
		for ix in range(x0, x1):
			var c := center_at(ix, iz)
			if c.is_finite(): _grow(ix, iz, c.x, c.y, tiles)
	return tiles


static func build(life) -> void:
	_clods(life)
	var tiles: Dictionary = life.world.keep('near', _strewn)
	if tiles.is_empty(): return
	var meshes: Array = [_hole(), _pellet(), _clam(), _oyster(), _shard(), _shell_rim()]
	var names := ['burrow', 'pellet', 'clam', 'oyster', 'shard', 'shellrim']
	var tints := [Color(.030, .028, .025), Color(.27, .23, .19), Color(.27, .255, .225), Color(.27, .255, .225), Color(.25, .23, .20), Color(.20, .175, .15)]
	var wets := [.95, .90, .45, .55, .35, .85]
	var gains := [.5, .5, .5, .5, .5, .5]
	for kind in 6:
		var mesh: ArrayMesh = meshes[kind]
		var mat := _mat(tints[kind], wets[kind], gains[kind])
		mesh.surface_set_material(0, mat)
		for key: Vector2i in tiles:
			var poses: Array = tiles[key][kind]
			if poses.is_empty(): continue
			var centre := Vector3((key.x + .5) * TILE, 0.0, (key.y + .5) * TILE)
			var ysum := 0.0
			for xf: Transform3D in poses: ysum += xf.origin.y
			centre.y = ysum / float(poses.size())
			var node: MultiMeshInstance3D = life._many(mesh, poses.size(), 0.0, 2)
			node.name = 'TidalNear_%s_%d_%d' % [names[kind], key.x, key.y]
			var mm := node.multimesh
			for i in poses.size():
				var xf: Transform3D = poses[i]
				xf.origin -= centre
				mm.set_instance_transform(i, xf)
				mm.set_instance_custom_data(i, Color(fposmod(i * .173, 1.0), 0, 0, 0))
			node.position = centre
			node.material_override = mat
			node.custom_aabb = AABB(Vector3(-TILE * .5, -2.0, -TILE * .5), Vector3(TILE, 4.0, TILE))
			node.visibility_range_end = RANGES[kind]
			node.visibility_range_end_margin = FADES[kind]
			node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
