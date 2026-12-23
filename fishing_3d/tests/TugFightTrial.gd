extends SceneTree
## CI: (?m)^TUG_FIGHT_TRIAL: [1-9]\d* checks, 0 failures$
## CI: (?m)^TUG_GAME overload=line_break landed=0 hud=restored$
## CI: (?m)^TUG_STANCE_MATRIX: 5 actual input runs, same 52cm carp/seed=2$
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
const Land := preload("res://tests/Land.gd")
const DT := 1.0 / 60.0
const SEEDS := [1, 2, 3, 4, 5, 6, 7, 8]
const SHOWN_SEED := 2
const MATCHED_LOOK := 331002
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
						check(f.result == "line_break" and f.peak >= 0.9 * f.limit(), tag + " (B overloads)")
					_:
						check(f.result in ["slack_off", "spool_out"], tag + " (neglect loses the fish)")
			if kind == "C2":
				check(outcomes.has("slack_off"), name + " C2 loses at least one fish to a loose line")
			if kind == "C1" and name == "big":
				check(outcomes.has("spool_out"), "big C1 empties the spool at least once")
	check(seen.has("landed") and seen.has("line_break")
		and seen.has("slack_off") and seen.has("spool_out"), "every ending is told apart: %s" % [seen.keys()])

	# Near landing, the feet, not a swept rod, define the landing circle.
	for sample in [[Vector2.ZERO, 0.0, false], [Vector2(0.0, 0.5), 0.0, true],
			[Vector2(0.0, -0.5), 0.0, false], [Vector2.ZERO, 3.0, false]]:
		var close := TugFight.new()
		close.setup(2, sizes.big[0], sizes.big[1], sizes.big[2], sizes.big[3], 102.0, 12.0)
		close.fx = 2.0
		close.fy = 2.1
		close.stamina = 0.18
		close.line = close._path()
		close.side = sample[1]
		close.step(DT, false, false, 0, sample[1], false, sample[0])
		check((close.result == "landed") == sample[2], "landing circle anchored to accepted feet: %s" % [sample])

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


## The same 1/60 s steps, run faster than the clock, for the long waits.
func _hurry(times: int) -> void:
	Engine.physics_ticks_per_second = 60 * times
	Engine.time_scale = times
	Engine.max_physics_steps_per_frame = 8 * times


func _ticks(n: int) -> void:
	for _i in n:
		await physics_frame


## The HUD is drawn by frames, not physics steps, and a busy machine takes
## many steps to a frame.
func _until_drawn(tug: bool) -> void:
	for _i in 30:
		await process_frame
		if bool(lake.hud.drawn.get("tug", not tug)) == tug and lake.hud.conditions_label.visible != tug: return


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
	_hurry(6)
	await _ticks(238)
	_hurry(1)
	_key(KEY_W, false)
	await _ticks(18)
	_tap(KEY_V)
	# The draw alone, without the hour's and the place's say in it.
	lake.f._bite_traits = {}
	lake.f.ground.clear()
	lake.f.schools.stations.clear()
	seed(roll)
	_button(LEFT, true)
	await _ticks(52) # 17 m
	_button(LEFT, false)
	if lake.f.phase != "flight":
		check(false, "cast from the dock head (phase %s)" % lake.f.phase)
		return false
	if not (await _until_phase("wait", 180)):
		check(false, "float lands")
		return false
	_tap(KEY_V)
	if lake.f.story != null: lake.f.story.ends = lake.f.FloatBite.TAKE
	lake.f.coming = 0.0
	lake.f.timer = maxf(lake.f.timer, -0.02)
	if not (await _until_phase("bite", 120)):
		check(false, "bite comes")
		return false
	lake.f.timer = maxf(lake.f.timer, lake.f.strike_window().x + 0.01)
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
	var drawn: Dictionary = lake.hud.drawn
	check(bool(drawn.get("tug", false)) and not bool(drawn.get("ring", true)) and not bool(drawn.get("arrow", true))
		and not bool(drawn.get("check", true)) and not bool(drawn.get("cards", true)), "old fight HUD left out")
	check(not lake.hud.conditions_label.visible, "no conditions pill in the tug fight")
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
	_hurry(6)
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
	_hurry(1)
	if mask & MOUSE_BUTTON_MASK_LEFT:
		_button(LEFT, false)
	if mask & MOUSE_BUTTON_MASK_RIGHT:
		_button(RIGHT, false)
	await _ticks(2)
	if lake.f.phase == "land":
		Land.finish(lake.f, lake.p, lake.w)
		await _ticks(2)
	return f


## Repeat the same natural species draw, cast, tackle, fish size and steering
## through Lake's actual input pipeline. No teleport, synthetic movement
## vector, mouse turn, or direct adjustment of model positions in this test.
func _stance_checks() -> void:
	var rows := {}
	var reference: Array = []
	var first_body := Vector2.ZERO
	for binding in [["idle", KEY_NONE], ["W", KEY_W], ["S", KEY_S], ["A", KEY_A], ["D", KEY_D]]:
		var label: String = binding[0]
		var key: Key = binding[1]
		if not (await _to_bite(331)):
			return
		lake.f.tug_length_cm = 52.0
		lake.f.tug_seed = SHOWN_SEED
		check(lake.f.index == 1, label + ": unforced seeded carp draw")
		# Drag-mode hooks on tap release, locked mode on press. Dispatch both
		# before the next physics frame, then freeze the new fish's look.
		_button(LEFT, true)
		_button(LEFT, false)
		check(lake.f.phase == "fight" and lake.landing.specimen == null,
			label + ": actual tap created the tug before the first specimen frame")
		# Individual.new_seed() uses entropy separately from the fight RNG.
		lake.f.appearance_seed = MATCHED_LOOK
		await _ticks(39)
		var f: TugFight = lake.f.tug
		if f == null or lake.f.phase != "fight":
			check(false, label + ": baited cast and strike")
			return
		var origin: Vector3 = lake.p.global_position
		var yaw: float = lake.p.rotation.y
		var pitch: float = lake.p.eye.rotation.x
		var cast: Vector3 = lake.f.target - lake.f.start
		var away := Vector3(cast.x, 0.0, cast.z).normalized()
		var right := away.cross(Vector3.UP)
		var setup_values: Array = [lake.f.index, lake.f.hooked_cm, lake.f.tug_seed, f._s, f.line_limit, f.drag_step,
			f.time, f.fx, f.fy, f.fz, f.line, f.tension, f.stamina, yaw, pitch, cast.x, cast.z, lake.f.appearance_seed]
		var body_start := Vector2(origin.x, origin.z)
		if reference.is_empty():
			reference = setup_values
			first_body = body_start
		else:
			check(reference == setup_values, label + ": identical initial physics, individual, tackle, cast and aim")
			# No body teleport for the comparison. The ordinary R + W route on the dock
			# can resolve a contact 0.031 mm differently on subsequent real walks.
			check(body_start.distance_to(first_body) < 0.0001, "%s: walk start within 0.1 mm (%.6f m)" %
				[label, body_start.distance_to(first_body)])
		check(lake.p.is_on_floor() and not lake.f.bail_open and not lake.f.held and not lake.f.pulling
			and is_equal_approx(f.line_limit, 3.06) and f.drag_step == TugFight.DRAG_DEFAULT,
			label + ": grounded, standard tackle, bail closed, hands off")
		var before_mesh: Vector3 = lake.landing.specimen.global_position
		if key != KEY_NONE:
			_key(key, true)
		await _ticks(16)
		if key != KEY_NONE:
			_key(key, false)
		var body: Vector3 = lake.p.global_position
		var offset := body - origin
		var body_delta := Vector2(offset.dot(right), offset.dot(away))
		var absolute: Vector3 = body - lake.f.start
		var expected := Vector2(absolute.dot(right), absolute.dot(away))
		check(f.stance.distance_to(expected) < 0.001 and lake.p.rotation.y == yaw and lake.p.eye.rotation.x == pitch,
			label + ": model uses the resolved body and an unchanged camera")
		var relative := Vector2(f.fx - expected.x, f.fy - expected.y)
		var view: Vector3 = lake.f.bob - body
		var seen := Vector2(view.dot(right), view.dot(away))
		check(absf(f.reach() - relative.length()) < 0.001 and seen.normalized().dot(relative.normalized()) > 0.99999,
			label + ": physically measured landing reach and on-screen direction")
		var mesh: Node3D = lake.landing.specimen
		var swim: Vector3 = mesh.global_position - before_mesh
		swim.y = 0.0
		var nose := mesh.global_basis.x
		nose.y = 0.0
		var mesh_offset: Vector3 = mesh.global_position - lake.f.bob
		# Landing._swim turns the body toward the drawn path over about a third
		# of a second, so it is within a body turn of the path, not locked to it.
		var facing: float = swim.normalized().dot(nose.normalized()) if swim.length() > 0.001 else 0.0
		check(Vector2(mesh_offset.x, mesh_offset.z).length() < 0.001 and swim.length() > 0.001
			and facing > 0.7
			and mesh.to_global(Vector3(0.47, 0, 0)).distance_to(lake.f.hook) < 0.001,
			label + ": visible fish faces its drawn swim heading (%.3f), line attached at its moving lip" % facing)
		check(lake.f.phase == "fight" and absf(f.time - (float(setup_values[6]) + 16.0 * DT)) < 0.0001,
			label + ": same number of real physics ticks")
		rows[label] = {"delta": body_delta, "T": f.tension, "path": f._path(), "reach": f.reach(),
			"steer": f.heading, "bearing": atan2(relative.x, relative.y), "paid": f.line}
		print("TUG_STANCE key=%s body=(%.4f,%.4f)m T=%.5fkgf path=%.4fm paid=%.4fm reach=%.4fm bearing=%.5frad heading=%.5frad" %
			[label, body_delta.x, body_delta.y, f.tension, f._path(), f.line, f.reach(),
			atan2(relative.x, relative.y), f.heading])
		# A closed spool below its drag need not pay line even when the path grows.
		# Open the actual bail for the same 20 ticks and compare how much pays out.
		_tap(KEY_V)
		await _ticks(20)
		rows[label]["payout"] = f.line - float(rows[label].paid)
		check(lake.f.bail_open and f.slip > 0.0 and rows[label].payout > 0.0,
			label + ": actual free spool pays line under load")
		print("TUG_STANCE_SPOOL key=%s paid=%.4fm payout=%.4fm (20 ticks open bail)" %
			[label, f.line, rows[label].payout])
		_tap(KEY_V)
		_tap(KEY_Q)
		await _ticks(2)
		check(lake.f.phase == "idle", label + ": recall before next matched cast")
	check(rows.idle.delta.length() < 0.002 and rows.W.delta.y > 0.20 and rows.S.delta.y < -0.20
		and rows.A.delta.x < -0.20 and rows.D.delta.x > 0.20, "all four real walk inputs move in their named axes")
	check(rows.W.T + 0.025 < rows.idle.T and rows.S.T > rows.idle.T + 0.025
		and rows.W.path < rows.idle.path and rows.idle.path < rows.S.path
		and rows.W.reach < rows.idle.reach and rows.idle.reach < rows.S.reach,
		"toward/away change path, landing distance and load in opposite directions")
	check(rows.A.bearing > rows.idle.bearing + 0.008 and rows.D.bearing < rows.idle.bearing - 0.008
		and absf(rows.A.steer - rows.D.steer) > 0.00005, "side steps change real bearing and steer the fish")
	check(rows.W.payout + 0.10 < rows.idle.payout and rows.S.payout > rows.idle.payout + 0.10,
		"when the spool is freed, approach pays out less line and retreat pays more")
	print("TUG_STANCE_MATRIX: 5 actual input runs, same 52cm carp/seed=2")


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
	await _stance_checks()
	var told := ""
	var overload := ""
	if await _to_bite(309):
		# B on a trout: drag screwed down, both buttons held.
		var f: TugFight = await _play("B", 4, 40.0, 11)
		if f != null:
			overload = f.result
			told = lake.message.text
			check(f.result == "line_break" and lake.f.phase == "idle"
				and lake.pending.is_empty(), "over-reeling overloads in the lake (%s)" % f.result)
			check(told == lake.f.TUG_LOST.get(f.result, "?"), "short message for the loss: " + told)
	await _until_drawn(false)
	var hud_back: bool = not bool(lake.hud.drawn.get("tug", true)) and lake.hud.conditions_label.visible \
		and (lake.f._tug_gauge == null or not lake.f._tug_gauge.panel.visible)
	check(hud_back, "old HUD back after the fight")
	var landed_id := -1
	if await _to_bite(309):
		# A on a small 송사리: lands, and the lake lifts it as any catch.
		var f: TugFight = await _play("A", 0, 9.0, 12)
		if f != null:
			check(f.result == "landed" and lake.screen == "lift"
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
