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
const PITCH := .40 # with JITTER, neighbours stand 0.31 to 0.50 m apart
const JITTER := .045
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

## cover < 0 takes the shared patch noise.
static func _test_at(out: Dictionary, kind: String, p: Vector2, rng: RandomNumberGenerator, trees: PackedVector2Array, rule: Dictionary, cap: int, cover := -1.0) -> void:
	if out[kind].size() >= cap or not _open(p): return
	var shore := Shape.shore(p.x, p.y)
	var h := Shape.height(p.x, p.y)
	var nearest := 10000.0
	if kind == "pine":
		for old in trees: nearest = minf(nearest, p.distance_to(old))
		for t: Transform3D in out.pine: nearest = minf(nearest, p.distance_to(Vector2(t.origin.x, t.origin.z)))
	var sample := {"shore_m": shore, "height_m": h, "tree_m": nearest, "cluster": cover if cover >= 0.0 else Eco.cluster_at(p, SEED, 5.8)}
	if not Eco.accepts(rule, sample, rng): return
	var s := rng.randf_range(.5, 1.07)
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

static func _plant_clumps(out: Dictionary, rng: RandomNumberGenerator, trees: PackedVector2Array) -> void:
	var list := clumps()
	for k in list.size():
		var at: Vector2 = list[k].at
		var r: float = list[k].r
		var edge: float = list[k].edge
		var m := ceili(r * 1.1 / PITCH)
		for i in range(-m, m + 1):
			for j in range(-m, m + 1):
				var off := Vector2(i, j) * PITCH + Vector2(rng.randf_range(-JITTER, JITTER), rng.randf_range(-JITTER, JITTER))
				var a := off.angle()
				var rim := r * (1.0 + .2 * (Shape.n(cos(a) * 1.7 + k * 7.3, sin(a) * 1.7 + k * 3.1) - .5))
				var d := off.length()
				if d >= rim: continue
				# Full inside, thinning over the outer 1 to 2 m.
				var thin := clampf((d - (rim - edge)) / edge, 0.0, 1.0)
				_test_at(out, "suaeda", at + off, rng, trees, HABITATS.suaeda, CAP.suaeda, lerpf(1.0, .12, thin))

## Glasswort: a band 1 to 3 m wide following each bank. Drains, boats and the
## road line still break it.
static func _plant_band(out: Dictionary, rng: RandomNumberGenerator, trees: PackedVector2Array) -> void:
	for side: float in [-1.0, 1.0]:
		var z := -99.6
		while z < -40.0:
			var mid := 6.2 + 2.2 * (Shape.n(z * .085 + side * 9.0, 3.5) - .5)
			var wide := lerpf(1.0, 3.0, smoothstep(.25, .75, Shape.n(z * .13 + side * 31.0, 11.5)))
			# On the road's bank the band passes beside the road, not under it.
			var road := side * (24.0 + .12 * z - Shape.cx(z)) - Shape.half_width(z)
			if side > 0.0 and absf(mid - road) < 1.5 + wide * .5:
				mid = road - 1.5 - wide * .5
				if mid - wide * .5 < 3.0: mid = road + 1.5 + wide * .5
			var across := -wide * .5 + PITCH * .5
			while across < wide * .5:
				var zz := z + rng.randf_range(-JITTER, JITTER)
				var x := Shape.cx(zz) + side * (Shape.half_width(zz) + mid + across + rng.randf_range(-JITTER, JITTER))
				_test_at(out, "glasswort", Vector2(x, zz), rng, trees, HABITATS.glasswort, CAP.glasswort, 1.0)
				across += PITCH
			z += PITCH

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
	_plant_clumps(out, bed, trees)
	_plant_band(out, bed, trees)
	return out

static func prepare(w, sets: Array) -> void:
	var trees := PackedVector2Array()
	for group: Array in sets:
		for t: Transform3D in group: trees.append(Vector2(t.origin.x, t.origin.z))
	w.set_meta(&"tidal_outer_layout", layout(trees))

static func field(w, kind: String, meshes: Array, ends: Array, skin: Material) -> void:
	if not w.has_meta(&"tidal_outer_layout"): return
	var poses: Array = w.get_meta(&"tidal_outer_layout")[kind]
	if poses.is_empty(): return
	var before: int = w.get_child_count()
	# Separate batches share the existing geometry/material by reference and do not
	# alter anyone else's instance transforms, bounds, or LOD ranges.
	preload("res://maps/photoreal/TidalWorks.gd").field(w, meshes, ends, poses, skin, 14.0, false)
	for i in range(before, w.get_child_count()):
		w.get_child(i).set_meta(&"tidal_outer_kind", kind)
