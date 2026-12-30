extends RefCounted
## What a float does from the first touch at the bait to the fish leaving with
## it. The fish tries the bait before it takes it: how often, how long and in
## what way is its own, so no count of knocks tells when to strike. Only the
## take itself does, and it always looks like one:
## - lift: carp and crucians tip up to feed; the float rises slowly and lies over.
## - drag: catfish, eels and bottom fish go off with it; it sinks and slides away.
## - snatch: bass, trout and other hunters; it is simply gone.
## - peck: minnows and small fry; it chatters and is held just under.
## A knock never pulls the float right under: that is kept for the take.
##
## Time is Angling's clock: below zero before the take, above it after. All of
## it is settled when the cast lands, from the cast itself, so it draws no dice
## from the game's own stream and reads the same however it is stepped.

const Feeding := preload("res://scripts/fishing/Feeding.gd")
const RigShape := preload("res://scripts/fishing/RigShape.gd")

const LIFT := &"lift"
const DRAG := &"drag"
const SNATCH := &"snatch"
const PECK := &"peck"
## Legacy size rule (cm); shaped-place species overrides are explicit.
const SMALL_CM := 16.0
## By style: how many knocks, how long each lasts and the pause after it (s),
## how far one moves the float (m), and how likely the fish turns away once
## and comes back.
const MANNERS := {
	LIFT: {"knocks": [1, 4], "long": [.35, .8], "pause": [.35, 1.7], "far": [.04, .075], "leaves": .35},
	DRAG: {"knocks": [0, 3], "long": [.6, 1.2], "pause": [.5, 2.2], "far": [.05, .09], "leaves": .25},
	SNATCH: {"knocks": [0, 1], "long": [.14, .24], "pause": [.25, 1.1], "far": [.05, .09], "leaves": .12},
	PECK: {"knocks": [3, 8], "long": [.10, .22], "pause": [.06, .6], "far": [.03, .06], "leaves": .45},
}
## Real-sized Sanbit float excursions, metres. Timing and ending tables stay.
const SHAPED_KNOCKS := {LIFT: [.01, .02], PECK: [.005, .015], DRAG: [.015, .03], SNATCH: [.015, .03]}
## Drop-back chance among eligible non-peck takes. Estimates, not catch odds.
const BOTTOM_DROP_CHANCES := {
	"crucian_carp": .25, "nuchi": .15, "pseudogobio_esocinus": .15,
	"hemibarbus_longirostris": .15, "dongjagae": .12,
	"misgurnus_anguillicaudatus": .12, "misgurnus_mizolepis": .12,
	"mid_latitude_carp": .07, "mid_latitude_catfish": .05,
}
## How a visit ends. Not every fish that tries the bait takes it: some pick it
## off the hook, some lose interest. Neither shows more than the knocks did.
const TAKE := &"take"
const STRIP := &"strip"
const LEAVE := &"leave"
## By style: how likely each of those two is once a fish has knocked at the
## bait (one that never knocks always takes it), and from when to when after the
## take a strike sets the hook (s). Before it the bait is only at the lips;
## after it the fish has felt the hook and is gone with the bait.
const ENDS := {
	LIFT: {"strip": .12, "leave": .20, "hold": [.45, 3.3]},
	DRAG: {"strip": .08, "leave": .15, "hold": [.35, 4.2]},
	SNATCH: {"strip": .05, "leave": .12, "hold": [0.0, 1.6]},
	PECK: {"strip": .34, "leave": .18, "hold": [0.0, 1.2]},
}
## A strike this soon after a knock is felt by the fish, too (s).
const WARY := .45
## Nobody watches a float being tried for longer than this (s).
const LONGEST := 11.0

var style := LIFT
## Seconds from the first touch to the take, added to the quiet wait.
var lead := 0.0
## Each knock: when it starts and ends, how far up or down, how far aside.
var knocks: Array[Dictionary] = []
## TAKE, STRIP or LEAVE.
var ends := TAKE
## Whose story it is, so that the next visit can be told after it.
var _of := []
var _aside := 1.0
var _phase := 0.0
var _place := ""
var _bottom_roll := 1.0


static func style_of(species_id: String, cm: float, roll: float, place := "") -> StringName:
	if RigShape.told_apart(place):
		match species_id:
			"salchi", "beodeulmaechi", "sarcocheilichthys_variegatus_wakiyae", "tridentiger_brevispinis": return PECK
			"dongjagae": return DRAG
			"pseudogobio_esocinus", "misgurnus_anguillicaudatus", "misgurnus_mizolepis": return PECK if roll < .65 else DRAG
			"nuchi":
				if cm <= 0.0 or cm >= SMALL_CM: return DRAG if roll < .70 else LIFT
	if cm > 0.0 and cm < SMALL_CM: return PECK
	match Feeding.group_of(species_id):
		"night": return DRAG
		"twilight": return SNATCH
		"carp": return LIFT if roll < .72 else DRAG
		"daylight": return PECK
	return [LIFT, DRAG, SNATCH][int(roll * 2.999)]


## `again` counts the times this fish has come back to the same cast, `turn`
## the casts before it: the same water does not tell the same story twice.
static func of(species_id: String, cm: float, at: Vector3, again := 0, turn := 0, place := "") -> RefCounted:
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([species_id, snappedf(at.x, .001), snappedf(at.z, .001), again, turn])
	var story = new()
	story._of = [species_id, cm, again, turn]
	story._place = place
	if RigShape.told_apart(place):
		# A separate deterministic stream: no draw added to the existing story or game RNG.
		var drop_dice := RandomNumberGenerator.new()
		drop_dice.seed = hash([dice.seed, &"bottom-drop"])
		story._bottom_roll = drop_dice.randf()
	story.style = style_of(species_id, cm, dice.randf(), place)
	story._aside = 1.0 if dice.randf() < .5 else -1.0
	story._phase = dice.randf() * TAU
	var ways: Dictionary = MANNERS[story.style]
	var far_range: Array = SHAPED_KNOCKS[story.style] if RigShape.told_apart(place) else ways.far
	var made: Array[Dictionary] = []
	var clock := 0.0
	for visit in (2 if dice.randf() < ways.leaves else 1):
		if visit == 1: clock += dice.randf_range(1.6, 4.2)
		for i in dice.randi_range(ways.knocks[0], ways.knocks[1]):
			var long: float = dice.randf_range(ways.long[0], ways.long[1])
			var far: float = dice.randf_range(far_range[0], far_range[1])
			var up := dice.randf() < (.55 if story.style == LIFT else .2)
			made.append({"from": clock, "to": clock + long, "rise": far if up else -far,
				"side": dice.randf_range(-1.0, 1.0) * far * 1.4})
			clock += long + dice.randf_range(ways.pause[0], ways.pause[1])
	story.lead = minf(clock, LONGEST)
	for knock in made:
		knock.from -= clock
		knock.to -= clock
		if knock.from >= -LONGEST: story.knocks.append(knock)
	# A fish that only picks at the bait is at least seen to do that.
	var roll := dice.randf()
	var way: Dictionary = ENDS[story.style]
	if not story.knocks.is_empty():
		if roll < way.strip: story.ends = STRIP
		elif roll < way.strip + way.leave: story.ends = LEAVE
	return story


## The same fish come back to the bait at `at`.
func next(at: Vector3) -> RefCounted:
	return of(_of[0], _of[1], at, int(_of[2]) + 1, _of[3], _place)


## Same story in hand or on a stand; only use as the bottom-rig selector.
func bottom_drops() -> bool:
	if ends != TAKE: return false
	if not RigShape.told_apart(_place): return style == LIFT
	if style == PECK: return false
	return _bottom_roll < float(BOTTOM_DROP_CHANCES.get(str(_of[0]), 0.0)) if not _of.is_empty() else false


## From when to when after the take a strike sets the hook.
func hold() -> Array:
	return ENDS[style].hold


## How hard a knock is at its height, and 0 between knocks.
func _knock(at: float) -> Dictionary:
	for knock in knocks:
		if at >= knock.from and at < knock.to: return knock
	return {}


## Where the float is moved to: x aside, y up from the water, z how far it
## leans (radians).
func moved(at: float) -> Vector3:
	if at < 0.0:
		var knock := _knock(at)
		if knock.is_empty(): return Vector3.ZERO
		var u: float = (at - knock.from) / (knock.to - knock.from)
		# Quick to go, slow to come back.
		var swell := sin(PI * pow(u, .7))
		return Vector3(knock.side * swell, knock.rise * swell, .30 * swell * signf(knock.side))
	match style:
		LIFT:
			var gone := smoothstep(2.4, 3.3, at)
			var peak := .06 + .01 * sin(_phase) if RigShape.told_apart(_place) else .13
			return Vector3(_aside * .9 * gone, peak * smoothstep(0.0, 1.5, at) - .62 * gone, 0.0)
		DRAG:
			return Vector3(_aside * 1.3 * smoothstep(.3, 4.0, at), -.46 * smoothstep(0.0, 1.25, at) - .03 * sin(at * 5.0 + _phase) * smoothstep(.2, 1.0, at), _aside * .5 * smoothstep(0.0, .9, at))
		SNATCH:
			return Vector3(_aside * .7 * smoothstep(.05, .9, at), -.60 * (1.0 - exp(-at * 9.0)) + .04 * sin(at * 21.0), _aside * .6 * smoothstep(0.0, .15, at))
	return Vector3(.05 * sin(at * 11.0 + _phase), -.15 * smoothstep(0.0, .25, at) + .045 * sin(at * 19.0), .22 * sin(at * 13.0))


## How hard it pulls at the rod, 0 to 1.
func tug(at: float) -> float:
	if at < 0.0:
		var knock := _knock(at)
		if knock.is_empty(): return 0.0
		return (.22 if style == PECK else .36) * sin(PI * (at - knock.from) / (knock.to - knock.from))
	var beat := fmod(at, 1.7)
	match style:
		LIFT: return .30 * smoothstep(0.0, .04, beat) * (1.0 - smoothstep(.10, .26, beat)) + .7 * smoothstep(2.4, 2.9, at)
		DRAG: return smoothstep(0.0, .9, at) * (.80 + .20 * sin(at * 6.0))
		SNATCH: return smoothstep(0.0, .07, at) * (.78 + .22 * sin(at * 26.0))
	return .34 + .16 * sin(at * 19.0)


## A knock beginning between two moments: how far it moves the float.
func begins(before: float, now: float) -> float:
	for knock in knocks:
		if before < knock.from and now >= knock.from: return absf(knock.rise)
	return 0.0


## Whether the fish is at the bait but has not taken it.
func trying(at: float) -> bool:
	for knock in knocks:
		if at >= knock.from and at < minf(0.0, knock.to + WARY): return true
	return false


## How much water a take throws up.
func splash() -> float:
	return {LIFT: 0.0, DRAG: .10, SNATCH: .30, PECK: .05}[style]
