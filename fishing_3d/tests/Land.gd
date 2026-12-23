extends RefCounted
## Small helpers for tests that fish through the game's own states: bring a
## float in, get a bite, open the strike window, and finish a fish at the bank
## with the rod (a light one) or the net (a heavy one). Not a trial itself.

const DT := 1.0 / 60.0


## Puts a float that is waiting on a deterministic take, near enough to bite.
static func bite_soon(f) -> void:
	if f.phase != 'wait' or f.story == null:
		return
	f.story.ends = f.FloatBite.TAKE
	f.coming = 0.0
	f.timer = minf(f.timer, -0.02)


## Lets the strike window open so a press sets the hook rather than coming back
## empty. Only moves the bite's clock forward within the bite.
static func strike_ready(f, margin := 0.01) -> void:
	if f.phase != 'bite':
		return
	var lo: float = f.strike_window().x
	if f.timer < lo + margin:
		f.timer = lo + margin


## Actions for one step of the bank stage: wind a kicked-out fish back, net a
## heavy one, or lift a light one with the rod.
static func _step(f) -> StringName:
	if f.gap > f.WITHIN:
		return &'wind'
	if f.net_in >= 0.0 or f.netted >= 0.0 or f.reached >= 0.0:
		return &'wait'
	if f.needs_net():
		return &'wait' if f.kicking else &'net'
	return &'lift'


## Drives a fish in 'land' to the hand or the net. Returns true once it is
## landed (or no longer at the bank).
static func finish(f, player = null, world = null, dt := DT, max_s := 60.0) -> bool:
	var steps := 0
	while f.phase == 'land' and steps * dt < max_s:
		var act: StringName = _step(f)
		f.held = act == &'wind' and not f.bail_open
		if act == &'wind' and f.bail_open:
			f.bail_open = false
			f.held = true
		f.pulling = act == &'lift' or f.held
		if act == &'net':
			f.held = false
			f.pulling = false
			f.use_net()
		f.tick(dt, player, null, world)
		steps += 1
	f.held = false
	f.pulling = false
	return f.phase != 'land'
