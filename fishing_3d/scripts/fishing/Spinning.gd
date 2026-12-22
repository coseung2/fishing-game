extends RefCounted
## A lure on a spinning rod: thrown, let sink, and worked back past the places
## fish lie. It sinks while the reel rests, climbs while it is wound, and goes
## with the rod when that is pulled; the current carries it a little. Nothing
## takes a lure that only lies there.
##
## How it is worked makes one of six moves, and every fish has its own mind
## about each (LureMoves):
##   steady     wound without a break
##   burn       wound fast, up under the surface
##   stop_go    wound, let hang and fall, wound again
##   twitch     short taps of the rod
##   jerk       a long hard pull of the rod, and the fall after it
##   lift_fall  the same pull with the lure on the bottom: up it comes, and down
##
## Angling owns the cast and the bite; this keeps the lure between them.

const WIND := 1.15       # m/s over the water while the reel turns
const FAST := WIND * 1.8        # and turned as fast as it goes
const FALL := .42        # m/s down while it rests
const CLIMB := .38       # m/s up while it is wound
const SHALLOWEST := .16  # m under the surface, wound steadily
const TAP := .28         # m a tap of the rod moves it
const REACH := 1.15      # m the rod can pull it in one sweep
const SWEEP := 3.0       # m/s in that sweep
## A take a second by a fresh lie, from a fish that likes what it sees.
const EAGER := .42
## Within this of the angler's feet the lure leaves the water (m).
const HOME := 2.0
## A move is what the fish has just seen for this long (s).
const SEEN := 2.6
const BETWEEN_KNOCKS := 2.5

const LureMoves := preload('res://scripts/fishing/LureMoves.gd')

var at := Vector3.ZERO
var bed := 1.0
var winding := false
## 0 dead in the water to 1 at its liveliest.
var life := 0.0
var move := ''
## Which way it last moved, for the drawn lure.
var heading := Vector3.FORWARD
var turned := 0.0
## 0 to 1: how far the rod is drawn back in a pull.
var drawn := 0.0
var home := false
## What the line bears of the lure alone, as a share of what it holds: the
## water's drag on it, more when it is wound fast or swept by the rod.
var load := 0.0
## Seconds since a fish last knocked it without taking it.
var knocked := INF
var _moving := 0.0
var _resting := 0.0
var _spark := 0.0
var _pulling := false
var _pulled := 0.0
var _owed := 0.0
var _off_bed := false
var _since := 9.0


func drop(where: Vector3) -> void:
	at = where
	at.y = -.02
	_spark = .5
	move = 'stop_go'
	_since = 0.0


## The rod pulled, and let go again: a tap, or a sweep for as long as it is held.
func pull(on: bool) -> void:
	if on:
		_pulling = true
		_pulled = 0.0
		_owed = TAP
		_off_bed = at.y < -bed + .14
	elif _pulling:
		_pulling = false
		_see('lift_fall' if _off_bed and _pulled > TAP * 1.5 else ('jerk' if _pulled > REACH * .55 else 'twitch'))


func _see(what: String) -> void:
	move = what
	_since = 0.0
	_spark = {'twitch': .80, 'stop_go': .85}.get(what, 1.0)


## A fish has had a look, given it a knock and let it be. Not again at once.
func knock() -> bool:
	if knocked < BETWEEN_KNOCKS: return false
	knocked = 0.0
	return true


## That knock as the hand feels it, 0 to 1: two quick taps.
func tapped() -> float:
	var felt := 0.0
	for tap: Array in [[0.0, 1.0], [.15, .7]]:
		var t: float = knocked - float(tap[0])
		if t > 0.0 and t < .16: felt = maxf(felt, float(tap[1]) * smoothstep(0.0, .025, t) * (1.0 - smoothstep(.05, .16, t)))
	return felt


## One step. feet: where the angler stands. fast: the crank turned hard.
## Returns the chance of a take in it, before the lie and the fish are counted.
func step(dt: float, reel: bool, feet: Vector3, world: Object, fast := false, speed_scale := 1.0) -> float:
	var before := at
	var way := (feet - at) * Vector3(1, 0, 1)
	var left := way.length()
	way = way / maxf(left, .001)
	bed = -float(world.call('height', at.x, at.z))
	_since += dt
	knocked += dt
	if reel != winding:
		# Starting again after a pause, or stopping: the moment they strike.
		if (reel and _resting > .35) or (not reel and _moving > .6):
			if _since > .8: _see('stop_go')
		winding = reel
		_moving = 0.0
		_resting = 0.0
	if reel: _moving += dt
	else: _resting += dt
	if reel and _moving > 1.5 and _since > SEEN * .6: move = 'burn' if fast else 'steady'
	var go := (FAST if fast else WIND) * speed_scale * dt if reel else 0.0
	# The rod takes the lure along, up off the bottom if that is where it lay.
	var swept := 0.0
	if _owed > 0.0 or (_pulling and _pulled < REACH):
		swept = minf(SWEEP * dt, REACH - _pulled)
		_pulled += swept
		_owed = maxf(0.0, _owed - swept)
	drawn = move_toward(drawn, _pulled / REACH if _pulling or _owed > 0.0 else 0.0, dt * (7.0 if _pulling else 2.4))
	at += way * (go + swept * (.38 if _off_bed else 1.0))
	if world.has_method('current_at'):
		var run: Vector2 = world.current_at(at.x, at.z) * dt * (.22 if reel else .38)
		at += Vector3(run.x, 0, run.y)
	var lowest := -maxf(bed - .05, .03)
	if swept > 0.0: at.y += swept * (.85 if _off_bed else .22)
	elif reel: at.y += CLIMB * (2.6 if fast else 1.0) * dt
	else: at.y -= FALL * dt
	at.y = clampf(at.y, lowest, maxf(lowest, -(.04 if fast else SHALLOWEST)) if reel else -.02)
	_spark = maxf(0.0, _spark - dt * .55)
	var dead := not reel and swept <= 0.0 and at.y <= lowest + .02 and _resting > 1.4 and _since > 1.4
	life = move_toward(life, 0.0 if dead else clampf((.40 if reel else .28) + _spark * .60, 0.0, 1.0), dt * 3.0)
	turned += dt * (26.0 * speed_scale * (1.8 if fast else 1.0) if reel else (30.0 if swept > 0.0 else 9.0 * float(not dead)))
	# The blade throbs as it turns: the line is never quite still.
	var drag := (.135 if fast else .075) + .010 * sin(turned * 1.3) if reel else .012
	load = move_toward(load, drag + (.15 if swept > 0.0 else 0.0), dt * 1.6)
	var moved := at - before
	if moved.length() > .0005: heading = heading.lerp(moved.normalized(), 1.0 - exp(-dt * 9.0)).normalized()
	home = left < HOME or bed < .07
	return EAGER * life * dt
