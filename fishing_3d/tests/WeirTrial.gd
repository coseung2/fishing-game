extends SceneTree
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
const MapCatalog := preload("res://maps/MapCatalog.gd")
const GameClock := preload("res://scripts/fishing/GameClock.gd")
const Baked := preload("res://maps/Baked.gd")
const DT := 1.0 / 60.0

var checks := 0
var failures := 0
var catalog: Array = []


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


func _unique(arr: Array) -> int:
	var seen := {}
	for v in arr: seen[v] = true
	return seen.size()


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
	# Wall geometry from the node.
	var w = b._weir
	var kept := 0
	var min_h := 99.0
	var max_h := -99.0
	var top_count := 0
	for slot: int in w._cols:
		kept += 1
		var c: Dictionary = w._cols[slot]
		var hh: float = float(c.top_y) - float(c.ground)
		min_h = minf(min_h, hh)
		max_h = maxf(max_h, hh)
	for ki in w._top_cols.size():
		top_count += (w._top_cols[ki] as Array).size()
	check(kept == Weir.COLUMNS - 2 and top_count == kept, "the ring has 74 stone columns and a movable top stone for each")
	check(min_h >= 0.5 and max_h <= 0.9, "the wall's height is 0.5 to 0.9 m above the mud (%.2f to %.2f)" % [min_h, max_h])
	check(w._kinds.size() == 8 and w._top_nodes.size() == 8, "the wall uses the eight scanned boulder and stone pieces")
	var bottoms_ok := true
	for ki in w._top_cols.size():
		var cols: Array = w._top_cols[ki]
		for entry: Dictionary in cols:
			var up: Transform3D = entry.upright
			var slot: int = int(entry.slot)
			var c2: Dictionary = w._cols[slot]
			# origin.y is the mesh origin; its bottom is box.position.y * scale below the stone's top
			var box: AABB = w._kinds[ki].box
			var bottom: float = up.origin.y + box.position.y * up.basis.get_scale().y
			var rest: float = float(c2.top_y) - float(c2.top_h)
			if bottom > rest + 0.006 or bottom < rest - 0.095: bottoms_ok = false
	check(bottoms_ok, "each top stone's foot sits on the stone below it")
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
	# Fish swim with their bodies under the surface and fins cutting it.
	w._process(0.016)
	var swim_ok: bool = w._fish_nodes.size() >= 3
	for i in w._fish_nodes.size():
		var fish_node: Node3D = w._fish_nodes[i]
		var fb: float = float(fish_node.position.y) + float(w._fish_top[i].body) * fish_node.scale.y
		var ff: float = float(fish_node.position.y) + float(w._fish_top[i].fin) * fish_node.scale.y
		if not fish_node.visible or fb > 0.0005 or ff < 0.002: swim_ok = false
	check(swim_ok, "body and eyes of every fish are just under the water and the fins cut it")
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
		for i in 14:
			weir._process(0.05)
		var up_y: float = (weir._top_ref[slot].upright as Transform3D).origin.y
		var cur_y: float = (weir._top_shown.get(slot, Transform3D.IDENTITY) as Transform3D).origin.y
		check(not weir._repair_anim.has(slot) and absf(cur_y - up_y) < 0.01, "the stone is back in its wall slot after the lift (%.3f vs %.3f)" % [cur_y, up_y])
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
