extends RefCounted
## The mudflat's shape in GDScript: the twin of TidalShape.gdshaderinc, which
## draws it. Change a number on both sides together.

const HEAD_Z := 20.0
const SEA_Z := -150.0
const DIKE_TOP := 3.2


static func h(x: float, y: float) -> float:
	var a := fposmod(x * .1031, 1.0)
	var b := fposmod(y * .1031, 1.0)
	var d := a * (b + 33.33) + b * (a + 33.33) + a * (a + 33.33)
	return fposmod((fposmod(a + d, 1.0) + fposmod(b + d, 1.0)) * fposmod(a + d, 1.0), 1.0)


static func n(x: float, y: float) -> float:
	var ix := floorf(x)
	var iy := floorf(y)
	var fx := x - ix
	var fy := y - iy
	fx = fx * fx * (3.0 - 2.0 * fx)
	fy = fy * fy * (3.0 - 2.0 * fy)
	return lerpf(lerpf(h(ix, iy), h(ix + 1.0, iy), fx), lerpf(h(ix, iy + 1.0), h(ix + 1.0, iy + 1.0), fx), fy)


static func cx(z: float) -> float:
	return 6.0 * sin(z * .03) + 2.5 * sin(z * .085 + 1.3) - (6.0 * sin(HEAD_Z * .03) + 2.5 * sin(HEAD_Z * .085 + 1.3))


static func half_width(z: float) -> float:
	return 6.5 + .07 * maxf(0.0, HEAD_Z - z)


static func creek(x: float, z: float) -> float:
	if z > HEAD_Z: return Vector2(x, z - HEAD_Z).length() - half_width(HEAD_Z)
	return absf(x - cx(z)) - half_width(z)


static func shore(x: float, z: float) -> float:
	return minf(creek(x, z), z - SEA_Z)


## Where boats lie aground: [z, side of the creek, metres in from its edge, how
## far round them no runnel is cut].
## Then each boat's heading, length and beam.
const BERTHS := [[-34.0, -1.0, 9.5, 6.2, .6, 7.4, 2.25], [-60.0, 1.0, 8.5, 4.4, 1.2, 4.6, 1.45], [-88.0, -1.0, 9.0, 4.8, 2.9, 5.2, 1.65]]

static func berth(i: int) -> Vector2:
	var b: Array = BERTHS[i]
	return Vector2(cx(b[0]) + b[1] * (half_width(b[0]) + b[2]), b[0])


## The ground before any runnel is cut in it. Its edge is not the creek's: the
## mud comes down to the water in coves and spits, and from the creek's true
## edge (d 0, where a float can lie) to the mud there is a shelf under a hand
## of water, never deep enough to take one.
static func bed(x: float, z: float) -> float:
	var d := shore(x, z)
	if d < 0.0:
		# The shelf runs on out under the water, farther here than there, before
		# the bed falls away: the creek's edge itself is nowhere to be seen.
		var brink := lerpf(.2, 1.9, smoothstep(.25, .75, n(x * .16 + 13.0, z * .16 + 5.0))) + (n(x * .6, z * .6 + 80.0) - .5) * 2.2 + (n(x * 1.9, z * 1.9 + 33.0) - .5) * .9
		var past := maxf(0.0, -d - brink)
		return -(.121 + .05 * minf(-d, 3.0) + minf(3.2, .60 * past * past / (past + 1.1)) + n(x * .8, z * .8) * .035 * smoothstep(0.0, 1.0, -d))
	var cove := maxf(0.0, 5.6 * n(x * .083 + 3.0, z * .083 + 9.0) + 2.0 * n(x * .27 + 51.0, z * .27) + .7 * n(x * .93, z * .93 + 27.0) - 2.7)
	var s := d - cove
	var t := clampf(s / lerpf(4.5, 11.0, n(x * .05 + 77.0, z * .05)), 0.0, 1.0)
	var rise := .64 * t * (2.0 - t)
	if s < 0.0: rise = -.09 * (1.0 - exp(s * .8))
	# Here and there the bank has let go in soft steps.
	var bank := (1.0 - smoothstep(6.0, 11.0, s)) * smoothstep(.1, .8, s)
	var stray := (n(x * .21 + 60.0, z * .21 + 60.0) - .5) * 2.6 + (n(x * .9 + 14.0, z * .9 + 14.0) - .5) * .9
	var q := rise / .13 + stray
	var tread := (floorf(q) + smoothstep(.25, .97, fposmod(q, 1.0)) - stray) * .13
	var y := -.012 + lerpf(rise, tread, .30 * smoothstep(.50, .70, n(x * .13 + 31.0, z * .13 + 31.0)) * bank)
	# Small lumps are held off near the water, so the shore is one clean step
	# rather than a sheet of half-flooded mud.
	var quiet := smoothstep(.12, .60, d)
	y += ((n(x * .55 + 40.0, z * .55 + 40.0) - .5) * .034 + (n(x * 1.9 + 40.0, z * 1.9 + 40.0) - .5) * .022 * smoothstep(-1.0, 1.0, s) * (1.0 - smoothstep(6.0, 12.0, d))) * quiet
	y += .14 * smoothstep(7.0, 45.0, d) + (n(x * .06, z * .06) - .5) * .12 * smoothstep(4.0, 12.0, d)
	# Roughness of 5 to 15 cm breaks the smooth humps and the lips of channels.
	y += ((n(x * .58 + 17.0, z * .58 + 43.0) - .5) * .105 + (n(x * 1.21 + 71.0, z * 1.21 + 9.0) - .5) * .065 + (n(x * 2.35 + 3.0, z * 2.35 + 29.0) - .5) * .030) * smoothstep(.45, 1.5, d)
	y += scar(x, z, s)
	# Shallow pans that the ebb leaves full.
	y -= .055 * smoothstep(.66, .84, n(x * .15 + 110.0, z * .19 + 23.0) * .75 + n(x * .62 + 5.0, z * .62 + 90.0) * .25) * smoothstep(3.0, 6.0, d) * (1.0 - smoothstep(19.0, 21.0, z))
	return lerpf(-.112, y + .135, smoothstep(0.0, .40, d))


## Where the bank has torn and slid a little: two low ledges with sharp lips
## that wander across it.
static func scar(x: float, z: float, s: float) -> float:
	if s < .15 or s > 12.0: return 0.0
	var v := n(x * .42 + 71.0, z * .42 + 8.0) * .66 + n(x * 1.5 + 2.0, z * 1.5 + 47.0) * .25 + n(x * 5.5, z * 5.5 + 19.0) * .09
	return (.045 - .055 * smoothstep(.49, .52, v) - .050 * smoothstep(.60, .63, v)) * smoothstep(.15, 1.0, s) * (1.0 - smoothstep(7.0, 12.0, s))


static func height(x: float, z: float) -> float:
	var y := bed(x, z)
	if y <= -.12: return y
	y = maxf(y - cut(x, z), -.112)
	if z > 22.0: y = maxf(y, smoothstep(22.0, 30.0, z) * DIKE_TOP - smoothstep(38.0, 44.0, z) * (DIKE_TOP - 1.0))
	return y


# --- The runnels -------------------------------------------------------------------
# A tree of channels grown into each bank from the creek, as the ebb cuts them:
# winding, widening and deepening to the mouth, joined by side runnels and
# those by rills. Worked out once (kept in the place's baked file) into a grid
# both this and the shader read.

## The grid: its corner, metres a cell, cells across and down.
const RUNS_AT := Vector2(-120.0, -146.0)
const RUNS_CELL := .2
const RUNS_WIDE := 1200
const RUNS_DOWN := 810

## Metres cut from the bed, row by row; the same as the shader's smooth look-up
## of `runs`, which holds the raw cut and the level standing water lies at.
static var _cut := PackedFloat32Array()
static var runs: Image


static func cut(x: float, z: float) -> float:
	if _cut.is_empty(): lay(work_out(false))
	var fx := (x - RUNS_AT.x) / RUNS_CELL - .5
	var fz := (z - RUNS_AT.y) / RUNS_CELL - .5
	if fx < 0.0 or fz < 0.0 or fx >= RUNS_WIDE - 1 or fz >= RUNS_DOWN - 1: return 0.0
	var i := int(fz) * RUNS_WIDE + int(fx)
	var u := fx - floorf(fx)
	var v := fz - floorf(fz)
	var c := lerpf(lerpf(_cut[i], _cut[i + 1], u), lerpf(_cut[i + RUNS_WIDE], _cut[i + RUNS_WIDE + 1], u), v)
	# The lip breaks off sharp and ragged instead of rounding over, wandering
	# in and out a few centimetres so no channel edge runs smooth.
	var cut_out := c * smoothstep(.030, .046, c + (n(x * 1.3 + 4.0, z * 1.3 + 9.0) - .5) * .055 + (n(x * 3.1, z * 3.1 + 5.0) - .5) * .034) if c > 0.0 else c
	# Runnels shallow out as they meet the creek, so no low shard of mud is
	# left cut off between two mouths at the waterline.
	return cut_out * smoothstep(.25, 1.8, shore(x, z))


## Takes up what work_out() made.
static func lay(made: Array) -> void:
	_cut = made[0]
	if made.size() > 1: runs = Image.create_from_data(RUNS_WIDE, RUNS_DOWN, false, Image.FORMAT_RGH, made[1])


static var _made := []

static func work_out(pools: bool) -> Array:
	if _made.size() > (1 if pools else 0): return _made
	var raw := PackedFloat32Array()
	raw.resize(RUNS_WIDE * RUNS_DOWN)
	for c: Dictionary in _network(): _carve(raw, c)
	_settle(raw)
	if pools: _fill(raw)
	# As the shader's cubic look-up will see it at the cells' middles.
	var smooth := raw.duplicate()
	for j in range(1, RUNS_DOWN - 1):
		for i in range(j * RUNS_WIDE + 1, (j + 1) * RUNS_WIDE - 1):
			var beside := raw[i - 1] + raw[i + 1] + raw[i - RUNS_WIDE] + raw[i + RUNS_WIDE]
			if beside == 0.0 and raw[i] == 0.0: continue
			smooth[i] = (16.0 * raw[i] + 4.0 * beside + raw[i - RUNS_WIDE - 1] + raw[i - RUNS_WIDE + 1] + raw[i + RUNS_WIDE - 1] + raw[i + RUNS_WIDE + 1]) / 36.0
	var made := [smooth]
	if pools:
		var level := _pools(smooth)
		var both := PackedFloat32Array()
		both.resize(raw.size() * 2)
		for i in raw.size():
			both[i * 2] = raw[i]
			both[i * 2 + 1] = level[i]
		var image := Image.create_from_data(RUNS_WIDE, RUNS_DOWN, false, Image.FORMAT_RGF, both.to_byte_array())
		image.convert(Image.FORMAT_RGH)
		made.append(image.get_data())
	_made = made
	return made


static func _network() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 521014
	var all := []
	var taken := {}
	for side: float in [-1.0, 1.0]:
		var z := 9.0 if side < 0.0 else 5.0
		while z > -138.0:
			var long := rng.randf_range(12.0, 62.0)
			var at := Vector2(cx(z) + side * (half_width(z) + .2), z)
			_grow(all, taken, rng, at, (0.0 if side > 0.0 else PI) + rng.randf_range(-.5, .5), long, lerpf(.65, 1.9, (long - 12.0) / 50.0) * rng.randf_range(.8, 1.25), -.10, 0, side)
			z -= rng.randf_range(5.0, 13.0)
		# Short rills that only drain the bank itself.
		z = 11.0
		while z > -100.0:
			_grow(all, taken, rng, Vector2(cx(z) + side * (half_width(z) + .2), z), (0.0 if side > 0.0 else PI) + rng.randf_range(-.6, .6), rng.randf_range(3.0, 13.0), rng.randf_range(.14, .46), -.06, 2, side)
			z -= rng.randf_range(.7, 3.6)
	return all


## One channel from its mouth inland, then the ones that join it.
static func _grow(all: Array, taken: Dictionary, rng: RandomNumberGenerator, from: Vector2, way: float, long: float, wide: float, mouth: float, order: int, side: float) -> void:
	const STEP := .25
	var id := all.size()
	var sway := rng.randf_range(.5, 1.0) * (1.0 if order < 2 else .7)
	var turn := TAU / maxf(wide * rng.randf_range(8.0, 13.0), 1.4)
	var phase := rng.randf() * TAU
	var odd := rng.randf() * 500.0
	var points := PackedVector2Array([from])
	var bend := PackedFloat32Array([0.0])
	var p := from
	var steps := int(long / STEP)
	for k in steps:
		var s := k * STEP
		# Winds about its way, tighter and looser, and drifts off it.
		var wind := sin(phase + s * turn * (.75 + .5 * n(s * .13, odd))) * sway * minf(1.0, s / (wide * 2.0) + .2)
		var a := way + wind + (n(s * .10, odd + 9.0) - .5) * 1.7 * minf(1.0, s / 6.0) + (n(s * .9, odd + 31.0) - .5) * .5
		p += Vector2(cos(a), sin(a)) * STEP
		if p.y > 14.0 or p.y < -142.0 or absf(p.x) > 117.0: break
		if shore(p.x, p.y) < .1: break
		var free := true
		for i in BERTHS.size(): free = free and p.distance_to(berth(i)) > BERTHS[i][3]
		if not free: break
		var cell := Vector2i(floori(p.x), floori(p.y))
		if s > 2.2 + wide and taken.get(cell, id) != id: break
		points.append(p)
		bend.append(clampf(cos(phase + s * turn) * sway, -1.0, 1.0))
	if points.size() < 5: return
	for i in points.size():
		var cell := Vector2i(floori(points[i].x), floori(points[i].y))
		if not taken.has(cell): taken[cell] = id
	var reach := (points.size() - 1) * STEP
	var head := bed(points[-1].x, points[-1].y)
	var half := PackedFloat32Array()
	var deep := PackedFloat32Array()
	for i in points.size():
		var t := i / float(points.size() - 1)
		var s := i * STEP
		half.append(maxf(wide * pow(1.0 - t, .62) * (.55 + .95 * n(s * .33 / maxf(wide, .4), odd + 60.0)) * (1.0 + (.9 * exp(-s / (wide * 2.0 + .5)) if order == 0 else .0)), .09))
		var ground := bed(points[i].x, points[i].y)
		var bottom := lerpf(mouth, head, pow(t, .8)) - .10 * (1.0 - t) * n(s * .21, odd + 80.0) * float(order < 2)
		deep.append(clampf(ground - bottom, .062 * (1.0 - t * .5), .9) * smoothstep(0.0, .06, 1.0 - t + .02))
	all.append({'points': points, 'half': half, 'deep': deep, 'bend': bend, 'order': order, 'odd': odd})
	if order >= 3: return
	var s := rng.randf_range(1.2, 3.0) * (1.0 if order < 2 else .4)
	var hand := 1.0 if rng.randf() < .5 else -1.0
	while s < reach * .92:
		var i := int(s / STEP)
		var along := (points[mini(i + 2, points.size() - 1)] - points[maxi(i - 2, 0)]).angle()
		var w := half[i]
		var l := (reach - s) * rng.randf_range(.22, .62) if order < 1 else rng.randf_range(1.0, 5.5) * (1.0 if order < 2 else .4)
		if w > .11 and l > .8:
			_grow(all, taken, rng, points[i], along + hand * rng.randf_range(.65, 1.3), l, clampf(w * rng.randf_range(.30, .65), .09, 1.1), bed(points[i].x, points[i].y) - deep[i] * rng.randf_range(.72, 1.0), order + 1, side)
		if rng.randf() < .68: hand = -hand
		s += rng.randf_range(1.2, 4.4) * (1.0 if order < 1 else (.55 if order < 2 else .35))


## Cuts one channel into the grid: steep on the outside of its bends and
## shelving inside, its lip bitten back and its floor lumpy with what fell in.
static func _carve(raw: PackedFloat32Array, c: Dictionary) -> void:
	var points: PackedVector2Array = c.points
	var by := 2 if c.order < 2 else 1
	var odd: float = c.odd
	for k in range(0, points.size() - 1, by):
		var e := mini(k + by, points.size() - 1)
		var a := points[k]
		var way := points[e] - a
		var long := way.length_squared()
		if long < 1e-6: continue
		var wide := maxf(c.half[k], c.half[e]) * 1.9 + .15
		var x0 := maxi(int((minf(a.x, points[e].x) - wide - RUNS_AT.x) / RUNS_CELL), 1)
		var x1 := mini(int((maxf(a.x, points[e].x) + wide - RUNS_AT.x) / RUNS_CELL) + 1, RUNS_WIDE - 2)
		var z0 := maxi(int((minf(a.y, points[e].y) - wide - RUNS_AT.y) / RUNS_CELL), 1)
		var z1 := mini(int((maxf(a.y, points[e].y) + wide - RUNS_AT.y) / RUNS_CELL) + 1, RUNS_DOWN - 2)
		for j in range(z0, z1 + 1):
			for i in range(x0, x1 + 1):
				var p := RUNS_AT + Vector2(i + .5, j + .5) * RUNS_CELL
				var off := p - a
				var u := clampf(off.dot(way) / long, 0.0, 1.0)
				var gap := (off - way * u).length()
				var half: float = lerpf(c.half[k], c.half[e], u)
				if gap > half * 1.9: continue
				var hand := signf(way.cross(off))
				var lean: float = c.bend[k] * hand
				# The outside of a bend stands steep and close, the inside runs out.
				var q := gap / (half * (1.0 + .55 * lean))
				if half > .3: q *= 1.0 + .75 * (n(p.x * .8 + odd, p.y * .8) - .5) + .40 * (n(p.x * 2.6, p.y * 2.6 + odd) - .5)
				if q >= 1.0: continue
				var toe := lerpf(.38, .10, clampf(lean + .5, 0.0, 1.0))
				var full := pow(1.0 - clampf((q - toe) / (1.0 - toe), 0.0, 1.0), .60)
				# A length of lip that has slid half way down and stuck.
				if half > .45:
					var slid := smoothstep(.56, .70, n(p.x * .37 + 90.0, p.y * .37 + odd))
					full = lerpf(full, full - .22 * smoothstep(.30, .50, q) * (1.0 - smoothstep(.55, .75, q)), slid)
				var deep: float = lerpf(c.deep[k], c.deep[e], u) * full
				if half > .3: deep -= .05 * full * smoothstep(.62, .78, n(p.x * 1.7 + 7.0, p.y * 1.7 + odd))
				var at := j * RUNS_WIDE + i
				if deep > raw[at]: raw[at] = deep


## Mud a stranded hull has pushed up round itself, and the moat the ebb scours
## outside that.
static func _settle(raw: PackedFloat32Array) -> void:
	for k in BERTHS.size():
		var b: Array = BERTHS[k]
		var at := berth(k)
		var way := Vector2(-sin(b[4]), -cos(b[4]))
		var reach: float = b[5] * .85
		for j in range(maxi(int((at.y - reach - RUNS_AT.y) / RUNS_CELL), 1), mini(int((at.y + reach - RUNS_AT.y) / RUNS_CELL), RUNS_DOWN - 1)):
			for i in range(maxi(int((at.x - reach - RUNS_AT.x) / RUNS_CELL), 1), mini(int((at.x + reach - RUNS_AT.x) / RUNS_CELL), RUNS_WIDE - 1)):
				var p := RUNS_AT + Vector2(i + .5, j + .5) * RUNS_CELL
				var off := p - at
				var e := Vector2(off.dot(way) / (b[5] * .53), off.cross(way) / (b[6] * .46)).length()
				var rough := n(p.x * 1.9 + 4.0, p.y * 1.9)
				raw[j * RUNS_WIDE + i] += .095 * exp(-pow((e - 1.42 - .2 * rough) / .16, 2.0)) * rough * 1.4 - .10 * exp(-pow((e - 1.02) / .15, 2.0)) * (.45 + .9 * rough)


## Raises every dip in the banks that lies under the tide but that the tide
## cannot reach: the sea's own surface would show in it. The cut goes negative
## where the bed itself has to come up.
static func _fill(raw: PackedFloat32Array) -> void:
	const DRY := .014
	var low := {}
	var queue := PackedInt32Array()
	for j in range(1, RUNS_DOWN - 1):
		var z := RUNS_AT.y + (j + .5) * RUNS_CELL
		if z > HEAD_Z: break
		for i in range(1, RUNS_WIDE - 1):
			var x := RUNS_AT.x + (i + .5) * RUNS_CELL
			var d := shore(x, z)
			if d < -.3 or d > 16.0: continue
			var c := j * RUNS_WIDE + i
			var y := bed(x, z) - raw[c]
			if y >= DRY: continue
			low[c] = y
			if d < .3: queue.append(c)
	var wet := {}
	for c in queue: wet[c] = true
	var at := 0
	while at < queue.size():
		var c := queue[at]
		at += 1
		for step in [-1, 1, -RUNS_WIDE, RUNS_WIDE]:
			var o: int = c + step
			if wet.has(o) or low.get(o, 1.0) > -.006: continue
			wet[o] = true
			queue.append(o)
	for c: int in low:
		if wet.has(c): continue
		# Beside the tide's own water it may slope down into it.
		if wet.has(c - 1) or wet.has(c + 1) or wet.has(c - RUNS_WIDE) or wet.has(c + RUNS_WIDE): continue
		raw[c] -= DRY - low[c]


## The level water stands at in every hollow the ebb cannot empty, -9 where
## none does: the lowest rim round each cell, found from the edges inward.
static func _pools(cuts: PackedFloat32Array) -> PackedFloat32Array:
	const BY := 2
	const WIDE := RUNS_WIDE / BY
	const DOWN := RUNS_DOWN / BY
	const FINE := 1000.0
	var ground := PackedFloat32Array()
	ground.resize(WIDE * DOWN)
	var level := PackedFloat32Array()
	level.resize(WIDE * DOWN)
	level.fill(-9.0)
	var queue := []
	for i in 1500: queue.append(PackedInt32Array())
	var out := PackedFloat32Array()
	out.resize(cuts.size())
	out.fill(-9.0)
	for j in DOWN:
		for i in WIDE:
			var x := RUNS_AT.x + (i + .5) * RUNS_CELL * BY
			var z := RUNS_AT.y + (j + .5) * RUNS_CELL * BY
			var y := bed(x, z)
			if y > -.12: y = maxf(y - cuts[(j * BY + 1) * RUNS_WIDE + i * BY + 1], -.112)
			var c := j * WIDE + i
			ground[c] = y
			if y < 0.0 or i == 0 or j == 0 or i == WIDE - 1 or j == DOWN - 1:
				level[c] = maxf(y, 0.0)
				queue[clampi(int((level[c] + .1) * FINE), 0, 1499)].append(c)
	for b in 1500:
		var at := 0
		while at < queue[b].size():
			var c: int = queue[b][at]
			at += 1
			for step in [-1, 1, -WIDE, WIDE]:
				var o: int = c + step
				if o < 0 or o >= level.size() or level[o] > -8.0: continue
				level[o] = maxf(ground[o], level[c])
				queue[clampi(int((level[o] + .1) * FINE), b, 1499)].append(o)
	# Out past its own rim each pool keeps its level, for the ground to cut.
	# Where it would spill it falls under the ground instead, by degrees, so a
	# pool ends along the lie of the mud and never along the grid.
	var wet := PackedFloat32Array()
	wet.resize(level.size())
	for c in level.size(): wet[c] = level[c] if level[c] > ground[c] + .009 and level[c] > .015 else -9.0
	# A puddle too small or too thin to last the ebb has soaked away.
	var seen := PackedByteArray()
	seen.resize(level.size())
	for c in level.size():
		if wet[c] < -8.0 or seen[c]: continue
		var all := PackedInt32Array([c])
		seen[c] = 1
		var at := 0
		var deepest := 0.0
		while at < all.size():
			var o := all[at]
			at += 1
			deepest = maxf(deepest, wet[o] - ground[o])
			for step in [-1, 1, -WIDE, WIDE]:
				var b: int = o + step
				if b < 0 or b >= level.size() or seen[b] or wet[b] < -8.0: continue
				seen[b] = 1
				all.append(b)
		if all.size() < 24 or deepest < .020:
			for o in all: wet[o] = -9.0
	for turn in 2:
		var was := wet.duplicate()
		for j in range(1, DOWN - 1):
			for c in range(j * WIDE + 1, (j + 1) * WIDE - 1):
				if was[c] > -8.0: continue
				# Only into the ground that holds it, never out over a drop.
				var beside := maxf(maxf(was[c - 1], was[c + 1]), maxf(was[c - WIDE], was[c + WIDE]))
				if beside > -8.0: wet[c] = beside if ground[c] >= beside else ground[c] - .03
	for c in level.size():
		if wet[c] < -8.0: wet[c] = ground[c] - .05
	for j in range(1, RUNS_DOWN - 2):
		for i in range(1, RUNS_WIDE - 2):
			var fx := (i + .5) / BY - .5
			var fz := (j + .5) / BY - .5
			var c := int(fz) * WIDE + int(fx)
			var u := fx - int(fx)
			var v := fz - int(fz)
			out[j * RUNS_WIDE + i] = lerpf(lerpf(wet[c], wet[c + 1], u), lerpf(wet[c + WIDE], wet[c + WIDE + 1], u), v)
	return out


static func marsh(x: float, z: float) -> float:
	var d := shore(x, z)
	if d < 3.2: return 0.0
	var near := smoothstep(-16.0, 10.0, z) * (1.0 - smoothstep(22.4, 23.4, z))
	var levee := .52 * smoothstep(4.0, 6.5, d) * (1.0 - smoothstep(9.0, 15.0, d)) * smoothstep(-70.0, -30.0, z)
	var where := maxf(near, levee) * smoothstep(3.2, 5.5, d)
	if where < .02: return 0.0
	if cut(x, z) > .05: return 0.0
	var grown := n(x * .085 + 11.0, z * .085 + 11.0) * .62 + n(x * .29 + 5.0, z * .29 + 5.0) * .38
	return smoothstep(0.0, .13, grown - lerpf(.82, .32, where)) * smoothstep(.02, .2, where)
