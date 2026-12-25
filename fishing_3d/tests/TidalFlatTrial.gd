extends SceneTree
## CI: Tidal flat: 27 checks, 0 failures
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
	if Shape.runs == null: Shape.lay(Shape.work_out(true))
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
	var pw: int = Shape.pools.get_width()
	var ph: int = Shape.pools.get_height()
	var bad_pf := 0
	var worst_pf := 0.0
	for j in ph:
		for i in pw:
			var a := pf[j * pw + i]
			if i + 1 < pw:
				var d1 := absf(pf[j * pw + i + 1] - a)
				worst_pf = maxf(worst_pf, d1)
				if d1 > 0.012: bad_pf += 1
			if j + 1 < ph:
				var d2 := absf(pf[(j + 1) * pw + i] - a)
				worst_pf = maxf(worst_pf, d2)
				if d2 > 0.012: bad_pf += 1
	check(bad_pf == 0, 'pool level field continuous (worst %.4f m, %d steps > 1.2 cm)' % [worst_pf, bad_pf])

	# No straight water edge 12 m or longer (max deviation under 15 cm): the
	# window fade and bent rill lines must leave only bent or short edges.
	var gf: PackedFloat32Array = Shape.ground_field
	var wm := PackedByteArray(); wm.resize(pw * ph)
	var bnd := PackedByteArray(); bnd.resize(pw * ph)
	for j in ph:
		for i in pw:
			var wx := (i + .5) * .1; var wz := (j + .5) * .1
			var ed := minf(minf(wx, Shape.RILL_SPAN.x - wx), minf(wz, Shape.RILL_SPAN.y - wz))
			if ed <= 4.0: continue
			if pf[j * pw + i] - gf[j * pw + i] > 0.0: wm[j * pw + i] = 1
	for j in ph:
		for i in pw:
			if wm[j * pw + i] == 0: continue
			var edge := false
			for d in 4:
				var ni := i + (1 if d == 0 else (-1 if d == 1 else 0))
				var nj := j + (1 if d == 2 else (-1 if d == 3 else 0))
				if ni < 0 or nj < 0 or ni >= pw or nj >= ph or wm[nj * pw + ni] == 0: edge = true
			if edge: bnd[j * pw + i] = 1
	var seen := PackedByteArray(); seen.resize(pw * ph)
	var straight := 0
	var worst_line := 0.0
	var qx := PackedInt32Array(); qx.resize(pw * ph)
	for j0 in ph:
		for i0 in pw:
			var s0 := j0 * pw + i0
			if bnd[s0] == 0 or seen[s0] == 1: continue
			var qh := 0; var qt := 0
			qx[qt] = s0; qt += 1; seen[s0] = 1
			var comp := PackedVector2Array()
			while qh < qt:
				var c := qx[qh]; qh += 1
				var ci := c % pw; var cj := c / pw
				comp.append(Vector2(ci * .1, cj * .1))
				for oy in range(-1, 2):
					for ox in range(-1, 2):
						if ox == 0 and oy == 0: continue
						var nx := ci + ox; var ny := cj + oy
						if nx < 0 or ny < 0 or nx >= pw or ny >= ph: continue
						var ni := ny * pw + nx
						if bnd[ni] == 1 and seen[ni] == 0:
							seen[ni] = 1; qx[qt] = ni; qt += 1
			if comp.size() < 40: continue
			var mean := Vector2.ZERO
			for p: Vector2 in comp: mean += p
			mean /= comp.size()
			var sxx := 0.0; var syy := 0.0; var sxy := 0.0
			for p: Vector2 in comp:
				var d := p - mean
				sxx += d.x * d.x; syy += d.y * d.y; sxy += d.x * d.y
			var ang := .5 * atan2(2.0 * sxy, sxx - syy)
			var ax := Vector2(cos(ang), sin(ang)); var ay := Vector2(-ax.y, ax.x)
			var lo := 1e9; var hi := -1e9; var dev := 0.0
			for p: Vector2 in comp:
				var d := p - mean
				var u := d.dot(ax); var v := absf(d.dot(ay))
				lo = minf(lo, u); hi = maxf(hi, u); dev = maxf(dev, v)
			if hi - lo >= 12.0 and dev <= .15:
				straight += 1
				worst_line = maxf(worst_line, hi - lo)
	check(straight == 0, 'no straight water edge 12 m or longer (%d straight, worst %.1f m)' % [straight, worst_line])
	# Beyond the flats the open sea is water again.
	check(map.shore(0, map.SEA_Z - 10.0) < 0.0, 'open sea beyond the flats')
	map.queue_free()
	await process_frame
	print('Tidal flat: %d checks, %d failures' % [checks, failures])
	quit(1 if failures else 0)
