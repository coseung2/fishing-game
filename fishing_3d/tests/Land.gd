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
	f.timer = maxf(f.timer, -0.02)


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
static func _step(f, use_net: bool) -> StringName:
	if f.gap > f.WITHIN:
		return &'wind'
	if f.net_in >= 0.0 or f.netted >= 0.0 or f.reached >= 0.0:
		return &'wait'
	if f.needs_net():
		if not use_net or f.kicking:
			return &'lift' if not use_net else &'wait'
		return &'net'
	return &'lift'


## Standalone controller replays have no physical keyboard. Walk the last
## metres of valid bank in small capsule-tested steps rather than moving
## the fish, granting reach, or allowing the net to stretch.
static func step_to_edge(f, player, dt: float) -> bool:
	if f.in_reach or not player is CharacterBody3D or not player.is_inside_tree(): return false
	var foot: Vector3 = player.global_position
	var dest: Vector3 = f.bank_at
	dest.y = foot.y
	var delta := foot.direction_to(dest) * minf(1.55 * dt, foot.distance_to(dest))
	if delta.is_zero_approx(): return false
	var to := foot + delta
	var ray := PhysicsRayQueryParameters3D.create(to + Vector3.UP * .19, to - Vector3.UP * .23)
	ray.exclude = [player.get_rid()]
	var hit:Dictionary = player.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty() or hit.normal.y < cos(player.floor_max_angle) or hit.position.y < minf(0.0,.04-player.wade): return false
	to.y = hit.position.y + .005
	if player.test_move(player.global_transform, Vector3(delta.x, maxf(.0,to.y-foot.y), delta.z)): return false
	player.global_position = to
	return true


## Drives a fish in 'land' to the hand or the net. True only when it was landed;
## a forced rod lift of a fish too heavy for it parts the leader and is false.
## `use_net` false keeps the rod in hand for a fish that needs the net.
static func finish(f, player = null, world = null, dt := DT, max_s := 60.0, use_net := true) -> bool:
	var steps := 0
	while f.phase == 'land' and steps * dt < max_s:
		step_to_edge(f, player, dt)
		var act: StringName = _step(f, use_net)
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
	return f.phase == 'idle' and str(f.state.get('result', '')) == ''
