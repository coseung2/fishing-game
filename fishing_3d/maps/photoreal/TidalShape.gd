extends RefCounted
## The mudflat's shape in GDScript: the twin of TidalShape.gdshaderinc, which
## draws it. Change a number on both sides together.

const HEAD_Z := 20.0
const SEA_Z := -150.0
const DIKE_TOP := 3.2
# Twin of TidalShape.gdshaderinc: the weir footing where the drawn ground is packed.
const WEIR_AT := Vector2(13.0, -10.0)
const WEIR_PACK_IN := 10.2
const WEIR_PACK_OUT := 12.0
## The narrow pad that carries spilled stones: their lowest vertices reach
## r=9.42 m from the site, so the pad is full to there and drops away in 1 cm;
## the natural creek bed and its waterline are untouched outside it.
const WEIR_SPILL_IN := 9.425
const WEIR_SPILL_OUT := 9.435
## Bake generators (runnels, rills, pools, flat normal) read the untouched bed.
static var _plain := false


static func weir_packed(x: float, z: float) -> float:
	return 1.0 - smoothstep(WEIR_PACK_IN, WEIR_PACK_OUT, (Vector2(x, z) - WEIR_AT).length())


## Packed mud footing under the weir: a broad, almost level plane fitting the
## flat round the stones (the shader's weir_bed).
## Packed footing on the land above the creek's bank; on the water side only
## the narrow spill pad is packed, so the natural bank and its swash stay.
static func weir_packing(x: float, z: float) -> float:
	var d := shore(x, z)
	if weir_packed(x, z) <= 0.0: return 0.0
	var fade := smoothstep(0.0, 0.28, d)
	var wob := (n(x * 0.7 + 3.0, z * 0.7 + 5.0) - 0.5) * 0.45 * fade * (1.0 - smoothstep(0.28, 0.40, d))
	var pad := 1.0 - smoothstep(WEIR_SPILL_IN, WEIR_SPILL_OUT, (Vector2(x, z) - WEIR_AT).length())
	return weir_packed(x, z) * maxf(smoothstep(0.0, 0.28, d + wob), pad)


static func weir_bed(x: float, z: float) -> float:
	return 0.1728 + 0.00606 * (x - WEIR_AT.x) - 0.0029 * (z - WEIR_AT.y)


## Broad mud lumps the close ground meshes carry (TidalMud.gdshader lumps).
static func lumps(x: float, z: float) -> float:
	return (n(x * .55 + 21.0, z * .55 + 3.0) - .5) * .032 + (n(x * 1.27 + 5.0, z * 1.27 + 62.0) - .5) * .024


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
static func _bed_raw(x: float, z: float) -> float:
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
	# The flat is almost level: low ground swells of two metres and more are
	# kept to a third of what they were, so six metres of mud rarely rise or
	# fall more than a hand's width between the channels.
	var rise := .16 * t * (2.0 - t)
	if s < 0.0: rise = -.09 * (1.0 - exp(s * .8))
	rise += (n(x * .31 + 12.0, z * .31 + 7.0) - .5) * .036 * smoothstep(.1, .8, d)
	if s < 0.0: rise += .012 * n(x * 1.7 + 3.0, z * 1.7 + 11.0) * smoothstep(0.0, .5, d)
	var y := -.012 + rise
	# The creek's bank is a sharp low step, its foot strewn with the clods of
	# mud that have given way below it. The line wanders in and out at arm's
	# length, never two paces the same way.
	var sw := lerpf(.86, 2.20, smoothstep(.18, .82, n(x * .19 + 47.0, z * .19 + 13.0) * .65 + n(x * .55 + 3.0, z * .55 + 71.0) * .35))
	var jag := (n(x * .61 + 13.0, z * .61 + 7.0) - .5) * .28 + (n(x * 1.45 + 3.0, z * 1.45 + 11.0) - .5) * .10
	var dj := d + jag
	var quiet := smoothstep(sw * .28, sw * 1.6, dj)
	y += ((n(x * .55 + 40.0, z * .55 + 40.0) - .5) * .026 + (n(x * 1.9 + 40.0, z * 1.9 + 40.0) - .5) * .018 * smoothstep(-1.0, 1.0, s) * (1.0 - smoothstep(6.0, 12.0, dj)) ) * quiet
	y += .035 * smoothstep(7.0, 45.0, d) + (n(x * .06, z * .06) - .5) * .034 * smoothstep(4.0, 12.0, d)
	# Roughness of 5 to 15 cm breaks the smooth surface; the rills themselves
	# are grown into the baked map on top of this.
	y += ((n(x * .58 + 17.0, z * .58 + 43.0) - .5) * .060 + (n(x * 1.21 + 71.0, z * 1.21 + 9.0) - .5) * .040 + (n(x * 2.35 + 3.0, z * 2.35 + 29.0) - .5) * .020) * smoothstep(.45, 1.5, dj)
	# A few slipped clods on the bank itself and heaped at the foot below it.
	var band := smoothstep(.03, .22, dj) * (1.0 - smoothstep(.35, 1.5, dj))
	y += (.032 + .055 * n(x * 3.7 + 9.0, z * 3.7 + 31.0)) * smoothstep(.48, .72, n(x * 1.7 + 13.0, z * 1.7 + 57.0) * .62 + n(x * 4.3 + 3.0, z * 4.3 + 4.0) * .38) * band
	y -= .030 * smoothstep(.52, .76, n(x * .71 + 57.0, z * .71 + 23.0) * .60 + n(x * 2.2 + 7.0, z * 2.2) * .40) * band
	# Slumped clods 5 to 25 cm across, in clusters on the bank above the tide's
	# lip, kept off the waterline so no shallow tongue breaks the edge.
	var shore_band := smoothstep(.14, .38, d) * (1.0 - smoothstep(.85, 1.75, d))
	var cluster := smoothstep(.38, .62, n(x * .47 + 31.0, z * .47 + 17.0) * .65 + n(x * 1.3 + 7.0, z * 1.3 + 11.0) * .35)
	var clod := smoothstep(.44, .68, n(x * 1.15 + 13.0, z * 1.15 + 7.0) * .55 + n(x * 3.6 + 5.0, z * 3.6 + 11.0) * .45)
	y += ((n(x * 2.8 + 17.0, z * 2.8 + 29.0) - .5) * .070 + (n(x * 6.4 + 11.0, z * 6.4 + 7.0) - .5) * .030) * clod * cluster * shore_band
	# Shallow pans that the ebb leaves full.
	y -= .016 * smoothstep(.66, .84, n(x * .15 + 110.0, z * .19 + 23.0) * .75 + n(x * .62 + 5.0, z * .62 + 90.0) * .25) * smoothstep(3.0, 6.0, d) * (1.0 - smoothstep(19.0, 21.0, z))
	var lift := lerpf(.045, .085, n(x * .17 + 5.0, z * .17 + 71.0))
	# Nothing outside a cut runnel lies below the tide: the flat's lowest mud
	# stays a hand above the water, so no chain of shallows beads along a contour.
	return lerpf(-.112, maxf(y + lift, .085), smoothstep(0.0, sw, dj))


static func bed(x: float, z: float) -> float:
	var y := _bed_raw(x, z)
	if _plain: return y
	return lerpf(y, weir_bed(x, z), weir_packing(x, z))


## Where the bank has torn and slid a little: two low ledges with sharp lips
## that wander across it.
static func scar(x: float, z: float, s: float) -> float:
	if s < .15 or s > 12.0: return 0.0
	var v := n(x * .42 + 71.0, z * .42 + 8.0) * .66 + n(x * 1.5 + 2.0, z * 1.5 + 47.0) * .25 + n(x * 5.5, z * 5.5 + 19.0) * .09
	return (.045 - .055 * smoothstep(.49, .52, v) - .050 * smoothstep(.60, .63, v)) * smoothstep(.15, 1.0, s) * (1.0 - smoothstep(7.0, 12.0, s))


static func height(x: float, z: float) -> float:
	var y := _bed_raw(x, z)
	if y > -.12:
		# Cut runnels on the flat stay just above the tide, so the open water plane
		# never shows through them as angular sheets; only their mouths by the
		# creek reach down to the water.
		var floor_y := lerpf(-.112, .092, smoothstep(.35, .9, shore(x, z)))
		# Soft floor: a deep runnel rounds into its bed instead of flattening onto
		# the tide floor and leaving a grey, walled ditch beside the creek.
		var rem := y - floor_y
		var c := cut(x, z) * (1.0 if _plain else (1.0 - weir_packing(x, z)))
		var y2 := y - c
		if rem > 1e-4 and c > rem:
			y2 = floor_y + rem * rem / c
		elif rem <= 1e-4:
			y2 = maxf(y2, floor_y)
		# The tide's edge: a low collapsed lip (1-2.2 cm, half the old height) with
		# rounded shoulders, so the shore is a soft mud bank and not a black cliff.
		var near0 := 1.0 - smoothstep(0.014, 0.105, absf(y2))
		var lip_s := 0.010 + 0.012 * n(x * 1.9 + 23.0, z * 1.9 + 11.0)
		y = y2 + (lip_s if y2 >= 0.0 else -lip_s) * near0
		if z > 22.0: y = maxf(y, smoothstep(22.0, 30.0, z) * DIKE_TOP - smoothstep(38.0, 44.0, z) * (DIKE_TOP - 1.0))
	if _plain: return y
	return lerpf(y, weir_bed(x, z), weir_packing(x, z))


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
	# Smooth bicubic B-spline read of the cut grid (same weights as the shader):
	# a bilinear (or single-tap) read leaves stair-step stitches along runnel lips.
	var bx := int(floorf(fx))
	var by := int(floorf(fz))
	var gx := fx - bx
	var gy := fz - by
	var w0 := (1.0 - gx) * (1.0 - gx) * (1.0 - gx) / 6.0
	var w1 := (3.0 * gx * gx * gx - 6.0 * gx * gx + 4.0) / 6.0
	var w2 := (-3.0 * gx * gx * gx + 3.0 * gx * gx + 3.0 * gx + 1.0) / 6.0
	var w3 := gx * gx * gx / 6.0
	var h0 := (1.0 - gy) * (1.0 - gy) * (1.0 - gy) / 6.0
	var h1 := (3.0 * gy * gy * gy - 6.0 * gy * gy + 4.0) / 6.0
	var h2 := (-3.0 * gy * gy * gy + 3.0 * gy * gy + 3.0 * gy + 1.0) / 6.0
	var h3 := gy * gy * gy / 6.0
	var ix0 := clampi(bx - 1, 0, RUNS_WIDE - 1)
	var ix1 := clampi(bx, 0, RUNS_WIDE - 1)
	var ix2 := clampi(bx + 1, 0, RUNS_WIDE - 1)
	var ix3 := clampi(bx + 2, 0, RUNS_WIDE - 1)
	var iy0 := clampi(by - 1, 0, RUNS_DOWN - 1) * RUNS_WIDE
	var iy1 := clampi(by, 0, RUNS_DOWN - 1) * RUNS_WIDE
	var iy2 := clampi(by + 1, 0, RUNS_DOWN - 1) * RUNS_WIDE
	var iy3 := clampi(by + 2, 0, RUNS_DOWN - 1) * RUNS_WIDE
	var r0 := w0 * _cut[iy0 + ix0] + w1 * _cut[iy0 + ix1] + w2 * _cut[iy0 + ix2] + w3 * _cut[iy0 + ix3]
	var r1 := w0 * _cut[iy1 + ix0] + w1 * _cut[iy1 + ix1] + w2 * _cut[iy1 + ix2] + w3 * _cut[iy1 + ix3]
	var r2 := w0 * _cut[iy2 + ix0] + w1 * _cut[iy2 + ix1] + w2 * _cut[iy2 + ix2] + w3 * _cut[iy2 + ix3]
	var r3 := w0 * _cut[iy3 + ix0] + w1 * _cut[iy3 + ix1] + w2 * _cut[iy3 + ix2] + w3 * _cut[iy3 + ix3]
	var c := h0 * r0 + h1 * r1 + h2 * r2 + h3 * r3
	# The lip breaks off sharp and ragged instead of rounding over, wandering
	# in and out a few centimetres so no channel edge runs smooth.
	var cut_out := c * smoothstep(.012, .160, c + (n(x * 1.3 + 4.0, z * 1.3 + 9.0) - .5) * .030 + (n(x * 3.1, z * 3.1 + 5.0) - .5) * .018) if c > 0.0 else c
	# Runnels shallow out as they meet the creek, so no low shard of mud is
	# left cut off between two mouths at the waterline.
	return cut_out * smoothstep(.25, 1.8, shore(x, z))


## Takes up what work_out() made.
static func lay(made: Array) -> void:
	_cut = made[0]
	if made.size() > 1: runs = Image.create_from_data(RUNS_WIDE, RUNS_DOWN, false, Image.FORMAT_RGH, made[1])


static var _made := []

static func work_out(pools: bool) -> Array:
	var was_plain := _plain
	_plain = true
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
		# The texture holds the same smoothed cut grid as _cut, so the shader's
		# bicubic read and cut() agree everywhere, narrow rills included.
		for i in raw.size():
			both[i * 2] = smooth[i]
			both[i * 2 + 1] = level[i]
		var image := Image.create_from_data(RUNS_WIDE, RUNS_DOWN, false, Image.FORMAT_RGF, both.to_byte_array())
		image.convert(Image.FORMAT_RGH)
		made.append(image.get_data())
	_made = made
	_plain = was_plain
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
		# No thin short runnels here: anything narrower than the mesh cannot
		# be carved into it without stitching the ground into dotted seams.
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
		var wide := maxf(c.half[k], c.half[e]) * 2.0 + .22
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
				# Gentle U: at least four 0.2 m cells across (>= 0.84 m) and a flat
				# shoulder that meets the flat with zero slope. Narrower rills are
				# never carved here; the shader draws them in colour and normal only.
				var spread := half * (1.18 + .40 * lean)
				if spread < .42: continue
				var ragged := 1.0 + .55 * (n(p.x * .8 + odd, p.y * .8) - .5) + .30 * (n(p.x * 2.6, p.y * 2.6 + odd) - .5)
				ragged = maxf(ragged, .42 / spread)
				var q := gap / (spread * ragged)
				var toe := lerpf(.30, .10, clampf(lean + .5, 0.0, 1.0))
				var full := pow(1.0 - clampf((q - toe) / (1.0 - toe), 0.0, 1.0), 1.20)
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


## Drawn rill hollow, metres 0..0.10, from the baked rills map, the twin of
## TidalMud.gdshader rill_at at its nearest level (the weir footing packs it flat).
const RILL_TEX := Vector2(2080.0, 1560.0)

static func _rills_px(col: float, row: float) -> float:
	if rills == null: return 0.0
	var w := rills.get_width(); var h := rills.get_height()
	var x := clampf(col, 0.0, float(w - 1)); var y := clampf(row, 0.0, float(h - 1))
	var x0 := int(floorf(x)); var y0 := int(floorf(y))
	var x1 := mini(x0 + 1, w - 1); var y1 := mini(y0 + 1, h - 1)
	var tx := x - float(x0); var ty := y - float(y0)
	var a := rills.get_pixel(x0, y0).r * (1.0 - tx) + rills.get_pixel(x1, y0).r * tx
	var b := rills.get_pixel(x0, y1).r * (1.0 - tx) + rills.get_pixel(x1, y1).r * tx
	return a * (1.0 - ty) + b * ty


static func rill_drawn(x: float, z: float) -> float:
	var uv := Vector2((x - RILL_AT.x) / RILL_SPAN.x, (z - RILL_AT.y) / RILL_SPAN.y)
	if uv.x <= 0.004 or uv.y <= 0.004 or uv.x >= 0.996 or uv.y >= 0.996: return 0.0
	var tc := uv * RILL_TEX - Vector2(0.5, 0.5)
	var b := tc.floor(); var f := tc - b
	var wx := Vector4(pow(1.0 - f.x, 3.0), 3.0 * f.x * f.x * f.x - 6.0 * f.x * f.x + 4.0, -3.0 * f.x * f.x * f.x + 3.0 * f.x * f.x + 3.0 * f.x + 1.0, f.x * f.x * f.x) / 6.0
	var wy := Vector4(pow(1.0 - f.y, 3.0), 3.0 * f.y * f.y * f.y - 6.0 * f.y * f.y + 4.0, -3.0 * f.y * f.y * f.y + 3.0 * f.y * f.y + 3.0 * f.y + 1.0, f.y * f.y * f.y) / 6.0
	var sx0 := wx.x + wx.y; var sx1 := wx.z + wx.w
	var sy0 := wy.x + wy.y; var sy1 := wy.z + wy.w
	var qx0 := b.x - 1.0 + wx.y / maxf(sx0, 1e-5); var qx1 := b.x + 1.0 + wx.w / maxf(sx1, 1e-5)
	var qy0 := b.y - 1.0 + wy.y / maxf(sy0, 1e-5); var qy1 := b.y + 1.0 + wy.w / maxf(sy1, 1e-5)
	var total := sx0 * sy0 * _rills_px(qx0, qy0) + sx0 * sy1 * _rills_px(qx0, qy1) + sx1 * sy0 * _rills_px(qx1, qy0) + sx1 * sy1 * _rills_px(qx1, qy1)
	var edge := smoothstep(0.0, 0.05, minf(minf(uv.x, uv.y), minf(1.0 - uv.x, 1.0 - uv.y)))
	return maxf(total, 0.0) * 0.20 * edge


# --- Rills and pools from the flat's own drainage -------------------------------------
# Each cell keeps a share of the rain: a priority flood fills every hollow and
# gives every cell a way down to the creek or the sea; drainage area gathered
# from high ground to low draws the gullies as one branching tree with no
# crossings. Painted once at bake time into rills: R depth / 0.20 m, G pool
# level ((m + 0.12) / 0.60), B pool mask.

const RILL_AT := Vector2(-52.0, -46.0)
const RILL_SPAN := Vector2(104.0, 78.0)
const RILL_CELL := .05
const FLOW_CELL := .25
static var flat_n: Image


static func lay_flat_n(made: Array) -> void:
	if made.size() < 3: return
	flat_n = Image.create_from_data(int(made[1]), int(made[2]), false, Image.FORMAT_RGB8, made[0])


## Low-frequency ground only (no roughness, clods or cuts), for smooth field clamping.
static func _soft_h(x: float, z: float) -> float:
	var d := shore(x, z)
	# The land formula continues flat under the water too, so the floor has no
	# steep seabed shelf to tear the field at the shore.
	var cove := maxf(0.0, 5.6 * n(x * .083 + 3.0, z * .083 + 9.0) + 2.0 * n(x * .27 + 51.0, z * .27) + .7 * n(x * .93, z * .93 + 27.0) - 2.7)
	var s := d - cove
	var t := clampf(s / lerpf(4.5, 11.0, n(x * .05 + 77.0, z * .05)), 0.0, 1.0)
	var rise := .16 * t * (2.0 - t)
	if s < 0.0: rise = -.09 * (1.0 - exp(s * .8))
	rise += (n(x * .31 + 12.0, z * .31 + 7.0) - .5) * .036 * smoothstep(.1, .8, d)
	if s < 0.0: rise += .012 * n(x * 1.7 + 3.0, z * 1.7 + 11.0) * smoothstep(0.0, .5, d)
	var y := -.012 + rise
	var sw := lerpf(.86, 2.20, smoothstep(.18, .82, n(x * .19 + 47.0, z * .19 + 13.0) * .65 + n(x * .55 + 3.0, z * .55 + 71.0) * .35))
	var jag := (n(x * .61 + 13.0, z * .61 + 7.0) - .5) * .28 + (n(x * 1.45 + 3.0, z * 1.45 + 11.0) - .5) * .10
	var dj := d + jag
	var quiet := smoothstep(sw * .28, sw * 1.6, dj)
	y += ((n(x * .55 + 40.0, z * .55 + 40.0) - .5) * .026 + (n(x * 1.9 + 40.0, z * 1.9 + 40.0) - .5) * .018 * smoothstep(-1.0, 1.0, s) * (1.0 - smoothstep(6.0, 12.0, dj)) ) * quiet
	y += .035 * smoothstep(7.0, 45.0, d) + (n(x * .06, z * .06) - .5) * .034 * smoothstep(4.0, 12.0, d)
	var lift := lerpf(.045, .085, n(x * .17 + 5.0, z * .17 + 71.0))
	return lerpf(-.112, maxf(y + lift, .085), smoothstep(0.0, sw, dj))


static func _base_h(x: float, z: float) -> float:
	var b := bed(x, z)
	var fl := lerpf(-.112, .092, smoothstep(.35, .9, shore(x, z)))
	return maxf(b, fl) if b - fl <= 1e-4 else b


## Smooth base-height gradient for the broad shading normal (no runnel cut):
## R x slope / 4 + .5, G z slope / 4 + .5. Baked once, read with one tap.
static func flat_n_made() -> Array:
	var was_plain := _plain
	_plain = true
	const FW := 416
	const FH := 312
	const CELL := .25
	var buf := PackedByteArray()
	buf.resize(FW * FH * 3)
	buf.fill(128)
	for j in FH:
		for i in FW:
			var idx := j * FW + i
			if i < 2 or j < 2 or i >= FW - 2 or j >= FH - 2:
				buf[idx * 3] = 128; buf[idx * 3 + 1] = 128; buf[idx * 3 + 2] = 255
				continue
			var x := RILL_AT.x + (i + .5) * CELL
			var z := RILL_AT.y + (j + .5) * CELL
			var gx := (_base_h(x + .25, z) - _base_h(x - .25, z)) / .5
			var gz := (_base_h(x, z + .25) - _base_h(x, z - .25)) / .5
			buf[idx * 3] = int(clampf(gx / 4.0 + .5, 0.0, 1.0) * 255.0)
			buf[idx * 3 + 1] = int(clampf(gz / 4.0 + .5, 0.0, 1.0) * 255.0)
			buf[idx * 3 + 2] = 255
	_plain = was_plain
	return [buf, FW, FH]


static var rills: Image
static var pools: Image
static var pool_field := PackedFloat32Array()
static var grounds: Image
static var ground_field := PackedFloat32Array()
static var rill_stats := {}
static var pool_levels := PackedFloat32Array()


static func lay_rills(made: Array) -> void:
	if made.size() < 3: return
	rills = Image.create_from_data(int(made[1]), int(made[2]), false, Image.FORMAT_RGB8, made[0])
	if made.size() >= 6:
		pool_field = (made[3] as PackedByteArray).to_float32_array()
		pools = Image.create_from_data(int(made[4]), int(made[5]), false, Image.FORMAT_RF, made[3])
		# Half float filters linearly on every GPU; 32-bit float does not.
		pools.convert(Image.FORMAT_RH)
	if made.size() >= 9:
		ground_field = (made[6] as PackedByteArray).to_float32_array()
		grounds = Image.create_from_data(int(made[7]), int(made[8]), false, Image.FORMAT_RF, made[6])
		grounds.convert(Image.FORMAT_RH)
	if made.size() >= 10:
		pool_levels = made[9]


static func _hpush(k: PackedFloat32Array, v: PackedInt32Array, n: int, key: float, val: int) -> int:
	k[n] = key
	v[n] = val
	var i := n
	while i > 0:
		var p := (i - 1) >> 1
		if k[p] <= k[i]: break
		var tk := k[p]; k[p] = k[i]; k[i] = tk
		var tv := v[p]; v[p] = v[i]; v[i] = tv
		i = p
	return n + 1


static func _hpop(k: PackedFloat32Array, v: PackedInt32Array, n: int) -> Array:
	n -= 1
	var rk := k[0]
	var rv := v[0]
	k[0] = k[n]
	v[0] = v[n]
	var i := 0
	while true:
		var l := i * 2 + 1
		var r := l + 1
		var sm := i
		if l < n and k[l] < k[sm]: sm = l
		if r < n and k[r] < k[sm]: sm = r
		if sm == i: break
		var tk := k[sm]; k[sm] = k[i]; k[i] = tk
		var tv := v[sm]; v[sm] = v[i]; v[i] = tv
		i = sm
	return [rk, rv, n]


static func _billow(x: float, z: float) -> float:
	return (n(x / 9.0 + 13.0, z / 9.0 + 7.0) - .5) * .040 + (n(x / 4.0 + 31.0, z / 4.0 + 5.0) - .5) * .026 + (n(x / 1.8 + 7.0, z / 1.8 + 19.0) - .5) * .014 + (n(x / .8 + 3.0, z / .8 + 29.0) - .5) * .006


static func _rill_thr(x: float, z: float) -> float:
	var d := shore(x, z)
	var t := lerpf(10.0, 22.0, smoothstep(20.0, 50.0, d))
	if marsh(x, z) > .3: t *= 1.5
	return t


static func _chaikin(pts: Array, vals: Array, times: int) -> Array:
	for it in times:
		var np := [pts[0]]
		var nv := [vals[0]]
		for i in pts.size() - 1:
			var p0: Vector2 = pts[i]
			var p1: Vector2 = pts[i + 1]
			np.append(p0.lerp(p1, .25))
			np.append(p0.lerp(p1, .75))
			nv.append(lerpf(vals[i], vals[i + 1], .25))
			nv.append(lerpf(vals[i], vals[i + 1], .75))
		np.append(pts[pts.size() - 1])
		nv.append(vals[vals.size() - 1])
		pts = np
		vals = nv
	return [pts, vals]


static func rills_made() -> Array:
	var was_plain := _plain
	_plain = true
	const FW := int(RILL_SPAN.x / FLOW_CELL)
	const FH := int(RILL_SPAN.y / FLOW_CELL)
	var N := FW * FH
	var zz := PackedFloat32Array(); zz.resize(N)
	var out := PackedByteArray(); out.resize(N)
	var xs := PackedFloat32Array(); xs.resize(N)
	var zs := PackedFloat32Array(); zs.resize(N)
	for j in FH:
		for i in FW:
			var idx := j * FW + i
			var x := RILL_AT.x + (i + .5) * FLOW_CELL
			var z := RILL_AT.y + (j + .5) * FLOW_CELL
			xs[idx] = x; zs[idx] = z
			var h := height(x, z)
			var sh := shore(x, z)
			zz[idx] = h + (_billow(x, z) if sh > 1.0 else 0.0)
			if sh < 1.2: out[idx] = 1
	# Priority flood: fill every hollow to its rim, tiny slope kept so all drain.
	var seen := PackedByteArray(); seen.resize(N)
	var fill := PackedFloat32Array(); fill.resize(N)
	var lev := PackedFloat32Array(); lev.resize(N)
	var par := PackedInt32Array(); par.resize(N); par.fill(-1)
	var hk := PackedFloat32Array(); hk.resize(N + 8)
	var hv := PackedInt32Array(); hv.resize(N + 8)
	var hn := 0
	for idx in N:
		if out[idx] == 1:
			seen[idx] = 1
			lev[idx] = zz[idx]
			hn = _hpush(hk, hv, hn, zz[idx], idx)
	var dxs := PackedInt32Array([1, -1, 0, 0, 1, 1, -1, -1])
	var dzs := PackedInt32Array([0, 0, 1, -1, 1, -1, 1, -1])
	var dis := PackedFloat32Array([1.0, 1.0, 1.0, 1.0, 1.4142, 1.4142, 1.4142, 1.4142])
	while hn > 0:
		var top := _hpop(hk, hv, hn)
		var ck: float = top[0]
		var ci: int = top[1]
		hn = top[2]
		var cx := ci % FW
		var cy := ci / FW
		for k in range(8):
			var nx: int = cx + dxs[k]
			var ny: int = cy + dzs[k]
			if nx < 0 or ny < 0 or nx >= FW or ny >= FH: continue
			var ni: int = ny * FW + nx
			if seen[ni] == 1: continue
			seen[ni] = 1
			var nk := maxf(zz[ni], ck + 1e-4)
			fill[ni] = nk - zz[ni]
			lev[ni] = nk
			par[ni] = ci
			hn = _hpush(hk, hv, hn, nk, ni)
	# Steepest descent receiver and drainage area, high to low. Every cell has
	# a way out through the flood parent, so no branch ever ends inland.
	var rout := PackedFloat32Array(); rout.resize(N)
	for idx in N:
		rout[idx] = lev[idx] + (n(xs[idx] * .43 + 11.0, zs[idx] * .43 + 5.0) - .5) * .0007
	var recv := PackedInt32Array(); recv.resize(N); recv.fill(-1)
	var ord := []
	ord.resize(N)
	for i in N: ord[i] = i
	ord.sort_custom(func(a, b): return rout[a] > rout[b])
	var acc := PackedFloat32Array(); acc.resize(N); acc.fill(FLOW_CELL * FLOW_CELL)
	for ii in N:
		var idx: int = ord[ii]
		if out[idx] == 1: continue
		var cx := idx % FW
		var cy := idx / FW
		var best := -1
		var bslope := 0.0
		for k in range(8):
			var nx: int = cx + dxs[k]
			var ny: int = cy + dzs[k]
			if nx < 0 or ny < 0 or nx >= FW or ny >= FH: continue
			var ni: int = ny * FW + nx
			var sl: float = (rout[idx] - rout[ni]) / dis[k]
			if sl > bslope:
				bslope = sl
				best = ni
		if best < 0: best = par[idx]
		recv[idx] = best
	for ii in N:
		var idx: int = ord[ii]
		var r := recv[idx]
		if r >= 0: acc[r] += acc[idx]
	# Keep only the biggest trunks that reach an outlet and carry at least two
	# tributaries; everything else is dropped.
	var rmask := PackedByteArray(); rmask.resize(N)
	var comp := PackedInt32Array(); comp.resize(N); comp.fill(-1)
	var chains := []
	var chosen: Array = []
	for sc: float in [1.0, .75, .58, .45, .34, 1.3]:
		rmask.fill(0)
		for idx in N:
			if shore(xs[idx], zs[idx]) > .25 and out[idx] == 0 and acc[idx] >= _rill_thr(xs[idx], zs[idx]) * sc:
				rmask[idx] = 1
		# Carry every rill downstream to the outlet, so rising thresholds never
		# cut a branch off inland as a broken stretch.
		for idx in N:
			if rmask[idx] == 0: continue
			var q: int = idx
			var guard := 0
			while q >= 0 and guard < 4000:
				guard += 1
				if rmask[q] == 1:
					var nxt := recv[q]
					if nxt < 0 or out[nxt] == 1: break
					q = nxt
					continue
				rmask[q] = 1
				var nx2 := recv[q]
				q = nx2
		comp.fill(-1)
		var comps := []
		var stack := PackedInt32Array(); stack.resize(N)
		for idx in N:
			if rmask[idx] == 0 or comp[idx] >= 0: continue
			var top := 0
			stack[top] = idx; top += 1
			comp[idx] = idx
			var cells := []
			var maxa := 0.0
			var maxc := idx
			while top > 0:
				top -= 1
				var c := stack[top]
				cells.append(c)
				if acc[c] > maxa:
					maxa = acc[c]; maxc = c
				var cx := c % FW
				var cy := c / FW
				for k in range(8):
					var nx: int = cx + dxs[k]
					var ny: int = cy + dzs[k]
					if nx < 0 or ny < 0 or nx >= FW or ny >= FH: continue
					var ni: int = ny * FW + nx
					if rmask[ni] == 0 or comp[ni] >= 0: continue
					comp[ni] = idx
					stack[top] = ni; top += 1
			# Follow the biggest cell down: it must reach an exit.
			var cur := maxc
			var hits := false
			var guard := 0
			while cur >= 0 and guard < N:
				guard += 1
				if out[cur] == 1:
					hits = true; break
				cur = recv[cur]
			if not hits: continue
			var inflow := {}
			for c in cells:
				var r := recv[c]
				if r >= 0 and rmask[r] == 1: inflow[r] = 1
			var sources := 0
			for c in cells:
				if not inflow.has(c):
					# A source whose walk down to the outlet is long enough.
					var q: int = int(c)
					var ln := 0
					while q >= 0 and ln < 4000:
						ln += 1
						if out[q] == 1: break
						q = recv[q]
					if ln >= 2: sources += 1
			if sources < 3: continue
			comps.append([maxa, idx, cells])
		comps.sort_custom(func(a, b): return a[0] > b[0])
		var keep_n := mini(comps.size(), 12)
		if keep_n >= 8:
			chosen = comps.slice(0, keep_n)
			break
	# Trace complete branches of the chosen trunks from source to outlet.
	var kept := {}
	for kc in chosen: kept[kc[1]] = true
	comp.fill(-1)
	var total_len := 0.0
	var rc := 0
	# Label the chosen cells for tracing.
	for kc in chosen:
		for c in kc[2]: comp[c] = kc[1]
	var inflow2 := PackedByteArray(); inflow2.resize(N)
	for idx in N:
		if comp[idx] < 0: continue
		var r := recv[idx]
		if r >= 0 and comp[r] >= 0: inflow2[r] = 1
	for idx in N:
		if comp[idx] < 0 or inflow2[idx] == 1: continue
		var pts := []
		var vals := []
		var cur := idx
		var guard := 0
		while cur >= 0 and guard < 4000:
			guard += 1
			pts.append(Vector2(xs[cur], zs[cur]))
			vals.append(acc[cur])
			if out[cur] == 1: break
			var r := recv[cur]
			if r < 0: break
			if comp[r] < 0:
				pts.append(Vector2(xs[r], zs[r]))
				vals.append(acc[r])
				break
			cur = r
		if pts.size() < 3: continue
		var ch := _chaikin(pts, vals, 3)
		chains.append(ch)
		for i in pts.size() - 1:
			total_len += (pts[i + 1] as Vector2).distance_to(pts[i])
	var ch_cells := 0
	for idx in N:
		if comp[idx] >= 0: ch_cells += 1
	# Paint the chains into the high-resolution map at RILL_CELL.
	var w := int(RILL_SPAN.x / RILL_CELL)
	var h := int(RILL_SPAN.y / RILL_CELL)
	var buf := PackedByteArray()
	buf.resize(w * h * 3)
	buf.fill(0)
	for ci in chains.size():
		var pts: Array = chains[ci][0]
		var vals: Array = chains[ci][1]
		var seed := float(ci) * 1.7 + 3.0
		var wp := PackedVector2Array()
		var ww := PackedFloat32Array()
		var wd := PackedFloat32Array()
		var wt := PackedFloat32Array()
		var s := 0.0
		for i in pts.size():
			var q: Vector2 = pts[i]
			var A: float = vals[i]
			var down := smoothstep(8.0, 140.0, A)
			var aw := clampf(lerpf(.20, 2.10, down), .20, 2.10)
			var ad := clampf(.06 + .085 * pow(down, .55), .055, .15)
			var t0 := _rill_thr(q.x, q.y)
			ad *= smoothstep(t0 * .7, t0 * 1.7, A)
			var along := s + float(i) * .01
			aw *= .86 + .28 * n(along * .7 + seed, 7.1)
			ad *= .84 + .32 * n(along * 1.1 + seed, 3.7)
			var turn := 0.0
			if i > 0 and i < pts.size() - 1:
				var d0: Vector2 = (pts[i] as Vector2) - (pts[i - 1] as Vector2)
				var d1: Vector2 = (pts[i + 1] as Vector2) - (pts[i] as Vector2)
				if d0.length() > 1e-4 and d1.length() > 1e-4:
					turn = clampf(d0.normalized().cross(d1.normalized()) * 2.4, -.45, .45)
			# Bend the centre line with a world fbm (3-8 m, 25-60 m wavelength).
			var amp := 3.0 + 5.0 * n(q.y * .021 + 7.0, q.x * .021 + 13.0)
			var wang := n(q.x * .035 + 11.0, q.y * .035 + 5.0) * TAU
			var wq := q + Vector2(cos(wang), sin(wang)) * amp
			wq.x = clampf(wq.x, RILL_AT.x + 2.0, RILL_AT.x + RILL_SPAN.x - 2.0)
			wq.y = clampf(wq.y, RILL_AT.y + 2.0, RILL_AT.y + RILL_SPAN.y - 2.0)
			wp.append(wq); ww.append(clampf(aw, .18, 2.7)); wd.append(maxf(ad, 0.0)); wt.append(turn)
		for i in pts.size() - 1:
			var a0: Vector2 = wp[i]
			var b0: Vector2 = wp[i + 1]
			if a0.distance_to(b0) < 1e-4: continue
			var w0 := ww[i]; var w1 := ww[i + 1]
			var d0v := wd[i]; var d1v := wd[i + 1]
			if maxf(d0v, d1v) < .0015: continue
			var ext := maxf(w0, w1) * .5 * 1.25 + .25
			var mn := Vector2(minf(a0.x, b0.x), minf(a0.y, b0.y)) - Vector2(ext, ext)
			var mx := Vector2(maxf(a0.x, b0.x), maxf(a0.y, b0.y)) + Vector2(ext, ext)
			var i0 := maxi(int((mn.x - RILL_AT.x) / RILL_CELL), 0)
			var i1 := mini(int((mx.x - RILL_AT.x) / RILL_CELL), w - 1)
			var j0 := maxi(int((mn.y - RILL_AT.y) / RILL_CELL), 0)
			var j1 := mini(int((mx.y - RILL_AT.y) / RILL_CELL), h - 1)
			var seg := b0 - a0
			var len2 := maxf(seg.length_squared(), 1e-9)
			var turn := (wt[i] + wt[i + 1]) * .5
			for j in range(j0, j1 + 1):
				var pz := RILL_AT.y + (j + .5) * RILL_CELL
				for ii in range(i0, i1 + 1):
					var px := RILL_AT.x + (ii + .5) * RILL_CELL
					var rel := Vector2(px, pz) - a0
					var tt := clampf(rel.dot(seg) / len2, 0.0, 1.0)
					var off := rel - seg * tt
					var dist := off.length()
					var half := lerpf(w0, w1, tt) * .5
					var side := signf(seg.cross(off))
					if side != 0.0: half *= 1.0 + turn * side
					if dist >= half: continue
					var prof := lerpf(d0v, d1v, tt) * (1.0 - dist / half)
					prof *= smoothstep(0.0, .10, 1.0 - dist / half)
					var val := int(clampf(prof * 255.0 / .20, 0.0, 255.0))
					var k := (j * w + ii) * 3
					if val > buf[k]: buf[k] = val
	# Candidate pools from the same fill: hollows of 7 mm or more, 0.30 to 8 m^2,
	# never over a rill bed 3 cm or deeper. Keep 60% of them, preferring deeper
	# hollows near rills and near other pools so they gather along low ground.
	var rblk := PackedByteArray(); rblk.resize(N); rblk.fill(0)
	for idx in N:
		var cx0: int = idx % FW
		var cy0: int = idx / FW
		var hx0 := RILL_AT.x + (cx0 + .5) * FLOW_CELL
		var hz0 := RILL_AT.y + (cy0 + .5) * FLOW_CELL
		var hi_i := int((hx0 - RILL_AT.x) / RILL_CELL)
		var hi_j := int((hz0 - RILL_AT.y) / RILL_CELL)
		var mx := 0
		for jj in range(maxi(hi_j - 1, 0), mini(hi_j + 2, h)):
			for ii2 in range(maxi(hi_i - 1, 0), mini(hi_i + 2, w)):
				mx = maxi(mx, buf[(jj * w + ii2) * 3])
		if mx >= 39: rblk[idx] = 1
	var pcomp := PackedInt32Array(); pcomp.resize(N); pcomp.fill(-1)
	var stack := PackedInt32Array(); stack.resize(N)
	var cands := []
	for idx in N:
		if pcomp[idx] >= 0 or fill[idx] < .007 or rblk[idx] == 1: continue
		var top := 0
		stack[top] = idx; top += 1
		pcomp[idx] = idx
		var cells := []
		while top > 0:
			top -= 1
			var c := stack[top]
			cells.append(c)
			var cx := c % FW
			var cy := c / FW
			for k in range(4):
				var nx: int = cx + (1 if k == 0 else (-1 if k == 1 else 0))
				var ny: int = cy + (1 if k == 2 else (-1 if k == 3 else 0))
				if nx < 0 or ny < 0 or nx >= FW or ny >= FH: continue
				var ni: int = ny * FW + nx
				if pcomp[ni] >= 0 or fill[ni] < .007 or rblk[ni] == 1: continue
				pcomp[ni] = idx
				stack[top] = ni; top += 1
		var area := cells.size() * FLOW_CELL * FLOW_CELL
		if area < .30 or area > 8.0: continue
		for c in cells: pcomp[c] = idx
		var hi := -999.0
		var lo := 999.0
		var cxsum := 0.0
		var czsum := 0.0
		for c in cells:
			var ccx: int = int(c) % FW
			var ccz: int = int(c) / FW
			var hx := RILL_AT.x + (ccx + .5) * FLOW_CELL
			var hz := RILL_AT.y + (ccz + .5) * FLOW_CELL
			var hh := height(hx, hz)
			hi = maxf(hi, hh); lo = minf(lo, hh)
			cxsum += hx; czsum += hz
		var ccx0 := cxsum / cells.size()
		var czz0 := czsum / cells.size()
		# A skin of water too thin to mirror anything only reads as a dark pit.
		if hi + .016 - lo < .030: continue
		cands.append([cells, hi + .016, hi, ccx0, czz0, hi - lo])
	var P := cands.size()
	var scores := PackedFloat32Array(); scores.resize(P)
	for i in P:
		var c: Array = cands[i]
		var cxx: float = c[3]
		var czz: float = c[4]
		var cl := 0
		for q in P:
			if q == i: continue
			var o: Array = cands[q]
			if Vector2(float(o[3]) - cxx, float(o[4]) - czz).length() < 4.0: cl += 1
		var icx := int((cxx - RILL_AT.x) / FLOW_CELL)
		var icz := int((czz - RILL_AT.y) / FLOW_CELL)
		var rl := 0
		for oy in range(-6, 7):
			for ox in range(-6, 7):
				var nx2 := icx + ox
				var ny2 := icz + oy
				if nx2 >= 0 and ny2 >= 0 and nx2 < FW and ny2 < FH and rblk[ny2 * FW + nx2] == 1:
					rl = 1
		scores[i] = float(c[5]) / .06 + 0.25 * minf(float(cl), 8.0) + float(rl)
	var order: Array = range(P)
	order.sort_custom(func(a,b): return scores[a] > scores[b])
	var keep_n := int(ceil(P * .60))
	var pkept := []
	var pool_area := 0.0
	var pool_n := pkept.size()
	pool_n = keep_n
	pool_levels = PackedFloat32Array()
	for k in keep_n:
		var d: Array = cands[order[k]]
		pkept.append(d)
		pool_area += (d[0] as Array).size() * FLOW_CELL * FLOW_CELL
		pool_levels.append_array([d[3], d[4], d[1], d[2]])
	# Continuous level field, 10 cm cells as an RF image. level(x) is the upper
	# envelope of cones falling 8 cm/m from each pool, clamped smoothly to the
	# ground less 6 cm, so there is no painted edge anywhere.
	const PC := .10
	var pw := int(round(RILL_SPAN.x / PC))
	var ph := int(round(RILL_SPAN.y / PC))
	# Smooth floor on a 0.25 m grid, bilinear to the 10 cm field.
	var sf := PackedFloat32Array(); sf.resize(FW * FH)
	for j in FH:
		for i in FW:
			sf[j * FW + i] = _soft_h(RILL_AT.x + (i + .5) * FLOW_CELL, RILL_AT.y + (j + .5) * FLOW_CELL) - .055
	# Widen the clamp floor so even the shore ramp stays under a 1.2 cm step.
	for sp in 8:
		var tmp := sf.duplicate()
		for j in FH:
			for i in FW:
				var sm := 0.0
				for oy in range(-2, 3):
					var by := clampi(j + oy, 0, FH - 1)
					for ox in range(-2, 3):
						sm += sf[by * FW + clampi(i + ox, 0, FW - 1)]
				tmp[j * FW + i] = sm / 25.0
		sf = tmp
	var field := PackedFloat32Array(); field.resize(pw * ph)
	for j in ph:
		var pz := RILL_AT.y + (j + .5) * PC
		var fz := (pz - RILL_AT.y) / FLOW_CELL - .5
		var jz := int(floorf(fz))
		var uz := clampf(fz - jz, 0.0, 1.0)
		for i in pw:
			var px := RILL_AT.x + (i + .5) * PC
			var fx := (px - RILL_AT.x) / FLOW_CELL - .5
			var ix := int(floorf(fx))
			var ux := clampf(fx - ix, 0.0, 1.0)
			var fl := 0.0
			for dzy in range(2):
				var by := clampi(jz + dzy, 0, FH - 1)
				var wy := (uz if dzy == 1 else 1.0 - uz)
				for dzx in range(2):
					var bx := clampi(ix + dzx, 0, FW - 1)
					fl += wy * (ux if dzx == 1 else 1.0 - ux) * sf[by * FW + bx]
			field[j * pw + i] = fl
	# Upper envelope of cones (8 cm/m fall beyond each pool's 0.15 m water
	# margin) by max-heap Dijkstra over the 10 cm grid; no cut-off anywhere.
	var phk := PackedFloat32Array(); phk.resize(pw * ph)
	var phv := PackedInt32Array(); phv.resize(pw * ph)
	var phn := 0
	for d in pkept:
		var cells: Array = d[0]
		var lv: float = d[1]
		for q in cells.size():
			var c: int = cells[q]
			var ccx: int = c % FW
			var ccz: int = c / FW
			var hx := RILL_AT.x + (ccx + .5) * FLOW_CELL
			var hz := RILL_AT.y + (ccz + .5) * FLOW_CELL
			var i0 := maxi(0, int(floorf((hx - .275 - RILL_AT.x) / PC)))
			var i1 := mini(pw - 1, int(ceilf((hx + .275 - RILL_AT.x) / PC)))
			var j0 := maxi(0, int(floorf((hz - .275 - RILL_AT.y) / PC)))
			var j1 := mini(ph - 1, int(ceilf((hz + .275 - RILL_AT.y) / PC)))
			for j in range(j0, j1 + 1):
				var pz := RILL_AT.y + (j + .5) * PC
				var dz := maxf(absf(pz - hz) - .125, 0.0)
				for ii in range(i0, i1 + 1):
					var px := RILL_AT.x + (ii + .5) * PC
					var dx := maxf(absf(px - hx) - .125, 0.0)
					if dx * dx + dz * dz > .0225: continue
					var kk := j * pw + ii
					if lv > field[kk]:
						field[kk] = lv
						phn = _hpush(phk, phv, phn, lv, kk)
	while phn > 0:
		var res: Array = _hpop(phk, phv, phn)
		phn = int(res[2])
		var val: float = res[0]
		var kk: int = res[1]
		if val < field[kk] - 1e-6: continue
		var jj := kk / pw
		var ii := kk - jj * pw
		var nv := val - .008
		if ii + 1 < pw:
			var nk := kk + 1
			if nv > field[nk] + 1e-7:
				field[nk] = nv
				phn = _hpush(phk, phv, phn, nv, nk)
		if ii > 0:
			var nk := kk - 1
			if nv > field[nk] + 1e-7:
				field[nk] = nv
				phn = _hpush(phk, phv, phn, nv, nk)
		if jj + 1 < ph:
			var nk := kk + pw
			if nv > field[nk] + 1e-7:
				field[nk] = nv
				phn = _hpush(phk, phv, phn, nv, nk)
		if jj > 0:
			var nk := kk - pw
			if nv > field[nk] + 1e-7:
				field[nk] = nv
				phn = _hpush(phk, phv, phn, nv, nk)
	# Ground as the shader sees it: drawn height on a 0.25 m grid, bilinear to
	# 10 cm, less the rill bed depth painted in R, so rills hold water by
	# depth = level - ground with no separate water mask.
	var bh := PackedFloat32Array(); bh.resize(FW * FH)
	for j in FH:
		for i in FW:
			bh[j * FW + i] = height(RILL_AT.x + (i + .5) * FLOW_CELL, RILL_AT.y + (j + .5) * FLOW_CELL)
	var gfield := PackedFloat32Array(); gfield.resize(pw * ph)
	for j in ph:
		var pz := RILL_AT.y + (j + .5) * PC
		var fz := (pz - RILL_AT.y) / FLOW_CELL - .5
		var jz := int(floorf(fz))
		var uz := clampf(fz - jz, 0.0, 1.0)
		var rz := (pz - RILL_AT.y) / RILL_CELL - .5
		var jr := int(floorf(rz))
		var ur := clampf(rz - jr, 0.0, 1.0)
		for i in pw:
			var px := RILL_AT.x + (i + .5) * PC
			var fx := (px - RILL_AT.x) / FLOW_CELL - .5
			var ix := int(floorf(fx))
			var ux := clampf(fx - ix, 0.0, 1.0)
			var base := 0.0
			for dzy in range(2):
				var by := clampi(jz + dzy, 0, FH - 1)
				var wy := (uz if dzy == 1 else 1.0 - uz)
				for dzx in range(2):
					var bx := clampi(ix + dzx, 0, FW - 1)
					base += wy * (ux if dzx == 1 else 1.0 - ux) * bh[by * FW + bx]
			var rx := (px - RILL_AT.x) / RILL_CELL - .5
			var ir := int(floorf(rx))
			var uxr := clampf(rx - ir, 0.0, 1.0)
			var rd := 0.0
			for dzy in range(2):
				var jy := clampi(jr + dzy, 0, h - 1)
				var wy := (ur if dzy == 1 else 1.0 - ur)
				for dzx in range(2):
					var ix2 := clampi(ir + dzx, 0, w - 1)
					rd += wy * (uxr if dzx == 1 else 1.0 - uxr) * float(buf[(jy * w + ix2) * 3])
			gfield[j * pw + i] = base - rd * (0.20 / 255.0)
	var ul := ch_cells * FLOW_CELL * 1.12
	rill_stats = {'chains': chains.size(), 'trunks': chosen.size(), 'length': total_len, 'uniq': ul, 'dens': ul / (RILL_SPAN.x * RILL_SPAN.y), 'pools': pool_n, 'pool_area': pool_area, 'cands': P}
	_plain = was_plain
	return [buf, w, h, field.to_byte_array(), pw, ph, gfield.to_byte_array(), pw, ph, pool_levels]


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
