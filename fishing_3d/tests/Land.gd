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
	if f.gap > f.WITHIN or (f.gap>0.001 and not f._within_hand()):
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
static func step_to_edge(f, player, dt: float, detour:=Vector3.ZERO) -> bool:
	if f.in_reach or not player is CharacterBody3D or not player.is_inside_tree(): return false
	var foot: Vector3 = player.global_position
	var dest: Vector3 = f.bank_at
	dest.y = foot.y
	var forward:=foot.direction_to(dest) if detour==Vector3.ZERO else detour
	if forward.is_zero_approx(): return false
	# A straight walk from a ledge can hit its retaining stones/rails.
	# Try a supported step along the edge, just as a player can sidestep.
	for angle:float in [0.,-32.,32.,-62.,62.,-88.,88.]:
		var delta:=forward.rotated(Vector3.UP,deg_to_rad(angle))*minf(1.55*dt,foot.distance_to(dest))
		var to:=foot+delta
		var ray:=PhysicsRayQueryParameters3D.create(to+Vector3.UP*.19,to-Vector3.UP*.23)
		ray.exclude=[player.get_rid()]
		var hit:Dictionary=player.get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty() or hit.normal.y<cos(player.floor_max_angle) or hit.position.y<minf(0.0,.04-player.wade): continue
		to.y=hit.position.y+.005
		if player.test_move(player.global_transform,Vector3(delta.x,maxf(.0,to.y-foot.y),delta.z)): continue
		player.global_position=to
		return true
	return false


## Drives a fish in 'land' to the hand or the net. True only when it was landed;
## a forced rod lift of a fish too heavy for it parts the leader and is false.
## `use_net` false keeps the rod in hand for a fish that needs the net.
static func finish(f, player = null, world = null, dt := DT, max_s := 60.0, use_net := true) -> bool:
	var steps := 0
	var previous:=Vector3.INF
	var detour:=Vector3.ZERO
	var left:=0.0
	var watch:=0.0
	var turns:=0
	while f.phase == 'land' and steps * dt < max_s:
		if not f.in_reach and player is CharacterBody3D:
			var feet:Vector3=player.global_position
			watch-=dt
			if left<=0.0 and watch<=0.0:
				if previous.is_finite() and feet.distance_to(previous)<.16:
					# A parapet blocks a straight approach. Follow it briefly
					# instead of steering into the same corner every tick.
					var bearing:Vector3=(f.bank_at-feet)*Vector3(1,0,1)
					detour=bearing.normalized().rotated(Vector3.UP,PI/2.0 if turns%2==0 else -PI/2.0)
					left=minf(4.0,1.1+.85*turns)
					turns+=1
				previous=feet
				watch=.55
			step_to_edge(f,player,dt,detour if left>0.0 else Vector3.ZERO)
			left-=dt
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
	if f.phase=='land': print("BANK_TIMEOUT ", f._spot_place, " foot=",player.global_position if player is Node3D else null," goal=",f.bank_at," fish=",f.hook," near=",f.in_reach," gap=",f.gap," hand=",f._within_hand())
	return f.phase == 'idle' and str(f.state.get('result', '')) == ''
