extends RefCounted
## Trolling on the open sea: a lure-rig rod set in the stern holder, the boat
## driven on, and the lure dragged 20 to 40 m behind the stern. This script
## only holds the rules and the lure's place in the sea's own coordinates;
## Camp mounts it on a LaidCast and reads its numbers, Lake drives the boat,
## OpenSea lays out the stern holder.
##
## Speed window: best between 4 and 7 knots; at or below 2 knots and at or
## above 9 knots nothing takes, smoothly between (speed_share). The lure runs
## 8 m deep at 2 knots and 3 m at 9 knots, shallower the faster she goes
## (depth_at). The line pays out astern as she drives: 20 m at 2 knots up to
## 40 m at full ahead (line_at). Passing 5 to 15 m from a boil's edge bites
## much better than open water (EDGE_MULT); driving through the middle of a
## feeding school puts it down early (spook, Boils.spooked); open water still
## takes the odd fish (OPEN_RATE). A fish holds for HOLDS seconds and is gone
## if the rod is not taken (Camp).
##
## Estimates of ours (not from the sources in docs/place-purpose/open_sea.md):
## the trailing distance and its pace, the running depth by speed, how long a
## fish holds, and the multipliers below.

const Helm := preload("res://scripts/fishing/Helm.gd")
const Boils := preload("res://scripts/fishing/Boils.gd")

## What a trolling lure takes here: the hunters that follow the schools.
const SPECIES := ["samchi", "bangeo", "busiri", "jaetbangeo", "mansaegi", "gadarangeo", "chamdarangeo", "dotsaechi"]
## Knots from and to which nothing takes, and the best window inside.
const NO_BITE := Vector2(2.0, 9.0)
const BEST := Vector2(4.0, 7.0)
## Metres it runs: deep at the low end, shallow at the high end.
const DEPTH := Vector2(8.0, 3.0)
## Metres of line behind the stern: the least driving, the most at full ahead.
const LINE := Vector2(20.0, 40.0)
## Metres a second the line pays out or comes back once driving.
const PAY := 6.0
## Metres from the boat's middle to where the line leaves the stern.
const STERN := 7.4
## Metres from a boil's edge that bite best, and how much better than open water.
## EDGE_MULT is set so that following the birds' edges whenever a school stands
## up averages about three times open water over the day's plan (measured by
## tests/TrollingTrial.gd: about 0.54 of the day is quiet, and the stages weigh
## 0.30/1.0/0.15, so 0.54 + 8.0 x 0.30 = 2.96).
const EDGE := Vector2(5.0, 15.0)
const EDGE_MULT := 8.0
## Seconds cut from a feeding school when the boat crosses its middle.
const SPOOK := 25.0
## Bites a second in open water at the best speed.
const OPEN_RATE := .5 / 60.0
## Seconds a fish holds the lure before it is gone.
const HOLDS := 5.0
## How the stages of a boil take: found, feeding, sunk (`Boils`), calm is open.
const STAGE := {Boils.CALM: 1.0, Boils.FOUND: .30, Boils.FEEDING: 1.0, Boils.SUNK: .15}

## Where the lure is in the sea's own coordinates and how much line is out.
var at := Vector2.ZERO
var out := 0.0
var depth := DEPTH.x
var rng := RandomNumberGenerator.new()
var _cross_wait := 0.0


## A rod just set in the holder, no line out yet: the lure hangs at her stern.
func begin(boat: Vector2, heading: Vector2) -> void:
	at = boat - heading * STERN
	out = 0.0
	depth = DEPTH.x
	_cross_wait = 0.0
	rng.randomize()


## A lure that was already cast out is gathered in to its own stretch of line.
func place(sea_at: Vector2, boat: Vector2, heading: Vector2) -> void:
	at = sea_at
	out = clampf(sea_at.distance_to(boat - heading * STERN), 0.0, LINE.y)


## One step: as she drives the line pays out and the lure rides astern.
func step(dt: float, boat: Vector2, heading: Vector2, knots: float) -> void:
	if knots > NO_BITE.x:
		out = move_toward(out, line_at(knots), dt * PAY)
	at = boat - heading * (STERN + out)
	depth = depth_at(knots)


## Drives through the middle of a feeding school: the seconds to cut from its
## feed (0 when not crossing, or while the last cut is still fresh). Camp hands
## them to Boils.spooked.
func cross(dt: float, boat: Vector2, sea: Dictionary) -> float:
	if _cross_wait > 0.0:
		_cross_wait = maxf(0.0, _cross_wait - dt)
		return 0.0
	var cut := spook(boat, sea)
	if cut > 0.0: _cross_wait = 10.0
	return cut


## One species from weight per catalog row, by this rod's own dice; -1 if none.
func pick(odds: Array) -> int:
	var total := 0.0
	for weight in odds: total += maxf(0.0, float(weight))
	if total <= 0.0: return -1
	var roll := rng.randf() * total
	for i in odds.size():
		roll -= maxf(0.0, float(odds[i]))
		if roll < 0.0: return i
	return -1


# --- The numbers ---------------------------------------------------------------

## How ready the fish are to take at this speed, 0 to 1: nothing at or below
## 2 knots and at or above 9, easing in to 4 and out from 7.
static func speed_share(knots: float) -> float:
	if knots <= NO_BITE.x or knots >= NO_BITE.y: return 0.0
	return smoothstep(NO_BITE.x, BEST.x, knots) * (1.0 - smoothstep(BEST.y, NO_BITE.y, knots))


## Metres it runs: DEPTH.x at the low end, DEPTH.y at the high end.
static func depth_at(knots: float) -> float:
	return lerpf(DEPTH.x, DEPTH.y, clampf((knots - NO_BITE.x) / (NO_BITE.y - NO_BITE.x), 0.0, 1.0))


## Metres of line behind the stern she pays out at this speed.
static func line_at(knots: float) -> float:
	return lerpf(LINE.x, LINE.y, clampf((knots - NO_BITE.x) / (Helm.AHEAD_KN - NO_BITE.x), 0.0, 1.0))


## How much a boil raises the take: at its edge (EDGE) EDGE_MULT of open water,
## nothing inside it, easing to open water by twice EDGE; by its stage.
static func boil_share(edge: float, stage: int) -> float:
	if stage == Boils.CALM: return 1.0
	var boost := 1.0
	if edge <= 0.0: boost = 0.0
	elif edge < EDGE.x: boost = lerpf(1.0, EDGE_MULT, smoothstep(0.0, EDGE.x, edge))
	elif edge <= EDGE.y: boost = EDGE_MULT
	elif edge < EDGE.y * 2.0: boost = lerpf(EDGE_MULT, 1.0, smoothstep(EDGE.y, EDGE.y * 2.0, edge))
	return boost * float(STAGE.get(stage, 1.0))


## Chance a lure is taken in one second at this speed and place. `sea` is
## Boils.now, or empty for open water.
static func take_rate(knots: float, boat: Vector2, sea: Dictionary) -> float:
	var rate := OPEN_RATE * speed_share(knots)
	if rate <= 0.0 or sea.is_empty(): return rate
	var stage := int(sea.get("stage", Boils.CALM))
	if stage == Boils.CALM: return rate
	var at_: Vector2 = sea.at
	return rate * boil_share(boat.distance_to(at_) - float(sea.wide), stage)


## Seconds to cut from a feeding school when the boat lies in its middle: 0
## unless the school is feeding and the boat is inside its circle.
static func spook(boat: Vector2, sea: Dictionary) -> float:
	if sea.is_empty() or int(sea.get("stage", Boils.CALM)) != Boils.FEEDING: return 0.0
	if boat.distance_to(sea.at) >= float(sea.wide): return 0.0
	return minf(SPOOK, float(sea.get("left", 0.0)))
