extends RefCounted
## A lure on a spinning rod: thrown, let sink, and worked back past the places
## fish lie. It sinks while the reel rests. Wound, it runs at the depth its
## speed holds it at: slowly along the bottom, at an ordinary pace in between,
## fast up to the surface and out through it. It goes with the rod when that is
## pulled. The current carries it, but no further than the line is long: with
## the reel locked it swings round below the angler until it hangs there.
## Nothing takes a lure that only lies there.
##
## How it is worked makes one of eight moves, and every fish has its own mind
## about each (LureMoves):
##   steady     wound without a break
##   burn       wound fast, breaking the surface
##   stop_go    wound, let hang and fall, wound again
##   pop        tapped along on the surface, a splash at each tap
##   crawl      wound a little and let down again, never far off the bottom
##   twitch     short taps of the rod
##   jerk       a long hard pull of the rod, and the fall after it
##   lift_fall  the same pull with the lure on the bottom: up it comes, and down
##
## Angling owns the cast and the bite; this keeps the lure between them.

const WIND := 1.15       # m/s over the water while the reel turns
const FAST := WIND * 1.8        # and turned as fast as it goes
const FALL := .42        # m/s down while it rests
## Wound slower than the first it keeps to the bottom; from the second on it
## runs on the surface (m/s).
const PLANES := Vector2(.45, 1.80)
const DEEPEST := 2.6     # m a wound lure stays down at the most
const RISE := .55        # m/s up for each m/s it is wound at
const ON_TOP := .07      # m: this near the surface it breaks it
const UNDER_TOP := .32   # m: a tap from this near throws it out on top
const NEAR_BED := .50    # m
## Slack a hand keeps in the line at most (m).
const SLACK := .7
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
## Line between the rod and the lure (m), and how loose it hangs, 0 to 1.
var out := 0.0
var loose := 0.0
## How hard it broke the surface in this step, 0 when it did not.
var splash := 0.0
var _splashed := 9.0
## The highest it has been off the bottom since the last pause (m).
var _off := 0.0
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
		_from_top = not _off_bed and at.y > -UNDER_TOP
		if _from_top: _broke(.8)
	elif _pulling:
		_pulling = false
		_see('lift_fall' if _off_bed and _pulled > TAP * 1.5 else ('jerk' if _pulled > REACH * .55 else ('pop' if _from_top else 'twitch')))


var _from_top := false
var _round := [0]
var _nearest := INF
var _no_nearer := 0.0
## Shut in by rocks and wound at all the same, it is drawn up over them.
var _climbing := false
## Fast in a crack of the stone: very seldom, and never for good. A pull or two
## of the rod frees it, or the line given slack.
const STICKS := .007
## Up a rock, and off it again (m/s); and how long it is wound at in vain (s).
const CLIMB := 1.4
const DROP := 3.5
const GIVEN_UP := 14.0
const UNDER := 7.0
var stuck := false
var _on_stone := false
var _tries := 0
var _slack_for := 0.0
var dice := RandomNumberGenerator.new()

func _init() -> void: dice.randomize()


func _meets(high: float) -> void:
	if _on_stone or not winding or high < .15 or at.y > -bed + high + .12: return
	_on_stone = true
	if dice.randf() < STICKS:
		stuck = true
		_tries = dice.randi_range(1, 2)
		_slack_for = 0.0


func _stuck(dt: float, reel: bool, free: bool) -> bool:
	if not stuck: return false
	_slack_for = _slack_for + dt if free else 0.0
	if _owed > 0.0:
		_owed = 0.0
		_tries -= 1
	if _tries <= 0 or _slack_for > 1.2:
		stuck = false
		_spark = .8
		return false
	drawn = move_toward(drawn, float(_pulling), dt * (7.0 if _pulling else 2.4))
	winding = reel
	load = move_toward(load, .62 if reel or _pulling else .10, dt * 2.4)
	life = move_toward(life, 0.0, dt * 3.0)
	loose = 0.0 if reel or _pulling else .4
	return true

var _hauled := 0.0

## The surface is broken: once each time, and a trail of it for as long as it lasts.
func _broke(how: float) -> void:
	if _splashed < .14: return
	_splashed = 0.0
	splash = how


func _see(what: String) -> void:
	move = what
	_since = 0.0
	_spark = {'twitch': .80, 'stop_go': .85, 'crawl': .80}.get(what, 1.0)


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


## The depth it runs at when wound at this speed (m under the surface).
func runs_at(speed: float) -> float:
	return minf(maxf(bed - .06, .03), DEEPEST) * (1.0 - smoothstep(PLANES.x, PLANES.y, speed))


## One step. feet: where the angler stands. fast: the crank turned hard.
## free: the bail is open, and the spool gives line to whatever takes it.
## Returns the chance of a take in it, before the lie and the fish are counted.
func step(dt: float, reel: bool, feet: Vector3, world: Object, fast := false, speed_scale := 1.0, free := false) -> float:
	var before := at
	var way := (feet - at) * Vector3(1, 0, 1)
	var left := way.length()
	way = way / maxf(left, .001)
	if out <= 0.0: out = left
	splash = 0.0
	_splashed += dt
	bed = -float(world.call('height', at.x, at.z))
	# A stone or a log under it is climbed, and one that stands out gone round.
	var stones = world.get('blocks')
	if stones != null:
		var over: float = -stones.top(at.x, at.z)
		if over < bed and over > .10:
			_meets(bed - over)
			bed = over
		else: _on_stone = false
	if _stuck(dt, reel, free): return 0.0
	_since += dt
	knocked += dt
	if reel != winding:
		# Starting again after a pause, or stopping: the moment they strike.
		if (reel and _resting > .35) or (not reel and _moving > .6):
			if _since > .8: _see('crawl' if _off < NEAR_BED and bed > NEAR_BED + .15 else 'stop_go')
		if reel: _off = 0.0
		winding = reel
		_moving = 0.0
		_resting = 0.0
	if reel: _moving += dt
	else: _resting += dt
	if reel and _moving > 1.5 and _since > SEEN * .6: move = 'burn' if fast else 'steady'
	var speed := (FAST if fast else WIND) * speed_scale if reel else 0.0
	out = maxf(HOME * .5, out - speed * dt)
	# The rod takes the lure along, up off the bottom if that is where it lay.
	var swept := 0.0
	if _owed > 0.0 or (_pulling and _pulled < REACH):
		swept = minf(SWEEP * dt, REACH - _pulled)
		_pulled += swept
		_owed = maxf(0.0, _owed - swept)
	drawn = move_toward(drawn, _pulled / REACH if _pulling or _owed > 0.0 else 0.0, dt * (7.0 if _pulling else 2.4))
	at += way * swept * (.38 if _off_bed else 1.0)
	if world.has_method('current_at'):
		# On the bottom it drags; clear of it the stream has it.
		var grip := .16 if at.y < -bed + .08 else .38
		var run: Vector2 = world.current_at(at.x, at.z) * dt * grip
		at += Vector3(run.x, 0, run.y)
	_tether(before, feet, world, free)
	var over := -INF
	if stones != null:
		if not _climbing and stones.stands(before.x, before.z): _climbing = stones.top(before.x, before.z) < stones.CLIMBS
		var wanted := at
		at = stones.along(before, at, .10, _round, stones.CLIMBS if _climbing else stones.BLOCKED)
		# In a corner of the rocks it gets no nearer: only then, and not when the
		# angler backs away or the stream has it.
		if not reel or left < _nearest - .03:
			_nearest = left if reel else INF
			_no_nearer = 0.0
		elif ((at - wanted) * Vector3(1, 0, 1)).length() > .001: _no_nearer += dt
		if _no_nearer > 1.6: _climbing = true
		if _climbing:
			over = stones.crest(at, way) + .05
			if over < stones.BLOCKED:
				_climbing = false
				_no_nearer = 0.0
			elif before.y < over - .02: # Up first, and then on.
				at = Vector3(before.x, at.y, before.z)
				over = minf(over, before.y + CLIMB * dt)
		# Held back by a stone it has that much more line out.
		out = maxf(out, ((at - feet) * Vector3(1, 0, 1)).length())
	var lowest := -maxf(bed - .05, .03)
	if stones != null: lowest = maxf(lowest, over if _climbing else minf(stones.crest(at, way, stones.BLOCKED) + .05, -.03))
	if swept > 0.0: at.y += swept * (.85 if _off_bed or _from_top else .22)
	elif reel:
		var run_at := -runs_at(speed)
		at.y = move_toward(at.y, run_at, (RISE * speed if run_at > at.y else FALL * .7) * dt)
	elif _hauled > .5: at.y = move_toward(at.y, -bed * .55, .30 * dt)
	else: at.y -= FALL * dt * (.45 if _from_top and _since < .5 else 1.0)
	# Off the far side of a rock it drops.
	if stones != null and not _climbing: lowest = maxf(lowest, minf(stones.beneath(at) + .05, -.03))
	at.y = clampf(at.y, lowest, maxf(lowest, maxf(-.02, before.y - DROP * dt)))
	_off = maxf(_off, at.y + bed)
	# Fast and shallow it skips: half out of the water, throwing it up behind.
	if reel and at.y > -ON_TOP and speed > WIND * 1.2:
		at.y = maxf(lowest, -.02 + .05 * absf(sin(turned * .31)))
		_broke(.28)
	if stones != null: at = stones.clear_step(before, at)
	_spark = maxf(0.0, _spark - dt * .55)
	# Swinging round on a tight line it swims without being wound, and is taken
	# most of all as the swing comes to its end.
	var went := ((at - before) * Vector3(1, 0, 1)).length() / dt
	if _hauled > .5 and went > .04: _spark = maxf(_spark, .30 if went > .14 else .65)
	var dead := not reel and swept <= 0.0 and at.y <= lowest + .02 and _resting > 1.4 and _since > 1.4
	life = move_toward(life, 0.0 if dead else clampf((.40 if reel else .28) + _spark * .60, 0.0, 1.0), dt * 3.0)
	turned += dt * (26.0 * speed_scale * (1.8 if fast else 1.0) if reel else (30.0 if swept > 0.0 else 9.0 * float(not dead)))
	# The blade throbs as it turns: the line is never quite still.
	var drag := (.135 if fast else .075) + .010 * sin(turned * 1.3) if reel else .012
	load = move_toward(load, drag + (.15 if swept > 0.0 else 0.0), dt * 1.6)
	var moved := at - before
	if moved.length() > .0005: heading = heading.lerp(moved.normalized(), 1.0 - exp(-dt * 9.0)).normalized()
	# Nothing it could climb or go round for so long: the angler has it lifted out.
	home = left < HOME or (reel and bed < .07) or _no_nearer > GIVEN_UP
	# Nor is it wound in under the deck: at its edge it comes up.
	if reel and not home and left < UNDER and stones != null: home = stones.covered(at)
	return EAGER * life * dt


## The line holds it: carried past the line's length it is drawn back onto it,
## so with the reel locked it swings round the angler and comes to rest.
func _tether(before: Vector3, feet: Vector3, world: Object, free: bool) -> void:
	var from := (at - feet) * Vector3(1, 0, 1)
	var far := from.length()
	if free: out = maxf(out, far)
	elif far > out + .0005 and far > .001:
		var held := feet + from * (out / far)
		# Hauled at by the stream on a tight line, it is lifted off the stones.
		_hauled = move_toward(_hauled, 1.0, .006)
		at = Vector3(held.x, at.y, held.z)
		far = out
	else: _hauled = move_toward(_hauled, 0.0, .03)
	out = minf(out, far + SLACK)
	loose = clampf((out - far) / SLACK, 0.0, 1.0)
	# It fetches up in the shallows; only the reel drags it out over the stones.
	if not winding and float(world.call('height', at.x, at.z)) > -.12 and float(world.call('height', before.x, before.z)) <= -.12:
		at = Vector3(before.x, at.y, before.z)
