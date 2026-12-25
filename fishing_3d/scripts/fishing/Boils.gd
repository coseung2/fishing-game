extends RefCounted
## Boils: on the open sea the fish keep no place. A school of hunters drives
## bait to the surface, feeds for a minute or two while it moves on, and sinks
## away; the shearwaters over it say where, and how far it has got. One boil at
## a time goes through four stages:
##   0 calm     nothing up; the birds go round wide and high
##   1 found    they wheel over one spot, and a fish or two breaks there
##   2 feeding  they come down and plunge, and the water seethes
##   3 sunk     they sit on the water; the fish are still about, but lower
##
## Nothing here is random at the time of a cast. A day's boils are laid out
## from the day alone (plan), and what one is doing follows from the clock
## (state), so the same day at the same hour always shows the same. The one
## thing that changes it is the angler: a cast into the middle of the feeding
## fish puts them down sooner (landed).
##
## Where a cast comes down goes in as one more bite condition ("boil"), told
## apart only for the wandering fish; what lives on the bottom bites as ever.
## By night there are no boils, and hairtail come to the boat's lamps instead
## ("lamp"). Nothing of it is said on the screen.

const GameClock := preload("res://scripts/fishing/GameClock.gd")
const Tides := preload("res://scripts/fishing/Tides.gd")

const PLACES := ["open_sea"]
enum { CALM, FOUND, FEEDING, SUNK }

## The fish that wander and feed together near the top.
const WANDERERS := ["godeungeo", "jeongaengi", "bangeo", "busiri", "jaetbangeo", "gadarangeo", "mansaegi", "samchi"]
## Those that come only with a great flock over them.
const GREAT := ["chamdarangeo", "dotsaechi"]
## A yellowtail amberjack this long comes only with a great flock too.
const LONE_CM := {"busiri": 100.0}

## How a wanderer bites, by where the bait is. `front`: before the fish, where
## they are going. `through`: a lure thrown past them and worked back through.
## `middle`: right among them. `side`: close by, but beside or behind them.
const SHARE := {"front": 3.0, "through": 2.6, "middle": 1.6, "side": 1.4, "found": 1.5, "sunk": 1.4, "near": 1.0, "off": .5}
## Metres from the edge of the fish: the water before them, and all that is
## still any nearer to them than the open sea.
const AHEAD := 6.0
const ROUND := 8.0
## Half the angle of `front`, as a cosine.
const FRONT := .5
## How much sooner a cast among them puts them down (s).
const SPOOK := 15.0

## Hairtail about the lamps by night, and how far off the boat that reaches.
const LAMP := {"galchi": 2.0}
const LAMP_M := 12.0
## The boat, seen from above: x, z, breadth and length (OpenSea.gd's hull).
const BOAT := Rect2(-2.4, -8.3, 4.8, 15.85)

## Seconds of play in a game minute, and in a game day.
const SECONDS := 1.0 / GameClock.RATE
const DAY := GameClock.MINUTES_PER_DAY * SECONDS
## Seconds each stage lasts, from and to. A great flock feeds the longest.
const FIND := Vector2(20, 40)
const FEED := Vector2(60, 120)
const FEED_GREAT := Vector2(100, 170)
const SINK := Vector2(30, 60)
## Quiet between two boils (s): halved in running water, and halved again at
## either end of the day.
const QUIET := Vector2(90, 150)
## How many boils have a great flock.
const GREAT_SHARE := .25
## Metres across the fish take up, half of it.
const WIDE := Vector2(5, 6.5)
const WIDE_GREAT := Vector2(6.5, 8)
## Metres a second they move on.
const PACE := Vector2(.5, .9)
## The boat's original berth on the sea: the map's own origin, not wherever the
## boat has gone. Every boil is laid out in these sea coordinates, so a day's
## boils stay where they were while the boat drives to them or away.
const BERTH := Vector2(0.0, 0.0)
## From the berth to where they pass, at the middle of their feeding (m):
## inside a cast of the boat at her berth.
const PASS := Vector2(13, 21)
## The rest stand this far from the berth: a run out by boat, 80 to 500 m.
const FAR := Vector2(80, 500)
## They go round the berth in a wide bow, so much wider than they are off.
const BOW := 1.6

var now := {"stage": CALM}
## The day's boils, in order.
var boils: Array = []
var _world: Object
var _day := -1
var _how := "off"
## Where the boat lies in the sea's own coordinates: her lamps are round her,
## not round her berth.
var _boat := BERTH


static func enabled(place: String) -> bool:
	return place in PLACES


## species_id -> {"boil": table, "lamp": table} for BiteModel.
static func bite_traits() -> Dictionary:
	var out := {}
	for id: String in WANDERERS:
		out[id] = {"boil": SHARE.duplicate()}
		for how: String in SHARE: out[id]["boil"]["great " + how] = SHARE[how]
	for id: String in GREAT:
		var table := {"bottom": 0.0}
		for how: String in SHARE:
			table[how] = 0.0
			table["great " + how] = SHARE[how] if how in ["front", "through", "middle", "side"] else 0.0
		out[id] = {"boil": table}
	for id: String in LAMP: out[id] = {"lamp": {"lit": LAMP[id]}}
	return out


# --- The day ------------------------------------------------------------------

## The mean quiet of an hour as a share of QUIET.
static func quiet_share(minute: float) -> float:
	var share := 1.0
	if Tides.stage_at("open_sea", minute) in [Tides.FLOOD, Tides.EBB]: share *= .5
	if GameClock.period_at(minute) in [GameClock.DAWN, GameClock.DUSK]: share *= .5
	return share


## A day's boils over this water: {start, find, feed, sink, great, wide, pace,
## at, way, turn, near}, times in seconds of play from midnight. They take
## turns: one inside a cast of the berth, then one far out at sea.
static func plan(world: Object, day: int) -> Array:
	var out: Array = []
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(["boil", day])
	var clock := dice.randf_range(0.0, QUIET.y)
	while true:
		var minute := clock / SECONDS
		if GameClock.period_at(minute) == GameClock.NIGHT:
			if minute > GameClock.MINUTES_PER_DAY * .5: break
			clock += 30.0
			continue
		var great := dice.randf() < GREAT_SHARE
		var feed := FEED_GREAT if great else FEED
		var wide := WIDE_GREAT if great else WIDE
		var one := {"start": clock, "find": dice.randf_range(FIND.x, FIND.y), "feed": lerpf(feed.x, feed.y, pow(dice.randf(), 1.4)),
			"sink": dice.randf_range(SINK.x, SINK.y), "great": great, "wide": dice.randf_range(wide.x, wide.y),
			"pace": dice.randf_range(PACE.x, PACE.y), "cut": 0.0}
		one["half"] = one.find + one.feed * .5
		_lay(world, one, dice, out.size() % 2 == 0)
		out.append(one)
		clock += one.find + one.feed + one.sink + dice.randf_range(QUIET.x, QUIET.y) * quiet_share(minute)
	return out


## Finds a boil its way over the sea: in the sea's own coordinates from the
## boat's berth, never off where the boat now lies. `near` lays it within a
## cast of the berth, past the angler's end of the boat most often; else it
## stands 80 to 500 m out. Both are clear of the hull at her berth, the islet
## and all that stands in the sea.
static func _lay(world: Object, one: Dictionary, dice: RandomNumberGenerator, near: bool) -> void:
	for attempt in 24:
		var turn := dice.randf_range(-1.2, 1.2) if near and dice.randf() < .75 else dice.randf_range(-PI, PI)
		var off := dice.randf_range(PASS.x, PASS.y) if near else dice.randf_range(FAR.x, FAR.y)
		var hand := 1.0 if dice.randf() < .5 else -1.0
		# The last tries go straight astern, where there is always room.
		if near and attempt > 20:
			turn = 0.0
			off = PASS.y
		var out := Vector2(sin(turn), cos(turn))
		one["at"] = BERTH + out * off
		one["way"] = Vector2(out.y, -out.x) * hand
		one["turn"] = -out
		one["bow"] = off * BOW
		one["near"] = near
		if _clear(world, one): return


static func _clear(world: Object, one: Dictionary) -> bool:
	var whole: float = one.find + one.feed + one.sink
	var t := 0.0
	while t <= whole:
		var at := place_of(one, t)
		if off_boat(at) < one.wide + 1.0 or _blocked(world, at): return false
		for k in 4:
			var rim := at + Vector2.from_angle(k * PI * .5) * float(one.wide)
			if _blocked(world, rim) or float(world.call("height", rim.x, rim.y)) > -4.0: return false
		t += 4.0
	return true


## Whether a point of the sea's own water is taken (open sea knows its islet,
## buoy and other boats: sea_blocked); older places answer for casts alone.
static func _blocked(world: Object, at: Vector2) -> bool:
	if world.has_method("sea_blocked"): return world.call("sea_blocked", at.x, at.y)
	return world.call("cast_blocked", Vector3(at.x, 0, at.y))


## Where a boil is, so many seconds after it began.
static func place_of(one: Dictionary, since: float) -> Vector2:
	var round_ := (since - float(one.half)) * float(one.pace) / float(one.bow)
	return one.at + (one.way * sin(round_) + one.turn * (1.0 - cos(round_))) * float(one.bow)


static func way_of(one: Dictionary, since: float) -> Vector2:
	var round_ := (since - float(one.half)) * float(one.pace) / float(one.bow)
	return one.way * cos(round_) + one.turn * sin(round_)


## What a boil is doing so many seconds after it began: {stage, at, way, wide,
## great, pace, since: how long it has been at that, left: how much longer}.
static func state(one: Dictionary, since: float) -> Dictionary:
	var feed: float = one.feed - one.cut
	var ends := [float(one.find), one.find + feed, one.find + feed + one.sink]
	if since < 0.0 or since >= ends[2]: return {"stage": CALM}
	var stage := FOUND if since < ends[0] else (FEEDING if since < ends[1] else SUNK)
	return {"stage": stage, "at": place_of(one, since), "way": way_of(one, since), "wide": one.wide, "great": one.great, "pace": one.pace,
		"since": since - (0.0 if stage == FOUND else ends[stage - 2]), "left": ends[stage - 1] - since}


# --- Where a cast lies ----------------------------------------------------------

## Metres from a point of the water to the boat's side.
static func off_boat(at: Vector2) -> float:
	return at.distance_to(at.clamp(BOAT.position, BOAT.end))


## How a bait lies to a boil, a name in SHARE. `from`, for a lure, is where the
## angler stands: thrown past the fish it will come back through them.
static func lies(what: Dictionary, at: Vector3, column: String, from := Vector3.INF) -> String:
	if what.stage == CALM: return "off"
	var to := Vector2(at.x, at.z) - (what.at as Vector2)
	var edge := to.length() - float(what.wide)
	if what.stage == FOUND: return "off" if edge > AHEAD else ("found" if column == "mid" else "near")
	if what.stage == SUNK: return "off" if edge > AHEAD else ("sunk" if column in ["mid", "bottom"] else "near")
	if edge <= 0.0: return "middle"
	if edge <= AHEAD and to.normalized().dot(what.way) >= FRONT: return "front"
	if from != Vector3.INF:
		var start := Vector2(from.x, from.z)
		var end := Vector2(at.x, at.z)
		if Geometry2D.get_closest_point_to_segment(what.at, start, end).distance_to(what.at) < float(what.wide) * .8: return "through"
	return "side" if edge <= ROUND else "off"


# --- For the angler ---------------------------------------------------------------

## The sea under this day and hour (Lake says so as the clock runs).
func turn(world: Object, day: int, minute: float) -> void:
	if day != _day or world != _world:
		_day = day
		_world = world
		boils = plan(world, day)
	_boat = BERTH
	if world != null and world.has_method("sea_origin"):
		var at = world.call("sea_origin")
		if at is Vector2: _boat = at
	now = {"stage": CALM}
	for one: Dictionary in boils:
		var since: float = minute * SECONDS - one.start
		if since < 0.0: break
		var what := state(one, since)
		if what.stage != CALM:
			now = what
			now["one"] = one


## A bait has come down: what it adds to the bite conditions. Among the
## feeding fish it frightens them, and they go down the sooner.
func landed(at: Vector3, from: Vector3, column: String, lure: bool, period: String) -> Dictionary:
	_how = lies(now, at, column, from if lure else Vector3.INF)
	if now.stage == FEEDING and _how == "middle" and column != "bottom":
		now.one.cut += minf(SPOOK, now.left)
	return _said(_how, at, column, period)


## The boat drove through the middle of it while trolling: they go down sooner
## (Troll.spook says how many seconds).
func spooked(seconds: float) -> void:
	if now.stage == FEEDING and now.has("one") and seconds > 0.0:
		now.one.cut += minf(seconds, float(now.left))


## A lure on its way back: it may have come among the fish since it landed.
func worked(at: Vector3, column: String, period: String) -> Dictionary:
	var how := lies(now, at, column)
	if now.stage == FEEDING and how != "off" and _how in ["through", "front"]: how = _how
	elif how == "middle" and _how != "middle": how = "through"
	return _said(how, at, column, period)


## A lure trailed behind a boat (trolling): the water it passes right now,
## with no memory of an earlier cast. `at` is in the sea's own coordinates.
func trailed(at: Vector3, column: String, period: String) -> Dictionary:
	return _said(lies(now, at, column), at, column, period)


func _said(how: String, at: Vector3, column: String, period: String) -> Dictionary:
	# On the bottom only a school that has gone down is met.
	if column == "bottom" and how != "sunk": how = "bottom"
	var out := {"boil": ("great " + how) if now.get("great", false) and how != "bottom" else how}
	if period == GameClock.NIGHT and column == "mid" and off_boat_at(Vector2(at.x, at.z), _boat) <= LAMP_M: out["lamp"] = "lit"
	return out


## Metres from a point of the sea to the boat's side with the boat at `origin`.
static func off_boat_at(at: Vector2, origin: Vector2) -> float:
	return (at - origin).distance_to((at - origin).clamp(BOAT.position, BOAT.end))


## How much readier a worked lure is taken there. Only hunters come after one,
## so what they do sets how soon it is taken, and not only by which of them.
static func eager(said: Dictionary) -> float:
	if said.has("lamp"): return 1.0
	return float(SHARE.get(str(said.get("boil", "near")).trim_prefix("great "), 1.0))


## The length a fish turns out to have: the longest of some kinds are met only
## under a great flock, and elsewhere one of the lesser comes. For a trolled
## fish `conditions` is the water it met when taken (troll_boil), not the
## (empty) conditions of a cast.
static func grown(id: String, cm: float, conditions: Dictionary) -> float:
	var most: float = LONE_CM.get(id, INF)
	if cm < most or str(conditions.get("boil", "")).begins_with("great"): return cm
	return most * clampf(.75 + (cm - most) / most * .6, .75, .99)
