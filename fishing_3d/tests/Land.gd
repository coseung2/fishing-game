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


static func _walking_key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


static func _reel_button(game, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	game._input(event)


## Only the high quay regressions need to replay the real player route. The
## generic helper above places the capsule after a small support ray; it
## neither slides nor takes the same route as the player on the Jeju rim.
## Here walking/steering is ordinary input, and the net is Space. Never
## write feet, reach, fish, tension or terrain while following the route.
static func finish_high_quay(game, sidestep := 0.0, replay_kick := false) -> bool:
	var f = game.f
	if f.phase != 'land' or not f.needs_net() or not is_equal_approx(f.hooked_cm, 58.0):
		return false
	print('COASTAL_SEED ', game.map_id, ' appearance=', f.appearance_seed)
	var player = game.p
	var start: Vector3 = player.global_position
	var right: Vector3 = player.global_basis.x
	var ahead: Vector3 = -player.global_basis.z
	var keys: Array[Key] = [KEY_W, KEY_A, KEY_S, KEY_D]
	var held: Array[Key] = []
	var was_automatic: bool = game.is_physics_processing()
	game.set_physics_process(false) # exactly one game tick per awaited physics frame
	_reel_button(game, true)
	_reel_button(game, false) # an ordinary release before the approach
	var winding := false
	var alongside := sidestep <= 0.0
	var detour := 0
	var in_net := false
	var kicked_net := false
	var off_floor_recovery := 0
	var retreat_from := Vector3.INF
	var retreat_returned := false
	var recovered_input := false
	var retreat_dist := 0.0
	var physically_supported_walk := 0.0
	var lost_floor := false
	var geometry := Vector2.INF
	var supported := false
	var max_step := 0.0
	var walk_distance := 0.0
	# A safe detour and a natural kick can take longer than 17 seconds
	# on Jeju's high rim. Keep this within the generic 60-second cap.
	for tick in range(2400 if sidestep > 0.0 else 1020):
		if game.screen != 'play' or f.phase != 'land':
			break
		await game.get_tree().physics_frame
		var foot: Vector3 = player.global_position
		var ready: bool = f._within_hand(true)
		var want: Array[Key] = []
		var check_retreat := replay_kick and kicked_net and not retreat_returned
		# The live fish can choose another water edge while the player
		# approaches. One inland detour to the next exposed ledge is a
		# real fallback, not a teleport or a grant of additional reach.
		if sidestep > 0.0 and not check_retreat and tick >= 480 and detour == 0 and not in_net and not ready and f.net_in < 0.0:
			print('COASTAL_STALL ', game.map_id, ' feet=', foot, ' bank=', f.bank_at,
				' gap=', f.gap, ' near=', f.in_reach, ' within=', ready,
				' floor=', player.is_on_floor(), ' support=', player._supported_at(foot),
				' velocity=', player.velocity, ' blocked_keys=', player.wait_for_keys, ' kicked_net=', kicked_net)
			detour = 1
		if not in_net and not ready and f.net_in < 0.0:
			if sidestep > 0.0:
				var offset := foot - start
				if detour == 1 and offset.dot(ahead) <= 1.0:
					detour = 2
				if detour == 2 and offset.dot(right) >= 3.2:
					detour = 3
				match detour:
					1: want = [KEY_S]
					2: want = [KEY_D]
					3:
						if not f.in_reach: want = [KEY_W]
					_:
						# Stay on the shelf while stepping right, then
						# approach the water rather than chase the low rim.
						alongside = alongside or offset.dot(right) >= sidestep
						if not f.in_reach: want = [KEY_W if alongside else KEY_D]
			elif not f.in_reach:
				var direction: Vector3 = (f.bank_at - foot) * Vector3(1, 0, 1)
				var local: Vector3 = player.global_basis.inverse() * direction.normalized()
				if absf(local.x) > .32:
					want.append(KEY_D if local.x > 0.0 else KEY_A)
				if absf(local.z) > .32:
					want.append(KEY_S if local.z > 0.0 else KEY_W)
		if check_retreat:
			# After an actual kick, step back by 30 cm, then toward the
			# shelf again. No scripted feet or floor flags.
			var inland := (retreat_from - foot).dot(ahead)
			retreat_dist = maxf(retreat_dist, inland)
			retreat_returned = retreat_dist >= .30 and inland <= .065
			want.clear()
			if not retreat_returned:
				want.append(KEY_W if retreat_dist >= .30 else KEY_S)
		for key in keys:
			if (key in held) != (key in want):
				_walking_key(key, key in want)
		held = want
		var want_wind: bool = not check_retreat and detour not in [1, 2] and f.in_reach and not ready and f.net_in < 0.0 and f.netted < 0.0
		if want_wind != winding:
			_reel_button(game, want_wind)
			winding = want_wind
		# In the targeted replay, dip the net near the end of a rest to
		# reproduce a kick instead of gambling on the fish's private RNG.
		# Read the current rest only; all state transitions are still live.
		var net_timing: bool = not replay_kick or (kicked_net and retreat_returned) or (not kicked_net and f._mood <= .18)
		if net_timing and ready and not f.kicking and f.net_in < 0.0 and f.netted < 0.0:
			var fish: Vector3 = f.bank_at + f.bank_away * f.gap
			var planar := Vector2(fish.x - foot.x, fish.z - foot.z).length()
			var direct := Vector2(planar, foot.y + .85 - fish.y).length()
			var ground: bool = player._supported_at(foot, true)
			_walking_key(KEY_SPACE, true)
			_walking_key(KEY_SPACE, false)
			if f.net_in >= 0.0:
				geometry = Vector2(planar, direct)
				supported = ground
		var net_started: bool = f.net_in >= 0.0
		var floor_before: bool = player.is_on_floor()
		var retreat: bool = KEY_S in held and Input.is_physical_key_pressed(KEY_S)
		var support_before: bool = retreat and player._supported_at(foot, true)
		game._physics_process(DT)
		if net_started and f.net_in < 0.0 and f.netted < 0.0 and f.kicking:
			if not kicked_net:
				retreat_from = player.global_position
			kicked_net = true
			print('COASTAL_NET_KICK ', game.map_id, ' tick=', tick, ' feet=', foot,
				' floor=', floor_before, ' support=', player._supported_at(foot), ' gap=', f.gap)
		var after: Vector3 = player.global_position
		var horizontal := Vector2(after.x - foot.x, after.z - foot.z).length()
		if kicked_net and retreat and not floor_before and support_before:
			if off_floor_recovery == 0 or (not recovered_input and horizontal > .002):
				print('COASTAL_RETREAT ', game.map_id, ' tick=', tick, ' from=', foot,
					' to=', after, ' horizontal=', horizontal, ' floor_after=', player.is_on_floor(),
					' velocity=', player.velocity, ' S=', retreat)
			off_floor_recovery += 1
			recovered_input = recovered_input or horizontal > .002
		lost_floor = lost_floor or (floor_before and not player.is_on_floor())
		if floor_before and player.is_on_floor() and player._supported_at(after, true):
			physically_supported_walk += horizontal
		max_step = maxf(max_step, horizontal)
		walk_distance += horizontal
		in_net = in_net or f.netted >= 0.0
	for key in held:
		_walking_key(key, false)
	if winding:
		_reel_button(game, false)
	game.set_physics_process(was_automatic)
	var legal_net: bool = (geometry.x <= f.NET_REACH + .00001 and geometry.y <= f.POLE_M + .00001) or (geometry.x <= f.HIGH_REACH + .00001 and geometry.y <= f.LONG_POLE_M + .00001)
	var landed: bool = game.screen in ['lift', 'result'] and f.phase == 'idle'
	print('COASTAL_WALKER ', game.map_id, ' net=', in_net, ' supported=', supported,
		' feet=', player.global_position, ' walk=', walk_distance, ' max_step=', max_step,
		' planar=', geometry.x, ' direct=', geometry.y, ' landed=', landed, ' detour=', detour,
		' bank=', f.bank_at, ' gap=', f.gap, ' near=', f.in_reach,
		' kicked_net=', kicked_net, ' retreat_off_floor=', off_floor_recovery,
		' recovered_input=', recovered_input, ' retreat_m=', retreat_dist, ' returned=', retreat_returned)
	print('COASTAL_SUPPORT ',game.map_id,' floor_loss=',lost_floor,' grounded_walk=',physically_supported_walk)
	var recovery_ok := not replay_kick or (kicked_net and retreat_returned and not lost_floor and physically_supported_walk >= .30)
	return recovery_ok and landed and in_net and supported and legal_net and max_step < .10 and (sidestep <= 0.0 or walk_distance >= sidestep)
