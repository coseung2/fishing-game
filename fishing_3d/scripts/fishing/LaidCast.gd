extends RefCounted
## A cast whose rod lies on its stand: what Angling holds for the rod in the
## hand, kept aside while the angler does something else. It waits and bites
## by the same clock and the same story (FloatBite), so laying a rod down or
## taking it up changes nothing the fish does. A take nobody comes for may end
## with the fish hooked by itself (Hooked), tugging there until it is found, or
## with the bait left or gone: only bringing it in shows a bare hook.
## Tackle draws it, so it has the names Tackle reads of Angling.

## How long a fish holds on, and how long until it tries again (s).
const RigShape := preload("res://scripts/fishing/RigShape.gd")
const TipBite := preload("res://scripts/fishing/TipBite.gd")
const Hooked := preload("res://scripts/fishing/Hooked.gd")
const HOLDS := 12.0
const AGAIN := Vector2(14.0, 34.0)
const NEVER := -1.0e6
## When it first tries the bait, before it takes it (s).
const TAPS := [-2.1, -1.7, -.6]
## The taps before each bite are its own: one to five of them, unevenly.
static func taps_of(at: Vector3, fish: int, bites: int) -> Array:
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([snappedf(at.x, .001), snappedf(at.z, .001), fish, bites])
	var taps := []
	var before := -dice.randf_range(.4, 1.6)
	for i in dice.randi_range(1, 5):
		taps.append(before)
		before -= dice.randf_range(.28, 1.3)
	return taps

var phase := "idle"
var timer := 0.0
var target := Vector3.ZERO
var start := Vector3.ZERO
var bob := Vector3.ZERO
var power := 0.0
var bail_open := false
var drops := false
## True while the rod is in the stern holder with a lure dragged behind the
## boat (Troll): its take bends the rod hard and holds it there.
var dragged := false
var state := {}
var tech = null
## Everything Angling keeps of the cast, by its own names.
var kept := {}
var _bites := 0
var _taps: Array = TAPS
var _tapped_for := []


static func of(kept_values: Dictionary) -> RefCounted:
	var cast = new()
	cast.kept = kept_values
	# The hand may have wound part of a drop-back before laying this rod.
	# It belongs to this cast, not the next rod taken into the hand.
	cast.kept["taken_up"] = float(kept_values.get("taken_up", 0.0))
	# By the time a rod is set on its stand the weight is down.
	cast.kept["sunk"] = 1.0
	for key in ["phase", "timer", "target", "start", "bob", "power", "bail_open", "drops"]:
		cast.set(key, kept_values[key])
	# The fish's time at the bait is still to come: one clock holds both here.
	if cast.phase == "wait" and cast.timer < 0.0:
		cast.timer -= float(cast.kept.get("coming", 0.0))
		cast.kept["coming"] = 0.0
	return cast


## The float's height as a fish brings the bait up under it.
static func lifted(at: float, rest := .03) -> float:
	return rest + .055 * smoothstep(0.0, .35, at) + sin(at * 5.0) * .012


## A fish that hooked itself while nobody came.
func on_the_hook() -> bool:
	return phase == "bite" and not dragged and float(kept.get("held_from", -1.0)) >= 0.0


func _held_tug() -> float:
	return Hooked.tug(timer - float(kept.held_from), float(kept.get("held_own", 0.0)))


func out() -> bool:
	return phase in ["wait", "bite"]


func _sits() -> Vector2:
	return RigShape.sits(str(kept.get("_cast_rig", "")), str(kept.get("_spot_place", "")))


## The actual cast, not a later change of the selected rig.
func bottom_weight() -> bool:
	return RigShape.kind(str(kept.get("_cast_rig", "")), str(kept.get("_spot_place", ""))) == RigShape.WEIGHT


## How hard the fish pulls at the rod now, signed for a floatless weight: a tap or two as it tries the
## bait, then a run every so often once it has it. The rod's nod, its bell and
## its alarm all come from this and from nothing else.
func tug() -> float:
	if on_the_hook():
		var lies := -.45 if drops and bottom_weight() else .05
		return lerpf(lies, 1.0, _held_tug())
	if bottom_weight():
		return TipBite.pull(kept.get("story"), timer, drops) if out() else 0.0
	if dragged and phase == "bite":
		# A fish has the trailing lure and holds against the drag.
		return .84 + .16 * absf(sin(timer * 9.0))
	var about := [target, int(kept.get("index", 0)), _bites]
	if about != _tapped_for: # Asked every frame, by the rod and by its bell.
		_tapped_for = about
		var story = kept.get("story")
		_taps = story.knocks.map(func(knock: Dictionary) -> float: return knock.from) if story != null else taps_of(about[0], about[1], about[2])
	return tug_at(phase, timer, drops, _taps)


## Whether this fish swims in and up with the bait instead of away: then the
## line drops slack, the tip springs back and the float lifts and lies over.
## About one bite in three; settled by the cast, so no dice are thrown.
static func drops_back(at: Vector3, fish: int, bites: int) -> bool:
	return fposmod(at.x * 3.137 + at.z * 1.717 + fish * .381 + bites * .618, 1.0) < .34


## The same for a cast in the hand, whose clock Angling keeps.
static func tug_at(at_phase: String, at: float, dropping := false, taps: Array = TAPS) -> float:
	if at_phase == "bite":
		var t := fmod(at, 1.7)
		if dropping: return .42 * smoothstep(0.0, .04, t) * (1.0 - smoothstep(.10, .26, t))
		return smoothstep(0.0, .10, t) * (1.0 - smoothstep(.55, 1.0, t)) * (.72 + .28 * sin(at * 26.0))
	if at_phase == "wait":
		for tap: float in taps:
			var since := at - tap
			if since > 0.0 and since < .22: return .34 * sin(PI * since / .22)
	return 0.0


func flown() -> float:
	return 1.0


## True on the step a fish takes the bait.
func tick(dt: float) -> bool:
	timer += dt
	match phase:
		"wait":
			if not bottom_weight(): bob.y = _sits().x + sin(timer * 3.0) * _sits().y
			if timer >= 0.0:
				var story = kept.get("story")
				if story != null and story.ends != story.TAKE:
					# It had what it wanted, or not: the rod says nothing of which.
					if story.ends == story.STRIP: _bare()
					else: _again(story)
					return false
				phase = "bite"
				timer = 0.0
				kept["held_from"] = -1.0
				_bites += 1
				# A newly acquired fish starts with its own slack, even if this
				# rod previously wound a fish tight before it was laid.
				if bottom_weight(): kept["taken_up"] = 0.0
				if story != null:
					drops = story.bottom_drops() if bottom_weight() else story.style == story.LIFT
				else: drops = drops_back(target, int(kept.get("index", 0)), _bites)
				return true
		"bite":
			if not bottom_weight(): bob.y = minf(lifted(timer, _sits().x), RigShape.highest(str(kept.get("_cast_rig", "")), str(kept.get("_spot_place", "")))) if drops else -.09 + sin(timer * 17.0) * .09
			if on_the_hook():
				if not bottom_weight(): bob.y = sin(timer * 3.0) * .02 - .012 - .42 * _held_tug()
				if timer - float(kept.held_from) > float(kept.get("held_for", 0.0)):
					phase = "wait"
					drops = false
					kept["held_from"] = -1.0
					_bare()
			elif timer > HOLDS: _left_alone()
	return false


func _left_alone() -> void:
	var story = kept.get("story")
	var dice: RandomNumberGenerator = kept.get("_hold_dice") if kept.get("_hold_dice") is RandomNumberGenerator else RandomNumberGenerator.new()
	var style: StringName = story.style if story != null else &"drag"
	var how := Hooked.HELD if not dragged and story != null else Hooked.BARE
	if how == Hooked.HELD:
		how = Hooked.left(style, str(kept.get("_cast_rig", "")) == "bottom", bail_open, 0.0, dice.randf(), dice.randf())
	if how == Hooked.HELD:
		kept["held_from"] = timer
		kept["held_for"] = Hooked.holds_for(dice.randf())
		kept["held_own"] = dice.randf()
		if bottom_weight():
			drops = dice.randf() < .6
			kept["taken_up"] = 0.0
		return
	phase = "wait"
	drops = false
	if how == Hooked.SPAT: _again(story)
	else: _bare()


## The bait is gone: nothing more comes to this hook.
func _bare() -> void:
	kept["robbed"] = true
	kept["story"] = null
	timer = NEVER


## It turned away and comes back to the same bait after a while; sooner to
## chummed water (no kept value is none).
func _again(story) -> void:
	var next = story.next(target)
	kept["story"] = next
	kept["_startled"] = int(kept.get("_startled", 0)) + 1
	_bites += 1
	timer = -randf_range(AGAIN.x, AGAIN.y) * (1.0 - .5 * float(kept.get("gathered", 0.0))) - next.lead


## What Angling takes back, with the clock as it stands now.
func give() -> Dictionary:
	for key in ["phase", "timer", "bob", "drops"]:
		kept[key] = get(key)
	return kept
