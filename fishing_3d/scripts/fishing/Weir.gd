extends RefCounted
## The stone weir (돌살) of the tidal flat: rules and state only, no scene
## nodes, no saving and no engine random stream. docs/place-purpose/tidal_flat.md
## section 9 has the numbers and the reasons.
##
## The tidal flat's tide (Tides.gd) brings a new group of fish into the ring at
## the first minute of every flood; the group stays in the pool through the
## flood and high water, is trapped at the end of the ebb and low water, and is
## let go at the next flood. Each tide 0 to 3 stones of the wall roll off; every
## gap still open when the fish are trapped lets one fish escape. A tide whose
## wall ends whole adds one to streak, which raises the chance of a big mullet
## or sea bass in the next tide up to 1.5 times. Fish are drawn from the map's
## own species weights (MapCatalog.TIDAL) and sized by the existing SizeClass;
## no new species table is made.

const Tides := preload("res://scripts/fishing/Tides.gd")
const SizeClass := preload("res://scripts/data/SizeClass.gd")

const PLACE := "tidal_flat"
const CYCLE := Tides.CYCLE
## Low water at the creek (Tides.PLACES.tidal_flat) and the flood's first minute.
const LOW_AT := 290.0
const FLOOD_START := LOW_AT + 60.0

# --- The site, as the terrain rule picks it (site_rule below) --------------------
## Ring centre and pool centre, metres. The pool sits at the lowest inner spot.
const SITE := Vector2(13.0, -10.0)
const POOL := Vector2(9.25, -8.25)
const SPAWN := Vector2(0.0, 19.2)
## Inner and outer foot radius of the wall: 1.45 m wide at the foot, with the
## inner clear diameter 14.0 m. The wall narrows to about 0.66 m at the top.
const R_IN := 7.0
const R_OUT := 8.45
## Wall columns round the ring, two of them (0 and COLUMNS-1) left open at the
## entrance, which faces the spawn. Every other column is a collapse slot: 3-5
## upper stones fall out into a V-shaped notch and scatter on the outer foot.
const COLUMNS := 76
## Pool: a shallow, irregular bowl cut into the mud. The waterline is about
## 4 m across (3.5-5.0 m with the irregular rim); 0.29 m deep below y=0.
const POOL_IN := 0.95
const POOL_OUT := 2.85
const POOL_DEPTH := 0.29
## Crescent of water held along the seaward inner face of the wall: from the
## wall foot in to 1.2-2.2 m, 15-22 cm deep at the wall, joined to the pool.
## Seaward is west, toward the creek's channel.
const CRESCENT_ANGLE := PI
const CRESCENT_SPAN := 1.34 # radians either side of seaward
const CRESCENT_WIDTH_MIN := 1.2
const CRESCENT_WIDTH_MAX := 2.2
const CRESCENT_DEPTH_MIN := 0.15
const CRESCENT_DEPTH_MAX := 0.22
## Wall tall as built (metres above the local mud).
const WALL_MIN := 0.6
const WALL_MAX := 0.9

# --- Interaction and behaviour (game numbers) -------------------------------------
## How near a fallen stone, and how near the pool, the angler may press E.
const REPAIR_REACH := 2.4
const POOL_REACH := 3.6
## Scoop: eye to fish at most this far, inside this angle of the view centre.
const SCOOP_REACH := 4.6
const AIM_COS := 0.9871 # cos 9.2 degrees
## Fish dart when the angler comes this near the pool centre, for this long.
const FLEE_NEAR := 3.3
const FLEE_SPEED := 2.4
const FLEE_TIME := 0.45
const FLEE_COOLDOWN := 2.2
## Slow swimming round the pool, metres a second.
const SWIM_MIN := 0.12
const SWIM_MAX := 0.42
## Fish keep their centres inside this radius of the pool centre.
const SWIM_ROOM := 1.18

# --- Tide draw, gaps, streak (game numbers) ---------------------------------------
const COUNT_MIN := 3
const COUNT_MAX := 7
## A rare big mullet or sea bass: base chance per tide and how streak lifts it.
const BIG_BASE := 0.15
const BIG_STEP := 0.1
const BIG_CAP := 1.5
const STREAK_CAP := 5
const BIG_SPECIES := ["mid_latitude_bass", "sungeo"]
## Stones that may fall in one tide, evenly 0..3.
const GAPS_MIN := 0
const GAPS_MAX := 3
const SAVE_VERSION := 1


# --- The site rule (the numbers above are its answer) -----------------------------

## Picks the weir's ring centre and pool centre from the terrain alone:
## on foot within the upper creek's banks, wall's seaward edge 0.25-1.4 m off
## the creek's own edge, firm and nearly level footing all round, bare mud
## (little seepweed), clear of the spawn, the apron, the plank walk, the boats
## and the stake rows. Callbacks take floats and return floats (heights and
## distances) or Vector2/float for boats. Returns {} when nothing qualifies.
static func site_rule(height_at: Callable, shore_at: Callable, marsh_at: Callable, berth_at: Callable, berth_half: Callable) -> Dictionary:
	var best_score := INF
	var best_site := Vector2.ZERO
	var best_info := {}
	# 0.5 m grid, z first then x, so a tie always goes to the first in this order.
	for zi in range(-28, 29):
		for xi in range(-60, 61):
			var cx: float = xi * 0.5
			var cz: float = zi * 0.5
			# The east bank of the creek: the plank walk and the way down from
			# the apron are on this side, and the mud there is bare and firm.
			if cx < 0.0: continue
			if cz > 15.0 or cz - R_OUT <= -18.5: continue
			var d_c: float = float(shore_at.call(cx, cz))
			if d_c < R_OUT + 0.25 or d_c > R_OUT + 1.4: continue
			var plank: float = absf(cx - (24.0 + cz * 0.12)) / sqrt(1.0 + 0.12 * 0.12)
			if plank < R_OUT + 1.2: continue
			if Vector2(cx, cz).distance_to(SPAWN) < R_OUT + 4.0: continue
			var berth_ok := true
			for bi in 3:
				var at: Vector2 = berth_at.call(bi)
				if Vector2(cx, cz).distance_to(at) < R_OUT + float(berth_half.call(bi)) + 2.5:
					berth_ok = false
					break
			if not berth_ok: continue
			var hmin := 99.0
			var hmax := -99.0
			var smax := 0.0
			var wet := 0
			var bad := false
			for k in 72:
				var a: float = TAU * k / 72.0
				for rr: float in [R_IN, R_IN + 0.375, R_OUT]:
					var px: float = cx + cos(a) * rr
					var pz: float = cz + sin(a) * rr
					var h: float = float(height_at.call(px, pz))
					hmin = minf(hmin, h)
					hmax = maxf(hmax, h)
					if h < -0.02: wet += 1
					if float(shore_at.call(px, pz)) < -0.35: bad = true
					if rr == R_IN:
						var hx: float = float(height_at.call(px + 0.5, pz)) - float(height_at.call(px - 0.5, pz))
						var hz: float = float(height_at.call(px, pz + 0.5)) - float(height_at.call(px, pz - 0.5))
						smax = maxf(smax, Vector2(hx, hz).length())
			if bad or hmin < -0.12 or hmax > 0.32 or smax > 0.15 or wet > 15: continue
			var imin := 99.0
			var imax := -99.0
			for rr: float in [0.5, 1.5, 2.5, 3.5, 4.5, 5.5, 6.5]:
				for k in 16:
					var a2: float = TAU * k / 16.0
					var h2: float = float(height_at.call(cx + cos(a2) * rr, cz + sin(a2) * rr))
					imin = minf(imin, h2)
					imax = maxf(imax, h2)
			if imin < 0.045 or imax > 0.35: continue
			var msum := 0.0
			var mn := 0
			for r3: float in [1.0, 2.5, 4.0, 5.5, 7.0, 8.0]:
				for k in 16:
					var a3: float = TAU * k / 16.0
					msum += float(marsh_at.call(cx + cos(a3) * r3, cz + sin(a3) * r3))
					mn += 1
			var marsh: float = msum / mn
			if marsh > 0.06: continue
			var gap: float = d_c - R_OUT
			var score: float = absf(gap - 0.6) + smax * 2.5 + (imax - imin) * 2.0 + Vector2(cx, cz).distance_to(SPAWN) * 0.01 + marsh * 12.0
			if score < best_score - 1e-9:
				best_score = score
				best_site = Vector2(cx, cz)
				best_info = {"gap": gap, "marsh": marsh, "slope": smax, "plank": plank}
	if best_score == INF: return {}
	var pool := pool_for(best_site, height_at)
	return {"site": best_site, "pool": pool, "score": best_score, "info": best_info}


## The pool sits at the lowest mean ground within 4.15 m of the ring centre,
## on a 0.25 m grid, ties to the one nearest the centre.
static func pool_for(site: Vector2, height_at: Callable) -> Vector2:
	var best := [999.0, 0.0, 0.0]
	for pz_i in range(-16, 17):
		for px_i in range(-16, 17):
			var ox: float = px_i * 0.25
			var oz: float = pz_i * 0.25
			var d: float = Vector2(ox, oz).length()
			if d > 4.15: continue
			var sum := 0.0
			for k in 8:
				var a: float = TAU * k / 8.0
				sum += float(height_at.call(site.x + ox + cos(a) * 0.9, site.y + oz + sin(a) * 0.9))
			var mean: float = sum / 8.0
			if mean < float(best[0]) - 1e-5 or (absf(mean - float(best[0])) <= 1e-5 and d < Vector2(best[1], best[2]).length()):
				best = [mean, ox, oz]
	return site + Vector2(best[1], best[2])


## Irregular radius of the pool rim: the circle nudged by three slow lobes,
## so the rim reads as dug mud instead of a crisp disc. The same formula as
## weir_pool_q() in maps/photoreal/TidalShape.gdshaderinc.
static func pool_q(x: float, z: float) -> float:
	var dx: float = x - POOL.x
	var dz: float = z - POOL.y
	var a: float = atan2(dz, dx)
	return Vector2(dx, dz).length() + 0.20 * sin(3.0 * a + 0.7) + 0.11 * sin(5.0 * a + 2.1) + 0.06 * sin(8.0 * a + 0.3)


## x: angular/radial mask 0..1 of the crescent; y: profile height relative
## to the water plane (m) before it is mixed into the ground (negative in the
## basin, positive on its banks). The same formula as weir_crescent() in
## TidalShape.gdshaderinc.
const CRESCENT_SLOPE := 0.22
const CRESCENT_WALL_R := R_IN - 0.06
static func crescent(x: float, z: float) -> Vector2:
	var dx: float = x - SITE.x
	var dz: float = z - SITE.y
	var r: float = sqrt(dx * dx + dz * dz)
	var a: float = atan2(dz, dx)
	var off: float = abs(wrapf(a - CRESCENT_ANGLE, -PI, PI))
	if off >= CRESCENT_SPAN: return Vector2.ZERO
	var ang: float = 0.5 + 0.5 * cos(clampf(off / CRESCENT_SPAN, 0.0, 1.0) * PI)
	# Low-frequency wobble along the wall: wavelengths 1.05-2.4 m in arc
	# length, moving the waterline from the foot stones out to 40 cm.
	var s: float = a * 6.70
	var raw: float = 0.16 + 0.18 * sin(2.618 * s + 0.7) + 0.10 * sin(4.054 * s + 2.1) + 0.06 * sin(5.983 * s + 4.0)
	var gap: float = clampf(raw, 0.0, 0.40)
	var w: float = lerpf(1.38, 2.20, 0.5 + 0.5 * sin(a * 1.9 + 0.4))
	var d: float = lerpf(CRESCENT_DEPTH_MIN, CRESCENT_DEPTH_MAX, 0.5 + 0.5 * sin(a * 2.7 - 0.4))
	var ro: float = CRESCENT_WALL_R - gap
	var ri: float = ro - w
	var target := 9.0
	if r >= ri and r <= ro:
		target = -minf(d, CRESCENT_SLOPE * minf(r - ri, ro - r))
	elif r > ro and r <= CRESCENT_WALL_R:
		target = minf(0.12, CRESCENT_SLOPE * (r - ro))
	elif r < ri and r >= ri - 0.90:
		target = minf(0.17, CRESCENT_SLOPE * (ri - r))
	var radial: float = 1.0 if (r <= CRESCENT_WALL_R + 0.05 and r >= ri - 0.95) else 0.0
	if radial <= 0.0: return Vector2.ZERO
	return Vector2(ang, target)


## Ground height inside the ring: the pool bowl and the seaward crescent cut
## into the flat, gently and unevenly. The same formula as tidal_height_k() in
## TidalShape.gdshaderinc.
static func pool_ground(h: float, x: float, z: float) -> float:
	var k: float = 1.0 - smoothstep(POOL_IN, POOL_OUT, pool_q(x, z))
	var y: float = lerpf(h, minf(h, -POOL_DEPTH), k)
	var c: Vector2 = crescent(x, z)
	if c.x > 0.0001:
		y = lerpf(y, minf(y, c.y), c.x)
	return y

## True inside the pool's outer rim or the crescent plus margin (water at low).
static func in_pool(x: float, z: float, margin := 0.0) -> bool:
	if pool_q(x, z) < POOL_OUT + margin: return true
	return crescent(x, z).x > 0.05 if margin <= 0.0 else crescent(x, z).x > 0.05 and Vector2(x - SITE.x, z - SITE.y).length() < R_IN + margin


# --- Wall geometry (scene and tests share it) -------------------------------------

## Direction from the ring centre toward the spawn; the entrance faces it.
static func entrance_angle() -> float:
	return atan2(SPAWN.y - SITE.y, SPAWN.x - SITE.x)


static func column_angle(i: int) -> float:
	return entrance_angle() + (float(i) + 0.5) * TAU / float(COLUMNS)


## Columns 0 and COLUMNS-1 stand either side of the entrance and are left out.
static func column_at_entrance(i: int) -> bool:
	return i == 0 or i == COLUMNS - 1


static func column_center(i: int, radius: float) -> Vector2:
	var a: float = column_angle(i)
	return Vector2(SITE.x + cos(a) * radius, SITE.y + sin(a) * radius)


## Where the angler reaches to put column `i`'s fallen stones back: by the
## inner foot of the column, or closer to the wall where that would lie in the
## pool. Always on the dry mud inside the ring.
static func fallen_spot(i: int) -> Vector2:
	var a: float = column_angle(i)
	var inside := Vector2(SITE.x + cos(a) * (R_IN - 0.85), SITE.y + sin(a) * (R_IN - 0.85))
	if inside.distance_to(POOL) < POOL_OUT + 0.35 or crescent(inside.x, inside.y).x > 0.02:
		# Find the nearest dry mud inward of the pool and the crescent.
		for rr: float in [R_IN - 1.15, R_IN - 1.5, R_IN - 1.9, R_IN - 2.3, R_IN - 2.8]:
			var p := Vector2(SITE.x + cos(a) * rr, SITE.y + sin(a) * rr)
			if p.distance_to(POOL) >= POOL_OUT + 0.25 and crescent(p.x, p.y).x <= 0.02:
				return p
		return Vector2(SITE.x + cos(a) * 2.5, SITE.y + sin(a) * 2.5)
	return inside


## Where column `i`'s fallen stones scatter: on the outer foot of the wall.
static func fallen_outer(i: int) -> Vector2:
	var a: float = column_angle(i)
	return Vector2(SITE.x + cos(a) * (R_OUT + 0.55), SITE.y + sin(a) * (R_OUT + 0.55))


# --- Tide clock -------------------------------------------------------------------

## The tide group in the ring at this absolute game minute (minutes since
## 1970-01-01 of the game's own calendar): the group the flood brought.
static func tide_at(minute: float) -> int:
	if not is_finite(minute): return 0
	return floori((minute - FLOOD_START) / CYCLE)


static func stage_at(minute: float) -> String:
	return Tides.stage_at(PLACE, minute)


## True at the end of the ebb and through low water, when the group is trapped
## in the pool: the last 150 minutes of the ebb, and all of low water.
static func trapped_at(minute: float) -> bool:
	var stage := stage_at(minute)
	if stage == Tides.LOW: return true
	return stage == Tides.EBB and Tides.run_at(PLACE, minute) == "last_ebb"


# --- Deterministic dice ------------------------------------------------------------

## Own integer mixer, so the engine's random streams are never touched. Salt
## keeps each roll's dice apart.
static func seed_for(tag: int, tide: int) -> int:
	var x: int = (tide * 2654435761 + tag * 40503 + 1013904223) & 0x7fffffff
	x = (x ^ (x >> 15)) * 2246822519
	x = (x ^ (x >> 13)) * 3266489917
	x = x & 0x7fffffff
	return x if x != 0 else 1


static func big_mult(streak: int) -> float:
	return minf(BIG_CAP, 1.0 + BIG_STEP * float(clampi(streak, 0, STREAK_CAP)))


## The group of this tide, from the map's own weights and the existing size
## classes: [{row, species, cm, big, bonus, seed}]. The same tide, streak,
## weights and catalog always give the same list.
static func draw(tide: int, streak: int, weights: Array, catalog: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if catalog.is_empty() or weights.is_empty(): return out
	var total := 0.0
	var rows: Array[int] = []
	var tones: Array[float] = []
	for row in mini(weights.size(), catalog.size()):
		if not catalog[row] is Dictionary: continue
		var w: Variant = weights[row]
		if not (w is int or w is float) or float(w) <= 0.0: continue
		rows.append(row)
		tones.append(float(w))
		total += float(w)
	if rows.is_empty() or total <= 0.0: return out
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_for(1, tide)
	var count := rng.randi_range(COUNT_MIN, COUNT_MAX)
	for i in count:
		var row := _weighted(rng, rows, tones, total)
		var species := str(catalog[row].get("species_id", ""))
		var cm := SizeClass.length_for(row, rng.randf())
		var own_seed := 1 + rng.randi() % 2147483646
		out.append({"row": row, "species": species, "cm": cm, "big": SizeClass.of(row, cm) >= SizeClass.BIG, "bonus": false, "seed": own_seed})
	# Rare big mullet or sea bass, one at most: its kind by the same weights.
	if not out.is_empty() and rng.randf() < BIG_BASE * big_mult(streak):
		var big_rows: Array[int] = []
		var big_tones: Array[float] = []
		var big_total := 0.0
		for row in rows:
			if str(catalog[row].get("species_id", "")) in BIG_SPECIES:
				var w: float = float(weights[row])
				big_rows.append(row)
				big_tones.append(w)
				big_total += w
		if not big_rows.is_empty():
			var pick := rng.randi_range(0, out.size() - 1)
			var row2 := _weighted(rng, big_rows, big_tones, big_total)
			# The BIG and TROPHY part of the existing size classes (roll 0.76..0.999).
			var cm2 := SizeClass.length_for(row2, rng.randf_range(0.76, 0.999))
			out[pick] = {"row": row2, "species": str(catalog[row2].get("species_id", "")), "cm": cm2, "big": true, "bonus": true, "seed": 1 + rng.randi() % 2147483646}
	return out


static func _weighted(rng: RandomNumberGenerator, rows: Array[int], tones: Array[float], total: float) -> int:
	var roll := rng.randf() * total
	for i in rows.size():
		roll -= tones[i]
		if roll <= 0.0: return rows[i]
	return rows[rows.size() - 1]


## Wall columns whose stones fall as a tide starts: 0 to 3, evenly, distinct,
## from the columns that are not the entrance. Ascending by column.
static func falls(tide: int) -> Array[int]:
	var out: Array[int] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_for(2, tide)
	var count := rng.randi_range(GAPS_MIN, GAPS_MAX)
	var tries := 0
	while out.size() < count and tries < 80:
		tries += 1
		var slot := rng.randi_range(1, COLUMNS - 2)
		if slot in out: continue
		out.append(slot)
	out.sort()
	return out


# --- State ------------------------------------------------------------------------

## The tide group in the ring (the group's number).
var tide := 0
## Consecutive tides whose wall ended whole.
var streak := 0
## 1 where a column's top stone has rolled off, 0 standing.
var down := PackedByteArray()
## The tide's fish, drawn from tide and streak: row, species, cm, big, bonus,
## seed, caught, lost, and the swimming state (pos, ang, rad, dir, speed, hd,
## panic, fx, fz).
var fish: Array[Dictionary] = []
## True once the trapped moment has been worked out for this tide.
var trapped_done := false
## The largest fish scooped here: {"species": String, "cm": float} or {}.
var biggest := {}
## Events of the last tick (scene cues): enter, release, fall, escape.
var events: Array[Dictionary] = []
var _weights: Array = []
var _catalog: Array = []
var _ready := false
var _panic_cool := 0.0
var _swim_clock := 0.0
var _swim_rng := RandomNumberGenerator.new()


func _init() -> void:
	down.resize(COLUMNS)
	down.fill(0)


## First run at `minute`: wall standing, streak 0, this tide's group and falls.
func setup(weights: Array, catalog: Array, minute: float) -> void:
	_weights = weights
	_catalog = catalog
	streak = 0
	tide = tide_at(minute)
	biggest = {}
	events.clear()
	_begin_tide()
	_ready = true
	_swim_clock = 0.0
	_panic_cool = 0.0


## Picks up from a saved state (see to_state) and brings it to `minute`:
## closes the tides that passed unseen and starts the one now under way.
func restore(data: Dictionary, weights: Array, catalog: Array, minute: float) -> void:
	_weights = weights
	_catalog = catalog
	events.clear()
	streak = maxi(0, int(data.get("streak", 0)))
	var b: Variant = data.get("biggest", {})
	if b is Dictionary and b.has("species") and b.has("cm"):
		biggest = {"species": str(b.species), "cm": float(b.cm)}
	else:
		biggest = {}
	var saved_stones: Variant = data.get("stones", [])
	down.fill(0)
	if saved_stones is Array:
		for i in mini(COLUMNS, (saved_stones as Array).size()):
			if int(saved_stones[i]) != 0: down[i] = 1
	var saved_tide := int(data.get("tide", tide_at(minute)))
	var saved_pool: Dictionary = data.get("pool", {}) if data.get("pool") is Dictionary else {}
	var cur := tide_at(minute)
	tide = saved_tide
	if cur >= saved_tide:
		if cur == saved_tide:
			# The saved wall is the wall: its repaired gaps must not fall again.
			_begin_tide(false)
			if int(saved_pool.get("tide", cur)) == cur:
				var caught: Variant = saved_pool.get("caught", [])
				var lost: Variant = saved_pool.get("lost", [])
				if caught is Array:
					for k: Variant in caught:
						var idx := int(k)
						if idx >= 0 and idx < fish.size(): fish[idx].caught = true
				if lost is Array:
					for k: Variant in lost:
						var idx := int(k)
						if idx >= 0 and idx < fish.size(): fish[idx].lost = true
				trapped_done = bool(saved_pool.get("trapped", false))
		else:
			for n in range(saved_tide + 1, cur + 1):
				_close_tide()
				tide = n
				_begin_tide()
		events.clear()
		if trapped_at(minute) and not trapped_done:
			_trap()
	else:
		# The clock stands earlier than the save: keep the saved wall, streak
		# and record, start the tide under way afresh without dropping stones.
		tide = cur
		_begin_tide(false)
		events.clear()
		if trapped_at(minute) and not trapped_done: _trap()
	events.clear()
	_ready = true
	_swim_clock = 0.0
	_panic_cool = 0.0


func to_state() -> Dictionary:
	var stones: Array = []
	for i in COLUMNS: stones.append(int(down[i]))
	var caught: Array = []
	var lost: Array = []
	for i in fish.size():
		if bool(fish[i].caught): caught.append(i)
		elif bool(fish[i].lost): lost.append(i)
	var big: Dictionary = {}
	if not biggest.is_empty(): big = {"species": str(biggest.species), "cm": snappedf(float(biggest.cm), 0.1)}
	return {
		"version": SAVE_VERSION,
		"tide": tide,
		"streak": streak,
		"stones": stones,
		"biggest": big,
		"pool": {"tide": tide, "caught": caught, "lost": lost, "trapped": trapped_done},
	}


func ready() -> bool:
	return _ready


## Runs the tide to `minute`. Call with the weights and catalog the first time.
## Returns the events raised since the last call (also kept in `events`).
func tick(minute: float, weights: Array = [], catalog: Array = []) -> Array[Dictionary]:
	events.clear()
	if not weights.is_empty(): _weights = weights
	if not catalog.is_empty(): _catalog = catalog
	if not _ready or not is_finite(minute) or _weights.is_empty() or _catalog.is_empty():
		return events
	var t := tide_at(minute)
	if t > tide:
		events.append({"kind": "release", "tide": tide})
		for n in range(tide + 1, t + 1):
			_close_tide()
			tide = n
			_begin_tide()
	elif t < tide:
		tide = t
		_begin_tide(false)
	if trapped_at(minute) and not trapped_done:
		_trap()
	return events


func _close_tide() -> void:
	if gap_count() == 0: streak += 1
	else: streak = 0


func _begin_tide(with_falls: bool = true) -> void:
	trapped_done = false
	var drawn := draw(tide, streak, _weights, _catalog)
	fish = []
	var r := RandomNumberGenerator.new()
	r.seed = seed_for(3, tide)
	for i in drawn.size():
		var one: Dictionary = drawn[i].duplicate()
		one["caught"] = false
		one["lost"] = false
		var ang := r.randf() * TAU
		var rad := r.randf_range(0.42, 1.05)
		var dir := -1.0 if r.randf() < 0.5 else 1.0
		var speed := r.randf_range(SWIM_MIN, SWIM_MAX) * (0.7 if float(one.cm) >= 35.0 else 1.0)
		one["ang"] = ang
		one["rad"] = rad
		one["dir"] = dir
		one["speed"] = speed
		one["hd"] = Vector2(-sin(ang), cos(ang)) * dir
		one["pos"] = POOL + Vector2(cos(ang), sin(ang)) * rad
		one["panic"] = 0.0
		one["fx"] = POOL.x + cos(ang) * rad
		one["fz"] = POOL.y + sin(ang) * rad
		fish.append(one)
	events.append({"kind": "enter", "tide": tide})
	if with_falls:
		for slot: int in falls(tide):
			if down[slot] == 0:
				down[slot] = 1
				events.append({"kind": "fall", "slot": slot})


## The end of the ebb: every gap still open takes one fish, in the tide's own
## order of loss. A fish already scooped is no longer there to lose.
func _trap() -> void:
	trapped_done = true
	var gaps := gap_count()
	if gaps <= 0:
		events.append({"kind": "escape", "indices": [], "gaps": 0})
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_for(4, tide)
	var order: Array[int] = []
	for i in fish.size(): order.append(i)
	for i in range(order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := order[i]
		order[i] = order[j]
		order[j] = tmp
	var lost: Array[int] = []
	for idx in order:
		if lost.size() >= gaps: break
		if bool(fish[idx].caught) or bool(fish[idx].lost): continue
		fish[idx].lost = true
		lost.append(idx)
	events.append({"kind": "escape", "indices": lost, "gaps": gaps})


func gap_count() -> int:
	var n := 0
	for v in down:
		if v != 0: n += 1
	return n


func gaps_list() -> Array[int]:
	var out: Array[int] = []
	for i in COLUMNS:
		if down[i] != 0: out.append(i)
	return out


func present_count() -> int:
	var n := 0
	for one in fish:
		if not bool(one.caught) and not bool(one.lost): n += 1
	return n


func present_indices() -> Array[int]:
	var out: Array[int] = []
	for i in fish.size():
		if not bool(fish[i].caught) and not bool(fish[i].lost): out.append(i)
	return out


func fish_at(i: int) -> Dictionary:
	return fish[i] if i >= 0 and i < fish.size() else {}


## Puts a fallen stone back. True when that column was down.
func repair(slot: int) -> bool:
	if slot < 0 or slot >= COLUMNS or down[slot] == 0: return false
	down[slot] = 0
	return true


## Takes one present fish out of the pool: {} when it is not there.
func scoop(index: int) -> Dictionary:
	if index < 0 or index >= fish.size(): return {}
	var one: Dictionary = fish[index]
	if bool(one.caught) or bool(one.lost): return {}
	one.caught = true
	if biggest.is_empty() or float(one.cm) > float(biggest.cm):
		biggest = {"species": str(one.species), "cm": float(one.cm)}
	return one


## Nearest fallen stone within repair reach of `player`, or -1.
func nearest_fallen(player: Vector3) -> int:
	var best := -1
	var near := REPAIR_REACH
	for i in COLUMNS:
		if down[i] == 0: continue
		var at := Vector2(player.x, player.z)
		var d := minf(at.distance_to(fallen_spot(i)), at.distance_to(fallen_outer(i)))
		if d <= near:
			near = d
			best = i
	return best


## True when the angler stands close enough to the pool to scoop.
func near_pool(player: Vector3) -> bool:
	return Vector2(player.x, player.z).distance_to(POOL) <= POOL_REACH


## The present fish nearest the view centre inside the scoop's reach and angle,
## or -1. Fish are taken at the water surface (y about 0).
func aimed(eye: Vector3, forward: Vector3) -> int:
	if forward.length_squared() < 1e-9: return -1
	var fwd := forward.normalized()
	var best := -1
	var best_dot := AIM_COS
	for i in fish.size():
		if bool(fish[i].caught) or bool(fish[i].lost): continue
		var p: Vector2 = fish[i].pos
		var v := Vector3(p.x, 0.02, p.y) - eye
		var d := v.length()
		if d <= 0.001 or d > SCOOP_REACH: continue
		var dot := v.normalized().dot(fwd)
		if dot >= best_dot:
			best_dot = dot
			best = i
	return best


## Moves the fish in the pool: slow circles, or a dart away when the angler
## comes near. Returns {"darted": bool, "splashes": [Vector2...]} for the cues.
func swim(dt: float, angler: Vector3 = Vector3.INF, has_angler: bool = false) -> Dictionary:
	var out := {"darted": false, "splashes": []}
	if not is_finite(dt) or dt <= 0.0: return out
	dt = minf(dt, 0.1)
	_swim_clock += dt
	_panic_cool = maxf(0.0, _panic_cool - dt)
	if has_angler and _panic_cool <= 0.0 and present_count() > 0:
		var away := Vector2(angler.x, angler.z)
		if away.distance_to(POOL) < FLEE_NEAR:
			var away_dir := (POOL - away)
			if away_dir.length_squared() < 1e-6: away_dir = Vector2(1, 0)
			away_dir = away_dir.normalized()
			var side := Vector2(-away_dir.y, away_dir.x)
			out.darted = true
			var splashes: Array[Vector2] = []
			for i in fish.size():
				var one: Dictionary = fish[i]
				if bool(one.caught) or bool(one.lost): continue
				var sway := side * (0.38 * (float(i) - float(fish.size() - 1) * 0.5) / maxf(1.0, float(fish.size() - 1) * 0.5))
				var target := POOL + away_dir * 1.12 + sway
				var off := target - POOL
				if off.length() > SWIM_ROOM: target = POOL + off.normalized() * SWIM_ROOM
				one["fx"] = target.x
				one["fz"] = target.y
				one["panic"] = FLEE_TIME
				if splashes.size() < 3: splashes.append(one.pos)
			out.splashes = splashes
			_panic_cool = FLEE_COOLDOWN
	for i in fish.size():
		var one: Dictionary = fish[i]
		if bool(one.caught) or bool(one.lost): continue
		var pos: Vector2 = one.pos
		if float(one.panic) > 0.0:
			one.panic = maxf(0.0, float(one.panic) - dt)
			var target2 := Vector2(float(one.fx), float(one.fz))
			var to := target2 - pos
			var d := to.length()
			if d > 0.0001:
				var step := minf(d, FLEE_SPEED * dt)
				pos += to / d * step
				one.hd = to / d
			if float(one.panic) <= 0.0:
				var off2 := pos - POOL
				one.ang = atan2(off2.y, off2.x)
				one.rad = clampf(off2.length(), 0.35, SWIM_ROOM)
		else:
			var ang: float = float(one.ang) + float(one.dir) * float(one.speed) / maxf(float(one.rad), 0.2) * dt
			one.ang = fposmod(ang, TAU)
			var rad: float = float(one.rad) + 0.10 * sin(_swim_clock * 0.9 + float(i) * 1.7) * dt
			one.rad = clampf(rad, 0.38, SWIM_ROOM)
			pos = POOL + Vector2(cos(float(one.ang)) * float(one.rad), sin(float(one.ang)) * float(one.rad))
			one.hd = Vector2(-sin(float(one.ang)), cos(float(one.ang))) * float(one.dir)
		# Never leave the pool's circle, even mid-dart.
		var off3 := pos - POOL
		if off3.length() > SWIM_ROOM + 0.14:
			pos = POOL + off3.normalized() * (SWIM_ROOM + 0.14)
		one.pos = pos
	return out


## How a present fish is heading (unit, xz).
static func heading_of(one: Dictionary) -> Vector2:
	var h: Vector2 = one.get("hd", Vector2.RIGHT)
	return h.normalized() if h.length_squared() > 1e-9 else Vector2.RIGHT
