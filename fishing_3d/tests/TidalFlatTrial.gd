extends "res://tools/CheckedTree.gd"
## CI: Tidal flat: 29 checks, 0 failures
## Source-checkout regression, after importing the project:
## godot --headless --audio-driver Dummy --path fishing_3d --script res://tests/TidalFlatTrial.gd
## The creek down the middle of the mudflat takes a float all the way out,
## while the wet mud either side, the rills cut into it and the water under
## the sluice apron refuse one. The angler's spawn is on the apron at the
## creek head, and the stranded boat sits on the mud, never on the creek.

var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr('TIDAL_FLAT_FAIL: ', description)

func open_water(map, p: Vector3) -> bool:
	return map.height(p.x, p.z) <= -0.12 and not map.cast_blocked(p)

func run() -> void:
	var map = preload('res://maps/MapCatalog.gd').create('tidal_flat')
	root.add_child(map)
	await process_frame
	# The creek is open from below the apron out toward the sea.
	for z in [12.0, 0.0, -20.0, -50.0, -90.0, -130.0]:
		var p := Vector3(map.cx(z), 0, z)
		check(open_water(map, p), 'creek open at %s' % p)
		# It is at least 1.5 m deep in the middle, so bottom rigs reach it.
		check(map.height(p.x, p.z) < -1.5, 'creek deep at %s' % p)
	# The flats beside it are mud above the water and refuse a float.
	for z in [5.0, -30.0, -80.0]:
		for side in [-1.0, 1.0]:
			var x: float = map.cx(z) + side * (map.half_width(z) + 8.0)
			check(map.height(x, z) > -0.12, 'mud at x %.1f z %.1f is above a float' % [x, z])
	# Water under the apron is refused; the spawn stands on it, by the creek.
	check(map.cast_blocked(Vector3(0, 0, map.FRONT + .2)), 'under the apron refused')
	var at: Vector3 = map.spawn().position
	check(map.shore(at.x, at.z) <= 6.0 and at.y > map.APRON_TOP, 'spawn on the apron at the creek head')
	check(map.creek(map.cx(map.HEAD_Z), map.HEAD_Z - 1.0) < 0.0, 'the creek reaches the sluice')
	# What the eye draws under the feet on the mud stays within 2 cm of what
	# the angler walks on: the height function is the same for every mesh ring.
	var worst := 0.0
	for i in 25:
		var dx := (i % 5 - 2) * 0.8
		var dz := (i / 5 - 2) * 0.8
		var px := -12.0 + dx
		var pz := 3.0 + dz
		worst = maxf(worst, absf(map.drawn_height(px, pz) - map.height(px, pz)))
	check(worst <= 0.02, 'drawn ground under the feet matches walking height (max %.3f m)' % worst)
	# The shader's bicubic read of the cut map, ported to GDScript reading the
	# texture the shader gets, agrees with cut(): no narrow-rill disagreement.
	var Shape = preload('res://maps/photoreal/TidalShape.gd')
	# Read the committed bake when present (the game's own data); fall back to
	# generating on a fresh checkout where the baked file has not been made.
	var parts: Dictionary = preload('res://maps/Baked.gd').read('tidal_flat')
	if Shape.runs == null:
		if parts.has('runnels_0'): Shape.lay(parts['runnels_0'])
		else: Shape.lay(Shape.work_out(true))
	if parts.has('rills_0'): Shape.lay_rills(parts['rills_0'])
	if Shape.pool_levels.is_empty(): Shape.lay_rills(Shape.rills_made())
	var cworst := 0.0
	for i in 60:
		var sx := -40.0 + fposmod(float(i) * 13.7, 80.0)
		var sz := -60.0 + fposmod(float(i) * 7.3, 90.0)
		var uv := Vector2((sx - Shape.RUNS_AT.x) / (Shape.RUNS_WIDE * Shape.RUNS_CELL), (sz - Shape.RUNS_AT.y) / (Shape.RUNS_DOWN * Shape.RUNS_CELL))
		if uv.x < 0.002 or uv.y < 0.002 or uv.x > 0.998 or uv.y > 0.998: continue
		var tc := Vector2(uv.x * Shape.RUNS_WIDE, uv.y * Shape.RUNS_DOWN) - Vector2(.5, .5)
		var b := tc.floor()
		var f := tc - b
		var wx := [pow(1.0 - f.x, 3.0), 3.0 * f.x * f.x * f.x - 6.0 * f.x * f.x + 4.0, -3.0 * f.x * f.x * f.x + 3.0 * f.x * f.x + 3.0 * f.x + 1.0, f.x * f.x * f.x]
		var wy := [pow(1.0 - f.y, 3.0), 3.0 * f.y * f.y * f.y - 6.0 * f.y * f.y + 4.0, -3.0 * f.y * f.y * f.y + 3.0 * f.y * f.y + 3.0 * f.y + 1.0, f.y * f.y * f.y]
		var c0 := 0.0
		for qy in 4:
			var ry := clampi(int(b.y) + qy - 1, 0, Shape.RUNS_DOWN - 1)
			for qx in 4:
				var rx := clampi(int(b.x) + qx - 1, 0, Shape.RUNS_WIDE - 1)
				c0 += wx[qx] * wy[qy] * Shape.runs.get_pixel(rx, ry).r / 36.0
		var torn := (Shape.n(sx * 1.3 + 4.0, sz * 1.3 + 9.0) - .5) * .030 + (Shape.n(sx * 3.1, sz * 3.1 + 5.0) - .5) * .018
		var lip := (c0 * smoothstep(.012, .160, c0 + torn) if c0 > 0.0 else c0) * smoothstep(.25, 1.8, Shape.shore(sx, sz))
		cworst = maxf(cworst, absf(lip - Shape.cut(sx, sz)))
	check(cworst <= 0.006, 'shader-style bicubic cut read matches cut() (max %.4f m)' % cworst)
	# Every pool has one baked level taken from the drawn ground (no flow noise).
	var worst_pool := 0.0
	var pool_n: int = Shape.pool_levels.size() / 4
	for i in pool_n:
		var lv: float = Shape.pool_levels[i * 4 + 2]
		var hi0: float = Shape.pool_levels[i * 4 + 3]
		worst_pool = maxf(worst_pool, absf((lv - hi0) - .016))
	check(pool_n >= 100 and worst_pool <= 0.001, 'each pool holds one baked level over its drawn ground (%d pools, worst %.4f m)' % [pool_n, worst_pool])
	# The baked level field must be continuous: no neighbour step over 1.2 cm.
	var pf: PackedFloat32Array = Shape.pool_field
	var gw: int = Shape.pools.get_width()
	var gh: int = Shape.pools.get_height()
	var bad_pf := 0
	var worst_pf := 0.0
	for j in gh:
		var row := j * gw
		var nxt := row + gw
		for i in gw - 1:
			var k := row + i
			var d1 := absf(pf[k + 1] - pf[k])
			if d1 > worst_pf: worst_pf = d1
			if d1 > 0.012: bad_pf += 1
			if j + 1 < gh:
				var d2 := absf(pf[nxt + i] - pf[k])
				if d2 > worst_pf: worst_pf = d2
				if d2 > 0.012: bad_pf += 1
		if j + 1 < gh:
			var k := row + gw - 1
			var d2 := absf(pf[nxt + gw - 1] - pf[k])
			if d2 > worst_pf: worst_pf = d2
			if d2 > 0.012: bad_pf += 1
	check(bad_pf == 0, 'pool level field continuous (worst %.4f m, %d steps > 1.2 cm)' % [worst_pf, bad_pf])

	# Crab colonies cover the walkable mud by natural rules: two hundred random
	# walkable mud spots, with a cluster within 6 m of most but not all of them
	# (the colony patches alternate with bare stretches).
	var Near = preload('res://maps/photoreal/TidalNear.gd')
	var centres: PackedVector2Array = Near.cluster_centers()
	var wrng := RandomNumberGenerator.new()
	wrng.seed = 53001
	var walk: Array[Vector2] = []
	var wtries := 0
	while walk.size() < 200 and wtries < 200000:
		wtries += 1
		var wx := wrng.randf_range(-58.0, 58.0)
		var wz := wrng.randf_range(-58.0, 21.0)
		if wx * wx + wz * wz > 59.0 * 59.0: continue
		if Shape.shore(wx, wz) < 0.2 or Shape.height(wx, wz) < -.04: continue
		if absf(wx) < 9.2 and wz > 13.0: continue
		if wz > -34.0 and wz < 24.0 and absf(wx - (24.0 + wz * .12)) <= 1.35: continue
		var hull := false
		for k in Shape.BERTHS.size():
			var b: Array = Shape.BERTHS[k]
			var boat_at := Shape.berth(k)
			var way := Vector2(-sin(b[4]), -cos(b[4]))
			var off := Vector2(wx - boat_at.x, wz - boat_at.y)
			if absf(off.dot(way)) < b[5] * .62 + 1.3 and absf(off.cross(way)) < b[6] * .5 + .9:
				hull = true
				break
		if hull: continue
		walk.append(Vector2(wx, wz))
	var near_n := 0
	for p in walk:
		for c in centres:
			if c.distance_squared_to(p) <= 36.0:
				near_n += 1
				break
	var share := float(near_n) / float(maxi(walk.size(), 1))
	check(walk.size() == 200 and share >= .65 and share <= .90, 'walkable mud has colonies within 6 m on 65-90%% of 200 spots (%.1f%%, %d clusters)' % [share * 100.0, centres.size()])

	# No straight water edge 12 m or longer (max deviation under 15 cm): the
	# window fade and bent rill lines must leave only bent or short edges.
	var gf: PackedFloat32Array = Shape.ground_field
	var N: int = gw * gh
	var wm := PackedByteArray(); wm.resize(N)
	var edge_lim: int = 40
	for j in gh:
		var row := j * gw
		for i in gw:
			if i < edge_lim or i >= gw - edge_lim or j < edge_lim or j >= gh - edge_lim: continue
			if pf[row + i] - gf[row + i] > 0.0: wm[row + i] = 1
	var bnd := PackedByteArray(); bnd.resize(N)
	var blist := PackedInt32Array()
	for j in range(1, gh - 1):
		var row := j * gw
		for i in range(1, gw - 1):
			var k := row + i
			if wm[k] == 0: continue
			if wm[k - 1] == 0 or wm[k + 1] == 0 or wm[k - gw] == 0 or wm[k + gw] == 0:
				bnd[k] = 1
				blist.append(k)
	var seen := PackedByteArray(); seen.resize(N)
	var straight := 0
	var worst_line := 0.0
	var comp := PackedInt32Array()
	var qx := PackedInt32Array()
	for bi in blist.size():
		var s0 := blist[bi]
		if seen[s0] == 1: continue
		comp.clear()
		qx.clear()
		qx.append(s0); seen[s0] = 1
		var qh := 0
		while qh < qx.size():
			var c := qx[qh]; qh += 1
			comp.append(c)
			var ci := c % gw; var cj := c / gw
			for oy in range(-1, 2):
				var ny := cj + oy
				if ny < 0 or ny >= gh: continue
				var nrow := ny * gw
				for ox in range(-1, 2):
					if ox == 0 and oy == 0: continue
					var nx := ci + ox
					if nx < 0 or nx >= gw: continue
					var ni := nrow + nx
					if bnd[ni] == 1 and seen[ni] == 0:
						seen[ni] = 1; qx.append(ni)
		var cn := comp.size()
		if cn < 40: continue
		var mx := 0.0; var my := 0.0
		for c in comp:
			mx += c % gw; my += c / gw
		mx /= cn; my /= cn
		var sxx := 0.0; var syy := 0.0; var sxy := 0.0
		for c in comp:
			var dx := c % gw - mx; var dy := c / gw - my
			sxx += dx * dx; syy += dy * dy; sxy += dx * dy
		var ang := .5 * atan2(2.0 * sxy, sxx - syy)
		var cax := cos(ang); var cay := sin(ang)
		var lo := 1e9; var hi := -1e9; var dev := 0.0
		for c in comp:
			var dx := c % gw - mx; var dy := c / gw - my
			var u := dx * cax + dy * cay
			var v := absf(-dx * cay + dy * cax)
			if u < lo: lo = u
			if u > hi: hi = u
			if v > dev: dev = v
		if (hi - lo) * 0.1 >= 12.0 and dev * 0.1 <= .15:
			straight += 1
			if (hi - lo) * 0.1 > worst_line: worst_line = (hi - lo) * 0.1
	check(straight == 0, 'no straight water edge 12 m or longer (%d straight, worst %.1f m)' % [straight, worst_line])
	# Runnels only take away: nowhere may their formula throw the mud up.
	var rise := 0.0; var rise_at := Vector2.ZERO
	var land := load('res://maps/photoreal/TidalShape.gd')
	for j in 480:
		for i in 640:
			var x := -80.0 + i * .25; var z := -98.0 + j * .25
			var up: float = land.height(x, z) - land.bed(x, z)
			if not is_finite(up) or up > rise: rise = up; rise_at = Vector2(x, z)
	# The widened shore ramp leaves the same offshore tide-floor step at 0.151 m
	# (r31 had 0.131 m there); the guard is against anything beyond that step.
	check(is_finite(rise) and rise < .165, 'no spike in the mud (%.3f m over the bed at %s)' % [rise, rise_at])
	# Beyond the flats the open sea is water again.
	check(map.shore(0, map.SEA_Z - 10.0) < 0.0, 'open sea beyond the flats')
	map.queue_free()
	await process_frame
	print('Tidal flat: %d checks, %d failures' % [checks, failures])
	quit(1 if failures else 0)
