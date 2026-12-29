extends "res://tools/CheckedTree.gd"
## CI: (?m)^WEIR_TRIAL: [1-9]\d* checks, 0 failures$
## The stone weir of the tidal flat: the pure rules and state (tide groups,
## species from the map's own weights, rare big mullet/bass lifted by kept
## tides, stones falling 0-3 a tide, one fish lost per open gap, scooping only
## what entered), its own save beside the journal (.weir-v1.json, .bak, locked
## when both are broken, old saves untouched), the site rule and wall/pool on
## the real terrain, a real Walker walking from the spawn through the entrance
## in and out of the wall while the rest of the wall blocks, [E] through Lake
## to the existing catch result, and the existing random streams and layout
## staying put with the weir off and on.
const Weir := preload("res://scripts/fishing/Weir.gd")
const WeirLog := preload("res://scripts/records/WeirLog.gd")
const Shape := preload("res://maps/photoreal/TidalShape.gd")
const TidalMud := preload("res://maps/photoreal/TidalMud.gd")
const MapCatalog := preload("res://maps/MapCatalog.gd")
const GameClock := preload("res://scripts/fishing/GameClock.gd")
const Baked := preload("res://maps/Baked.gd")
const DT := 1.0 / 60.0
## The 1.2 m close-up eye. The drawn-ground checks sample the ground mesh
## through the same ring and triangles the camera shows from here.
const PAINTED_EYE := Vector2(7.398, -11.501)
const EXPOSE_TOP := 0.25
const EXPOSE_R := 7.85
const BURY_MIN := 0.030
const BURY_MAX := 0.080
const SPILL_BURY_MIN := 0.030
const SPILL_BURY_MAX := 0.060

var checks := 0
var failures := 0
var catalog: Array = []
var _shape_fn: Callable = Callable()


func _weir_shape(x: float, z: float) -> float:
	return Weir.pool_ground(Shape.height(x, z), x, z)


func _painted_ground(x: float, z: float) -> float:
	if not _shape_fn.is_valid(): _shape_fn = Callable(self, "_weir_shape")
	return TidalMud.drawn_at(PAINTED_EYE, x, z, _shape_fn)


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("WEIR_FAIL: ", what)


func remove_tree(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path): return
	for entry in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(entry))
	for entry in DirAccess.get_directories_at(path):
		remove_tree(path.path_join(entry))
	DirAccess.remove_absolute(path)


func lay_shape() -> void:
	# As the scanned game lays its baked runnels/rills before building.
	var parts: Dictionary = Baked.read("tidal_flat")
	if Shape.runs == null and parts.has("runnels_0"): Shape.lay(parts["runnels_0"])
	if Shape.rills == null and parts.has("rills_0"): Shape.lay_rills(parts["rills_0"])
	if Shape.flat_n == null and parts.has("flat_n_0"): Shape.lay_flat_n(parts["flat_n_0"])


func run() -> void:
	catalog = JSON.parse_string(FileAccess.get_file_as_string("res://catalog.json"))
	check(catalog is Array and catalog.size() == 160, "catalog loads")
	pure_checks()
	var folder := "user://weir-trial-" + Crypto.new().generate_random_bytes(10).hex_encode()
	if DirAccess.make_dir_absolute(folder) != OK:
		check(false, "make a fresh folder")
	else:
		log_checks(folder.path_join("legacy.json"))
		await map_checks(folder)
		await lake_checks(folder)
		remove_tree(folder)
		check(not DirAccess.dir_exists_absolute(folder), "the trial folder is removed")
	print("WEIR_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


# --- Pure rules -------------------------------------------------------------------

func pure_checks() -> void:
	var weights: Array = MapCatalog.TIDAL
	var allowed := {}
	for row in weights.size():
		if float(weights[row]) > 0.0: allowed[row] = true
	var big_rows := {}
	for row in catalog.size():
		if str(catalog[row].get("species_id", "")) in Weir.BIG_SPECIES and weights[row] > 0: big_rows[row] = true
	check(big_rows.size() == 2, "both big-fish species are in the map's weights")
	# Tide clock: group number turns at the flood's first minute.
	check(Weir.FLOOD_START == 350.0 and Weir.tide_at(350.0) == 0 and Weir.tide_at(349.9) == -1, "the tide group turns at the flood's first minute")
	check(Weir.tide_at(1069.9) == 0 and Weir.tide_at(1070.0) == 1 and Weir.tide_at(500.0) == 0, "a group runs from flood to next flood")
	var stages := {300.0: "low", 350.0: "flood", 500.0: "flood", 660.0: "high", 800.0: "ebb", 950.0: "ebb", 1015.0: "low", 1080.0: "flood"}
	for m: float in stages:
		check(Weir.stage_at(m) == stages[m], "stage at %s is %s" % [str(m), stages[m]])
	check(not Weir.trapped_at(500.0) and not Weir.trapped_at(700.0) and Weir.trapped_at(870.0) and Weir.trapped_at(1010.0), "trapped only at the ebb's end and low water")
	check(not Weir.trapped_at(859.0) and Weir.trapped_at(860.0), "trap begins at the last-ebb minute (860)")
	# Draw: deterministic, 3-7, existing species weights only, own sizes and seeds.
	var a := Weir.draw(41, 0, weights, catalog)
	var b := Weir.draw(41, 0, weights, catalog)
	check(a.size() >= Weir.COUNT_MIN and a.size() <= Weir.COUNT_MAX and a == b, "the same tide draws the same %d fish" % a.size())
	var counts_ok := true
	var rows_ok := true
	var sizes_ok := true
	var differs := 0
	for t in range(0, 120):
		var d := Weir.draw(1000 + t, 0, weights, catalog)
		if d.size() < Weir.COUNT_MIN or d.size() > Weir.COUNT_MAX: counts_ok = false
		for one: Dictionary in d:
			if not allowed.has(int(one.row)): rows_ok = false
			if not (is_finite(float(one.cm)) and float(one.cm) > 0.0 and int(one.seed) > 0): sizes_ok = false
			if str(one.species) != str(catalog[int(one.row)].get("species_id", "")): rows_ok = false
		if d != Weir.draw(1001 + t, 0, weights, catalog): differs += 1
	check(counts_ok, "every tide brings 3 to 7 fish")
	check(rows_ok, "every drawn fish is a species of the map's own weights")
	check(sizes_ok, "every fish has a positive length and look")
	check(differs >= 100, "neighbouring tides bring different groups (%d of 120)" % differs)
	# Big-fish chance rises with kept tides, at most 1.5 times.
	check(is_equal_approx(Weir.big_mult(0), 1.0) and is_equal_approx(Weir.big_mult(5), 1.5) and is_equal_approx(Weir.big_mult(99), 1.5), "the kept-tide factor caps at 1.5")
	var n := 2000
	var bonus0 := 0
	var bonus5 := 0
	var bonus_ok := true
	for t in range(5000, 5000 + n):
		for one: Dictionary in Weir.draw(t, 0, weights, catalog):
			if bool(one.bonus):
				bonus0 += 1
				if not (bool(one.big) and big_rows.has(int(one.row))): bonus_ok = false
		for one: Dictionary in Weir.draw(t, 5, weights, catalog):
			if bool(one.bonus):
				bonus5 += 1
				if not (bool(one.big) and big_rows.has(int(one.row))): bonus_ok = false
	check(bonus_ok, "a rare big fish is always a big mullet or sea bass in a big size class")
	var r0 := float(bonus0) / float(n)
	var r5 := float(bonus5) / float(n)
	check(bonus5 > bonus0 and r0 > .11 and r0 < .19 and r5 / maxf(r0, .0001) > 1.3 and r5 / maxf(r0, .0001) < 1.7, "kept tides lift the big-fish rate about 1.5 times: %.3f to %.3f" % [r0, r5])
	# Falls: deterministic, 0-3, never the entrance columns, distinct.
	var seen_counts := {}
	var falls_ok := true
	for t in range(2000, 3200):
		var one := Weir.falls(t)
		if one != Weir.falls(t): falls_ok = false
		seen_counts[one.size()] = int(seen_counts.get(one.size(), 0)) + 1
		if one.size() < 0 or one.size() > 3 or one.size() != _unique(one): falls_ok = false
		for slot in one:
			if slot < 1 or slot > Weir.COLUMNS - 2: falls_ok = false
	check(falls_ok, "each tide's fallen stones are 0 to 3 distinct columns away from the entrance")
	var all_counts := true
	for k in 4:
		if int(seen_counts.get(k, 0)) < 100: all_counts = false
	check(all_counts, "0, 1, 2 and 3 fallen stones all happen: %s" % str(seen_counts))
	# A tide with gaps loses exactly that many fish at the trap; repairs save them.
	var gap_tide := -1
	for t in range(0, 80):
		if Weir.falls(t).size() >= 1:
			gap_tide = t
			break
	check(gap_tide >= 0, "found a tide whose wall loses at least one stone")
	var t0 := float(gap_tide) * 720.0 + Weir.FLOOD_START
	var flood_min := t0 + 100.0
	var last_ebb_min := t0 + 510.0 # 350 + 510 = 860: since low = 570
	var low_min := t0 + 660.0
	var next_flood := t0 + 720.0 + 1.0
	check(Weir.stage_at(flood_min) == "flood" and Weir.trapped_at(last_ebb_min) and Weir.stage_at(low_min) == "low", "the gap tide's test minutes sit in flood, last ebb and low")
	var st := Weir.new()
	st.setup(weights, catalog, flood_min)
	var entered := st.fish.size()
	var gaps := Weir.falls(gap_tide).size()
	check(st.tide == gap_tide and entered >= 3 and entered <= 7, "a fresh weir starts with this tide's %d fish" % entered)
	check(st.gap_count() == gaps and gaps >= 1, "the tide's %d fallen stones are down" % gaps)
	var ev := st.tick(last_ebb_min, weights, catalog)
	var lost_n := 0
	for e: Dictionary in ev:
		if e.kind == "escape": lost_n = (e.indices as Array).size()
	check(st.trapped_done and lost_n == mini(gaps, entered), "the trap loses one fish per gap: %d of %d gone" % [lost_n, gaps])
	check(st.present_count() == entered - mini(gaps, entered), "the pool keeps only the fish that did not slip out")
	# No time to lose a fish twice.
	st.tick(low_min, weights, catalog)
	check(st.present_count() == entered - mini(gaps, entered), "the trap takes fish only once a tide")
	# A kept wall: repairs before the trap keep every fish and lift streak.
	var st2 := Weir.new()
	st2.setup(weights, catalog, flood_min)
	for slot in Weir.falls(gap_tide):
		check(st2.repair(slot), "column %d can be put back" % slot)
		check(not st2.repair(slot), "a standing column cannot be put back twice")
	check(st2.gap_count() == 0, "all gaps are closed before the ebb ends")
	var ev2 := st2.tick(last_ebb_min, weights, catalog)
	var lost2 := 0
	for e: Dictionary in ev2:
		if e.kind == "escape": lost2 = (e.indices as Array).size()
	check(lost2 == 0 and st2.present_count() == entered, "a repaired wall loses no fish")
	ev2 = st2.tick(next_flood, weights, catalog)
	var kinds := ev2.map(func(e: Dictionary) -> String: return str(e.kind))
	check(st2.streak == 1 and "release" in kinds and "enter" in kinds and st2.tide == gap_tide + 1, "a tide kept whole lifts the streak and the next flood lets the old fish go and brings a new group")
	# An unrepaired gap resets the streak at the next flood.
	var st3 := Weir.new()
	st3.setup(weights, catalog, flood_min)
	st3.tick(last_ebb_min, weights, catalog)
	st3.tick(next_flood, weights, catalog)
	check(st3.streak == 0, "a gap left through the tide resets the streak")
	# One tide lets you take only what came in, and a scooped fish cannot slip out later.
	var st4 := Weir.new()
	st4.setup(weights, catalog, flood_min)
	var first_i := st4.present_indices()[0]
	var first := st4.scoop(first_i)
	check(not first.is_empty() and st4.scoop(first_i).is_empty(), "a scooped fish is gone and cannot be scooped twice")
	check(st4.present_count() == entered - 1, "scooping leaves one fewer in the pool")
	check(st4.biggest.get("species", "") == first.species and is_equal_approx(float(st4.biggest.cm), float(first.cm)), "the biggest scooped fish is kept")
	st4.tick(last_ebb_min, weights, catalog)
	check(st4.present_count() == entered - 1 - mini(gaps, entered - 1), "escapes at the trap take only fish still in the pool")
	# Swimming: coming near makes them dart and splash; they stay inside the pool.
	var st5 := Weir.new()
	st5.setup(weights, catalog, flood_min)
	var before := []
	for one: Dictionary in st5.fish: before.append(one.pos as Vector2)
	var near := Vector3(Weir.POOL.x + 2.0, 1.7, Weir.POOL.y)
	var cue := st5.swim(0.02, near, true)
	check(bool(cue.darted) and not (cue.splashes as Array).is_empty(), "an angler at the pool's edge puts the fish up with splashes")
	var moved := 0.0
	var inside := true
	for i in st5.fish.size():
		st5.swim(0.25, near, false)
		st5.swim(0.25, near, false)
		var p: Vector2 = st5.fish[i].pos
		moved += p.distance_to(before[i])
		if p.distance_to(Weir.POOL) > Weir.SWIM_ROOM + .15: inside = false
	check(moved > 0.5 and inside, "darting fish move and stay in the pool (%.2f m)" % moved)
	var calm := st5.swim(0.016, near, true)
	check(not bool(calm.darted), "the dart has a cooldown")
	# Aiming: eye and view centre pick the fish looked at inside reach and cone.
	var st6 := Weir.new()
	st6.setup(weights, catalog, flood_min)
	var target_i := st6.present_indices()[1] if st6.present_count() > 1 else 0
	var target: Dictionary = st6.fish[target_i]
	var eye := Vector3(target.pos.x + 1.8, 1.6, target.pos.y + 1.8)
	var fwd := (Vector3(target.pos.x, 0.02, target.pos.y) - eye).normalized()
	check(st6.aimed(eye, fwd) == target_i, "the fish under the view centre is the one aimed at")
	var away := (-fwd + Vector3(0, 0, .4)).normalized()
	check(st6.aimed(eye, away) != target_i, "looking away misses that fish")
	check(st6.aimed(eye + Vector3(9, 0, 0), fwd) == -1, "a fish beyond reach is not taken")
	check(st6.near_pool(Vector3(Weir.POOL.x + 2.5, 1.7, Weir.POOL.y)) and not st6.near_pool(Vector3(Weir.POOL.x + 5.0, 1.7, Weir.POOL.y)), "scooping needs the angler by the pool")
	# State round trip at the same minute, and advancing over missed tides.
	var saved := st4.to_state()
	check(WeirLog._valid(saved), "the state passes the log's check")
	var st7 := Weir.new()
	st7.restore(saved, weights, catalog, last_ebb_min)
	check(st7.tide == st4.tide and st7.streak == st4.streak and st7.present_count() == st4.present_count() and st7.gap_count() == st4.gap_count(), "restoring at the same minute keeps the pool, the gaps and the streak")
	check(not st4.biggest.is_empty() and str(st7.biggest.get("species", "")) == str(st4.biggest.get("species", "")) and absf(float(st7.biggest.get("cm", 0.0)) - snappedf(float(st4.biggest.get("cm", 0.0)), 0.1)) < 0.001 and st7.trapped_done == st4.trapped_done, "restoring keeps the record (to a tenth) and the trap")
	var same_fish := st7.fish.size() == st4.fish.size()
	for i in mini(st7.fish.size(), st4.fish.size()):
		if str(st7.fish[i].species) != str(st4.fish[i].species) or not is_equal_approx(float(st7.fish[i].cm), float(st4.fish[i].cm)) or int(st7.fish[i].seed) != int(st4.fish[i].seed) or bool(st7.fish[i].caught) != bool(st4.fish[i].caught):
			same_fish = false
	check(same_fish, "restored fish are the same fish")
	var st8 := Weir.new()
	st8.restore(saved, weights, catalog, flood_min + 720.0 * 2.0)
	check(st8.tide == st4.tide + 2 and st8.streak == 0, "two missed tides with a gap reset the streak")
	# Two tides in a row end with the wall whole: the missed tide still lifts it.
	var clean := -1
	for t in range(0, 120):
		if Weir.falls(t).is_empty() and Weir.falls(t + 1).is_empty():
			clean = t
			break
	check(clean >= 0, "found two tides in a row with no stone down")
	var tc := float(clean) * 720.0 + Weir.FLOOD_START
	var stc := Weir.new()
	stc.setup(weights, catalog, tc + 100.0)
	stc.tick(tc + 510.0, weights, catalog)
	stc.tick(tc + 721.0, weights, catalog)
	check(stc.tide == clean + 1 and stc.streak == 1 and stc.gap_count() == 0, "a tide kept whole lifts the streak to 1")
	var saved_whole := stc.to_state()
	var st9 := Weir.new()
	st9.restore(saved_whole, weights, catalog, tc + 1441.0)
	check(st9.tide == clean + 2 and st9.streak == 2, "a missed tide with a whole wall keeps lifting the streak")
	# Restoring keeps repaired stones at the same tide and when the clock stands
	# before the save; only a new tide may drop its own deterministic stones.
	var restore_tide := -1
	for t in range(1, 120):
		if not Weir.falls(t).is_empty() and not Weir.falls(t - 1).is_empty() and not Weir.falls(t + 1).is_empty():
			restore_tide = t
			break
	check(restore_tide >= 0, "found a tide and its neighbours that each drop stones")
	var restore_min := float(restore_tide) * 720.0 + Weir.FLOOD_START + 100.0
	var repaired := Weir.new()
	repaired.setup(weights, catalog, restore_min)
	for slot in Weir.falls(restore_tide):
		repaired.repair(slot)
	check(repaired.tide == restore_tide and repaired.gap_count() == 0, "the saved wall has all its stones put back before the ebb")
	var repaired_state := repaired.to_state()
	var same_tide := Weir.new()
	same_tide.restore(repaired_state, weights, catalog, restore_min)
	check(same_tide.tide == restore_tide and same_tide.gap_count() == 0 and same_tide.down == repaired.down,
		"restoring at the same tide keeps repaired stones standing instead of dropping them again")
	var early_clock := Weir.new()
	early_clock.restore(repaired_state, weights, catalog, restore_min - 720.0)
	check(early_clock.tide == restore_tide - 1 and early_clock.gap_count() == 0 and early_clock.down == repaired.down,
		"restoring with the clock before the save keeps the saved repaired wall without new falls")
	var next_tide := Weir.new()
	next_tide.restore(repaired_state, weights, catalog, restore_min + 720.0)
	var next_ok := next_tide.tide == restore_tide + 1 and next_tide.gap_count() == Weir.falls(restore_tide + 1).size()
	for slot in Weir.falls(restore_tide + 1):
		if next_tide.down[slot] != 1: next_ok = false
	check(next_ok, "a new tide reached after restoring still drops its own stones")


func _unique(arr: Array) -> int:
	var seen := {}
	for v in arr: seen[v] = true
	return seen.size()


var _mesh_local := {}

func _local_verts(w, i: int) -> PackedVector3Array:
	var k: int = w._stone_kind[i]
	if not _mesh_local.has(k):
		# The native L0 mesh is a triangle soup; keep one copy of each vertex
		# for the scans and contact test.
		var arr: Array = w._kinds[k].mesh.surface_get_arrays(0)
		var soup: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var seen := {}
		var out := PackedVector3Array()
		for p in soup:
			var key := Vector3i(roundi(p.x * 500.0), roundi(p.y * 500.0), roundi(p.z * 500.0))
			if seen.has(key): continue
			seen[key] = true
			out.append(p)
		_mesh_local[k] = out
	return _mesh_local[k]


func _wall_scan(w) -> Dictionary:
	var mid_r: float = (Weir.R_IN + Weir.R_OUT) * 0.5
	var n: int = int(ceil(TAU * mid_r / 0.05))
	var cover := PackedByteArray()
	cover.resize(n)
	cover.fill(0)
	var ent := Weir.entrance_angle()
	var gap: float = float(w._ring_gap_half) + 0.012
	for k in n:
		var a: float = ent + TAU * k / n
		if absf(wrapf(a - ent, -PI, PI)) <= gap:
			cover[k] = 1
	for i in w._stones.size():
		var xf: Transform3D = w._stones[i]
		var g: float = _painted_ground(xf.origin.x, xf.origin.z)
		var ca := atan2(xf.origin.z - Weir.SITE.y, xf.origin.x - Weir.SITE.x)
		var amin := 99.0
		var amax := -99.0
		var any := false
		for lp in _local_verts(w, i):
			var p: Vector3 = xf * lp
			if p.y - g > 0.35 or p.y - g < -0.05: continue
			var rr: float = Vector2(p.x - Weir.SITE.x, p.z - Weir.SITE.y).length()
			if rr < mid_r - 1.0 or rr > mid_r + 1.0: continue
			any = true
			var a2 := atan2(p.z - Weir.SITE.y, p.x - Weir.SITE.x)
			var d := wrapf(a2 - ca, -PI, PI)
			amin = minf(amin, d)
			amax = maxf(amax, d)
		if not any: continue
		var k0 := int(floor((ca + amin - ent) / (TAU / n))) - 1
		var k1 := int(ceil((ca + amax - ent) / (TAU / n))) + 1
		for k in range(k0, k1 + 1):
			var a3: float = ent + TAU * k / n
			var d3 := wrapf(a3 - ca, -PI, PI)
			if d3 >= amin and d3 <= amax:
				cover[posmod(k, n)] = 1
	var best := 0
	var run := 0
	for k in n * 2:
		if cover[k % n] == 0:
			run += 1
			best = maxi(best, run)
		else:
			run = 0
	return {"max_run": mini(best, n), "n": n}


func _low_gap(w, i: int, xf: Transform3D) -> Vector2:
	var low_y := INF
	var low_p := Vector3.ZERO
	for lp in _local_verts(w, i):
		var p: Vector3 = xf * lp
		if p.y < low_y:
			low_y = p.y; low_p = p
	return Vector2(low_y, low_y - _painted_ground(low_p.x, low_p.z))


func _view_xform(w, i: int) -> Transform3D:
	# _set_stone writes every drawn MultiMesh (near, far, shadow) from
	# _shown_stones; in headless runs the MultiMesh read-back buffer is empty,
	# so the transform the screen is given is the one _apply_stones recorded.
	return w._shown_stones.get(i, Transform3D.IDENTITY)


func _same_xf(a: Transform3D, b: Transform3D) -> bool:
	return a.origin.distance_to(b.origin) <= 0.0005 and a.basis.is_equal_approx(b.basis)


## The lowest near-mesh vertices form a real hull face (not one point) and both
## the local pivot and the vertex mean project inside it.
func _bottom_face_ok(w, i: int, xf: Transform3D) -> bool:
	var loc := _local_verts(w, i)
	if loc.size() < 3: return false
	var lo := INF
	for lp in loc:
		lo = minf(lo, (xf * lp).y)
	var bottom: Array = []
	var mean := Vector3.ZERO
	for lp in loc:
		var p: Vector3 = xf * lp
		mean += p
		if p.y <= lo + 0.008:
			bottom.append(Vector2(p.x, p.z))
	mean /= float(loc.size())
	if bottom.size() < 3: return false
	var hull := _hull2d_pts(bottom)
	if hull.size() < 3: return false
	var area := 0.0
	for k in hull.size():
		var a: Vector2 = hull[k]
		var b: Vector2 = hull[(k + 1) % hull.size()]
		area += a.x * b.y - b.x * a.y
	area = absf(area) * 0.5
	if area < 0.0001: return false
	var piv := Vector2(xf.origin.x, xf.origin.z)
	var mc := Vector2(mean.x, mean.z)
	for c: Vector2 in [piv, mc]:
		for k in hull.size():
			var a2: Vector2 = hull[k]
			var b2: Vector2 = hull[(k + 1) % hull.size()]
			var edge := b2 - a2
			var d := _cross2(a2, b2, c) / maxf(edge.length(), 1e-6)
			if d < -0.0005: return false
	return true


func _hull2d_pts(pts: Array) -> Array:
	var p: Array = []
	for q: Vector2 in pts: p.append(q)
	p.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		if a.x != b.x: return a.x < b.x
		return a.y < b.y)
	if p.size() <= 2: return p
	var lo: Array = []
	for q: Vector2 in p:
		while lo.size() >= 2 and _cross2(lo[lo.size() - 2], lo[lo.size() - 1], q) <= 0.0:
			lo.pop_back()
		lo.append(q)
	var hi: Array = []
	for idx in range(p.size() - 1, -1, -1):
		var q2: Vector2 = p[idx]
		while hi.size() >= 2 and _cross2(hi[hi.size() - 2], hi[hi.size() - 1], q2) <= 0.0:
			hi.pop_back()
		hi.append(q2)
	lo.pop_back(); hi.pop_back()
	return lo + hi


## Every stone the screen actually holds, through the MultiMesh instances that
## draw it: the same transform as _shown_stones, its lowest near-mesh vertex
## measured against the drawn ground. Ground-touching stones must sit 3-8 cm in
## the mud and no displayed stone may be buried deeper than that.
func _displayed_scan(w) -> Dictionary:
	var out := {"n": 0, "missing": 0, "mismatch": 0, "deep": 0, "ground": 0, "ground_bad": 0,
		"min_gap": INF, "max_gap": -INF, "gaps": []}
	var moving := {}
	for slot in w._repair_anim:
		for item: Dictionary in (w._repair_anim[slot] as Dictionary).get("items", []):
			moving[int(item.stone)] = true
	for i in w._stones.size():
		if not w._shown_stones.has(i):
			out.missing += 1
			continue
		var shown: Transform3D = w._shown_stones[i]
		var view := _view_xform(w, i)
		if not _same_xf(shown, view): out.mismatch += 1
		var low := _low_gap(w, i, view)
		var gap := low.y
		out.n += 1
		out.min_gap = minf(out.min_gap, gap)
		out.max_gap = maxf(out.max_gap, gap)
		if gap < -BURY_MAX - 0.0005: out.deep += 1
		if gap <= 0.002:
			out.ground += 1
			# A stone being lifted from its spill passes through the 3-8 cm
			# band on its way up; the rest rule is for stones at rest.
			if not moving.has(i) and (gap < -BURY_MAX or gap > -BURY_MIN): out.ground_bad += 1
		if i < 24 or gap > 0.25: out.gaps.append(gap)
	return out


func _hull2d(pts: Array) -> Array:
	var p: Array = []
	for q: Vector3 in pts: p.append(Vector2(q.x, q.z))
	# Strict x then z order. (is_equal_approx here would make the comparator
	# intransitive for world-coordinate values a fraction of a millimetre apart.)
	p.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		if a.x != b.x: return a.x < b.x
		return a.y < b.y)
	if p.size() <= 2: return p
	var lo: Array = []
	for q: Vector2 in p:
		while lo.size() >= 2 and _cross2(lo[lo.size() - 2], lo[lo.size() - 1], q) <= 0.0:
			lo.pop_back()
		lo.append(q)
	var hi: Array = []
	for idx in range(p.size() - 1, -1, -1):
		var q: Vector2 = p[idx]
		while hi.size() >= 2 and _cross2(hi[hi.size() - 2], hi[hi.size() - 1], q) <= 0.0:
			hi.pop_back()
		hi.append(q)
	lo.pop_back(); hi.pop_back()
	return lo + hi


func _cross2(a: Vector2, b: Vector2, c: Vector2) -> float:
	return (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)


## The near mesh is the one drawn close; contacts are real vertex touches
## (ground within 2.8 cm, another stone's mesh within 3.5 cm), clustered so a
## single touching face is one place. A stone floats unless it has at least two
## separate contacts below its centre of mass and that centre projects inside
## (or, for two places, between) them.
func _support_ok(pts: Array, com: Vector3) -> bool:
	if pts.size() < 2: return false
	var max_y := -99.0
	for pt: Vector3 in pts: max_y = maxf(max_y, pt.y)
	if com.y + 0.006 < max_y: return false
	var hull := _hull2d(pts)
	if hull.size() == 2:
		var a: Vector2 = hull[0]
		var b: Vector2 = hull[1]
		var c := Vector2(com.x, com.z)
		var ab := b - a
		var t := clampf((c - a).dot(ab) / maxf(ab.length_squared(), 1e-8), 0.0, 1.0)
		return c.distance_to(a + ab * t) <= 0.02 and t >= 0.05 and t <= 0.95
	if hull.size() >= 3:
		var c2 := Vector2(com.x, com.z)
		for hi in hull.size():
			var a2: Vector2 = hull[hi]
			var b2: Vector2 = hull[(hi + 1) % hull.size()]
			if _cross2(a2, b2, c2) < -0.015 * maxf(0.02, a2.distance_to(b2)):
				return false
		return true
	return false


func _pt_tri_d2(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> float:
	var ab := b - a
	var ac := c - a
	var ap := p - a
	var d1 := ab.dot(ap)
	var d2 := ac.dot(ap)
	if d1 <= 0.0 and d2 <= 0.0: return p.distance_squared_to(a)
	var bp := p - b
	var d3 := ab.dot(bp)
	var d4 := ac.dot(bp)
	if d3 >= 0.0 and d4 <= d3: return p.distance_squared_to(b)
	var vc := d1 * d4 - d3 * d2
	if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0:
		return p.distance_squared_to(a + ab * (d1 / (d1 - d3)))
	var cp := p - c
	var d5 := ab.dot(cp)
	var d6 := ac.dot(cp)
	if d6 >= 0.0 and d5 <= d6: return p.distance_squared_to(c)
	var vb := d5 * d2 - d1 * d6
	if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0:
		return p.distance_squared_to(a + ac * (d2 / (d2 - d6)))
	var va := d3 * d6 - d5 * d4
	if va <= 0.0 and (d4 - d3) >= 0.0 and (d5 - d6) >= 0.0:
		return p.distance_squared_to(b + (c - b) * ((d4 - d3) / ((d4 - d3) + (d5 - d6))))
	var denom := 1.0 / (va + vb + vc)
	return p.distance_squared_to(a + ab * (vb * denom) + ac * (vc * denom))


## The near L0 mesh is the one drawn close. Its unique vertices are the contact
## probes: ground within 2.8 cm, another stone's vertex within 3.5 cm, or (for
## a flat face resting on a face) another stone's triangle within 3.5 cm. A
## stone floats unless at least two contact vertices lie at or below its centre
## of mass and that centre projects inside their hull (or, for two, on the line
## between them).
func _no_floating(w) -> Dictionary:
	var n: int = w._stones.size()
	var verts: Array = []
	var comps: Array = []
	var boxes: Array = []
	const CELL := 0.04
	const TOUCH := 0.035
	const SUPPORT_UP := 0.005
	var grid := {}
	# Cells are offset by 1024 and packed into 11 bits each (world +/-41 m).
	var cell_off: Array = []
	for dz in range(-1, 2):
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				cell_off.append(dx + (dy << 11) + (dz << 22))
	for i in n:
		var xf: Transform3D = w._stones[i]
		var loc := _local_verts(w, i)
		var v := PackedVector3Array()
		v.resize(loc.size())
		var lo := Vector3(INF, INF, INF)
		var hi := Vector3(-INF, -INF, -INF)
		for k in loc.size():
			var p: Vector3 = xf * loc[k]
			v[k] = p
			lo = Vector3(minf(lo.x, p.x), minf(lo.y, p.y), minf(lo.z, p.z))
			hi = Vector3(maxf(hi.x, p.x), maxf(hi.y, p.y), maxf(hi.z, p.z))
			var key: int = (int(floor(p.x / CELL)) + 1024) + ((int(floor(p.y / CELL)) + 1024) << 11) + ((int(floor(p.z / CELL)) + 1024) << 22)
			if not grid.has(key): grid[key] = []
			grid[key].append((i << 9) | k)
		verts.append(v)
		comps.append(xf.origin)
		boxes.append(AABB(lo, hi - lo))
	# First pass on vertices alone; most contacts are vertex-to-vertex.
	var failed: Array = []
	for i in n:
		var v: PackedVector3Array = verts[i]
		var com: Vector3 = comps[i]
		var pts: Array = []
		for k in v.size():
			var p: Vector3 = v[k]
			if p.y > com.y + SUPPORT_UP: continue
			var hit := false
			var g := _painted_ground(p.x, p.z)
			if p.y - g <= 0.028 and p.y - g >= -0.08:
				hit = true
			else:
				var base: int = (int(floor(p.x / CELL)) + 1024) + ((int(floor(p.y / CELL)) + 1024) << 11) + ((int(floor(p.z / CELL)) + 1024) << 22)
				for off: int in cell_off:
					var lst = grid.get(base + off)
					if lst == null: continue
					for enc: int in lst:
						if (enc >> 9) == i: continue
						var q: Vector3 = verts[enc >> 9][enc & 511]
						if p.distance_squared_to(q) <= TOUCH * TOUCH:
							hit = true
							break
					if hit: break
			if hit: pts.append(p)
		if not _support_ok(pts, com): failed.append(i)
	if failed.is_empty():
		return {"bad": 0, "ids": []}
	# Second pass for the failed ones: exact vertex-to-triangle distance against
	# neighbouring stones, so a flat face resting on a face still finds contacts.
	var bad := 0
	var bad_ids: Array = []
	var r2 := TOUCH * TOUCH
	for i: int in failed:
		var v: PackedVector3Array = verts[i]
		var com: Vector3 = comps[i]
		var cand := {}
		var pts: Array = []
		for k in v.size():
			var p: Vector3 = v[k]
			if p.y > com.y + SUPPORT_UP: continue
			var hit := false
			var g := _painted_ground(p.x, p.z)
			if p.y - g <= 0.028 and p.y - g >= -0.08:
				hit = true
			if not hit:
				var base: int = (int(floor(p.x / CELL)) + 1024) + ((int(floor(p.y / CELL)) + 1024) << 11) + ((int(floor(p.z / CELL)) + 1024) << 22)
				for off: int in cell_off:
					var lst = grid.get(base + off)
					if lst == null: continue
					for enc: int in lst:
						if (enc >> 9) == i: continue
						var q: Vector3 = verts[enc >> 9][enc & 511]
						if p.distance_squared_to(q) <= r2:
							hit = true
							break
					if hit: break
			if not hit:
				for j in n:
					if j == i: continue
					var bj: AABB = boxes[j]
					if p.x < bj.position.x - TOUCH or p.x > bj.end.x + TOUCH or p.y < bj.position.y - TOUCH or p.y > bj.end.y + TOUCH or p.z < bj.position.z - TOUCH or p.z > bj.end.z + TOUCH:
						continue
					if not cand.has(j):
						var xj: Transform3D = w._stones[j]
						var arrj: Array = w._kinds[w._stone_kind[j]].mesh.surface_get_arrays(0)
						var soupj: PackedVector3Array = arrj[Mesh.ARRAY_VERTEX]
						var tc := soupj.size() / 3
						var tarr := PackedVector3Array()
						tarr.resize(tc * 3)
						var tbox: Array = []
						for t in tc:
							var a: Vector3 = xj * soupj[t * 3]
							var b: Vector3 = xj * soupj[t * 3 + 1]
							var c: Vector3 = xj * soupj[t * 3 + 2]
							tarr[t * 3] = a; tarr[t * 3 + 1] = b; tarr[t * 3 + 2] = c
							var tlo := Vector3(minf(a.x, minf(b.x, c.x)), minf(a.y, minf(b.y, c.y)), minf(a.z, minf(b.z, c.z)))
							var thi := Vector3(maxf(a.x, maxf(b.x, c.x)), maxf(a.y, maxf(b.y, c.y)), maxf(a.z, maxf(b.z, c.z)))
							tbox.append(AABB(tlo, thi - tlo))
						cand[j] = {"tris": tarr, "box": tbox}
					var cn: Dictionary = cand[j]
					var tris: PackedVector3Array = cn.tris
					var tb: Array = cn.box
					for t in tb.size():
						var bb: AABB = tb[t]
						if p.x < bb.position.x - TOUCH or p.x > bb.end.x + TOUCH or p.y < bb.position.y - TOUCH or p.y > bb.end.y + TOUCH or p.z < bb.position.z - TOUCH or p.z > bb.end.z + TOUCH:
							continue
						if _pt_tri_d2(p, tris[t * 3], tris[t * 3 + 1], tris[t * 3 + 2]) <= r2:
							hit = true
							break
					if hit: break
			if hit: pts.append(p)
		if not _support_ok(pts, com):
			bad += 1
			if bad_ids.size() < 12: bad_ids.append(i)

	return {"bad": bad, "ids": bad_ids}


var _tris_local := {}

func _local_tris(w, k: int) -> PackedVector3Array:
	if _tris_local.has(k): return _tris_local[k]
	var arr: Array = w._kinds[k].mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var out := PackedVector3Array()
	if ix.size() > 0:
		for t in range(0, ix.size(), 3):
			out.append_array([v[ix[t]], v[ix[t + 1]], v[ix[t + 2]]])
	else:
		for t in range(0, v.size(), 3):
			out.append_array([v[t], v[t + 1], v[t + 2]])
	_tris_local[k] = out
	return out


func _inside_mesh(p: Vector3, tris: PackedVector3Array) -> bool:
	# Vertical ray parity: an odd number of crossings means the vertex is
	# buried inside the other stone (still touching it).
	var hits := 0
	for t in range(0, tris.size(), 3):
		var a := tris[t]; var b := tris[t + 1]; var c := tris[t + 2]
		var minx := minf(a.x, minf(b.x, c.x)) - 1e-5
		var maxx := maxf(a.x, maxf(b.x, c.x)) + 1e-5
		var minz := minf(a.z, minf(b.z, c.z)) - 1e-5
		var maxz := maxf(a.z, maxf(b.z, c.z)) + 1e-5
		if p.x < minx or p.x > maxx or p.z < minz or p.z > maxz: continue
		var ab := b - a; var ac := c - a
		var den := (ab.z * ac.x - ab.x * ac.z)
		if absf(den) < 1e-12: continue
		var px := p.x - a.x; var pz := p.z - a.z
		var u := (pz * ac.x - px * ac.z) / den
		var vv := (ab.z * px - ab.x * pz) / den
		if u < -1e-6 or vv < -1e-6 or u + vv > 1.0 + 1e-6: continue
		var y := a.y + ab.y * u + ac.y * vv
		if y > p.y + 1e-6: hits += 1
	return (hits & 1) == 1


## Strict two-place contact within 5 mm: every displayed wall stone must touch
## another stone or the mud at two separate places (clusters >= 3 cm apart),
## whether touching or buried. `poses` holds one transform per stone (spill
## poses for open gaps). Returns failed stone ids.
func _contact_5mm(w, poses: Array, label: String, skip := {}) -> Array:
	const TOL := 0.005
	const CELL := 0.006
	var n: int = poses.size()
	var wverts: Array = []
	var boxes: Array = []
	var grid := {}
	for i in n:
		if skip.has(i): wverts.append(PackedVector3Array()); boxes.append(AABB(Vector3.ZERO, Vector3.ZERO)); continue
		var xf: Transform3D = poses[i]
		var vv := _verts_world(w, i, xf)
		wverts.append(vv)
		var lo := Vector3(INF, INF, INF); var hi := Vector3(-INF, -INF, -INF)
		for p: Vector3 in vv:
			lo = Vector3(minf(lo.x, p.x), minf(lo.y, p.y), minf(lo.z, p.z))
			hi = Vector3(maxf(hi.x, p.x), maxf(hi.y, p.y), maxf(hi.z, p.z))
			var key := int(floor(p.x / CELL)) + 2048 + ((int(floor(p.y / CELL)) + 2048) << 12) + ((int(floor(p.z / CELL)) + 2048) << 24)
			if not grid.has(key): grid[key] = []
			grid[key].append((i << 10) | 0)
			grid[key][grid[key].size() - 1] = [i, p]
		boxes.append(AABB(lo, hi - lo))
	var offs: Array = []
	for dz in range(-1, 2):
		for dy in range(-1, 2):
			for dx in range(-1, 2): offs.append(dx + (dy << 12) + (dz << 24))
	var tris_cache := {}
	var bad: Array = []
	for i in n:
		if skip.has(i): continue
		var xf: Transform3D = poses[i]
		var vv: PackedVector3Array = wverts[i]
		var pts: Array = []
		for p: Vector3 in vv:
			var hit := (p.y - _painted_ground(p.x, p.z)) <= TOL
			if not hit:
				var base := int(floor(p.x / CELL)) + 2048 + ((int(floor(p.y / CELL)) + 2048) << 12) + ((int(floor(p.z / CELL)) + 2048) << 24)
				for off: int in offs:
					var lst = grid.get(base + off)
					if lst == null: continue
					for e: Array in lst:
						if int(e[0]) == i: continue
						var q: Vector3 = e[1]
						if p.distance_squared_to(q) <= TOL * TOL:
							hit = true; break
					if hit: break
			if hit: pts.append(p)
		if _cluster_count(pts) < 2:
			# Exact surface fallback (vertices against the neighbours' triangles
			# and vertices buried inside a neighbour), only for those left.
			var cand: Array = []
			var b0: AABB = boxes[i]
			for j in n:
				if j == i or skip.has(j): continue
				var bj: AABB = boxes[j]
				if b0.position.x - TOL <= bj.end.x and b0.end.x + TOL >= bj.position.x and b0.position.y - TOL <= bj.end.y and b0.end.y + TOL >= bj.position.y and b0.position.z - TOL <= bj.end.z and b0.end.z + TOL >= bj.position.z: cand.append(j)
			for p: Vector3 in vv:
				var hit2 := (p.y - _painted_ground(p.x, p.z)) <= TOL
				if not hit2:
					for j: int in cand:
						var bj: AABB = boxes[j]
						if p.x < bj.position.x - TOL or p.x > bj.end.x + TOL or p.y < bj.position.y - TOL or p.y > bj.end.y + TOL or p.z < bj.position.z - TOL or p.z > bj.end.z + TOL: continue
						if not tris_cache.has(j):
							var local_tris: PackedVector3Array = _tris_for(w, j)
							var xfj: Transform3D = poses[j]
							var wt := PackedVector3Array(); wt.resize(local_tris.size())
							for q in local_tris.size(): wt[q] = xfj * local_tris[q]
							var cs := PackedVector3Array(); var rs := PackedFloat32Array()
							for t in range(0, wt.size(), 3):
								var cc := (wt[t] + wt[t + 1] + wt[t + 2]) / 3.0
								cs.append(cc)
								rs.append(maxf(cc.distance_to(wt[t]), maxf(cc.distance_to(wt[t + 1]), cc.distance_to(wt[t + 2]))))
							tris_cache[j] = {"t": wt, "c": cs, "r": rs}
						var tc: Dictionary = tris_cache[j]
						var tw: PackedVector3Array = tc.t
						var cs2: PackedVector3Array = tc.c
						var rs2: PackedFloat32Array = tc.r
						for ti in cs2.size():
							var rr := rs2[ti] + TOL
							if p.distance_squared_to(cs2[ti]) > rr * rr: continue
							if _pt_tri_d2(p, tw[ti * 3], tw[ti * 3 + 1], tw[ti * 3 + 2]) <= TOL * TOL:
								hit2 = true; break
						if not hit2 and p.x > bj.position.x + 1e-4 and p.x < bj.end.x - 1e-4 and p.y > bj.position.y + 1e-4 and p.y < bj.end.y - 1e-4 and p.z > bj.position.z + 1e-4 and p.z < bj.end.z - 1e-4:
							hit2 = _inside_mesh(p, tw)
						if hit2: break
				if hit2: pts.append(p)
		if _cluster_count(pts) < 2: bad.append(i)
	print("CONTACT5 %s: %d of %d stones under two 5 mm places %s" % [label, bad.size(), n, str(bad.slice(0, 20))])
	return bad


func _cluster_count(pts: Array) -> int:
	var clusters: Array = []
	for p: Vector3 in pts:
		var put := false
		for c: Vector3 in clusters:
			if p.distance_to(c) <= 0.03:
				put = true; break
		if not put: clusters.append(p)
	return clusters.size()


var _kind_tri_cache := {}

func _tris_for(w, i: int) -> PackedVector3Array:
	var k: int = w._stone_kind[i]
	if not _kind_tri_cache.has(k): _kind_tri_cache[k] = _local_tris(w, k)
	return _kind_tri_cache[k]


func _verts_world(w, i: int, xf: Transform3D) -> PackedVector3Array:
	var loc := _local_verts(w, i)
	var out := PackedVector3Array(); out.resize(loc.size())
	for q in loc.size(): out[q] = xf * loc[q]
	return out


func _poses_for(w, down: PackedByteArray) -> Array:
	var poses: Array = w._stones.duplicate()
	var assigned := {}
	for slot in range(1, Weir.COLUMNS - 1):
		if int(down[slot]) == 0: continue
		for one: Dictionary in w._slot_spills.get(slot, []):
			var si := int(one.stone)
			if not assigned.has(si):
				assigned[si] = true
				poses[si] = one.xf
	return poses


# --- The log ----------------------------------------------------------------------

func log_checks(save_path: String) -> void:
	var path := WeirLog.path_for(save_path)
	check(path.ends_with("legacy.weir-v1.json"), "the weir's book sits beside the journal: %s" % path)
	var weights: Array = MapCatalog.TIDAL
	var st := Weir.new()
	st.setup(weights, catalog, 500.0)
	var log := WeirLog.new(path)
	check(not log.has_data() and not log.locked, "a missing book is empty, not locked")
	var state_a := st.to_state()
	check(log.save(state_a), "the first state is written")
	check(FileAccess.file_exists(path) and not log.locked, "the book exists on disk")
	st.streak = 3
	var state_b := st.to_state()
	check(log.save(state_b), "a changed state is written and the old one kept as backup")
	check(FileAccess.file_exists(path + ".bak"), "the backup was made")
	var again := WeirLog.new(path)
	check(again.has_data() and int(again.data.streak) == 3 and (again.data.stones as Array).size() == Weir.COLUMNS, "a reload reads back what was saved")
	# A broken main file is restored from the backup.
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("{ not json")
	f.close()
	var healed := WeirLog.new(path)
	check(not healed.locked and healed.has_data() and int(healed.data.streak) == int(state_a.streak) and int(healed.data.streak) == 0, "a broken book falls back to the previous good copy in its backup")
	check(FileAccess.get_file_as_string(path).begins_with("{"), "and the good backup is put back in place")
	# Both broken: locked, nothing read, nothing written over it.
	for at in [path, path + ".bak"]:
		var bad := FileAccess.open(at, FileAccess.WRITE)
		bad.store_string("broken!")
		bad.close()
	var before := FileAccess.get_file_as_string(path)
	var locked_log := WeirLog.new(path)
	check(locked_log.locked and not locked_log.has_data() and locked_log.notice == WeirLog.UNREAD, "with both files broken the book is locked")
	check(not locked_log.save(state_a) and FileAccess.get_file_as_string(path) == before, "a locked book is never written over")
	# Invalid shapes are not books.
	check(not WeirLog._valid({"version": 2, "tide": 1, "streak": 0, "stones": [], "biggest": {}, "pool": {}}), "a future version is not a book")
	var bad_shape := state_a.duplicate(true)
	bad_shape.stones = [0, 1]
	check(not WeirLog._valid(bad_shape), "a stone list of the wrong length is not a book")
	var bad_pool := state_a.duplicate(true)
	bad_pool.pool = {"tide": 1, "caught": [0], "lost": [0], "trapped": false}
	check(not WeirLog._valid(bad_pool), "a fish both scooped and lost is not a book")
	var bad_bool := state_a.duplicate(true)
	bad_bool.pool.trapped = "yes"
	check(not WeirLog._valid(bad_bool), "a non-boolean trap flag is not a book")
	for at in [path, path + ".bak", path + ".tmp"]:
		if FileAccess.file_exists(at): DirAccess.remove_absolute(at)


# --- The real terrain, wall, pool, Walker and the existing random stream ---------

func map_checks(folder: String) -> void:
	lay_shape()
	# The site rule on this terrain lands exactly on the constants the game uses.
	var height := func(x: float, z: float) -> float: return Shape.height(x, z)
	var shore := func(x: float, z: float) -> float: return Shape.shore(x, z)
	var marsh := func(x: float, z: float) -> float: return Shape.marsh(x, z)
	var berth := func(i: int) -> Vector2: return Shape.berth(i)
	var half := func(i: int) -> float: return float(Shape.BERTHS[i][5]) * .5
	var rule: Dictionary = Weir.site_rule(height, shore, marsh, berth, half)
	check(not rule.is_empty() and (rule.site as Vector2).is_equal_approx(Weir.SITE) and (rule.pool as Vector2).is_equal_approx(Weir.POOL), "the terrain rule picks the site %s and pool %s" % [str(Weir.SITE), str(Weir.POOL)])
	check(Weir.pool_for(Weir.SITE, height).is_equal_approx(Weir.POOL), "the pool is the lowest inner spot")
	check(Weir.pool_ground(0.15, Weir.POOL.x, Weir.POOL.y) <= -Weir.POOL_DEPTH + .0001 and is_equal_approx(Weir.pool_ground(Shape.height(0.0, 10.0), 0.0, 10.0), Shape.height(0.0, 10.0)), "the pool bowl cuts to its depth and leaves the rest of the mud alone")
	# The seaward crescent: an irregular waterline 0-40 cm inside the wall
	# foot, depth 15-22 cm, gentle banks (<=1:4) and a water path to the pool.
	var walls_touch := 0
	var off_wall := 0
	var max_depth := 0.0
	var max_slope := 0.0
	var wl_closest := 0.0
	for k in 360:
		var a := TAU * float(k) / 360.0
		var ro := 0.0
		var prev := 9.0
		for j in 132:
			var rr := 4.0 + float(j) * 0.022
			var wx := Weir.SITE.x + cos(a) * rr
			var wz := Weir.SITE.y + sin(a) * rr
			var hh: float = Weir.pool_ground(Shape.height(wx, wz), wx, wz)
			var away_pool: bool = Weir.pool_q(wx, wz) >= Weir.POOL_OUT + 0.25
			if j > 0 and rr <= 6.90 and rr >= 5.6 and away_pool: max_slope = maxf(max_slope, absf(hh - prev) / 0.022)
			prev = hh
			if hh < 0.0:
				if away_pool and Weir.crescent(wx, wz).x > 0.2: max_depth = maxf(max_depth, -hh)
				if rr > ro: ro = rr
		if ro > 0.0 and absf(wrapf(a - PI, -PI, PI)) < 1.34:
			wl_closest = maxf(wl_closest, ro)
			if ro >= 6.88: walls_touch += 1
			if ro <= 6.84 and ro >= 6.52: off_wall += 1
	check(walls_touch >= 4 and off_wall >= 12, "the crescent waterline touches the wall foot in places and sits 10-40 cm out in others (touch %d, away %d of 360 rays)" % [walls_touch, off_wall])
	check(max_depth >= 0.145 and max_depth <= 0.235 and max_slope <= 0.28, "the crescent is 15-22 cm deep with bank slopes no steeper than 1:4 (%.2f m, slope %.2f)" % [max_depth, max_slope])
	check(wl_closest <= 6.96, "the crescent waterline stays within 40 cm of the wall foot (closest %.2f m)" % wl_closest)
	var joined := false
	for k in 24:
		var t := float(k) / 23.0
		var q := Weir.POOL.lerp(Vector2(Weir.SITE.x - (Weir.R_IN - 0.5), Weir.SITE.y), t)
		if Weir.pool_ground(Shape.height(q.x, q.y), q.x, q.y) < 0.0 and k > 2 and k < 20:
			joined = true
	check(joined, "the crescent water runs into the pool without a dry bar")
	# Build the place without the weir, then with it under the same seed, and
	# compare the random streams and the existing layout.
	var a = load("res://maps/TidalFlat.gd").new()
	a.enable_private_construction_rng()
	a.place_weir = false
	a.place_id = "tidal_flat"
	seed(9090)
	root.add_child(a)
	await process_frame
	var control_next := randf()
	var b = load("res://maps/TidalFlat.gd").new()
	b.enable_private_construction_rng()
	b.place_id = "tidal_flat"
	seed(9090)
	root.add_child(b)
	await process_frame
	var weir_next := randf()
	check(is_equal_approx(weir_next, control_next), "the weir does not draw from the engine's global random stream")
	check(a._construction_rng.state == b._construction_rng.state, "the place's own construction stream is untouched by the weir (%d, %d)" % [a._construction_rng.state, b._construction_rng.state])
	check(a._kit_clumps == b._kit_clumps, "the waterside tufts' clump plan is unchanged")
	check(a._weir == null and b._weir != null, "only the weir's own place has the weir")
	var far_same := true
	for p: Vector2 in [Vector2(0, 10), Vector2(-14, 4), Vector2(6, 14), Vector2(-8, -20), Vector2(18, -20), Vector2(2, -4)]:
		if absf(a.drawn_height(p.x, p.y) - b.drawn_height(p.x, p.y)) > 1e-5: far_same = false
	check(far_same, "the ground away from the pool is the same with and without the weir")
	# Pool depth and waterline width.
	check(b.height(Weir.POOL.x, Weir.POOL.y) <= -0.29, "the pool's bed is 0.29 m or more under the water (%.2f)" % b.height(Weir.POOL.x, Weir.POOL.y))
	var wl := 0.0
	for k in 72:
		var ang := TAU * k / 72.0
		var lo := 0.5
		var hi := 3.5
		for it in 18:
			var mid := (lo + hi) * .5
			if b.height(Weir.POOL.x + cos(ang) * mid, Weir.POOL.y + sin(ang) * mid) < 0.0: lo = mid
			else: hi = mid
		wl += hi * 2.0
	wl /= 72.0
	check(wl >= 3.0 and wl <= 5.0, "the pool's waterline is 3 to 5 m across (%.2f m)" % wl)
	check(Shape.height(Weir.POOL.x, Weir.POOL.y) > 0.05, "the mud's own shape function still stands at the pool (only the weir cuts it)")
	# Wall geometry from the node: stone poses from the physics tool.
	var w = b._weir
	# Compare the actual loop delivered to the positional player, after setup
	# has applied the loop points. This is the PCM of the original dense mix.
	var leak: AudioStreamWAV = w._leak_player.stream
	var pcm := HashingContext.new()
	pcm.start(HashingContext.HASH_SHA256)
	pcm.update(leak.data)
	check(leak.mix_rate == 22050 and leak.format == AudioStreamWAV.FORMAT_16_BITS and not leak.stereo and leak.data.size() == 114660, "the leak is the original 57,330 mono samples")
	check(leak.loop_mode == AudioStreamWAV.LOOP_FORWARD and leak.loop_begin == 0 and leak.loop_end == 57329, "the whole leak loops with the same endpoints")
	check(pcm.finish().hex_encode() == "ea1b5a1411ed288d4b43e2a77657ffc7d34e3754f68b369fdbb3337c347c95a2", "flood/ebb leak PCM is bit-for-bit unchanged")
	var stone_n: int = w._stones.size()
	check(stone_n >= 900 and stone_n <= 1600, "the wall is %d stones (900-1600)" % stone_n)
	check(w._kinds.size() == 16 and w._shadow_nodes.size() == 16 and w._sectors.size() >= 4, "the wall uses the sixteen Doksal pieces in MultiMeshes with L1 far LOD and L2 shadows")
	var refl_ok: bool = w._refl_nodes.size() == 16 and w._refl_mat != null
	for k in w._kinds.size():
		if k >= w._refl_nodes.size(): break
		var rn: MultiMeshInstance3D = w._refl_nodes[k]
		if rn == null or rn.layers != 1 or rn.multimesh.mesh != w._kinds[k].shadow or rn.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF: refl_ok = false
	check(refl_ok, "the wall stands in the water's mirror as sixteen L2 meshes on the mirror layer only")
	var big_n := 0
	var fill_n := 0
	var dims_ok := true
	var lo_h := 99.0
	var hi_h := -99.0
	var min_r := 99.0
	var max_r := -99.0
	var base_n := 0; var base_big := 0; var base_sum := 0.0
	var top_n2 := 0; var top_sum := 0.0
	var inner_n := 0; var inner_sum := 0.0
	var outer_n := 0; var outer_sum := 0.0
	for i in stone_n:
		var xf: Transform3D = w._stones[i]
		var box: AABB = w._kinds[w._stone_kind[i]].box
		var sc: Vector3 = xf.basis.get_scale()
		var dm: float = maxf(box.size.x * sc.x, maxf(box.size.y * sc.y, box.size.z * sc.z))
		if dm >= 0.25 and dm <= 0.50: big_n += 1
		elif dm >= 0.08 and dm <= 0.17: fill_n += 1
		else: dims_ok = false
		var g: float = _painted_ground(xf.origin.x, xf.origin.z)
		if dm >= 0.25 and dm <= 0.50:
			var oh: float = xf.origin.y - g
			var orr: float = Vector2(xf.origin.x - Weir.SITE.x, xf.origin.z - Weir.SITE.y).length()
			if oh <= 0.10:
				base_n += 1; base_sum += dm
				if dm >= 0.45: base_big += 1
			elif oh >= 0.35:
				top_n2 += 1; top_sum += dm
			if orr <= 7.45:
				inner_n += 1; inner_sum += dm
			elif orr >= 7.95:
				outer_n += 1; outer_sum += dm
		var lo := 99.0
		var hi := -99.0
		for lp in _local_verts(w, i):
			var p: Vector3 = xf * lp
			lo = minf(lo, p.y - g)
			hi = maxf(hi, p.y - g)
		lo_h = minf(lo_h, lo); hi_h = maxf(hi_h, hi)
	# Widths at the foot (lowest quarter metre) and at the head (top 0.20 m).
	var top_min_r := 99.0
	var top_max_r := -99.0
	for i in stone_n:
		for lp in _local_verts(w, i):
			var p: Vector3 = (w._stones[i] as Transform3D) * lp
			var g: float = _painted_ground((w._stones[i] as Transform3D).origin.x, (w._stones[i] as Transform3D).origin.z)
			var rel: float = p.y - g
			var rr: float = Vector2(p.x - Weir.SITE.x, p.z - Weir.SITE.y).length()
			if rel <= 0.18:
				min_r = minf(min_r, rr)
				max_r = maxf(max_r, rr)
			if rel >= hi_h - 0.20:
				top_min_r = minf(top_min_r, rr)
				top_max_r = maxf(top_max_r, rr)
	check(big_n >= 700 and fill_n >= 100 and dims_ok, "big stones 25-50 cm and 8-17 cm fillers (%d big, %d fillers)" % [big_n, fill_n])
	var base_big_share: float = float(base_big) / maxf(1.0, float(base_n))
	var base_mean: float = base_sum / maxf(1.0, float(base_n))
	var top_mean: float = top_sum / maxf(1.0, float(top_n2))
	var inner_mean: float = inner_sum / maxf(1.0, float(inner_n))
	var outer_mean: float = outer_sum / maxf(1.0, float(outer_n))
	check(base_n >= 300 and base_big_share >= 0.14, "about a sixth of the base course is 45-50 cm slabs (%.1f%% of %d base stones)" % [base_big_share * 100.0, base_n])
	check(base_mean - top_mean >= 0.03, "the base course is visibly larger than the top course (%.1f cm vs %.1f cm)" % [base_mean * 100.0, top_mean * 100.0])
	check(outer_mean - inner_mean >= 0.04, "outer stones are visibly larger than inner ones (%.1f cm vs %.1f cm)" % [outer_mean * 100.0, inner_mean * 100.0])
	check(hi_h >= 0.60 and hi_h <= 0.92, "the wall reaches 0.60-0.9 m above the mud (%.2f m)" % hi_h)
	check(max_r - min_r >= 1.38 and max_r - min_r <= 1.82, "the wall's foot is about 1.4-1.8 m wide (%.2f m)" % (max_r - min_r))
	check(top_max_r - top_min_r >= 0.45 and top_max_r - top_min_r <= 0.80, "the wall's head is 0.5-0.7 m wide (%.2f m)" % (top_max_r - top_min_r))
	# The required scans: no gap wider than 6 cm below 0.35 m (5 cm steps,
	# entrance and fallen slots excluded) and no floating stones.
	var saved_down: PackedByteArray = w._state.down.duplicate()
	w._state.down.fill(0)
	var scan := _wall_scan(w)
	check(int(scan.max_run) <= 1, "no gap wider than 6 cm below 0.35 m around the ring (longest empty run %d x 5 cm, entrance excluded)" % int(scan.max_run))
	var floaty := _no_floating(w)
	check(int(floaty.bad) == 0, "no stone floats: two or more near-mesh contacts on the drawn ground with the centre of mass above and inside them (%d unsupported %s)" % [int(floaty.bad), str(floaty.get("ids", []))])
	# Strict contact: every wall stone touches stone or mud at two separate
	# places within 5 mm, at four tides and with the gaps fixed whole, one,
	# all, and each tide's own falls.
	var contact_bad := 0
	var contact_told := []
	var contact_cache := {}
	var first_slot := -1
	for slot in range(1, Weir.COLUMNS - 1):
		if w._slot_spills.has(slot) and not (w._slot_spills[slot] as Array).is_empty():
			first_slot = slot; break
	for td: Array in [[1055.0, 0.0], [1220.0, 0.225], [1400.0, 0.45], [1580.0, 0.225]]:
		var minute: float = float(td[0])
		var tide_live := Weir.tide_at(20000.0 * 1440.0 + minute)
		var scen: Array = [["whole", []], ["natural", Weir.falls(tide_live)]]
		for one_s: Array in scen:
			var down := PackedByteArray(); down.resize(Weir.COLUMNS); down.fill(0)
			for s: int in one_s[1]:
				if s > 0 and s < Weir.COLUMNS - 1: down[s] = 1
			var poses := _poses_for(w, down)
			var skip := {}
			for s2: int in one_s[1]:
				if s2 > 0 and s2 < Weir.COLUMNS - 1:
					for one_d: Dictionary in w._slot_spills.get(s2, []): skip[int(one_d.stone)] = true
			var ckey := str(one_s[1])
			if not contact_cache.has(ckey):
				contact_cache[ckey] = _contact_5mm(w, poses, "%s@%.0f" % [str(one_s[0]), minute], skip)
			var bad: Array = contact_cache[ckey]
			contact_bad += bad.size()
			if bad.size() > 0 and contact_told.size() < 24: contact_told.append("%s@%.0f:%s" % [str(one_s[0]), minute, str(bad.slice(0, 6))])
	check(contact_bad == 0, "every wall stone touches another stone or the mud within 5 mm at two separate places, at four tides, wall whole and with each tide's own gaps (%d stone-checks unsupported %s)" % [contact_bad, str(contact_told)])
	# Ground-touching stones sit 3-8 cm in the drawn mud; every stone is on the
	# packed footing where the drawn ground and the analytic shape agree.
	var bury_bad := 0
	var bury_n := 0
	var bury_lo := 99.0
	var bury_hi := -99.0
	var pack_bad := 0
	for i in stone_n:
		var xf: Transform3D = w._stones[i]
		if Shape.weir_packed(xf.origin.x, xf.origin.z) < 0.999: pack_bad += 1
		var low_y := INF
		var low_p := Vector3.ZERO
		for lp in _local_verts(w, i):
			var p: Vector3 = xf * lp
			if p.y < low_y:
				low_y = p.y; low_p = p
		var gap: float = low_y - _painted_ground(low_p.x, low_p.z)
		if gap <= 0.002:
			bury_n += 1
			bury_lo = minf(bury_lo, gap); bury_hi = maxf(bury_hi, gap)
			if gap < -BURY_MAX or gap > -BURY_MIN: bury_bad += 1
	check(pack_bad == 0, "every stone stands on the packed mud footing around the weir (%d outside)" % pack_bad)
	check(bury_bad == 0 and bury_n > 100, "ground-touching stones sit 3-8 cm in the drawn mud (%d stones, deepest %.1f cm, shallowest %.1f cm below)" % [bury_n, -bury_lo * 100.0, -bury_hi * 100.0])
	# Exposed stones (top rows and the outer face) lie with their longest axis
	# within 25 degrees of the horizontal; spilled stones too.
	var tilt_bad := 0
	var tilt_n := 0
	for i in stone_n:
		var xf: Transform3D = w._stones[i]
		var rel: float = xf.origin.y - _painted_ground(xf.origin.x, xf.origin.z)
		var rad := Vector2(xf.origin.x - Weir.SITE.x, xf.origin.z - Weir.SITE.y).length()
		if rel >= EXPOSE_TOP or rad >= EXPOSE_R:
			tilt_n += 1
			var tilt := rad_to_deg(asin(clampf(absf(xf.basis.x.normalized().y), 0.0, 1.0)))
			if tilt > 25.0: tilt_bad += 1
	check(tilt_bad == 0 and tilt_n > 100, "top and outer stones lie flat with the longest axis within 25 degrees of horizontal (%d bad of %d)" % [tilt_bad, tilt_n])
	# A check that passes a lifted stone would be no check: raise the top stone
	# 10 cm into open air, where nothing can hold it from below or the side.
	var lift_i := 0
	for i in stone_n:
		if (w._stones[i] as Transform3D).origin.y > (w._stones[lift_i] as Transform3D).origin.y: lift_i = i
	var keep_xf: Transform3D = w._stones[lift_i]
	w._stones[lift_i] = Transform3D(keep_xf.basis, keep_xf.origin + Vector3(0.0, 0.10, 0.0))
	var sabotage := _no_floating(w)
	w._stones[lift_i] = keep_xf
	check(int(sabotage.bad) >= 1, "sabotage: lifting the top stone 10 cm fails the floating check (%d flagged)" % int(sabotage.bad))
	# Doksal dry/wet blend with a per-stone wobble of +/-8 cm and no old crust.
	var wob_lo := 2.0
	var wob_hi := -1.0
	for wob in w._stone_wobble:
		wob_lo = minf(wob_lo, float(wob)); wob_hi = maxf(wob_hi, float(wob))
	check(w._wall_mat != null and wob_hi - wob_lo > 0.7 and w._tide_y > 0.3, "stones blend dry to wet on height with a +/-8 cm per-stone wobble (spread %.2f)" % (wob_hi - wob_lo))
	# Shell colonies: clustered on wet sides/shaded gaps, at most 25% of stones,
	# and not drawn at all past 12 m.
	var shell_hosts_ok: bool = w._shell_hosts.size() > 0 and w._shell_hosts.size() <= int(floor(float(stone_n) * 0.25))
	var shell_wet_ok := true
	for si: int in w._shell_hosts:
		if w._shell_points(si, w._tide_y).is_empty(): shell_wet_ok = false
	var shell_range_ok: bool = w._shell_nodes.size() > 0
	for node: Node in w._shell_nodes:
		if (node as GeometryInstance3D).visibility_range_end > 12.0 + 0.001: shell_range_ok = false
	check(shell_hosts_ok and shell_wet_ok and shell_range_ok, "barnacle/oyster colonies sit on wet sides and shaded gaps of %d/%d stones (<=25%%) and stop at 12 m" % [w._shell_hosts.size(), stone_n])
	check(w.find_children("Weir_mud_foot*", "", true, false).is_empty() and w.find_children("Weir_puddle*", "", true, false).is_empty() and w.find_children("Weir_stain*", "", true, false).is_empty() and w.find_children("Weir_flow*", "", true, false).is_empty(), "no pale foot band, puddle sheet or ghost trickle meshes remain")
	# Every collapse slot has 3-5 upper stones that lie flat on a real hull face,
	# sunk 3-6 cm into the drawn mud at their lowest near-mesh vertex. Each one is
	# shown through the actual MultiMesh while its own slot is open.
	var groups_ok := true
	var spill_ok := true
	var spill_bury_bad := 0
	var spill_stable_bad := 0
	var spill_view_bad := 0
	var spill_n := 0
	var spill_gaps: Array = []
	for slot in w._slot_spills:
		var ents: Array = w._slot_spills[slot]
		if ents.size() < 3 or ents.size() > 5: groups_ok = false
		w._state.down.fill(0)
		w._state.down[slot] = 1
		w._apply_stones()
		for one: Dictionary in ents:
			var si := int(one.stone)
			var sp: Transform3D = one.xf
			var shown: Transform3D = _view_xform(w, si)
			if not _same_xf(shown, sp): spill_view_bad += 1
			var rr2 := Vector2(sp.origin.x - Weir.SITE.x, sp.origin.z - Weir.SITE.y).length()
			if rr2 <= Weir.R_OUT + 0.15: spill_ok = false
			if rad_to_deg(asin(clampf(absf(sp.basis.x.normalized().y), 0.0, 1.0))) > 25.0: spill_ok = false
			var gap := _low_gap(w, si, shown).y
			spill_gaps.append(gap)
			spill_n += 1
			if gap < -SPILL_BURY_MAX or gap > -SPILL_BURY_MIN: spill_bury_bad += 1
			if not _bottom_face_ok(w, si, sp): spill_stable_bad += 1
	check(groups_ok, "each of the 74 collapse slots drops a group of 3-5 upper stones")
	check(spill_ok, "the fallen stones scatter flat (longest axis within 25 degrees) on the outer foot of the wall")
	check(spill_view_bad == 0 and spill_n > 0, "all %d fallen-stone entries are drawn by the MultiMeshes at their recorded poses (%d not)" % [spill_n, spill_view_bad])
	spill_gaps.sort()
	check(spill_bury_bad == 0, "all %d fallen stones have their lowest near-mesh vertex 3-6 cm under the drawn mud (bad %d, min %.1f cm, median %.1f cm, max %.1f cm)" % [spill_n, spill_bury_bad, float(spill_gaps[0]) * 100.0, float(spill_gaps[spill_gaps.size() / 2]) * 100.0, float(spill_gaps[-1]) * 100.0])
	check(spill_stable_bad == 0, "every fallen stone lies on a flat convex-hull face that holds its centre of mass (%d bad of %d)" % [spill_stable_bad, spill_n])
	# The baked foot-distance map drives the mud's contact shadow: zero under
	# or at a stone, 8 cm away beyond its 8 cm reach.
	var d_foot := 99.0
	for i in mini(32, w._stones.size()):
		var xf0: Transform3D = w._stones[i]
		d_foot = minf(d_foot, TidalMud.weir_dist_at(xf0.origin.x, xf0.origin.z))
	var d_far: float = TidalMud.weir_dist_at(Weir.SITE.x, Weir.SITE.y)
	check(d_foot <= 0.006 and d_far >= 0.075, "the baked foot distance reads near 0 at stone feet and 8 cm or more away beyond its 8 cm reach (%.3f, %.3f)" % [d_foot, d_far])
	# Fallen stones get one per-slot contact-shadow decal each, so no baked
	# shadow sits on empty mud; each decal shows only while its slot is open.
	var shade_n := 0
	var shade_bad := 0
	for slot in w._slot_spills:
		var sn: MeshInstance3D = w._spill_shade_nodes.get(slot)
		if sn == null or sn.mesh == null or int(sn.layers) != 4: shade_bad += 1
		else: shade_n += 1
	check(shade_bad == 0 and shade_n == w._slot_spills.size(), "each collapse slot has its own contact-shadow decal for its fallen group (%d of %d)" % [shade_n, w._slot_spills.size()])
	# With every gap open, every stone the screen draws (home and fallen) is
	# compared by its real MultiMesh transform and lowest near-mesh vertex.
	w._state.down.fill(0)
	for slot in range(1, Weir.COLUMNS - 1): w._state.down[slot] = 1
	w._apply_stones()
	var all_scan := _displayed_scan(w)
	check(all_scan.missing == 0 and all_scan.mismatch == 0 and int(all_scan.n) == stone_n, "all %d stones shown with every gap open use their displayed MultiMesh transforms" % stone_n)
	var shade_vis := 0
	for slot in w._spill_shade_nodes:
		if (w._spill_shade_nodes[slot] as MeshInstance3D).visible: shade_vis += 1
	check(shade_vis == w._slot_spills.size(), "with every gap open every spill contact-shadow decal is shown (%d of %d)" % [shade_vis, w._slot_spills.size()])
	check(int(all_scan.deep) == 0 and int(all_scan.ground_bad) == 0, "with every gap open, all ground-touching displayed stones sit 3-8 cm in the drawn mud and none is deeper (ground %d, bad %d, deep %d, gap %.1f..%.1f cm)" % [int(all_scan.ground), int(all_scan.ground_bad), int(all_scan.deep), float(all_scan.min_gap) * 100.0, float(all_scan.max_gap) * 100.0])
	# A repair in progress: stones moving up to the wall are in the air, every
	# other displayed stone keeps its rest rule, and all end back at home.
	var repair_slot := -1
	for slot in w._slot_spills:
		repair_slot = slot
		break
	w._state.down.fill(0)
	w._state.down[repair_slot] = 1
	w._apply_stones()
	w._state.down[repair_slot] = 0
	w._repair_anim.clear()
	w._start_repair(repair_slot)
	var anim_ok: bool = w._repair_anim.has(repair_slot) and not (w._repair_anim[repair_slot].items as Array).is_empty()
	w._update_repair(0.16)
	var mid_scan := _displayed_scan(w)
	var lifted := 0
	for item: Dictionary in w._repair_anim.get(repair_slot, {}).get("items", []):
		var gi := _low_gap(w, int(item.stone), _view_xform(w, int(item.stone)))
		if float(gi.y) > 0.005: lifted += 1
	check(anim_ok and lifted >= 1, "a repair lifts its fallen stones through the air (%d lifted)" % lifted)
	check(mid_scan.missing == 0 and mid_scan.mismatch == 0 and int(mid_scan.n) == stone_n and int(mid_scan.deep) == 0 and int(mid_scan.ground_bad) == 0, "mid-repair, all %d displayed stones match their MultiMesh, moving stones are aloft and the rest keep their 3-8 cm ground rule (ground %d, bad %d, deep %d, gap %.1f..%.1f cm)" % [stone_n, int(mid_scan.ground), int(mid_scan.ground_bad), int(mid_scan.deep), float(mid_scan.min_gap) * 100.0, float(mid_scan.max_gap) * 100.0])
	w._update_repair(0.60)
	var done_scan := _displayed_scan(w)
	var home_back := true
	for i in w._stones.size():
		if not _same_xf(_view_xform(w, i), w._stones[i]): home_back = false
	check(not w._repair_anim.has(repair_slot) and home_back and int(done_scan.ground_bad) == 0 and int(done_scan.deep) == 0, "after the repair all stones are drawn at their home poses and the ground rule still holds")
	w._repair_anim.clear()
	w._state.down = saved_down
	w._apply_stones()
	var shade_match := true
	for slot in w._spill_shade_nodes:
		var want: bool = int(w._state.down[slot]) > 0
		if (w._spill_shade_nodes[slot] as MeshInstance3D).visible != want: shade_match = false
	check(shade_match, "spill contact-shadow decals show only for open slots and leave no shadow on empty mud")
	# The collision ring leaves the entrance open and blocks elsewhere.
	var body: StaticBody3D = w.get_node_or_null("TidalWeir_wall")
	check(body != null and body.get_child_count() >= 12, "the wall has its collision ring")
	var shape_n := body.get_child_count() if body != null else 0
	check(shape_n > 0, "collision shapes present")
	# Existing clutter avoids the pool without shifting the hash-grid layout.
	var Near = preload("res://maps/photoreal/TidalNear.gd")
	check(not Near._spot_ok(Weir.POOL.x, Weir.POOL.y) and not Near._clod_ok(Weir.POOL.x, Weir.POOL.y) and not Near._particle_ok(Weir.POOL.x, Weir.POOL.y), "crab burrows, shells and clods keep out of the pool")
	var clear_centers := not Near.cluster_centers().is_empty()
	for c: Vector2 in Near.cluster_centers():
		if Weir.in_pool(c.x, c.y, .35): clear_centers = false
	check(clear_centers, "no crab-burrow cluster centre lies in the pool")
	# Cover grass keeps off the stones and their spills, and no bird stands in
	# the ring or its outer foot; all of them feed on the open mud beyond.
	var plant_near := 0
	for n: Node in b.find_children("*", "MultiMeshInstance3D", true, false):
		var om := n as MultiMeshInstance3D
		if om == null or om.multimesh == null: continue
		var sm := om.material_override as ShaderMaterial
		if sm == null or sm.shader == null or not sm.shader.resource_path.ends_with("TidalPlant.gdshader"): continue
		for j in om.multimesh.instance_count:
			var p0: Vector3 = om.global_transform * om.multimesh.get_instance_transform(j).origin
			if Vector2(p0.x - Weir.SITE.x, p0.z - Weir.SITE.y).length() < Weir.R_OUT + 1.30: plant_near += 1
	check(plant_near == 0, "no hay or cover tuft grows in the stones' ring or over a fallen spill (%d inside)" % plant_near)
	var living: Variant = b.get("living")
	var bird_bad := 0
	var bird_n := 0
	if living != null:
		# Headless maps are not 'scanned', so build the bird parties here.
		if (living.get("_parties") as Array).is_empty(): living._set_birds()
		for party: Dictionary in living._parties:
			for bird: Dictionary in party.get("birds", []):
				bird_n += 1
				var bp: Vector3 = bird.at
				if Vector2(bp.x - Weir.SITE.x, bp.z - Weir.SITE.y).length() < Weir.R_OUT + 4.0: bird_bad += 1
			var sp: Vector3 = living._spot((party.homes as Array)[0])
			if Vector2(sp.x - Weir.SITE.x, sp.z - Weir.SITE.y).length() < Weir.R_OUT + 4.0: bird_bad += 1
	check(living != null and bird_n >= 20 and bird_bad == 0, "shorebirds stand and feed on the open mud clear of the weir (%d ground birds, %d inside)" % [bird_n, bird_bad])
	# Fish swim with their backs 3-6 cm under the silty surface; only the
	# taller fish's dorsal fins break it now and then.
	w._process(0.016)
	var swim_ok: bool = w._fish_nodes.size() >= 3
	var fin_break := false
	var keep_t: float = w._swim_t
	for step in 80:
		w._swim_t = keep_t + float(step) * 0.25
		w._update_fish_visuals(0.0)
		for i in w._fish_nodes.size():
			var fish_node: Node3D = w._fish_nodes[i]
			var sc: float = float(w._state.fish[i].cm) * 0.01
			var fb: float = float(fish_node.position.y) + float(w._fish_top[i].body) * sc
			var ff: float = float(fish_node.position.y) + float(w._fish_top[i].fin) * sc
			if not fish_node.visible or fb > -0.030 or fb < -0.062 or ff > 0.010 or ff < -0.060: swim_ok = false
			if ff > 0.0005: fin_break = true
	w._swim_t = keep_t
	w._update_fish_visuals(0.0)
	check(swim_ok, "back of every fish stays 3-6 cm under the water through the fin cycle")
	check(fin_break, "at least one taller fish's dorsal fin breaks the surface now and then")
	var dark_ok := true
	for i in w._fish_nodes.size():
		for mi: Node in (w._fish_nodes[i] as Node3D).find_children("*", "MeshInstance3D", true, false):
			var sk := (mi as MeshInstance3D).material_override as ShaderMaterial
			if sk != null:
				var tv: Variant = sk.get_shader_parameter("tint")
				if tv is Vector3 and not (float((tv as Vector3).z) > float((tv as Vector3).x) * 1.15 and float((tv as Vector3).x) < 0.5):
					dark_ok = false
	check(dark_ok, "the fish show a dark blue-grey mullet back")
	check(w.find_children("Weir_wake*", "", true, false).is_empty() and w._pass_drawn >= w._state.present_count() and w._state.present_count() > 0, "each fish draws a soft V wake in the water surface only, with no ribbon mesh")
	check(w._bird_node != null and w._bird_node.visible, "the egret sits on the wall while fish are in the pool")
	for i in w._state.fish.size(): w._state.scoop(i)
	w._update_bird()
	check(not w._bird_node.visible, "the egret is gone when no fish are left in the pool")
	# A real Walker: from the spawn onto the flat and through the entrance, in and out.
	await walk_checks(b)
	a.queue_free()
	b.queue_free()
	await process_frame


var man = null
var walk_map = null

func _hold(down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = KEY_W
	e.keycode = KEY_W
	e.pressed = down
	Input.parse_input_event(e)


func _go(to: Vector3, most := 1500) -> bool:
	_hold(true)
	for i in most:
		var d := Vector2(to.x - man.position.x, to.z - man.position.z)
		if d.length() < .45:
			_hold(false)
			return true
		man.rotation.y = atan2(-d.x, -d.y)
		await physics_frame
		man.step(DT, true)
	_hold(false)
	return false


func walk_checks(map) -> void:
	walk_map = map
	man = load("res://Walker.gd").new()
	root.add_child(man)
	await physics_frame
	man.bound = map.walk_radius
	man.wade = map.wade
	var s: Dictionary = map.spawn()
	man.position = s.position
	man.rotation.y = s.yaw
	for i in 20:
		await physics_frame
		man.step(DT, true)
	# Off the apron by the east gangway, down the dike foot and along the east
	# bank of the creek to the weir.
	var route: Array = [
		Vector3(3.0, 0, 23.2), Vector3(3.75, 0, 24.05), Vector3(4.4, 0, 24.05), Vector3(5.15, 0, 24.05),
		Vector3(6.3, 0, 23.2), Vector3(7.4, 0, 23.0), Vector3(8.1, 0, 21.0), Vector3(8.3, 0, 19.0),
		Vector3(8.4, 0, 17.0), Vector3(8.4, 0, 15.0), Vector3(8.3, 0, 13.0), Vector3(8.2, 0, 11.0),
		Vector3(8.2, 0, 9.0), Vector3(8.2, 0, 7.0), Vector3(8.3, 0, 5.0), Vector3(8.5, 0, 3.0),
		Vector3(8.8, 0, 1.0),
	]
	var ok_route := true
	for point: Vector3 in route:
		if not await _go(point, 900):
			ok_route = false
			printerr("WEIR_ROUTE_FAIL at %s, now %s" % [str(point), str(man.position)])
			break
	check(ok_route, "a real Walker walks from the spawn off the apron and down the east bank to the weir")
	# Outside the entrance, then through it to the pool's edge inside.
	var ent_a := Weir.entrance_angle()
	var out_at := Vector3(Weir.SITE.x + cos(ent_a) * 9.4, 0, Weir.SITE.y + sin(ent_a) * 9.4)
	var in_at := Vector3(Weir.SITE.x + cos(ent_a) * 5.6, 0, Weir.SITE.y + sin(ent_a) * 5.6)
	check(await _go(out_at, 900), "to the entrance mouth")
	check(await _go(in_at, 900), "through the entrance into the ring")
	var inside_d := Vector2(man.position.x - Weir.SITE.x, man.position.z - Weir.SITE.y).length()
	check(inside_d < Weir.R_IN - 0.5, "stands inside the wall (%.2f m from the centre)" % inside_d)
	var pool_edge := Vector3(Weir.POOL.x + 2.45, 0, Weir.POOL.y)
	check(await _go(pool_edge, 900), "to the pool's edge inside")
	check(Vector2(man.position.x - Weir.POOL.x, man.position.z - Weir.POOL.y).length() <= Weir.POOL_REACH + .35, "stands within scooping reach of the pool")
	# The wall blocks a straight walk out anywhere but the entrance.
	var wall_target := Vector3(Weir.SITE.x + 10.5, 0, Weir.SITE.y)
	var reached := await _go(wall_target, 700)
	var d_wall := Vector2(man.position.x - Weir.SITE.x, man.position.z - Weir.SITE.y).length()
	check(not reached and d_wall < Weir.R_IN + 0.1 and d_wall > Weir.R_IN - 0.9, "the wall stops him at its inner face (%.2f m from the centre)" % d_wall)
	# Back out through the entrance.
	check(await _go(in_at, 900), "back to the entrance inside")
	check(await _go(out_at, 900), "out through the entrance")
	check(Vector2(man.position.x - Weir.SITE.x, man.position.z - Weir.SITE.y).length() > Weir.R_OUT, "stands outside the wall again")
	man.queue_free()
	man = null
	walk_map = null


# --- Lake: [E], existing catch result, old saves, other places -------------------

func _key(code: Key, pressed: bool, echoing := false) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = pressed
	e.echo = echoing
	root.push_input(e, true)


func _tap(code: Key) -> void:
	_key(code, true)
	_key(code, false)


func lake_checks(folder: String) -> void:
	var save := folder.path_join("lake.json")
	var lake = load("res://Lake.tscn").instantiate()
	lake.save_path = save
	lake.aquarium_save_path = folder.path_join("decor.json")
	lake._shop_profile_dir = folder
	root.add_child(lake)
	await process_frame
	lake.set_process(false)
	lake.set_physics_process(false)
	lake.landing.set_process(false)
	# The reservoir has no weir, and visiting it writes no weir book.
	var existing := {}
	for entry in DirAccess.get_files_at(folder):
		if not entry.contains(".weir-v1.json") and not entry.ends_with(".tmp") and not entry.ends_with(".bak"):
			existing[entry] = FileAccess.get_sha256(folder.path_join(entry))
	check(lake.w.find_children("*", "TidalWeir", true, false).is_empty(), "the reservoir has no stone weir")
	check(lake.travel("tidal_flat"), "the lake travels to the tidal flat")
	await process_frame
	var map = lake.w
	var weir = map._weir
	check(weir != null and map.has_method("place_e"), "the tidal flat attaches the weir and its [E]")
	var log_path := WeirLog.path_for(save)
	check(FileAccess.file_exists(log_path), "arriving at the creek writes the weir's own book beside the save")
	var unchanged := true
	for entry: String in existing:
		if not FileAccess.file_exists(folder.path_join(entry)) or FileAccess.get_sha256(folder.path_join(entry)) != existing[entry]: unchanged = false
	check(unchanged, "existing save files are byte-for-byte untouched")
	# Bind the trial's own deterministic calendar day: a flood minute whose
	# tide drops at least one stone.
	var weights: Array = map.species_weights()
	var day := 20000
	var tide_k := -1
	while tide_k < 0 and day < 20040:
		for m in range(0, 1440):
			var abs_m := float(day) * 1440.0 + float(m)
			if Weir.stage_at(abs_m) == "flood" and Weir.falls(Weir.tide_at(abs_m)).size() >= 1:
				tide_k = m
				break
		if tide_k < 0: day += 1
	check(tide_k >= 0, "found a flood minute on the trial's day whose tide drops stones")
	# Start from a clean book so the trial does not depend on the real calendar.
	if FileAccess.file_exists(log_path): DirAccess.remove_absolute(log_path)
	for suffix in [".bak", ".tmp"]:
		if FileAccess.file_exists(log_path + suffix): DirAccess.remove_absolute(log_path + suffix)
	lake.clock.set_minute(float(tide_k))
	map.bind_weir(save, lake.clock, day)
	weir._process(0.016)
	var t_id := Weir.tide_at(float(day) * 1440.0 + float(tide_k))
	var down_slots: Array[int] = weir._state.gaps_list()
	check(weir._state.tide == t_id and down_slots.size() == Weir.falls(t_id).size() and not down_slots.is_empty(), "the weir follows the clock and this tide's fallen stones (%d down)" % down_slots.size())
	# Repair path: put a fallen stone back with a real E at a fallen stone's side.
	lake.menu("play")
	lake.f.phase = "idle"
	lake.f.held = false
	var slot: int = down_slots[0] if not down_slots.is_empty() else -1
	if slot >= 0:
		var spot := Weir.fallen_spot(slot)
		var sx: float = spot.x + 0.7
		var sz: float = spot.y + 0.7
		lake.p.position = Vector3(sx, map.height(sx, sz) + 0.05, sz)
		lake.p.velocity = Vector3.ZERO
		# Facing the wall (away from the pool), so the [E] is for the stone.
		var outward := Vector2(spot.x - Weir.SITE.x, spot.y - Weir.SITE.y).normalized()
		lake.p.rotation.y = atan2(-outward.x, -outward.y)
		lake.p.eye.rotation.x = -0.35
		lake.p.force_update_transform()
		lake.p.eye.force_update_transform()
		weir._process(0.016)
		check(weir._state.nearest_fallen(lake.p.global_position) == slot, "the angler stands by the fallen stone")
		_tap(KEY_E)
		check(weir._state.down[slot] == 0, "[E] beside a fallen stone puts it back")
		check(weir._log.has_data() and int((weir._log.data.stones as Array)[slot]) == 0, "the repair is written to the weir's book")
		for i in 22:
			weir._process(0.05)
		var back_ok: bool = not weir._repair_anim.has(slot)
		for one: Dictionary in weir._slot_spills.get(slot, []):
			var si := int(one.stone)
			var up_xf: Transform3D = weir._stones[si]
			var cur: Transform3D = weir._shown_stones.get(si, Transform3D.IDENTITY)
			if cur.origin.distance_to(up_xf.origin) > 0.02 or not cur.basis.is_equal_approx(up_xf.basis):
				back_ok = false
		check(back_ok, "the fallen group is back in its wall places after the lift")
	# Scoop path through the real E and the existing landing result.
	lake.clock.set_minute(float(tide_k))
	lake.menu("play")
	weir._process(0.016)
	var present: Array = weir._state.present_indices()
	check(present.size() >= 3, "fish are in the pool on the flood (%d)" % present.size())
	var entered: int = weir._state.fish.size()
	var start_log_count: int = lake.f.catch_log.count()
	if not present.is_empty():
		var idx: int = present[0]
		var fish: Dictionary = weir._state.fish[idx]
		var fish_pos := Vector3(float(fish.pos.x), 0.02, float(fish.pos.y))
		var stand := Vector3(Weir.POOL.x + 2.55, 0, Weir.POOL.y + 1.05)
		lake.p.position = Vector3(stand.x, map.height(stand.x, stand.z) + 0.05, stand.z)
		lake.p.velocity = Vector3.ZERO
		lake.p.force_update_transform()
		var eye_pos: Vector3 = lake.p.global_position + Vector3(0, lake.p.eye.position.y, 0)
		var to := fish_pos - eye_pos
		lake.p.rotation.y = atan2(-to.x, -to.z)
		lake.p.eye.rotation.x = atan2(to.y, Vector2(to.x, to.z).length())
		lake.p.force_update_transform()
		lake.p.eye.force_update_transform()
		lake.f.phase = "idle"
		lake.f.held = false
		check(weir._state.near_pool(lake.p.global_position), "the angler stands by the pool")
		check(weir._state.aimed(lake.p.eye.global_position, -lake.p.eye.global_basis.z) == idx, "the view centre is on the chosen fish")
		_tap(KEY_E)
		check(lake.screen == "lift" and not lake.pending.is_empty(), "[E] aimed at a pool fish starts the existing landing result (%s)" % lake.screen)
		check(weir._state.present_count() == entered - 1, "one fish fewer in the pool after the scoop")
		check(int(lake.pending.get("id", -1)) == int(fish.row) and is_equal_approx(float(lake.pending.get("cm", 0.0)), snappedf(float(fish.cm), .1)), "the landing result is that fish")
		lake.landing._process(2.1)
		check(lake.screen == "result", "the existing result card opens")
		lake.decide("bag")
		check(lake.screen == "play" and lake.f.catch_log.count() == start_log_count + 1, "kept in the bag, it goes into the existing catch log")
		check(weir._log.has_data() and str(weir._log.data.biggest.get("species", "")) == str(fish.species), "the biggest scooped here is in the weir's book")
	# The other places have no weir and write no weir book.
	check(lake.travel("sanbit_reservoir"), "back to the reservoir")
	await process_frame
	check(lake.w.find_children("*", "TidalWeir", true, false).is_empty() and not lake.w.has_method("place_e"), "the weir belongs to the tidal flat alone")
	var other := folder.path_join("other.json")
	var lake2 = load("res://Lake.tscn").instantiate()
	lake2.save_path = other
	lake2.aquarium_save_path = folder.path_join("other-decor.json")
	lake2._shop_profile_dir = folder
	root.add_child(lake2)
	await process_frame
	lake2.set_process(false)
	lake2.set_physics_process(false)
	lake2.travel("sanbit_reservoir")
	await process_frame
	check(not FileAccess.file_exists(WeirLog.path_for(other)), "a save that never visits the creek gets no weir book")
	lake2.free()
	lake.free()
	await process_frame
