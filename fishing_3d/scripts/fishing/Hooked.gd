extends RefCounted
## What becomes of a fish that took the bait and was not struck. It is not
## simply gone: some set the hook on themselves against the line and stay on it,
## tugging now and then and otherwise lying still, for as long as it holds. The
## others spit it out, and then the bait may be on the hook yet or not.
const FloatBite := preload("res://scripts/fishing/FloatBite.gd")
const HELD := &"held"
const SPAT := &"spat"
const BARE := &"bare"
## How likely a fish hooks itself, by the way it takes: one that goes off with
## the bait runs into the line, one that nibbles hardly does.
const SELF := {FloatBite.LIFT: .28, FloatBite.DRAG: .42, FloatBite.SNATCH: .50, FloatBite.PECK: .16}
## A lying weight is what it pulls against; an open bail gives it nothing.
const ON_WEIGHT := 1.5
const OPEN_BAIL := .3
const LOOSE_LINE := .6
## Of those that let go, how many leave the bait.
const LEAVES_BAIT := .45
## A bait pulled from its lips too early is as often still on the hook.
const EARLY_LEAVES_BAIT := .55
## How long the hook holds a fish nobody comes for: half are still there after
## this (s), and none is lost in the first moments.
const HALF_S := 900.0
const LEAST_S := 45.0
## It tugs once in about this long (s), for so long, and tires.
const EVERY := 13.0
const LONG := 1.7
const TIRES_S := 260.0
## A moving bait is taken on the go, by the way the fish feeds.
const CHASES := {FloatBite.LIFT: .30, FloatBite.DRAG: .55, FloatBite.SNATCH: .90, FloatBite.PECK: .50}


static func left(style: StringName, weight: bool, bail_open: bool, loose: float, roll: float, bait_roll: float) -> StringName:
	var holds: float = SELF[style] * (ON_WEIGHT if weight else 1.0) * (OPEN_BAIL if bail_open else 1.0) * lerpf(1.0, LOOSE_LINE, clampf(loose, 0.0, 1.0))
	if roll < holds: return HELD
	return SPAT if bait_roll < LEAVES_BAIT else BARE


static func holds_for(roll: float) -> float:
	return LEAST_S - HALF_S * log(1.0 - clampf(roll, 0.0, .999)) / log(2.0)


## How hard it pulls `at` seconds after it was left, 0 between its tugs. The
## same fish (`own`) tugs at the same moments whoever looks.
static func tug(at: float, own: float) -> float:
	if at < 0.0: return 0.0
	var turn := floorf(at / EVERY)
	var begins := fposmod(sin(turn * 12.9898 + own * 78.233) * 43758.5453, 1.0) * (EVERY - LONG)
	var since := at - turn * EVERY - begins
	if since < 0.0 or since > LONG: return 0.0
	var might := lerpf(.42, .95, exp(-at / TIRES_S))
	return might * sin(PI * since / LONG) * (.82 + .18 * sin(since * 23.0))
