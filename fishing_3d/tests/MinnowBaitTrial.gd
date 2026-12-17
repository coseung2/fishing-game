extends SceneTree
## CI: (?m)^Minnow bait: 458 checks, 0 failures$
## Run after importing: godot --headless --audio-driver Dummy --path fishing_3d --script tests/MinnowBaitTrial.gd
## Real viewport events, stock accepted casts and fishing code. No injected catch or species.
## Each bait's first cast uses the Lake physics loop; the remaining flights advance in one tick.

const LAKE := preload("res://Lake.tscn")
const DT := 1.0 / 60.0
const HISTORIC_CASTS := 128
const FIRST_SEED := 143001
# The 128 original seeds are retained first. These seeds each add exactly
# one ticket the original corpus misses in the 34-species catalog.
const EXTRA_ROLLS := {
	"worm": [143132, 143135, 143140, 143141, 143143, 143146, 143164],
	"shrimp": [143154, 143203, 143242, 143321],
	"minnow": [143160],
}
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
	mouse(true)
	mouse(false)

func equipped(base: int, special: bool) -> bool:
	return lake.f.bait == base and (lake.f.get("minnow_equipped") == true) == special

func fence(phase: String, base: int, special: bool) -> void:
	for code in [KEY_N, KEY_B]:
		tap(code)
		check(lake.f.phase == phase and equipped(base, special), phase + " blocks bait switching")

func switch_checks() -> void:
	tap(KEY_N)
	check(lake.screen == "intro" and equipped(0, false) and lake.hint.text.contains("N 작은 물고기"), "intro")
	enter()
	check(lake.screen == "play" and lake.f.phase == "idle" and equipped(0, false), "start on worm")
	seed(4711)
	var untouched := randi()
	seed(4711)
	key(KEY_N, true, false, true)
	key(KEY_N, false)
	check(equipped(0, false), "Ctrl+N is not bait input")
	key(KEY_N, true)
	check(equipped(0, true) and lake.message.text.begins_with("작은 물고기 미끼:"), "N from worm")
	lake.expire = 1.0
	key(KEY_N, true, true)
	key(KEY_N, false)
	check(equipped(0, true) and lake.expire == 1.0, "repeat and up ignored")
	tap(KEY_N)
	check(equipped(0, false) and lake.message.text.begins_with("지렁이 미끼:"), "N restores worm")
	tap(KEY_N)
	tap(KEY_B)
	check(equipped(0, false) and lake.message.text.begins_with("지렁이 미끼:"), "B restores worm")
	tap(KEY_B)
	tap(KEY_N)
	check(equipped(1, true), "N from shrimp")
	tap(KEY_J)
	tap(KEY_N)
	check(lake.screen == "book" and equipped(1, true), "book ignores N")
	enter()
	tap(KEY_ESCAPE)
	tap(KEY_N)
	check(lake.screen == "pause" and equipped(1, true), "pause ignores N")
	enter()
	tap(KEY_B)
	check(equipped(1, false) and lake.message.text.begins_with("새우 미끼:"), "B restores shrimp")
	tap(KEY_N)
	tap(KEY_N)
	check(equipped(1, false) and lake.message.text.begins_with("새우 미끼:"), "N restores shrimp")
	tap(KEY_B)
	check(equipped(0, false) and randi() == untouched, "legacy cycle resumes; no RNG drawn by switching")

## The game's own draw: every species once, twice when it likes the bait.
## Read from the catalog so a new species needs no edit here.
func tickets(kind: String) -> Array:
	var table := []
	for i in lake.f.catalog.size():
		table.append(i)
		if kind in lake.f.catalog[i].baits:
			table.append(i)
	return table

func casts(kind: String, base: int) -> void:
	tap(KEY_R)
	var table: Array = tickets(kind)
	var slots: Array = range(table.size())
	var seen := {}
	var special := kind == "minnow"
	check(equipped(base, special) and not lake.audible, kind + ": selected before charge")
	var rolls: Array = range(FIRST_SEED, FIRST_SEED + HISTORIC_CASTS)
	rolls.append_array(EXTRA_ROLLS[kind])
	for i in rolls.size():
		# Draw from indices of the same length to witness even repeated ticket slots.
		var roll: int = rolls[i]
		seed(roll)
		var delay := randf_range(2.6, 5.5)
		var slot: int = slots.pick_random()
		var following := randi()
		var covered_before := seen.has(slot)
		seen[slot] = true
		seed(roll)
		mouse(true)
		if i == 0:
			fence("charge", base, special)
		lake.f.tick(36.0 * DT, lake.p)
		mouse(false)
		var accepted: bool = lake.f.phase == "flight"
		if i == 0:
			fence("flight", base, special)
			lake.set_physics_process(true)
			for frame in 80:
				if lake.f.phase != "flight":
					break
				await physics_frame
			lake.set_physics_process(false)
			check(lake.ring_time == 0.0 and lake.ring_at.is_equal_approx(lake.f.target), kind + ": splash")
		else:
			lake.f.tick(0.64, lake.p)
		check(accepted and lake.f.phase == "wait" and lake.f.index == table[slot]
			and lake.f.timer == -delay and randi() == following
			and (i < HISTORIC_CASTS or not covered_before), "%s: ticket/RNG %d" % [kind, i])
		if i == 0:
			fence("wait", base, special)
			lake.f.tick(-lake.f.timer + DT, lake.p)
			fence("bite", base, special)
			mouse(true)
			fence("fight", base, special)
			check(lake.f.state.get("fish") == lake.f.catalog[table[slot]], kind + ": actual hook")
			mouse(false)
		tap(KEY_Q)
	check(seen.size() == slots.size() and lake.f.phase == "idle" and equipped(base, special), kind + ": every slot, Q retains bait")

func reject_checks() -> void:
	seed(7743)
	var untouched := randi()
	seed(7743)
	tap(KEY_R)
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
	lake.set_process(false)
	lake.set_physics_process(false)
	lake.landing.set_process(false)
	await process_frame
	check(lake.records.size() == 1 and lake.f.baits == ["worm", "shrimp"], "legacy fixture")
	switch_checks()
	await casts("worm", 0)
	tap(KEY_B)
	await casts("shrimp", 1)
	tap(KEY_N)
	await casts("minnow", 1)
	reject_checks()
	check(lake.records == JSON.parse_string(ROW) and FileAccess.get_sha256(path) == ROW.sha256_text()
		and not FileAccess.file_exists(path + ".tmp") and not FileAccess.file_exists(path + ".bak"), "journal untouched")
	lake.free()
	check(DirAccess.remove_absolute(path) == OK and DirAccess.remove_absolute(folder) == OK, "fixture cleanup")
	if checks != 458:
		failures += 1
		printerr("MINNOW_FAIL: incomplete exercise")
	print("Minnow bait: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
