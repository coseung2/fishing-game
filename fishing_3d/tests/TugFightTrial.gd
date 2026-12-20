extends SceneTree
## CI: (?m)^TUG_FIGHT_TRIAL: [1-9]\d* checks, 0 failures$
## CI: (?m)^TUG_GAME overload=(line_break|hook_pulled) landed=0 hud=restored$
## The tug fight experiment (Angling.tug_mode, scripts/fishing/TugFight.gd).
## First the pure model on fixed seeds, a small fish (붕어 24 cm) and a big
## one (잉어 52 cm), each under the four policies of tools/fight/TugPolicy.gd:
## A lands it, B overloads the tackle, C1 (drag backed off, no input) and C2
## (no input) lose it to a loose line or an empty spool. It prints a line a
## second for each run on seed 2, so the same seed can be compared across
## policies. Then the same fight in the real lake with real mouse events:
## the strike, the wheel, an overload and a landing. Saves go to a temporary
## folder that the test removes.

const LAKE := preload("res://Lake.tscn")
const TugFight := preload("res://scripts/fishing/TugFight.gd")
const TugPolicy := preload("res://tools/fight/TugPolicy.gd")
const DT := 1.0 / 60.0
const SEEDS := [1, 2, 3, 4, 5, 6, 7, 8]
const SHOWN_SEED := 2
const LEFT := MOUSE_BUTTON_LEFT
const RIGHT := MOUSE_BUTTON_RIGHT

var checks := 0
var failures := 0
var catalog: Array = []
var lake: Node
var mask := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("TUG_FIGHT_FAIL: ", description)


## weight kg, speed, difficulty, pattern of a catalog row at a length.
func fish(index: int, cm: float) -> Array:
	var row: Dictionary = catalog[index]
	return [float(row.grams_per_cm3) * cm * cm * cm * 0.001, float(row.speed), float(row.difficulty), str(row.pattern)]


func fight(kind: String, about: Array, seed_value: int, shift: int = 0, log_as: String = "", drag: int = 6) -> TugFight:
	var f := TugFight.new()
	f.setup(seed_value, about[0], about[1], about[2], about[3], 102.0, 22.0, 3.0, drag)
	var policy := TugPolicy.new(kind)
	var queue: Array = []
	for _i in shift:
		queue.append(TugPolicy._out(false, false, 0, 0.0))
	var next_log := 0.0
	while f.result.is_empty() and f.time < 400.0:
		queue.append(policy.act(f, DT))
		var act: Dictionary = queue.pop_front()
		f.step(DT, act.reel, act.lift, act.wheel, act.side)
		if not log_as.is_empty() and f.time >= next_log:
			next_log += 1.0
			print("TUG_LOG %s t=%5.1f mode=%-4s T=%.2f lim=%.2f(%s) line=%5.1f drag=%.1f heat=%.2f st=%.2f reach=%5.1f wear=%.2f slack=%.1f in=%s%s%+d" % [
				log_as, f.time, f.mode, f.tension, f.limit(), f.weakest(), f.line, f.drag(), f.heat,
				f.stamina, f.reach(), f.overload(), f.slack_time, "L" if act.reel else "-", "R" if act.lift else "-", act.wheel])
	return f


func summary(name: String, kind: String, f: TugFight) -> void:
	print("TUG_SUMMARY %s %s seed=%d result=%s t=%.1fs peak=%.2f/%.2f kgf weakest=%s line=%.1fm" % [
		name, kind, SHOWN_SEED, f.result if not f.result.is_empty() else "none", f.time, f.peak, f.limit(), f.weakest(), f.line])


func model_checks() -> void:
	var sizes := {"small": fish(5, 24.0), "big": fish(1, 52.0)}
	var seen := {}
	for name in ["small", "big"]:
		var about: Array = sizes[name]
		for kind in ["A", "B", "C1", "C2"]:
			var shown := fight(kind, about, SHOWN_SEED, 0, name + " " + kind)
			summary(name, kind, shown)
			var outcomes: Array = []
			for s in SEEDS:
				var f := fight(kind, about, s)
				outcomes.append(f.result)
				seen[f.result] = true
				var tag := "%s %s seed %d: %s at %.1f s" % [name, kind, s, f.result, f.time]
				match kind:
					"A":
						var lo := 18.0 if name == "small" else 80.0
						var hi := 50.0 if name == "small" else 170.0
						check(f.result == "landed" and f.time >= lo and f.time <= hi, tag + " (A lands in time)")
						check(f.peak < f.limit(), tag + " (A stays under the weakest link)")
					"B":
						check(f.result in ["line_break", "hook_pulled"] and f.peak >= 0.9 * f.limit(), tag + " (B overloads)")
					_:
						check(f.result in ["slack_off", "spool_out"], tag + " (neglect loses the fish)")
			if kind == "C2":
				check(outcomes.has("slack_off"), name + " C2 loses at least one fish to a loose line")
			if kind == "C1" and name == "big":
				check(outcomes.has("spool_out"), "big C1 empties the spool at least once")
	check(seen.has("landed") and seen.has("line_break") and seen.has("hook_pulled")
		and seen.has("slack_off") and seen.has("spool_out"), "every ending is told apart: %s" % [seen.keys()])

	# The same seed and inputs give the same fight.
	var again_a := fight("A", sizes.big, 3)
	var again_b := fight("A", sizes.big, 3)
	check(again_a.result == again_b.result and again_a.time == again_b.time and again_a.peak == again_b.peak,
		"deterministic replay")

	# No timing bonus: the same play three frames late ends the same way.
	for name in ["small", "big"]:
		for s in [1, 2, 3, 4]:
			var on_time := fight("A", sizes[name], s)
			var late := fight("A", sizes[name], s, 3)
			check(on_time.result == late.result and absf(on_time.time - late.time) <= 0.25 * on_time.time
				and absf(on_time.peak - late.peak) <= 0.15 * on_time.peak,
				"%s seed %d three frames late: %s %.1f s vs %s %.1f s" % [name, s, on_time.result, on_time.time, late.result, late.time])
	for property in TugFight.new().get_property_list():
		var said := str(property.name)
		check(not ("window" in said or "perfect" in said or "strike" in said or "bonus" in said),
			"no timing state in TugFight: " + said)

	# A looser drag lets the spool give line and eases the load; a tight one
	# loads the tackle toward its limit. Twelve seconds of reeling and lifting.
	var loose := TugFight.new()
	var tight := TugFight.new()
	loose.setup(2, sizes.big[0], sizes.big[1], sizes.big[2], sizes.big[3], 102.0, 22.0, 3.0, 2)
	tight.setup(2, sizes.big[0], sizes.big[1], sizes.big[2], sizes.big[3], 102.0, 22.0, 3.0, 16)
	for _i in 720:
		loose.step(DT, true, true, 0, 0.0)
		tight.step(DT, true, true, 0, 0.0)
	print("TUG_DRAG low=%.1fkgf line=%.1fm peak=%.2f high=%.1fkgf line=%.1fm peak=%.2f wear=%.2f" % [
		loose.drag(), loose.line, loose.peak, tight.drag(), tight.line, tight.peak, tight.overload()])
	check(loose.line > tight.line + 8.0 and loose.peak < 0.5 * tight.peak and tight.peak > 0.85 * tight.limit(),
		"low drag gives line and eases the load, high drag loads the tackle")

	# Load is continuous: no step-to-step jump bigger than the line can stretch.
	var smooth := TugFight.new()
	smooth.setup(5, sizes.big[0], sizes.big[1], sizes.big[2], sizes.big[3], 102.0, 22.0, 3.0)
	var policy := TugPolicy.new("A")
	var biggest := 0.0
	var last := 0.0
	for _i in 3600:
		var act: Dictionary = policy.act(smooth, DT)
		smooth.step(DT, act.reel, act.lift, act.wheel, act.side)
		biggest = maxf(biggest, absf(smooth.tension - last))
		last = smooth.tension
		if not smooth.result.is_empty():
			break
	check(biggest < 0.25 * smooth.limit(), "load changes continuously (largest step %.3f kgf)" % biggest)


# --- The real lake ---------------------------------------------------------

func _key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _tap(code: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = true
	root.push_input(e, true)
	var up := InputEventKey.new()
	up.keycode = code
	up.physical_keycode = code
	up.pressed = false
	root.push_input(up, true)


func _button(button: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new()
	var flag := MOUSE_BUTTON_MASK_LEFT if button == LEFT else MOUSE_BUTTON_MASK_RIGHT
	mask = (mask | flag) if down else (mask & ~flag)
	e.button_index = button
	e.button_mask = mask
	e.pressed = down
	e.position = Vector2(root.size) * 0.5
	e.global_position = e.position
	root.push_input(e, true)


func _wheel(up: bool) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
		e.button_mask = mask
		e.pressed = down
		e.factor = 1.0
		e.position = Vector2(root.size) * 0.5
		e.global_position = e.position
		root.push_input(e, true)


func _ticks(n: int) -> void:
	for _i in n:
		await physics_frame


func _until_phase(phase: String, limit: int) -> bool:
	for _i in limit:
		await physics_frame
		if lake.f.phase == phase:
			return true
	return false


## Walk to the dock head, cast, close the bail and wait for the float to go.
func _to_bite(roll: int) -> bool:
	_tap(KEY_R)
	await _ticks(39)
	_key(KEY_W, true)
	await _ticks(238)
	_key(KEY_W, false)
	await _ticks(18)
	_tap(KEY_V)
	seed(roll)
	_button(LEFT, true)
	await _ticks(18)
	_button(LEFT, false)
	if lake.f.phase != "flight":
		check(false, "cast from the dock head (phase %s)" % lake.f.phase)
		return false
	if not (await _until_phase("wait", 60)):
		check(false, "float lands")
		return false
	_tap(KEY_V)
	if not (await _until_phase("bite", 420)):
		check(false, "bite comes")
		return false
	return true


## Strike with a tap, then play a policy with real button and wheel events
## until the fight ends. Returns the TugFight.
func _play(kind: String, index: int, cm: float, fight_seed: int) -> TugFight:
	lake.f.index = index
	lake.f.tug_length_cm = cm
	lake.f.tug_seed = fight_seed
	await _ticks(20)
	check(lake.f.phase == "bite", "late strike is still a bite")
	_button(LEFT, true)
	await _ticks(1)
	_button(LEFT, false)
	await _ticks(2)
	var f: TugFight = lake.f.tug
	check(lake.f.phase == "fight" and f != null, "a tap sets the hook")
	if f == null:
		return null
	check(lake.f.tech.feedback.is_empty() and lake.f.tech.flash == 0.0 and lake.f.tech.reserve == 100.0,
		"no strike praise or bonus in tug mode")
	check(lake.hud.self_modulate.a == 0.0, "old fight HUD hidden")
	check(lake.f._tug_gauge != null and lake.f._tug_gauge.panel.visible, "tug gauge shown")
	var drag_before: int = f.drag_step
	for _i in 3:
		_wheel(false)
	await _ticks(1)
	check(f.drag_step == drag_before - 3, "wheel down loosens the drag by notches (%d to %d)" % [drag_before, f.drag_step])
	for _i in 3:
		_wheel(true)
	await _ticks(1)
	check(f.drag_step == drag_before, "wheel up tightens it again")
	var policy := TugPolicy.new(kind)
	var reel := false
	var lift := false
	var next_log := 0.0
	for _i in 60 * 120:
		if lake.f.phase != "fight":
			break
		var act: Dictionary = policy.act(f, DT)
		if act.reel != reel:
			reel = act.reel
			_button(LEFT, reel)
		if act.lift != lift:
			lift = act.lift
			_button(RIGHT, lift)
		if act.wheel != 0:
			_wheel(act.wheel > 0)
		await physics_frame
		if f.time >= next_log:
			next_log += 1.0
			print("TUG_GAME_LOG %s t=%5.1f T=%.2f lim=%.2f line=%5.1f drag=%.1f heat=%.2f st=%.2f in=%s%s" % [
				kind, f.time, f.tension, f.limit(), f.line, f.drag(), f.heat, f.stamina, "L" if reel else "-", "R" if lift else "-"])
	if mask & MOUSE_BUTTON_MASK_LEFT:
		_button(LEFT, false)
	if mask & MOUSE_BUTTON_MASK_RIGHT:
		_button(RIGHT, false)
	await _ticks(2)
	return f


func game_checks(path: String) -> Array:
	lake = LAKE.instantiate()
	lake.save_path = path.path_join("scratch.json")
	root.add_child(lake)
	lake.f.species_weights = [1, 1, 1, 1, 1, 1, 1, 1, 1]
	lake.f.tug_mode = true
	await physics_frame
	_button(LEFT, true)
	_button(LEFT, false)
	await _ticks(2)
	check(lake.screen == "play" and lake.f.phase == "idle", "enter play")
	var told := ""
	var overload := ""
	if await _to_bite(309):
		# B on a trout: drag screwed down, both buttons held.
		var f: TugFight = await _play("B", 4, 40.0, 11)
		if f != null:
			overload = f.result
			told = lake.message.text
			check(f.result in ["line_break", "hook_pulled"] and lake.f.phase == "idle"
				and lake.pending.is_empty(), "over-reeling overloads in the lake (%s)" % f.result)
			check(told == lake.f.TUG_LOST.get(f.result, "?"), "short message for the loss: " + told)
	var hud_back: bool = lake.hud.self_modulate.a == 1.0 and (lake.f._tug_gauge == null or not lake.f._tug_gauge.panel.visible)
	check(hud_back, "old HUD back after the fight")
	var landed_id := -1
	if await _to_bite(309):
		# A on a small 송사리: lands, and the lake lifts it as any catch.
		var f: TugFight = await _play("A", 0, 9.0, 12)
		if f != null:
			check(f.result == "landed" and lake.f.state.result == "caught" and lake.screen == "lift"
				and int(lake.pending.get("id", -1)) == 0, "sensible play lands in the lake (%s, %s)" % [f.result, lake.screen])
			if lake.screen == "lift":
				landed_id = int(lake.pending.get("id", -1))
	_key(KEY_W, false)
	lake.f.tug_mode = false
	lake.free()
	return [overload, landed_id, hud_back]


func _run() -> void:
	catalog = JSON.parse_string(FileAccess.get_file_as_string("res://catalog.json"))
	model_checks()
	var folder := DirAccess.create_temp("tug-fight-" + Crypto.new().generate_random_bytes(12).hex_encode())
	var game: Array = ["", -1, false]
	if folder == null:
		check(false, "temporary folder")
	else:
		game = await game_checks(folder.get_current_dir())
	print("TUG_GAME overload=%s landed=%d hud=%s" % [game[0] if not str(game[0]).is_empty() else "none", game[1],
		"restored" if game[2] else "hidden"])
	print("TUG_FIGHT_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
