extends "res://tools/CheckedTree.gd"
## CI: (?m)^LONG_DOCK_RECOVERY: real cast, strike, supported walk, close landing and Q OK$
## Exercise the whole 13 m approach at Sanbit's R reset, not the usual pier-head
## cast. Only the fish's visit is seeded/shortened. Feet, fight, distance, net
## and result are driven by the same inputs and physics steps as the game.

const LAKE := preload("res://Lake.tscn")
const L := MOUSE_BUTTON_LEFT
const R := MOUSE_BUTTON_RIGHT
var lake
var f
var apron := false
var mask := 0
var fault := ""

func _initialize() -> void:
	run.call_deferred()

func need(ok: bool, label: String) -> bool:
	if not ok and fault.is_empty():
		fault = label
		printerr("LONG_DOCK_FAIL: ", label, " phase=", f.phase, " feet=", lake.p.position,
			" fish=", f.hook, " bank_m=", f._bank_m, " distance=", f.state.get("distance", -1))
	return ok

func key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func tap(code: Key) -> void:
	key(code, true)
	key(code, false)

func mouse(button: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new()
	var bit := MOUSE_BUTTON_MASK_LEFT if button == L else MOUSE_BUTTON_MASK_RIGHT
	mask = mask | bit if down else mask & ~bit
	e.button_index = button
	e.device = 0
	e.pressed = down
	e.button_mask = mask
	e.position = Vector2(root.size) * .5
	e.global_position = e.position
	root.push_input(e, true)

func ticks(n: int) -> void:
	for i in n: await physics_frame

func wait_phase(phase: String, n: int) -> bool:
	for i in n:
		if f.phase == phase: return true
		await physics_frame
	return f.phase == phase

func cast() -> bool:
	# Only a weight carries from the foot of the long dock to past its end.
	f.set_rig("bottom")
	if not f.bail_open: tap(KEY_V)
	mouse(L, true)
	await ticks(68 if apron else 52)
	mouse(L, false)
	if not need(f.phase == "flight" and f.target.z < 22.7, "release casts beyond the dock"): return false
	if not need(await wait_phase("wait", 220), "splash"): return false
	mouse(L, true)
	mouse(L, false)
	return need(f.phase == "wait" and not f.bail_open and not f.held, "first tap closes bail only")

func strike() -> bool:
	# Fix the take, not the outcome. Never set the hook, phase, player
	# transform, stamina, remaining line, bank position or physical reach.
	f.index = 5
	f._tell_bite(0)
	f.story.ends = f.FloatBite.TAKE
	f.coming = 0.0
	f.timer = -.02
	if not need(await wait_phase("bite", 100), "bite from wait"): return false
	# This is about the walk that follows, not about a line gone slack.
	f.drops = false
	while f.timer <= f.strike_window().x + .12: await physics_frame
	mouse(L, true)
	return need(f.phase == "fight" and f.held, "physical strike")

func exercise() -> bool:
	tap(KEY_R)
	await ticks(28)
	var origin: Vector3 = lake.p.position
	if not need(origin.distance_to(Vector3(0, .575, 36)) < .10 and lake.p.is_on_floor(), "start on reset pier"): return false
	if apron:
		# A legal cast from just behind the long pier, then one permitted
		# backstep on the line. No position assignments, shortcuts or R warp
		# after the initial reset.
		key(KEY_S, true)
		await ticks(140)
		key(KEY_S, false)
		await ticks(12)
		key(KEY_A, true)
		await ticks(24)
		key(KEY_A, false)
		await ticks(12)
		origin = lake.p.position
		if not need(origin.z > 43 and lake.w.shore(origin.x, origin.z) <= 6, "legal landward stance"): return false
	else:
		# Port from the reset spot: the old code fetched the fish through
		# the planks, even on runs where it eventually found a side bank.
		key(KEY_LEFT, true)
		await ticks(4)
		key(KEY_LEFT, false)
	if not await cast(): return false
	# A held crank can be released over water. Q (not that release) brings
	# the rig all the way home; no catch or involuntary recast.
	f.loose_line = 0.0 # HookedTrial winds up what the throw left slack.
	mouse(L, true)
	await ticks(8)
	var moved: bool = f.phase == "retrieve" and f.brought_in() > 0
	mouse(L, false)
	if not need(moved and not f.held and f.phase == "wait", "manual winding stops on release"): return false
	tap(KEY_Q)
	if not need(await wait_phase("idle", 600) and lake.pending.is_empty(), "explicit Q retrieves safely"): return false
	await ticks(30)
	if not await cast(): return false
	if not await strike(): return false
	tap(KEY_Q)
	if not need(f.phase == "fight" and f.held, "short Q does not interrupt the fight"): return false
	key(KEY_Q, true)
	var cut_clock:=Time.get_ticks_usec()
	while Time.get_ticks_usec()-cut_clock<860000: await physics_frame
	key(KEY_Q, false)
	mouse(L, false)
	await ticks(3)
	if not need(f.phase == "idle" and f.state.get("result") == "line_cut" and not f.held and not f.pulling and lake.pending.is_empty(),
			"held Q cuts without catching; stale release stays idle"): return false
	if not need(f.equipment.rows[lake.camp.hand][2] == 1.0, "cut wears only the leader"): return false
	f.equipment.service(lake.camp.hand,2,true)
	if not await cast(): return false
	if apron:
		key(KEY_S, true)
		await ticks(52)
		key(KEY_S, false)
		await ticks(10)
		var backstep: float = lake.p.position.distance_to(origin)
		if not need(backstep > 1.1 and backstep <= lake.p.CAST_RADIUS + .001, "real on-line backstep stays leashed"): return false
	if not await strike(): return false
	# Landing.follow replaces f.hook with its presentation point on the specimen
	# during both fight and land; Angling's own anchor is f.bob.
	var before: Vector3 = f.bob
	var closest: float = 1000.0
	var low: float = INF
	var high: float = -INF
	var empty_ticks := 0
	var refused_ticks := 0
	for i in 60 * 180:
		if f.phase != "fight": break
		before = f.bob
		closest = minf(closest, origin.distance_to(before))
		low = minf(low, float(f.state.tension))
		high = maxf(high, float(f.state.tension))
		if float(f.state.distance)*f._per_unit() <= f._bank_m: refused_ticks += 1
		if float(f.state.distance) < .01: empty_ticks += 1
		if empty_ticks >= 900: break
		await physics_frame
	print("DOCK_FIGHT bank_m=", f._bank_m, " phase=", f.phase, " nearest=", closest,
		" tension=", Vector2(low, high), " declined_bank_ticks=", refused_ticks, " zero_ticks=", empty_ticks, " end=", f.hook)
	if not need(f.phase == "land", "held reel reaches a real water anchor, not an endless fight"):
		key(KEY_W, true)
		await ticks(150)
		key(KEY_W, false)
		print("DOCK_STALL_W travel=", origin.distance_to(lake.p.position), " feet=", lake.p.position, " phase=", f.phase)
		lake._reset_hand()
		f.cancel()
		mouse(L, false)
		print("DOCK cleanup after stalled fight: ", f.phase, " pending=", lake.pending)
		return false
	if not need(f._bank_m > 9.0 and not f.in_reach and before.distance_to(f.bob) < .45
			and high - low > 1 and refused_ticks == 0 and not lake.w.cast_blocked(f.bank_at), "outboard water, tension, no snap"): return false
	tap(KEY_SPACE)
	if not need(f.net_in < 0 and f.netted < 0 and lake.pending.is_empty(), "no net across the pier"): return false
	var wet_anchor: Vector3 = f.bank_at
	if apron:
		key(KEY_D, true)
		await ticks(48)
		key(KEY_D, false)
		await ticks(12)
	else:
		key(KEY_RIGHT, true)
		await ticks(4)
		key(KEY_RIGHT, false)
	key(KEY_W, true)
	var max_step := 0.0
	var last: Vector3 = lake.p.position
	for i in 850:
		await physics_frame
		var feet: Vector3 = lake.p.position
		max_step = maxf(max_step, last.distance_to(feet))
		last = feet
		if not need(lake.p._supported_at(feet) and absf(feet.x) < .1, "real supported W approach"): break
		if not need(not lake.w.cast_blocked(f.hook) and lake.w.height(f.hook.x, f.hook.z) < -.08,
				"the fish stays in open water as the angler walks"): break
		if feet.z <= (23.18 if apron else 23.38): break
	key(KEY_W, false)
	await ticks(5)
	print("DOCK_W from=", origin, " to=", lake.p.position, " max_step=", max_step,
		" anchor=", f.bank_at, " gap=", f.gap, " cm=", f.hooked_cm, " net=", f.needs_net())
	if not need(fault.is_empty() and origin.z - lake.p.position.z > 11 and max_step < .045
			and f.phase == "land" and f.in_reach and f.bank_at.distance_to(wet_anchor) < .01,
			"walk beyond cast leash; the fish is not dragged through the pier"): return false
	for i in 1200:
		if f.phase != "land": break
		if f._within_hand(f.needs_net()) and not f.kicking:
			if f.needs_net(): tap(KEY_SPACE)
			elif not f.pulling: mouse(R, true)
		await physics_frame
	mouse(R, false)
	mouse(L, false)
	return need(lake.screen in ["lift", "result"] and f.phase == "idle" and not lake.pending.is_empty(),
		"caught only by close rod/net after walking")

func outing(from_apron: bool) -> bool:
	apron = from_apron
	mask = 0
	fault = ""
	var folder := DirAccess.create_temp("long-dock-XXXXXX")
	lake = LAKE.instantiate()
	lake._shop_profile_dir = folder.get_current_dir()
	lake.save_path = lake._shop_profile_dir.path_join("save.json")
	lake.aquarium_save_path = lake._shop_profile_dir.path_join("decor.json")
	root.add_child(lake)
	f = lake.f
	await process_frame
	seed(11)
	lake.menu("play")
	lake.pointer.mode = "locked"
	var pass_all := await exercise()
	key(KEY_W, false)
	lake.free()
	return pass_all

func run() -> void:
	var pier_ok := await outing(false)
	var apron_ok := await outing(true)
	var pass_all := pier_ok and apron_ok
	if pass_all: print("LONG_DOCK_RECOVERY: real cast, strike, supported walk, close landing and Q OK")
	quit(0 if pass_all else 1)
