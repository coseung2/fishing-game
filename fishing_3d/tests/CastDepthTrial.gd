extends "res://tools/CheckedTree.gd"
## CI: (?m)^Cast depth: 36 checks, 0 failures$
## Headless after project import: --script tests/CastDepthTrial.gd
## Real input dispatch and stock physics through splash; named fixture poses are not a route test.

const LAKE := preload("res://Lake.tscn")
const BiteModel := preload("res://scripts/fishing/BiteModel.gd")
const Rigs := preload("res://scripts/fishing/Rigs.gd")
const Styles := preload("res://scripts/fishing/Styles.gd")
const DT := 1.0 / 60.0
const RNG_PROBE := 92146
var lake: Node
var caption: Label
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, context: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("CAST_DEPTH_FAIL: ", context)

func mouse(down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.position = Vector2(root.size) * 0.5
	event.global_position = event.position
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(event, true)

func tap(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event, true)

func enter() -> void:
	mouse(true)
	mouse(false)

func hidden() -> bool:
	lake.hud._process(0.0)
	return not caption.is_visible_in_tree() and caption.text.is_empty()

func cast(ticks: int) -> void:
	mouse(true)
	check(lake.f.phase == "charge" and hidden(), "no depth during charge")
	# Charge is elapsed time only; keep the documented stance and power exact.
	lake.f.tick(ticks * DT, lake.p)
	mouse(false)

func await_splash() -> void:
	lake.set_physics_process(true)
	for _frame in 180:
		if lake.f.phase != "flight":
			break
		await physics_frame
	lake.set_physics_process(false)
	lake.hud._process(0.0)

## The pool this cast draws from: place weights, the bait, the spot it landed
## in and the rig on the line (Angling._species_pool's own conditions).
func expected_pool(kind: String) -> Array:
	var f = lake.f
	var conditions: Dictionary = f.bite_conditions.duplicate()
	conditions.merge(f.spot_conditions, true)
	conditions.merge(Rigs.conditions(f.rig), true)
	if conditions.get("spot", "") == "shallows": conditions.erase("column")
	var style := Styles.condition(str(lake.w.get("place_id")), conditions)
	if not style.is_empty(): conditions["style"] = style
	return BiteModel.pool(BiteModel.odds(f.catalog, f.species_weights, kind, conditions, f._bite_traits))


func accepted_cast(ticks: int, kind: String, description: String) -> float:
	cast(ticks)
	# The dock cast reads its spot now, so the draw follows the pool it landed in.
	var pool: Array = expected_pool(kind)
	seed(RNG_PROBE)
	var f = lake.f
	var quiet: float = f.EMPTY_WATER if f.Schools.enabled(f._spot_place) and not f.spot_conditions.has('school') else 1.0
	var gathered_before: float = 0.0
	if f._spot_place in f.Groundbait.PLACES and f._cast_rig != 'lure':
		gathered_before = f.ground.gathered(f.target)
	var expected_wait: float
	if f.learning():
		expected_wait = randf_range(6.0, 10.0)
	elif f._spot_place in f.Groundbait.PLACES:
		if f._cast_rig == 'bottom':
			var hour := str(f.bite_conditions.get('time', 'day'))
			expected_wait = randf_range(20.0, 48.0) * (1.0 - .6 * gathered_before) * float(f.BOTTOM_WAIT_TIME.get(hour, 1.0)) * quiet
		else:
			expected_wait = randf_range(11.0, 34.0) * (1.0 - .35 * gathered_before) * quiet
	else:
		expected_wait = randf_range(11.0, 34.0) * quiet
	var expected_index: int = pool.pick_random()
	var following_draw := randf()
	seed(RNG_PROBE)
	check(lake.f.phase == "flight" and hidden(), description + ": no depth in flight")
	await await_splash()
	var target: Vector3 = lake.f.target
	var measured: float = -lake.w.height(target.x, target.z)
	var centered: bool = absf(caption.get_rect().get_center().x - lake.hud.size.x * 0.5) < 1.0
	check(lake.f.phase == "wait" and lake.ring_at.is_equal_approx(target) and lake.ring_time == 0.0,
		description + ": real splash")
	check(measured >= 0.12 and is_equal_approx(lake.f.cast_depth_m, measured)
		and caption.is_visible_in_tree() and centered and caption.text == "찌 아래 수심 약 %.1f m" % measured,
		description + ": estimate visible from actual splash coordinate")
	check(lake.f.index == expected_index and is_equal_approx(lake.f.timer, -expected_wait)
		and randf() == following_draw, description + ": existing bite timing and species RNG")
	return measured

## The game's own draw: every species once, twice when it likes the bait.
## Read from the catalog so a new species needs no edit here.
func tickets(kind: String) -> Array:
	var table := []
	# Rows the place leaves out (other places' fish) never bite here.
	var place: Array = lake.f.species_weights
	for i in lake.f.catalog.size():
		var share: int = 1 if place.is_empty() else (int(place[i]) if i < place.size() else 0)
		for n in share:
			table.append(i)
		if kind in lake.f.catalog[i].baits:
			for n in share:
				table.append(i)
	return table

func exercise() -> void:
	check(lake.screen == "intro" and hidden(), "intro does not display a measurement")
	enter()
	check(lake.screen == "play" and lake.f.phase == "idle" and hidden(), "no cast/depth on entry")
	tap(KEY_V)
	await accepted_cast(36, "worm", "stock intro stance")
	var text_before := caption.text
	tap(KEY_ESCAPE)
	check(lake.screen == "pause" and hidden(), "pause hides measurement")
	enter()
	lake.hud._process(0.0)
	check(lake.screen == "play" and lake.f.phase == "wait" and caption.text == text_before
		and caption.is_visible_in_tree(), "resume retains estimated depth for the same cast")

	# Advance the remaining original wait through the real bite handler.
	if lake.f.story != null: lake.f.story.ends = lake.f.FloatBite.TAKE
	lake.f.tick(-lake.f.timer + DT, lake.p)
	check(lake.f.phase == "bite" and caption.is_visible_in_tree() and caption.text == text_before,
		"depth stays on screen through the bite, unchanged")
	lake.f.timer = maxf(lake.f.timer, lake.f.strike_window().x + 0.01)
	# The first press on the cast's still-open bail only latches it; depth
	# belongs to the same bite until a new press actually sets the hook.
	mouse(true)
	check(lake.f.phase == "bite" and not lake.f.bail_open and not lake.f.held
		and caption.is_visible_in_tree() and caption.text == text_before,
		"first LMB closes only; depth stays with its bite")
	mouse(false)
	mouse(true)
	var state: Dictionary = lake.f.state
	check(lake.f.phase == "fight" and not state.has("bottom_depth") and state.get("fish_depth") == 0.8
		and state.get("bait_depth") == 0.65 and hidden(), "fight inputs unchanged")
	mouse(false)
	lake._reset_hand()
	lake.f.cancel()
	check(lake.f.phase == "idle" and lake.f.cast_depth_m == 0.0 and hidden(), "cancel clears the measurement")

	tap(KEY_R)
	tap(KEY_B)
	var shrimp_at: int = lake.tackle_bench.options().find_custom(func(one: Dictionary) -> bool: return one.id == "shrimp")
	check(lake.screen == "gear" and lake.f.bait == 0 and shrimp_at >= 0 and hidden(),
		"B opens the bait cell without changing bait or showing stale depth")
	var got_shrimp: bool = lake.tackle_bench.choose_index(shrimp_at)
	tap(KEY_B)
	check(got_shrimp and lake.screen == "play" and lake.f.bait == 1 and hidden(),
		"picking shrimp returns to the water with no stale depth")
	if not lake.f.bail_open: tap(KEY_V)
	var shallow: float = await accepted_cast(1, "shrimp", "dock reset short cast")
	check(lake.f.phase == "wait" and caption.is_visible_in_tree() and not lake.message.is_visible_in_tree(),
		"no toast shows its backing Label while the float waits")
	tap(KEY_Q)
	tap(KEY_R)
	if not lake.f.bail_open: tap(KEY_V)
	var deep: float = await accepted_cast(81, "shrimp", "dock reset full cast")
	check(shallow > 3.0 and shallow < 3.7 and deep > shallow + .25 and deep < 4.3,
		"the exact centerline bed gives a distinct near/deep estimate")
	tap(KEY_Q)
	tap(KEY_R)
	if not lake.f.bail_open: tap(KEY_V)

	# Landward end of the same dry deck: a very short cast reaches submerged terrain
	# under the deck. The stock under-pier guard, not dry land, rejects it.
	lake.p.position = Vector3(0.0, 0.65, 38.2)
	cast(1)
	var target: Vector3 = lake.f.target
	check(absf(target.x) < 1.6 and target.z > 22.7
		and lake.w.height(target.x, target.z) <= -0.12 and lake.w.shore(0.0, 38.2) <= 6.0,
		"under-pier fixture is wet, in range, and falls in the protected strip")
	check(lake.f.phase == "idle" and not lake.f.held and lake.f.cast_depth_m == 0.0 and hidden(),
		"under-pier cast stays rejected with no measurement")
	# Face the flattened lodge bank from the deck. This is an exact dry target
	# outside the protected strip; no procedural-noise assumption is needed.
	# From the landward half, so that no water lies on the way there: a long
	# cast now comes down in the last water before the far bank.
	lake.p.position = Vector3(0.31, 0.62, 38.2)
	lake.p.rotation.y = PI * 0.90
	cast(31) # 7 m
	target = lake.f.target
	check(absf(target.x) > 1.6 and is_equal_approx(lake.w.height(target.x, target.z), 0.57),
		"flattened dry bank outside the under-pier strip")
	check(lake.f.phase == "idle" and lake.f.cast_depth_m == 0.0 and hidden(),
		"dry cast stays rejected with no measurement")
	check(lake.records.is_empty() and not FileAccess.file_exists(lake.save_path),
		"cast estimates do not create a journal")

func run() -> void:
	if DisplayServer.get_name() != "headless":
		printerr("Run CastDepthTrial with --headless --audio-driver Dummy.")
		quit(2)
		return
	var folder := "user://cast-depth-trial-" + Crypto.new().generate_random_bytes(12).hex_encode()
	if DirAccess.dir_exists_absolute(folder) or DirAccess.make_dir_absolute(folder) != OK:
		quit(2)
		return
	lake = LAKE.instantiate()
	lake.save_path = folder.path_join("journal.json")
	root.add_child(lake)
	lake.set_process(false)
	lake.set_physics_process(false)
	lake.landing.set_process(false)
	await process_frame
	# Schools and the hook lean the draw and the wait (HooksTrial); here the cast alone is measured.
	lake.f.schools.stations.clear()
	caption = lake.hud.get("depth_label") as Label
	var has_caption := caption != null
	check(has_caption, "stock HUD has depth readout")
	if has_caption:
		await exercise()
	lake.free()
	check(DirAccess.remove_absolute(folder) == OK, "isolated unused test folder removed")
	if has_caption and checks != 36:
		failures += 1
		printerr("CAST_DEPTH_FAIL: incomplete exercise")
	print("Cast depth: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
