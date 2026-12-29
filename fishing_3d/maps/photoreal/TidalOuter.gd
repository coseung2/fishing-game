extends RefCounted
## Optional detail in the 60..100 m annulus, stationary low-water coordinates.
## Only produces candidate transforms; does not modify map bounds, collision or existing scenery.
const Eco := preload("res://maps/photoreal/Ecotope.gd")
const Shape := preload("res://maps/photoreal/TidalShape.gd")
const Weir := preload("res://scripts/fishing/Weir.gd")
const SEED := 8524917
const CLUMP_SEED := 8524918
const PLANT_SEED := 8524919
## Suaeda stands in separate clumps and glasswort in one band along each bank.
## "cluster" is the clump's or band's own cover here, so nothing grows outside.
const HABITATS := {
	"suaeda": {"weight": 1.0, "shore_m": [10, 32, 2], "height_m": [.17, .32, .04], "cluster_weight": 1.0},
	"glasswort": {"weight": 1.0, "shore_m": [3, 10, 1], "height_m": [.12, .23, .04], "cluster_weight": 1.0},
	"grass": {"weight": .81, "height_m": [.55, 1.65, .20], "cluster_weight": .7},
	"pine": {"weight": .84, "height_m": [.90, 1.5, .20], "tree_m": [5.5, 16, 1.0], "cluster_weight": .65},
}
# Distances from the actual ebb channel; follow its bends, not concentric height rings.
# [channel z, bank side, metres from bank, along-flow length].
const BANK := [[-64, -1, 12, 5], [-73, 1, 7, 7], [-81, -1, 15, 6], [-87, 1, 8, 4], [-69, 1, 21, 6]]
const BANK_TOP := [Vector2(-67, 24.5), Vector2(79, 25.5), Vector2(88, 24)]
const CAP := {"suaeda": 3200, "glasswort": 800, "grass": 48, "pine": 6}
const CLUMPS := 22
## Salt plants are thrown down as tufts of one to three, never on a lattice.
const MIN_GAP := .22 # no two salt plants closer than this
const TUFT_APART := .40 # between the first plants of two tufts in a clump
const TUFTS_M2 := 4.5 # asked for; TUFT_APART lets fewer in
const BAND_TUFTS_M2 := 6.0
const CELL := .5 # lookup cell, no smaller than any distance asked of _clear
const HOLE_R := .30 # bare spots about 0.6 m across
const HOLE_M2 := 3.5 # one to about every so many square metres
const BAND_STEP := .5
## Full plant to 6 m, lighter one to 16 m, a six-triangle stand-in beyond.
## By small tiles: a tile changes whole, and a full plant is 5,000 triangles.
const SALT_TILE := 5.0
const SALT_NEAR := [6.0, 16.0]
## The earlier thin scatter is still drawn from the SEED stream and thrown away,
## only so that the grass and pine drawn after it stay exactly where they were.
const OLD_BANK := {
	"suaeda": [{"weight": .83, "shore_m": [9, 32, 4], "height_m": [.19, .32, .04], "cluster_weight": .9}, 90],
	"glasswort": [{"weight": .89, "shore_m": [4, 11, 2], "height_m": [.12, .23, .04], "cluster_weight": .85}, 75],
}

## Ground this file may plant at all.
static func _open(p: Vector2) -> bool:
	if p.length_squared() <= 3600 or p.length_squared() >= 10000: return false
	if Shape.shore(p.x, p.y) < 2 or absf(p.x - 24.0 - .12 * p.y) <= 1.4: return false
	if p.distance_to(Weir.SITE) < Weir.R_OUT + 4: return false
	for i in Shape.BERTHS.size():
		if Shape.berth(i).distance_squared_to(p) < 52: return false
	if Shape.cut(p.x, p.y) > .018: return false # active runnels stay bare
	if p.y >= -75 and p.y < 22 and Shape.marsh(p.x, p.y) > 0: return false # legacy bed owns this ground
	return true

## cover < 0 takes the shared patch noise. size is the range of the plant's scale.
static func _test_at(out: Dictionary, kind: String, p: Vector2, rng: RandomNumberGenerator, trees: PackedVector2Array, rule: Dictionary, cap: int, cover := -1.0, size := Vector2(.5, 1.07)) -> void:
	if out[kind].size() >= cap or not _open(p): return
	var shore := Shape.shore(p.x, p.y)
	var h := Shape.height(p.x, p.y)
	var nearest := 10000.0
	if kind == "pine":
		for old in trees: nearest = minf(nearest, p.distance_to(old))
		for t: Transform3D in out.pine: nearest = minf(nearest, p.distance_to(Vector2(t.origin.x, t.origin.z)))
	var sample := {"shore_m": shore, "height_m": h, "tree_m": nearest, "cluster": cover if cover >= 0.0 else Eco.cluster_at(p, SEED, 5.8)}
	if not Eco.accepts(rule, sample, rng): return
	var s := rng.randf_range(size.x, size.y)
	var sink := .018
	if kind == "glasswort": s *= .71 # shorter green salt-marsh proxy; not a new model
	if kind == "pine":
		s = rng.randf_range(.78, .97)
		sink = .15
	var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s)
	out[kind].append(Transform3D(basis, Vector3(p.x, h - sink * s, p.y)))

## Suaeda clumps, 4.5 to 11 m across (the ragged rim adds up to a tenth either
## way), by turns on the two banks. Same list every time.
static func clumps() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = CLUMP_SEED
	var out := []
	for attempt in 4000:
		if out.size() >= CLUMPS: break
		var side := 1.0 if out.size() % 2 else -1.0
		var z := rng.randf_range(-98.0, -50.0)
		var x := Shape.cx(z) + side * (Shape.half_width(z) + rng.randf_range(12.0, 28.0))
		var r := lerpf(2.25, 5.5, pow(rng.randf(), 1.4))
		var edge := minf(rng.randf_range(1.0, 2.0), r * .6)
		var at := Vector2(x, z)
		if at.length() < 64.0 or at.length() > 97.0 or not _open(at) or Shape.height(x, z) < .17: continue
		var apart := true
		for c: Dictionary in out: apart = apart and at.distance_to(c.at) >= c.r + r + 1.2
		if apart: out.append({"at": at, "r": r, "edge": edge})
	return out

## Points kept in CELL squares: nothing already there within gap of p?
static func _clear(grid: Dictionary, p: Vector2, gap: float) -> bool:
	var c := Vector2i(floori(p.x / CELL), floori(p.y / CELL))
	for i in range(-1, 2):
		for j in range(-1, 2):
			for q: Vector2 in grid.get(c + Vector2i(i, j), []):
				if p.distance_squared_to(q) < gap * gap: return false
	return true

static func _note(grid: Dictionary, p: Vector2) -> void:
	var c := Vector2i(floori(p.x / CELL), floori(p.y / CELL))
	if not grid.has(c): grid[c] = []
	grid[c].append(p)

## Big in the middle of a stand (1.0 to 1.25), small at its edge (0.4 to 0.6);
## far is 0 at the middle and 1 at the edge.
static func _size(far: float) -> Vector2:
	var t := smoothstep(.2, 1.0, far)
	return Vector2(lerpf(1.0, .4, t), lerpf(1.25, .6, t))

## One tuft: its members stand MIN_GAP to 0.30 m from the first, inside reach
## of heart and clear of the bare spots.
static func _tuft(out: Dictionary, kind: String, at: Vector2, rng: RandomNumberGenerator, trees: PackedVector2Array, cover: float, size: Vector2, plants: Dictionary, holes: Dictionary, heart: Vector2, reach: float) -> void:
	var n := 1 + int(rng.randf() < .7) + int(rng.randf() < .45)
	for k in n:
		var p := at
		if k > 0: p += Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(MIN_GAP + .005, .30)
		if p.distance_to(heart) >= reach or not _clear(plants, p, MIN_GAP) or not _clear(holes, p, HOLE_R): continue
		var had: int = out[kind].size()
		_test_at(out, kind, p, rng, trees, HABITATS[kind], CAP[kind], cover, size)
		if out[kind].size() > had: _note(plants, p)

static func _plant_clumps(out: Dictionary, rng: RandomNumberGenerator, trees: PackedVector2Array, plants: Dictionary) -> void:
	var list := clumps()
	for k in list.size():
		var at: Vector2 = list[k].at
		var r: float = list[k].r
		var edge: float = list[k].edge
		var holes := {}
		for h in int(PI * r * r / HOLE_M2):
			_note(holes, at + Vector2.from_angle(rng.randf() * TAU) * r * sqrt(rng.randf()))
		var tufts := {}
		var want := int(PI * r * r * TUFTS_M2)
		var made := 0
		for attempt in want * 6:
			if made >= want: break
			var off := Vector2.from_angle(rng.randf() * TAU) * r * 1.1 * sqrt(rng.randf())
			var a := off.angle()
			var rim := r * (1.0 + .2 * (Shape.n(cos(a) * 1.7 + k * 7.3, sin(a) * 1.7 + k * 3.1) - .5))
			var d := off.length()
			if d >= rim or not _clear(tufts, at + off, TUFT_APART): continue
			_note(tufts, at + off)
			made += 1
			# Full inside, thinning over the outer 1 to 2 m.
			var thin := clampf((d - (rim - edge)) / edge, 0.0, 1.0)
			_tuft(out, "suaeda", at + off, rng, trees, lerpf(1.0, .2, thin), _size(d / rim), plants, holes, at, rim)

## Glasswort: a band 1 to 3 m wide following each bank. Drains, boats and the
## road line still break it.
static func _plant_band(out: Dictionary, rng: RandomNumberGenerator, trees: PackedVector2Array, plants: Dictionary) -> void:
	for side: float in [-1.0, 1.0]:
		var tufts := {}
		var holes := {}
		var owed := 0.0
		var bare := 0.0
		var z := -99.6
		while z < -40.0:
			var mid := 6.2 + 2.2 * (Shape.n(z * .085 + side * 9.0, 3.5) - .5)
			var wide := lerpf(1.0, 3.0, smoothstep(.25, .75, Shape.n(z * .13 + side * 31.0, 11.5)))
			# On the road's bank the band passes beside the road, not under it.
			var road := side * (24.0 + .12 * z - Shape.cx(z)) - Shape.half_width(z)
			if side > 0.0 and absf(mid - road) < 1.5 + wide * .5:
				mid = road - 1.5 - wide * .5
				if mid - wide * .5 < 3.0: mid = road + 1.5 + wide * .5
			bare += wide * BAND_STEP / HOLE_M2
			while bare >= 1.0:
				bare -= 1.0
				var hz := z + rng.randf() * BAND_STEP
				_note(holes, Vector2(Shape.cx(hz) + side * (Shape.half_width(hz) + mid + rng.randf_range(-.5, .5) * wide), hz))
			owed += wide * BAND_STEP * BAND_TUFTS_M2
			while owed >= 1.0:
				owed -= 1.0
				var across := rng.randf_range(-.5, .5) * (wide - .3)
				var zz := z + rng.randf() * BAND_STEP
				var p := Vector2(Shape.cx(zz) + side * (Shape.half_width(zz) + mid + across), zz)
				if not _clear(tufts, p, TUFT_APART * .8): continue
				_note(tufts, p)
				_tuft(out, "glasswort", p, rng, trees, 1.0, _size(absf(across) / (wide * .5)), plants, holes, p, 1.0)
			z += BAND_STEP

static func layout(trees: PackedVector2Array) -> Dictionary:
	var out := {"suaeda": [], "glasswort": [], "grass": [], "pine": []}
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var dropped := {"suaeda": [], "glasswort": []}
	for row: Array in BANK:
		for j in 80:
			var z := float(row[0]) + rng.randfn() * float(row[3])
			var x := Shape.cx(z) + float(row[1]) * (Shape.half_width(z) + float(row[2]) + rng.randfn() * 2.25)
			var kind := "glasswort" if row[2] < 10 else "suaeda"
			_test_at(dropped, kind, Vector2(x,z), rng, trees, OLD_BANK[kind][0], OLD_BANK[kind][1])
	for center: Vector2 in BANK_TOP:
		for j in 50:
			_test_at(out, "grass", center + Vector2(rng.randfn() * 4.8, rng.randfn() * .85), rng, trees, HABITATS.grass, CAP.grass)
	for i in 160:
		# Lee of the bank; no road, cables or sluice corridor.
		var p := Vector2(rng.randf_range(-90,90), rng.randf_range(45,60))
		if absf(p.x) > 20: _test_at(out, "pine", p, rng, trees, HABITATS.pine, CAP.pine)
	var bed := RandomNumberGenerator.new()
	bed.seed = PLANT_SEED
	var plants := {}
	_plant_clumps(out, bed, trees, plants)
	_plant_band(out, bed, trees, plants)
	return out

static func prepare(w, sets: Array) -> void:
	var trees := PackedVector2Array()
	for group: Array in sets:
		for t: Transform3D in group: trees.append(Vector2(t.origin.x, t.origin.z))
	w.set_meta(&"tidal_outer_layout", w.keep("outer_layout", layout.bind(trees)))

static func field(w, kind: String, meshes: Array, ends: Array, skin: Material) -> void:
	if not w.has_meta(&"tidal_outer_layout"): return
	var poses: Array = w.get_meta(&"tidal_outer_layout")[kind]
	if poses.is_empty(): return
	var before: int = w.get_child_count()
	# Separate batches share the existing geometry/material by reference and do not
	# alter anyone else's instance transforms, bounds, or LOD ranges.
	var works := preload("res://maps/photoreal/TidalWorks.gd")
	if kind == "suaeda" or kind == "glasswort":
		works.field(w, meshes.slice(0, 2), SALT_NEAR, poses, skin, SALT_TILE, false)
		var far: int = w.get_child_count()
		# Mean colour is measured after the original far mesh upload (8-bit
		# packed colours), not from pristine SurfaceTool input.
		var tone: Variant = w.keep("outer_salt_tone_" + kind, _stand_tone.bind(meshes[-1]))
		works.field(w, [_stand_in(meshes[-1], tone)], [ends[-1]], poses, skin, SALT_TILE, false)
		for i in range(far, w.get_child_count()): w.get_child(i).visibility_range_begin = SALT_NEAR[1]
	else:
		works.field(w, meshes, ends, poses, skin, 14.0, false)
	for i in range(before, w.get_child_count()):
		w.get_child(i).set_meta(&"tidal_outer_kind", kind)

## Three upright diamonds in the plant's own mean colour and height: six
## triangles where the lightest plant mesh has several hundred.
static func _stand_tone(from: Mesh) -> Color:
	var painted: Variant = from.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var tones: PackedColorArray = painted if painted != null else PackedColorArray([Color.WHITE])
	var tone := Color(0, 0, 0)
	for c in tones: tone += c
	return tone / float(maxi(1, tones.size()))


static func _stand_in(from: Mesh, saved: Variant = null) -> ArrayMesh:
	var tone: Color = saved if saved is Color and is_finite(saved.r) and is_finite(saved.g) and is_finite(saved.b) and is_finite(saved.a) else _stand_tone(from)
	var box := from.get_aabb()
	var tall := box.end.y
	var half := maxf(box.size.x, box.size.z) * .34
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 3:
		var side := Vector3(cos(k * PI / 3.0), 0, sin(k * PI / 3.0))
		var up := (side.cross(Vector3.UP) * .35 + Vector3.UP).normalized()
		var foot := [Vector3.ZERO, tone * .72]
		var left := [-side * half + Vector3(0, tall * .55, 0), tone]
		var right := [side * half + Vector3(0, tall * .55, 0), tone]
		var top := [Vector3(0, tall * .92, 0), tone * 1.12]
		for v: Array in [foot, left, right, left, top, right]:
			st.set_normal(up)
			st.set_color(v[1])
			st.add_vertex(v[0])
	return st.commit()
