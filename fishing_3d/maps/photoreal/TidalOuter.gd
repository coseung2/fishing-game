extends RefCounted
## Optional detail in the 60..100 m annulus, stationary low-water coordinates.
## Only produces candidate transforms; does not modify map bounds, collision or existing scenery.
const Eco := preload("res://maps/photoreal/Ecotope.gd")
const Shape := preload("res://maps/photoreal/TidalShape.gd")
const Weir := preload("res://scripts/fishing/Weir.gd")
const SEED := 8524917
const HABITATS := {
	"suaeda": {"weight": .83, "shore_m": [9, 32, 4], "height_m": [.19, .32, .04], "cluster_weight": .9},
	"glasswort": {"weight": .89, "shore_m": [4, 11, 2], "height_m": [.12, .23, .04], "cluster_weight": .85},
	"grass": {"weight": .81, "height_m": [.55, 1.65, .20], "cluster_weight": .7},
	"pine": {"weight": .84, "height_m": [.90, 1.5, .20], "tree_m": [5.5, 16, 1.0], "cluster_weight": .65},
}
# Distances from the actual ebb channel; follow its bends, not concentric height rings.
# [channel z, bank side, metres from bank, along-flow length].
const BANK := [[-64, -1, 12, 5], [-73, 1, 7, 7], [-81, -1, 15, 6], [-87, 1, 8, 4], [-69, 1, 21, 6]]
const BANK_TOP := [Vector2(-67, 24.5), Vector2(79, 25.5), Vector2(88, 24)]
const CAP := {"suaeda": 90, "glasswort": 75, "grass": 48, "pine": 6}

static func _test_at(out: Dictionary, kind: String, p: Vector2, rng: RandomNumberGenerator, trees: PackedVector2Array) -> void:
	if out[kind].size() >= CAP[kind] or p.length_squared() <= 3600 or p.length_squared() >= 10000: return
	var shore := Shape.shore(p.x, p.y)
	if shore < 2 or absf(p.x - 24.0 - .12 * p.y) <= 1.4: return
	if p.distance_to(Weir.SITE) < Weir.R_OUT + 4: return
	for i in Shape.BERTHS.size():
		if Shape.berth(i).distance_squared_to(p) < 52: return
	if Shape.cut(p.x, p.y) > .018: return # active runnels stay bare
	if p.y >= -75 and p.y < 22 and Shape.marsh(p.x, p.y) > 0: return # legacy bed owns this ground
	var h := Shape.height(p.x, p.y)
	var nearest := 10000.0
	if kind == "pine":
		for old in trees: nearest = minf(nearest, p.distance_to(old))
		for t: Transform3D in out.pine: nearest = minf(nearest, p.distance_to(Vector2(t.origin.x, t.origin.z)))
	var sample := {"shore_m": shore, "height_m": h, "tree_m": nearest, "cluster": Eco.cluster_at(p, SEED, 5.8)}
	if not Eco.accepts(HABITATS[kind], sample, rng): return
	var s := rng.randf_range(.5, 1.07)
	var sink := .018
	if kind == "glasswort": s *= .71 # shorter green salt-marsh proxy; not a new model
	if kind == "pine":
		s = rng.randf_range(.78, .97)
		sink = .15
	var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s)
	out[kind].append(Transform3D(basis, Vector3(p.x, h - sink * s, p.y)))

static func layout(trees: PackedVector2Array) -> Dictionary:
	var out := {"suaeda": [], "glasswort": [], "grass": [], "pine": []}
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	for row: Array in BANK:
		for j in 80:
			var z := float(row[0]) + rng.randfn() * float(row[3])
			var x := Shape.cx(z) + float(row[1]) * (Shape.half_width(z) + float(row[2]) + rng.randfn() * 2.25)
			var kind := "glasswort" if row[2] < 10 else "suaeda"
			_test_at(out, kind, Vector2(x,z), rng, trees)
	for center: Vector2 in BANK_TOP:
		for j in 50:
			_test_at(out, "grass", center + Vector2(rng.randfn() * 4.8, rng.randfn() * .85), rng, trees)
	for i in 160:
		# Lee of the bank; no road, cables or sluice corridor.
		var p := Vector2(rng.randf_range(-90,90), rng.randf_range(45,60))
		if absf(p.x) > 20: _test_at(out, "pine", p, rng, trees)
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
