extends "res://tools/CheckedTree.gd"
## CI: (?m)^Minnow bait: 449 checks, 0 failures$
## Run after importing: godot --headless --audio-driver Dummy --path fishing_3d --script tests/MinnowBaitTrial.gd
## Real viewport events, stock accepted casts and fishing code. No injected catch or species.
## Each bait's first cast uses the Lake physics loop; the remaining flights advance in one tick.

const LAKE := preload("res://Lake.tscn")
const BiteModel := preload("res://scripts/fishing/BiteModel.gd")
const Rigs := preload("res://scripts/fishing/Rigs.gd")
const Styles := preload("res://scripts/fishing/Styles.gd")
const DT := 1.0 / 60.0
const ROW := '[{"id":1,"cm":39.2,"grams":900,"place":"bag"}]\n'
var lake: Node
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, context: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("MINNOW_FAIL: ", context)

func key(code: Key, down: bool, repeat := false, ctrl := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	event.echo = repeat
	event.ctrl_pressed = ctrl
	root.push_input(event, true)

func tap(code: Key) -> void:
	key(code, true)
	key(code, false)

func mouse(down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.position = Vector2(root.size) * 0.5
	event.global_position = event.position
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(event, true)

func enter() -> void:
	if lake.screen == "book":
		tap(KEY_ENTER)
		return
	mouse(true)
	mouse(false)

func equipped(base: int, special: bool) -> bool:
	return lake.f.bait == base and (lake.f.get("minnow_equipped") == true) == special

func fence(phase: String, base: int, special: bool) -> void:
	for code in [KEY_N, KEY_B]:
		tap(code)
		if phase in ["wait", "bite"]:
			var was_open: bool = lake.screen == "gear" and lake.tackle_bench.picked == 6 and lake.f.phase == phase and equipped(base, special)
			var refused: bool = not lake.tackle_bench.choose_index(0) and equipped(base, special)
			tap(code)
			check(was_open and refused and lake.screen == "play" and lake.f.phase == phase and equipped(base, special), phase + " only looks at the bait cell")
		else:
			check(lake.screen == "play" and lake.f.phase == phase and equipped(base, special), phase + " blocks bait switching")

## Opens the bait cell with the key, picks one there and goes back with it again.
func select_bait(code: Key, id: String) -> void:
	tap(code)
	var at: int = lake.tackle_bench.options().find_custom(func(one: Dictionary) -> bool: return one.id == id)
	if at >= 0: lake.tackle_bench.choose_index(at)
	tap(code)

func switch_checks() -> void:
	tap(KEY_N)
	check(lake.screen == "intro" and equipped(0, false) and lake.hint.text.contains("B 미끼 고르기"), "intro")
	enter()
	check(lake.screen == "play" and lake.f.phase == "idle" and equipped(0, false), "start on worm")
	seed(4711)
	var untouched := randi()
	seed(4711)
	key(KEY_N, true, false, true)
	key(KEY_N, false)
	check(equipped(0, false), "Ctrl+N is not bait input")
	key(KEY_N, true)
	check(lake.screen == "gear" and lake.tackle_bench.picked == 6 and equipped(0, false), "N opens the bait cell without changing bait")
	lake.expire = 1.0
	key(KEY_N, true, true)
	key(KEY_N, false)
	check(equipped(0, false) and lake.tackle_bench.picked == 6 and lake.expire == 1.0, "repeat and up ignored")
	var minnow_at: int = lake.tackle_bench.options().find_custom(func(one: Dictionary) -> bool: return one.id == "minnow")
	check(minnow_at >= 0 and lake.tackle_bench.choose_index(minnow_at) and equipped(0, true), "N's list puts the live fish on")
	tap(KEY_N)
	check(lake.screen == "play" and equipped(0, true) and lake.expire == 1.0, "the same N goes back without a water toast")
	tap(KEY_N)
	var worm_at: int = lake.tackle_bench.options().find_custom(func(one: Dictionary) -> bool: return one.id == "worm")
	check(worm_at >= 0 and lake.tackle_bench.choose_index(worm_at) and equipped(0, false), "the list restores the worm")
	tap(KEY_N)
	check(lake.screen == "play" and equipped(0, false), "and goes back to the water")
	tap(KEY_J)
	tap(KEY_N)
	check(lake.screen == "book" and equipped(0, false), "book ignores N")
	enter()
	tap(KEY_ESCAPE)
	tap(KEY_N)
	check(lake.screen == "pause" and equipped(0, false), "pause ignores N")
	enter()
	tap(KEY_B)
	var shrimp_at: int = lake.tackle_bench.options().find_custom(func(one: Dictionary) -> bool: return one.id == "shrimp")
	var got_shrimp: bool = shrimp_at >= 0 and lake.tackle_bench.choose_index(shrimp_at)
	tap(KEY_B)
	check(got_shrimp and lake.screen == "play" and equipped(1, false), "picking shrimp puts it on and returns")
	tap(KEY_N)
	worm_at = lake.tackle_bench.options().find_custom(func(one: Dictionary) -> bool: return one.id == "worm")
	lake.tackle_bench.choose_index(worm_at)
	tap(KEY_N)
	check(equipped(0, false) and randi() == untouched, "the cycle resumes; no RNG drawn by switching")

## The game's own draw for this cast: place weights, the bait, the spot it
## landed in and the rig on the line (Angling._species_pool's conditions).
func pool_for(kind: String) -> Array:
	var f = lake.f
	var conditions: Dictionary = f.bite_conditions.duplicate()
	conditions.merge(f.spot_conditions, true)
	conditions.merge(Rigs.conditions(f.rig), true)
	if conditions.get("spot", "") == "shallows": conditions.erase("column")
	var style := Styles.condition(str(lake.w.get("place_id")), conditions)
	if not style.is_empty(): conditions["style"] = style
	return BiteModel.pool(BiteModel.odds(f.catalog, f.species_weights, kind, conditions, f._bite_traits))

func casts(kind: String, base: int) -> void:
	tap(KEY_R)
	# The bait's own say, without whose water the cast lands in (SchoolsTrial).
	lake.f.schools.stations.clear()
	var table: Array = []
	var rows := {}
	var slots: Array = []
	var seen := {}
	var special := kind == "minnow"
	check(equipped(base, special) and not lake.audible, kind + ": selected before charge")
	# 128 checked casts, then unchecked-count casts until every species that
	# can bite here has been witnessed: a larger catalog needs more draws.
	var extra_ok := true
	var i := 0
	while i < 128 or (seen.size() < slots.size() and i < 4000):
		if not lake.f.bail_open: tap(KEY_V)
		seed(143001 + i)
		mouse(true)
		if i == 0:
			fence("charge", base, special)
		lake.f.tick(36.0 * DT, lake.p)
		mouse(false)
		var accepted: bool = lake.f.phase == "flight"
		if i == 0:
			table = pool_for(kind)
			for row in table: rows[row] = true
			slots = rows.keys()
		if i == 0:
			fence("flight", base, special)
			lake.set_physics_process(true)
			for frame in 180:
				if lake.f.phase != "flight":
					break
				await physics_frame
			lake.set_physics_process(false)
			check(lake.ring_time == 0.0 and lake.ring_at.is_equal_approx(lake.f.target), kind + ": splash")
		else:
			lake.f.tick(lake.f.FLIGHT_S, lake.p)
		# Chummed water grows with each landing here, so the wait shrinks; empty water waits 1.6x.
		var after_landing := randi()
		seed(143001 + i)
		var quiet: float = lake.f.EMPTY_WATER if lake.f.Schools.enabled(lake.f._spot_place) and not lake.f.spot_conditions.has('school') else 1.0
		var delay: float = randf_range(6.0, 10.0) if lake.f.learning() else randf_range(11.0, 34.0) * (1.0 - .35 * lake.f.gathered) * quiet
		var picked: int = table.pick_random()
		var following := randi()
		seen[picked] = true
		var drawn: bool = accepted and lake.f.phase == "wait" and lake.f.index == picked \
			and lake.f.timer == -delay and after_landing == following
		if i < 128:
			check(drawn, "%s: ticket/RNG %d" % [kind, i])
		else:
			extra_ok = extra_ok and drawn
		if i == 0:
			fence("wait", base, special)
			if lake.f.story != null: lake.f.story.ends = lake.f.FloatBite.TAKE
			lake.f.tick(-lake.f.timer + DT, lake.p)
			lake.f.timer = maxf(lake.f.timer, lake.f.strike_window().x + .01)
			fence("bite", base, special)
			# The bait's accepted cast is still open. The first press
			# only latches; retain the actual fish, cast and bait.
			var bitten_at: Vector3 = lake.f.target
			mouse(true)
			check(lake.f.phase == "bite" and not lake.f.bail_open and not lake.f.held
				and lake.f.index == picked and lake.f.target.is_equal_approx(bitten_at)
				and equipped(base, special), kind + ": first LMB only latches its own bite")
			mouse(false)
			mouse(true)
			fence("fight", base, special)
			check(lake.f.state.get("fish") == lake.f.catalog[picked], kind + ": actual hook")
			mouse(false)
		if lake.f.phase in ["fight","land"]:
			lake._reset_hand()
			lake.f.cancel()
		else: tap(KEY_Q)
		if lake.f.phase == "retrieve":
			lake.f.tick(lake.f.IN_S.y + .2, lake.p)
		i += 1
	check(extra_ok and seen.size() == slots.size() and lake.f.phase == "idle" and equipped(base, special), kind + ": every slot, recall/cleanup retains bait")

func reject_checks() -> void:
	seed(7743)
	var untouched := randi()
	seed(7743)
	tap(KEY_R)
	if not lake.f.bail_open: tap(KEY_V)
	enter()
	check(lake.f.phase == "flight", "valid short cast before recall")
	tap(KEY_Q)
	check(lake.f.phase == "idle" and equipped(1, true), "flight recall retains minnow")
	# Short throw beneath the deck: valid shore distance, wet, but protected.
	lake.p.position = Vector3(0.0, 0.65, 38.2)
	enter()
	var target: Vector3 = lake.f.target
	check(absf(target.x) < 1.6 and target.z > 22.7 and lake.w.height(target.x, target.z) <= -0.12
		and lake.w.shore(0.0, 38.2) <= 6.0, "under-pier guard control")
	check(lake.f.phase == "idle" and not lake.f.held and equipped(1, true)
		and randi() == untouched, "rejection neither changes bait nor samples a fish")

func run() -> void:
	if DisplayServer.get_name() != "headless":
		quit(2)
		return
	var folder := "user://minnow-trial-" + Crypto.new().generate_random_bytes(12).hex_encode()
	if DirAccess.dir_exists_absolute(folder) or DirAccess.make_dir_absolute(folder) != OK:
		quit(2)
		return
	var path := folder.path_join("journal.json")
	var fixture := FileAccess.open(path, FileAccess.WRITE)
	if fixture == null:
		quit(2)
		return
	fixture.store_string(ROW)
	fixture.close()
	lake = LAKE.instantiate()
	lake.save_path = path
	root.add_child(lake)
	# All of it bought: this is about using it (buying is PurseTrial).
	lake.f.purse.bait = {"shrimp": 99, "paste": 99, "maggot": 99, "corn": 99, "minnow": 20}
	lake.set_process(false)
	lake.set_physics_process(false)
	lake.landing.set_process(false)
	await process_frame
	check(lake.records.size() == 1 and lake.f.baits == ["worm", "shrimp", "paste", "maggot", "corn"], "legacy fixture")
	switch_checks()
	tap(KEY_V)
	await casts("worm", 0)
	select_bait(KEY_B, "shrimp")
	await casts("shrimp", 1)
	select_bait(KEY_N, "minnow")
	await casts("minnow", 1)
	reject_checks()
	check(lake.records == JSON.parse_string(ROW) and FileAccess.get_sha256(path) == ROW.sha256_text()
		and not FileAccess.file_exists(path + ".tmp") and not FileAccess.file_exists(path + ".bak"), "journal untouched")
	var purse: String = path.get_basename() + ".purse-v1.json"
	lake.free()
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(purse+suffix): DirAccess.remove_absolute(purse+suffix)
	check(DirAccess.remove_absolute(path) == OK and DirAccess.remove_absolute(folder) == OK, "fixture cleanup")
	if checks != 449:
		failures += 1
		printerr("MINNOW_FAIL: incomplete exercise")
	print("Minnow bait: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
