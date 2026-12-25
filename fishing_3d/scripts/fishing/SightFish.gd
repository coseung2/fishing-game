extends RefCounted
## The visible fish of the clearwater riffle and what a cast, a footstep or
## the angler's shadow does to them (docs/place-purpose/casimbu_riffle.md,
## rules 2, 3, 4 and 7). State only: no scene nodes, no saving, and neither
## the clock nor any random number is read from the engine. The caller passes
## dt to tick() and, when it wants staggered starting places, a seeded RNG to
## setup().
##
## Each fish is either CALM (on its route, eligible ahead), ALARM (out of
## sight for its recovery time and deaf to further alarms) or RETURN (coming
## back from deeper water to its route). The shoal of red piranha is one
## entity whose position is its centre. Invisible payara rises are kept apart
## so they never count as visible fish.

enum { CALM, ALARM, RETURN }

## Per species: count, speed (m/s), alarm radius (m), recovery (s), forward
## window (m, both ends included), sideways reach (m), and the distances at
## which walking (3.1 m/s), running (5.8 m/s) and low walking (C) put the fish
## up (m). The shoal is one centre; its visual members are drawn elsewhere.
const SPECIES := {
	"red_piranha": {"count": 1, "shoal": true, "speed": .6, "alarm": 1.0, "recover": 10.0, "ahead": [1.0, 3.5], "tread": [3.0, 6.0, 1.5]},
	"peacock_bass": {"count": 2, "speed": .5, "alarm": 1.2, "recover": 20.0, "ahead": [1.2, 4.0], "tread": [4.0, 10.0, 2.0]},
	"tambaqui": {"count": 3, "speed": .3, "alarm": 1.8, "recover": 25.0, "ahead": [1.8, 4.5], "tread": [5.0, 10.0, 2.5]},
	"aimara": {"count": 1, "speed": 0.0, "alarm": .5, "recover": 8.0, "ahead": [.5, 2.5], "tread": [2.0, 4.0, 1.0]},
}
## The invisible fish at a rise: only its place on the water matters.
const PAYARA := {"alarm": 1.0, "recover": 10.0, "ahead": [1.0, 4.0], "lateral": 1.5}
## A rise stays a reference for as long as the map keeps one (8 s).
const RISE_LIFE := 8.0

## A frightened fish darts toward deeper water at three times its pace; the
## aimara, which otherwise holds still, still darts at this floor speed.
const RUN_SCALE := 3.0
const RUN_MIN := .9
## "Ahead" lasts as long as a rise is remembered, and reaches this far aside.
const AHEAD_S := 8.0
const AHEAD_LATERAL := 1.5
## A cast that startles a fish slows the bite in this radius round that place.
const BITE_ALARM_M := 4.5
## Shadow of the standing angler (1.8 m) and crouched one (1.3 m), and how
## near a visible fish's centre the segment has to pass.
const SHADOW_LONG := 1.8
const SHADOW_LOW := 1.3
const SHADOW_HALF := .5
## Speeds at which a footstep is heard, from Walker (m/s).
const STAND_SPEED := .5
const RUN_SPEED := 3.6
## Inclusive edges survive float rounding in Vector3 arithmetic.
const EDGE := .0001

## Visible fish, each a Dictionary: species, uid, index, state (CALM, ALARM
## or RETURN), pos, heading, timer, alarm_at, cause, plus its route data.
var fish: Array[Dictionary] = []
## Recent invisible payara rises, each with uid, pos, state, timer, age.
var rises: Array[Dictionary] = []
## Unit horizontal direction from the angler's feet away from the sun.
var shadow_dir := Vector3.ZERO

var _next_uid := 1


## Build the fish from track definitions. A track is {species_id?, path: [Vector3],
## count?, phase?, deep?, closed?} or {species_id?, center: Vector3, radius:
## Vector2, count?, deep?}. Count, speed, alarm and recovery come from SPECIES
## unless the track overrides count. A seeded rng, when given, staggers the
## starting places; without it the phases are the track's own (plus even
## spacing for several fish on one track).
func setup(tracks: Array, rng: RandomNumberGenerator = null, sun_shadow_dir: Vector3 = Vector3.ZERO) -> void:
	fish.clear()
	rises.clear()
	_next_uid = 1
	shadow_dir = Vector3(sun_shadow_dir.x, 0.0, sun_shadow_dir.z)
	if shadow_dir.length_squared() > 0.0:
		shadow_dir = shadow_dir.normalized()
	for raw: Variant in tracks:
		if not raw is Dictionary:
			continue
		var track: Dictionary = raw
		var species := str(track.get("species_id", ""))
		if not SPECIES.has(species):
			continue
		var spec: Dictionary = SPECIES[species]
		var route := _route_of(track)
		if route.is_empty():
			continue
		var closed := bool(track.get("closed", route.size() > 2))
		var pts := route.duplicate()
		if closed:
			pts.append(pts[0])
		var cum := PackedFloat32Array([0.0])
		var total := 0.0
		for i in range(pts.size() - 1):
			total += _flat(pts[i + 1] - pts[i]).length()
			cum.append(total)
		var center := _centroid(route)
		var deep: Vector3 = track.get("deep", center)
		var count := maxi(1, int(track.get("count", spec.count)))
		var speed := float(track.get("speed", spec.speed))
		var heading0 := Vector3.RIGHT
		if route.size() > 1:
			var first := _flat(route[1] - route[0])
			if first.length_squared() > 0.0:
				heading0 = first.normalized()
		if track.has("heading"):
			var asked := _flat(track.heading)
			if asked.length_squared() > 0.0:
				heading0 = asked.normalized()
		for k in count:
			var phase := float(track.get("phase", 0.0))
			if count > 1:
				phase += float(k) / float(count)
			if rng != null:
				phase += rng.randf()
			var entry := {
				"species": species, "uid": _next_uid, "index": k, "count": count,
				"shoal": bool(spec.get("shoal", false)),
				"state": CALM, "pos": route[0], "heading": heading0,
				"alarm": float(spec.alarm), "recover": float(spec.recover),
				"ahead_lo": float(spec.ahead[0]), "ahead_hi": float(spec.ahead[1]),
				"tread": spec.tread, "speed": speed, "total": total,
				"s": fposmod(phase, 1.0) * total if closed else 0.0,
				"pts": pts, "cum": cum, "closed": closed,
				"deep": deep, "timer": 0.0, "return_total": 0.0,
				"alarm_at": Vector3.ZERO, "cause": "",
			}
			_next_uid += 1
			var at := _sample(entry, float(entry.s))
			entry.pos = at[0]
			entry.heading = at[1]
			fish.append(entry)


func _route_of(track: Dictionary) -> PackedVector3Array:
	if track.has("path"):
		var given: Variant = track.path
		if given is PackedVector3Array:
			return given
		var out := PackedVector3Array()
		for p: Variant in given:
			if p is Vector3:
				out.append(p)
		return out
	if track.has("center"):
		var center: Vector3 = track.center
		var radius: Vector2 = track.get("radius", Vector2(1, 1))
		var n := maxi(3, int(track.get("points", 40)))
		var out := PackedVector3Array()
		for i in n:
			var a := TAU * float(i) / float(n)
			out.append(center + Vector3(cos(a) * radius.x, 0.0, sin(a) * radius.y))
		return out
	if track.has("pos"):
		var p: Vector3 = track.pos
		var h := _flat(track.get("heading", Vector3.RIGHT))
		if h.length_squared() <= 0.0:
			h = Vector3.RIGHT
		return PackedVector3Array([p, p + h.normalized() * .2])
	return PackedVector3Array()


## The fish entry of a species and index ({} when absent), for tests and views.
func of(species_id: String, index: int = 0) -> Dictionary:
	var seen := 0
	for f in fish:
		if str(f.species) != species_id:
			continue
		if seen == index:
			return f
		seen += 1
	return {}


func _find(uid: int) -> Dictionary:
	for f in fish:
		if int(f.uid) == uid:
			return f
	for r in rises:
		if int(r.uid) == uid:
			return r
	return {}


## Time passes for every fish and every recent rise. dt is the caller's own
## step; no engine clock is read.
func tick(dt: float) -> void:
	if not is_finite(dt) or dt <= 0.0:
		return
	for f in fish:
		_advance(f, dt)
	for i in range(rises.size() - 1, -1, -1):
		var r: Dictionary = rises[i]
		r.age = float(r.age) + dt
		if int(r.state) == ALARM:
			r.timer = maxf(0.0, float(r.timer) - dt)
			if float(r.timer) <= 0.0:
				rises.remove_at(i)
		elif float(r.age) > RISE_LIFE:
			rises.remove_at(i)


func _advance(f: Dictionary, dt: float) -> void:
	match int(f.state):
		CALM:
			if float(f.total) > 0.0 and float(f.speed) > 0.0:
				f.s = fposmod(float(f.s) + float(f.speed) * dt, float(f.total))
				var at := _sample(f, float(f.s))
				f.pos = at[0]
				f.heading = at[1]
		ALARM:
			f.timer = maxf(0.0, float(f.timer) - dt)
			_dart(f, dt)
			if float(f.timer) <= 0.0:
				f.state = RETURN
				var home: Vector3 = _sample(f, float(f.s))[0]
				var back := _flat(home - (f.pos as Vector3)).length()
				f.return_total = back / maxf(_run_speed(f), .01)
				f.timer = float(f.return_total)
		RETURN:
			var home: Vector3 = _sample(f, float(f.s))[0]
			var step := _run_speed(f) * dt
			var gap := (home - (f.pos as Vector3))
			var dist := gap.length()
			if dist <= step or dist <= .001:
				f.pos = home
				f.heading = _sample(f, float(f.s))[1]
				f.timer = 0.0
				f.state = CALM
			else:
				f.pos += gap / dist * step
				var flat := _flat(gap)
				if flat.length_squared() > 0.0:
					f.heading = flat.normalized()
				f.timer = maxf(0.0, float(f.timer) - dt)


func _dart(f: Dictionary, dt: float) -> void:
	var goal: Vector3 = f.flee_to if f.has("flee_to") else f.deep
	var gap := goal - (f.pos as Vector3)
	var dist := gap.length()
	if dist <= 0.001:
		return
	var step := _run_speed(f) * dt
	f.pos += gap / dist * minf(dist, step)
	var flat := _flat(gap)
	if flat.length_squared() > 0.0:
		f.heading = flat.normalized()


func _run_speed(f: Dictionary) -> float:
	return maxf(float(f.speed) * RUN_SCALE, RUN_MIN)


func _sample(f: Dictionary, s: float) -> Array:
	var pts: PackedVector3Array = f.pts
	var cum: PackedFloat32Array = f.cum
	var segments := pts.size() - 1
	if segments <= 0:
		return [pts[0] if pts.size() > 0 else Vector3.ZERO, f.heading]
	var at := fposmod(s, float(f.total)) if bool(f.closed) and float(f.total) > 0.0 else clampf(s, 0.0, float(f.total))
	for i in segments:
		if at <= cum[i + 1] or i == segments - 1:
			var span := float(cum[i + 1]) - float(cum[i])
			var t := clampf((at - float(cum[i])) / maxf(span, .000001), 0.0, 1.0)
			var p: Vector3 = (pts[i] as Vector3).lerp(pts[i + 1], t)
			var h := _flat(pts[i + 1] - pts[i])
			if h.length_squared() > 0.0:
				h = h.normalized()
			else:
				h = f.heading
			return [p, h]
	return [pts[segments], f.heading]


## The rig came down at `at`: alarm every calm fish within its alarm radius
## (inclusive), ignoring fish already alarmed, and find the nearest calm fish
## the cast landed ahead of. Returns {alarmed: [{species, at, recover}],
## ahead: species id or "", ahead_uid: uid or -1}.
func landing(at: Vector3) -> Dictionary:
	var result := {"alarmed": [], "ahead": "", "ahead_uid": -1}
	var nearest := INF
	for f in fish:
		if int(f.state) == ALARM:
			continue
		var dist := _horiz(f.pos - at)
		if dist <= float(f.alarm) + EDGE:
			if _startle(f, "cast"):
				result.alarmed.append({"species": f.species, "at": f.alarm_at, "recover": f.recover})
			continue
		if int(f.state) == CALM:
			var forward := _flat(at - (f.pos as Vector3))
			var ahead := forward.dot(f.heading)
			var side := absf(forward.cross(f.heading).y)
			if ahead >= float(f.ahead_lo) - EDGE and ahead <= float(f.ahead_hi) + EDGE and side <= AHEAD_LATERAL + EDGE and dist < nearest:
				nearest = dist
				result.ahead = str(f.species)
				result.ahead_uid = int(f.uid)
	for r in rises:
		if int(r.state) == ALARM:
			continue
		var dist := _horiz(r.pos - at)
		if dist <= float(PAYARA.alarm) + EDGE:
			if _startle_rise(r, "cast"):
				result.alarmed.append({"species": "payara", "at": r.alarm_at, "recover": PAYARA.recover})
			continue
		if int(r.state) == CALM:
			# Water runs downstream toward larger z, so another fish's rise is
			# ahead when the cast lands on its upstream (smaller z) side.
			var forward_z := float(r.pos.z) - at.z
			var side := absf(float(r.pos.x) - at.x)
			if forward_z >= float(PAYARA.ahead[0]) - EDGE and forward_z <= float(PAYARA.ahead[1]) + EDGE and side <= float(PAYARA.lateral) + EDGE and dist < nearest:
				nearest = dist
				result.ahead = "payara"
				result.ahead_uid = int(r.uid)
	return result


## Feet on the bank: a step in range puts visible fish up; the shadow of the
## angler does too, even while standing still. Invisible rises are not put up
## by feet. A fish already alarmed ignores both.
func tread(at: Vector3, speed: float, _dt: float, low: bool = false, line_out: bool = false) -> void:
	if speed > STAND_SPEED:
		var which := 0
		if speed > RUN_SPEED:
			which = 1
		elif low or line_out:
			which = 2
		for f in fish:
			if int(f.state) == ALARM:
				continue
			if _horiz(f.pos - at) <= float(f.tread[which]) + EDGE:
				_startle(f, "tread")
	if shadow_dir.length_squared() <= 0.0:
		return
	var length := SHADOW_LOW if low else SHADOW_LONG
	var a := Vector2(at.x, at.z)
	var b := a + Vector2(shadow_dir.x, shadow_dir.z) * length
	for f in fish:
		if int(f.state) == ALARM:
			continue
		if _segment_gap(Vector2(f.pos.x, f.pos.z), a, b) <= SHADOW_HALF + EDGE:
			_startle(f, "shadow")


## A landed fish: a single fish (not the piranha shoal) leaves for its
## recovery time and then comes back; the shoal is left as it was.
func took(species_id: String, at: Vector3 = Vector3.ZERO) -> bool:
	if not SPECIES.has(species_id) or bool(SPECIES[species_id].get("shoal", false)):
		return false
	var best := {}
	var nearest := INF
	for f in fish:
		if str(f.species) != species_id or int(f.state) == ALARM:
			continue
		var d := _horiz(f.pos - at) if at != Vector3.ZERO else float(f.index)
		if d < nearest:
			nearest = d
			best = f
	return not best.is_empty() and _startle(best, "caught")


## One more invisible payara rise on the water. Non-payara rises need no
## fish state: the spot bonus reads the map's own rise list.
func note_rise(at: Vector3, payara: bool = true) -> void:
	if not payara:
		return
	rises.append({"uid": _next_uid, "species": "payara", "pos": Vector3(at.x, 0.0, at.z),
		"state": CALM, "timer": 0.0, "age": 0.0, "alarm_at": Vector3.ZERO, "cause": ""})
	_next_uid += 1


## ×0.3 on a bite whose rig is within 4.5 m of a cast-alarmed fish's place
## while that fish is still recovering; 1.0 otherwise.
func cast_penalty(at: Vector3) -> float:
	for f in fish:
		if int(f.state) == ALARM and str(f.cause) == "cast" and _horiz(f.alarm_at - at) <= BITE_ALARM_M:
			return .3
	for r in rises:
		if int(r.state) == ALARM and str(r.cause) == "cast" and _horiz(r.alarm_at - at) <= BITE_ALARM_M:
			return .3
	return 1.0


## Whether the fish judged ahead is still calm and on the water.
func ahead_alive(uid: int) -> bool:
	var e := _find(uid)
	return not e.is_empty() and int(e.state) == CALM and (not e.has("age") or float(e.age) <= RISE_LIFE)


## Whether the ahead fish is still calm and its centre is within `distance`
## of `at` (the lure bonus and the forced taker).
func ahead_within(uid: int, at: Vector3, distance: float) -> bool:
	if not ahead_alive(uid):
		return false
	return _horiz(_find(uid).pos - at) <= distance + EDGE


## Centre and heading of the piranha shoal (the rule 4 tie to _swim).
func shoal_center() -> Vector3:
	var f := of("red_piranha")
	return f.pos if not f.is_empty() else Vector3.ZERO


func shoal_heading() -> Vector3:
	var f := of("red_piranha")
	return f.heading if not f.is_empty() else Vector3.ZERO


func _startle(f: Dictionary, cause: String) -> bool:
	if int(f.state) == ALARM:
		return false
	f.state = ALARM
	f.timer = float(f.recover)
	f.cause = cause
	f.alarm_at = f.pos
	f.return_total = 0.0
	var away := _flat((f.deep as Vector3) - (f.pos as Vector3))
	if away.length_squared() < .0025:
		away = -(f.heading as Vector3)
		if away.length_squared() < .0025:
			away = Vector3.FORWARD
		f.flee_to = (f.pos as Vector3) + away.normalized() * 1.5
	else:
		f.flee_to = f.deep
	return true


func _startle_rise(r: Dictionary, cause: String) -> bool:
	if int(r.state) == ALARM:
		return false
	r.state = ALARM
	r.timer = float(PAYARA.recover)
	r.alarm_at = r.pos
	r.cause = cause
	return true


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _horiz(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()


func _centroid(route: PackedVector3Array) -> Vector3:
	if route.is_empty():
		return Vector3.ZERO
	var sum := Vector3.ZERO
	for p in route:
		sum += p
	return sum / float(route.size())


func _segment_gap(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var length2 := ab.length_squared()
	var t := 0.0 if length2 <= 0.0 else clampf((p - a).dot(ab) / length2, 0.0, 1.0)
	return p.distance_to(a + ab * t)
