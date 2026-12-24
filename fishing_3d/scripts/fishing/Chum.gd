extends RefCounted
## Chum thrown with the float where the tide runs (docs/place-purpose/
## jeju_rocks.md, R1-R9). Each cast with krill and chum on lays a band where the
## float came down; the band drifts down the tide as it sinks, and it is only at
## the fish's depth for a while. The next float has to be let down where the
## band has gone by then, not where the last one fell. Kept up so, the opaleye
## come up to it, layer by layer. A short throw at the feet stays in the
## backwash and holds the small fry there, off the band. At slack water a band
## stays where it fell.
##
## The still water of the reservoir gathers fish its own way (Groundbait).
## Nothing here reads the system time or writes on the screen: what the water
## shows of it is ChumDrift's.

const Tides := preload("res://scripts/fishing/Tides.gd")

## Where chum runs with the tide, and which way the flood takes it (x, z).
const FLOWING := {"jeju_rocks": Vector2(-1, 0)}
## Five metres in thirty seconds, and half as fast again in the middle two
## hours of the flood and of the ebb.
const DRIFT := .17
const STRONG := 1.5
const STRONG_HOURS := [[150.0, 270.0], [510.0, 630.0]]
## A band is among the fish from the one age to the other (s); past LAST
## nothing is left of it.
const SYNC := Vector2(15.0, 60.0)
const LAST := 75.0
## Strength of one cast's two or three ladles. A float let down in the band
## feeds it on: what the band held is carried into the new one.
const FEED_ADD := .22
const HALF_LIFE := 300.0
const FLOOR := .05
## A cast this close to a band still near the surface goes into the same one,
## and the third that does is too much: the fish go down to the bed for it.
const NEAR_M := 3.5
const SHIFT := .3
const TOO_MANY := 3
## In step with a band: wholly within the one, not at all from the other (m).
const IN_M := 2.0
const OUT_M := 4.0
## Chum put in no farther than this from the angler stays at the feet (m), and
## holds the small fry off bands no farther than the other. Seven and a half
## metres leaves a charge of about a third of a second to reach the shore.
const FEET_M := 7.5
## The backwash sets chum at the feet off the rocks, this fast (m/s), as far as
## water this deep (m), and there it stays.
const WASH := .35
const WASH_DEEP := 3.4
const HOLDS_M := 32.0
## The wait's cut in step with a band, from the first one to a full one.
const SOONER := Vector2(.35, .60)
## How strong a band is when the opaleye begin to come up, and when they are up.
const RISE := Vector2(.4, .6)
## Strength at which the big ones feed on top as well.
const FULL := .9
const FRY := ["jaridom", "nollaegi", "yongchinollaegi"]
const OPALEYE := "bengedom"
const BREAM := "gamseongdom"
## A bait picked clean by the fry under a full band with nothing at the feet.
const ROBBED := .28
const LAND_ADD := .1

## Bands and patches at the feet: {at: Vector2, strength, age (s), feet: bool,
## adds: casts put in after the first}.
var bands: Array[Dictionary] = []
## Where chum has gone in since they were last asked for (ChumDrift).
var thrown: Array[Dictionary] = []
## Casts whose float came down in step with a band, for ChumDrift's wordless reply.
var synced: Array[Vector3] = []


## Metres a second the tide runs there at a game minute, along x and z.
static func flow(place: String, minute: float) -> Vector2:
	if not FLOWING.has(place): return Vector2.ZERO
	var stage := Tides.stage_at(place, minute)
	if stage not in [Tides.FLOOD, Tides.EBB]: return Vector2.ZERO
	var since := fposmod(minute - float(Tides.PLACES[place]), Tides.CYCLE)
	var strong := STRONG_HOURS.any(func(hours: Array) -> bool: return since >= hours[0] and since < hours[1])
	return (FLOWING[place] as Vector2) * DRIFT * (STRONG if strong else 1.0) * (1.0 if stage == Tides.FLOOD else -1.0)


## Time passes: bands run with the tide, sink and thin out. One that comes on
## the rocks stays there.
func tick(dt: float, run := Vector2.ZERO, world: Object = null) -> void:
	var fade := pow(.5, dt / HALF_LIFE)
	for band in bands:
		band.age += dt
		band.strength *= fade
		if band.feet and world != null: band.at += _off_the_rocks(world, band.at) * WASH * dt
		if band.feet or run == Vector2.ZERO: continue
		var to: Vector2 = band.at + run * dt
		if world == null or float(world.call("height", to.x, to.y)) < -.5: band.at = to
	bands = bands.filter(func(band: Dictionary) -> bool: return band.strength >= FLOOR and (band.feet or band.age < LAST))


## Down the slope of the bed, or nowhere once the water is deep enough.
static func _off_the_rocks(world: Object, at: Vector2) -> Vector2:
	var bed := func(x: float, z: float) -> float: return float(world.call("height", x, z))
	if bed.call(at.x, at.y) <= -WASH_DEEP: return Vector2.ZERO
	return -Vector2(bed.call(at.x + 1.0, at.y) - bed.call(at.x - 1.0, at.y), bed.call(at.x, at.y + 1.0) - bed.call(at.x, at.y - 1.0)).normalized()


## Whether chum let down at `at` stays at the feet: a short throw. One meant to
## be short is carried to the first open water (Angling), which is the same
## backwash.
static func at_feet(at: Vector3, from: Vector3, meant_m := INF) -> bool:
	return minf(Vector2(at.x - from.x, at.z - from.z).length(), meant_m) <= FEET_M


## Chum goes in at `at`. held: what the float read there just before (read()).
func feed(at: Vector3, feet := false, held := {}) -> void:
	var p := Vector2(at.x, at.z)
	thrown.append({"at": p, "feet": feet})
	for band in bands:
		if band.feet != feet or (not feet and band.age >= SYNC.x) or band.at.distance_to(p) > NEAR_M: continue
		band.at = band.at.lerp(p, SHIFT)
		band.adds += 1
		if feet or band.adds < TOO_MANY: band.strength = minf(1.0, band.strength + FEED_ADD)
		return
	var carried: float = float(held.strength) * float(held.near) if held.get("kind", "") == "band" else 0.0
	bands.append({"at": p, "strength": minf(1.0, FEED_ADD + carried), "age": 0.0, "feet": feet, "adds": 0})


static func too_much(band: Dictionary) -> bool:
	return not band.feet and band.adds >= TOO_MANY


static func in_layer(band: Dictionary) -> bool:
	return not band.feet and band.age >= SYNC.x and band.age <= SYNC.y


## What a float let down at `at` meets: {} for nothing, else kind ("band" or
## "feet"), near (0 to 1, how well it is in it), strength, over (too much was
## put in) and held (how well the fry are kept at the feet).
func read(at: Vector3) -> Dictionary:
	var p := Vector2(at.x, at.z)
	var best := {}
	for band in bands:
		if not band.feet and not in_layer(band): continue
		var near := 1.0 - smoothstep(IN_M, OUT_M, band.at.distance_to(p))
		if near <= 0.0: continue
		var strength: float = band.strength * (.5 if too_much(band) else 1.0)
		if not best.is_empty() and near * strength <= best.near * best.strength: continue
		best = {"kind": "feet" if band.feet else "band", "near": near, "strength": strength, "over": too_much(band), "held": feet_held(at)}
	return best


static func gathered(seen: Dictionary) -> float:
	return 0.0 if seen.is_empty() else float(seen.near) * float(seen.strength)


## How well a patch at the feet keeps the fry from chum at `at`, 0 to 1.
func feet_held(at: Vector3) -> float:
	var held := 0.0
	for band in bands:
		if band.feet and band.at.distance_to(Vector2(at.x, at.z)) <= HOLDS_M: held = maxf(held, minf(1.0, band.strength / FEED_ADD))
	return held


## A fish landed at `at`: what is there holds a little more.
func landed(at: Vector3) -> void:
	for band in bands:
		if too_much(band) or band.at.distance_to(Vector2(at.x, at.z)) > NEAR_M: continue
		band.strength = minf(1.0, band.strength + LAND_ADD)
		return


func clear() -> void:
	bands.clear()
	thrown.clear()
	synced.clear()


# --- What it does to the bites -----------------------------------------------------

## The wait's share that is left when the float is in step with a band.
static func wait_share(seen: Dictionary) -> float:
	if seen.get("kind", "") != "band": return 1.0
	return 1.0 - float(seen.near) * lerpf(SOONER.x, SOONER.y, float(seen.strength)) * (.5 if seen.over else 1.0)


## How far up the opaleye have come: 0 in midwater, 1 under the surface.
static func risen(seen: Dictionary) -> float:
	if seen.get("kind", "") != "band" or seen.over: return 0.0
	return smoothstep(RISE.x, RISE.y, float(seen.strength))


## species_id -> how much more readily it bites there, for a rig at `column`
## ("" for the plain float) in this kind of water (Spots).
static func factors(seen: Dictionary, column: String, spot: String) -> Dictionary:
	if seen.is_empty(): return {}
	var out := {}
	var strength := float(seen.strength)
	if seen.kind == "feet":
		for id: String in FRY: out[id] = 4.0
		out[OPALEYE] = .5
	else:
		for id: String in FRY: out[id] = lerpf(1.0 + 1.5 * strength, .4, float(seen.held))
		var up := risen(seen)
		# Midwater against the surface: a rig at their own depth and the place's
		# way (Styles) already count nearly three times there.
		match column:
			"mid": out[OPALEYE] = lerpf(2.6, 1.7, up)
			"surface": out[OPALEYE] = lerpf(1.4, 12.0, up)
			"bottom":
				out[OPALEYE] = lerpf(1.0, .6, up)
				if spot == "dropoff": out[BREAM] = lerpf(1.8, 2.6, strength)
			_: out[OPALEYE] = lerpf(1.8, 3.4, up)
	for id: String in out: out[id] = lerpf(1.0, out[id], float(seen.near))
	return out


## The odds of a cast (one weight per catalogue row) with the chum in it.
static func weigh(odds: Array, catalog: Array, seen: Dictionary, conditions: Dictionary) -> Array:
	var more := factors(seen, str(conditions.get("column", "")), str(conditions.get("spot", "")))
	if more.is_empty(): return odds
	for i in odds.size():
		if float(odds[i]) > 0.0: odds[i] = float(odds[i]) * float(more.get(str(catalog[i].get("species_id", "")), 1.0))
	return odds


## How likely the fry are to pick this cast's hook clean, whatever else is about.
static func robbing(seen: Dictionary) -> float:
	if seen.get("kind", "") != "band": return 0.0
	return ROBBED * gathered(seen) * (1.0 - float(seen.held))


## Whether a fish of this kind is drawn for size twice: opaleye and black bream
## in step with a band at slack water, and opaleye taken on top of a full one.
static func big(seen: Dictionary, stage: String, species_id: String, column: String) -> bool:
	if seen.get("kind", "") != "band" or float(seen.near) < 1.0: return false
	if stage in [Tides.HIGH, Tides.LOW] and species_id in [OPALEYE, BREAM]: return true
	return species_id == OPALEYE and column == "surface" and not seen.over and float(seen.strength) >= FULL
