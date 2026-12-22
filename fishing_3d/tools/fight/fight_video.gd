extends SceneTree
## Records one tug fight in the real lake for review, with Godot's Movie
## Maker. The case names the fish and the policy (tools/fight/TugPolicy.gd):
##   small_A   붕어 24 cm, sensible play (about half a minute)
##   big_A     잉어 52 cm, sensible play (about two minutes)
##   big_B     the same carp and seed, over-reeling with the drag screwed down
##   big_C1    the same carp and seed, drag backed off and no input
##   big_C2    the same carp and seed, no input at all
## Every button, wheel notch and step is a real input event, and each change
## is printed (INPUT lines), with the fight once a second (FIGHT lines) and
## one closing FIGHT_VIDEO line. Run from fishing_3d (ci/godot_gate.py
## --fight-video does this on a virtual display):
##   godot --audio-driver Dummy --rendering-method gl_compatibility \
##     --resolution 960x540 --write-movie out.avi --fixed-fps 20 \
##     --script tools/fight/fight_video.gd ++ big_A

const LAKE := preload("res://Lake.tscn")
const TugFight := preload("res://scripts/fishing/TugFight.gd")
const TugPolicy := preload("res://tools/fight/TugPolicy.gd")
const DT := 1.0 / 60.0
## case: [catalog row, length cm, policy, fight seed]
const CASES := {
	"small_A": [5, 24.0, "A", 2],
	"big_A": [1, 52.0, "A", 2],
	"big_B": [1, 52.0, "B", 2],
	"big_C1": [1, 52.0, "C1", 2],
	"big_C2": [1, 52.0, "C2", 2],
}
const LEFT := MOUSE_BUTTON_LEFT
const RIGHT := MOUSE_BUTTON_RIGHT

var lake: Node
var mask := 0
var walking := KEY_NONE
var frames := 0


func _initialize() -> void:
	_run.call_deferred()


func _key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _tap(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		root.push_input(e, true)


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
		frames += 1


func _until_phase(phase: String, limit: int) -> bool:
	for _i in limit:
		await _ticks(1)
		if lake.f.phase == phase:
			return true
	return false


func _walk(code: Key) -> void:
	if code == walking:
		return
	if walking != KEY_NONE:
		_key(walking, false)
	walking = code
	if code != KEY_NONE:
		_key(code, true)


## To the dock head, cast, close the bail and wait for the float to go under.
func _to_bite() -> bool:
	_tap(KEY_R)
	await _ticks(20)
	for attempt in 2:
		if attempt == 0:
			# Straight to where the walk along the dock ends, to keep the film short.
			lake.p.position = Vector3(0.0, lake.p.position.y, 23.70)
			await _ticks(12)
		else:
			_tap(KEY_R)
			await _ticks(39)
			_key(KEY_W, true)
			await _ticks(238)
			_key(KEY_W, false)
			await _ticks(18)
		_tap(KEY_V)
		# The draw alone, without the hour's and the place's say in it.
		lake.f._bite_traits = {}
		lake.f.ground.clear()
		lake.f.schools.stations.clear()
		seed(309)
		_button(LEFT, true)
		await _ticks(52)
		_button(LEFT, false)
		if lake.f.phase == "flight":
			break
		_tap(KEY_V)
		await _ticks(2)
	if not (await _until_phase("wait", 180)):
		return false
	_tap(KEY_V)
	await _ticks(20)
	if lake.f.phase == "wait":
		lake.f.timer = minf(lake.f.timer, -0.8)
	return await _until_phase("bite", 1200)


func _say(f: TugFight, said: String) -> void:
	print("INPUT t=%6.2f %s" % [f.time if f != null else 0.0, said])


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var name: String = args[0] if args.size() > 0 else "small_A"
	if not CASES.has(name):
		printerr("FIGHT_VIDEO_FAIL: unknown case ", name)
		quit(2)
		return
	var plan: Array = CASES[name]
	var folder := DirAccess.create_temp("tug-video-" + Crypto.new().generate_random_bytes(8).hex_encode())
	lake = LAKE.instantiate()
	lake.save_path = folder.get_current_dir().path_join("scratch.json")
	root.add_child(lake)
	lake.f.species_weights = [1, 1, 1, 1, 1, 1, 1, 1, 1]
	lake.f.tug_mode = true
	await _ticks(1)
	_button(LEFT, true)
	_button(LEFT, false)
	await _ticks(2)
	if not (await _to_bite()):
		printerr("FIGHT_VIDEO_FAIL: no bite (phase ", lake.f.phase, ", screen ", lake.screen, ")")
		quit(3)
		return
	var row: Dictionary = lake.f.catalog[plan[0]]
	lake.f.index = plan[0]
	lake.f.tug_length_cm = plan[1]
	lake.f.tug_seed = plan[3]
	await _ticks(24)
	_say(null, "strike: left tap")
	_button(LEFT, true)
	await _ticks(1)
	_button(LEFT, false)
	await _ticks(1)
	var f: TugFight = lake.f.tug
	if f == null:
		printerr("FIGHT_VIDEO_FAIL: the tap did not set the hook (phase ", lake.f.phase, ")")
		quit(4)
		return
	var policy := TugPolicy.new(plan[2])
	var reel := false
	var lift := false
	var next_log := 0.0
	var right: Vector3 = (lake.f.target - lake.f.start).cross(Vector3.UP).normalized()
	while lake.f.phase == "fight" and f.time < 240.0:
		var act: Dictionary = policy.act(f, DT)
		if act.reel != reel:
			reel = act.reel
			_button(LEFT, reel)
			_say(f, "left %s (reel, rod up)" % ("down" if reel else "up"))
		if act.lift != lift:
			lift = act.lift
			_button(RIGHT, lift)
			_say(f, "right %s (lift, pump)" % ("down" if lift else "up"))
		if act.wheel != 0:
			_wheel(act.wheel > 0)
			_say(f, "wheel %s (drag %d -> %d)" % ["up" if act.wheel > 0 else "down", f.drag_step, f.drag_step + act.wheel])
		if plan[2] == "A":
			# Step within reach of the cast to pull from the side the fish is not on.
			var stand: float = (lake.p.position - lake.f.start).dot(right)
			var goal := clampf(float(act.side), -1.0, 1.0)
			var code := KEY_NONE
			if stand < goal - 0.15:
				code = KEY_D
			elif stand > goal + 0.15:
				code = KEY_A
			if code != walking:
				_say(f, "walk %s" % ("stop" if code == KEY_NONE else ("right (D)" if code == KEY_D else "left (A)")))
			_walk(code)
		await _ticks(1)
		if f.time >= next_log:
			next_log += 1.0
			print("FIGHT t=%5.1f mode=%-4s T=%.2f lim=%.2f(%s) line=%5.1f drag=%.1f heat=%.2f st=%.2f reach=%5.1f wear=%.2f slack=%.1f" % [
				f.time, f.mode, f.tension, f.limit(), f.weakest(), f.line, f.drag(), f.heat, f.stamina, f.reach(),
				f.overload(), f.slack_time])
	_walk(KEY_NONE)
	if mask & MOUSE_BUTTON_MASK_LEFT:
		_button(LEFT, false)
	if mask & MOUSE_BUTTON_MASK_RIGHT:
		_button(RIGHT, false)
	# A little of what follows: the fish lifted out, or the empty water.
	await _ticks(120)
	print("FIGHT_VIDEO %s result=%s t=%.1fs peak=%.2f/%.2f kgf weakest=%s fish=%s %.0fcm seed=%d frames=%d screen=%s" % [
		name, f.result if not f.result.is_empty() else "none", f.time, f.peak, f.limit(), f.weakest(),
		str(row.get("name", "")), float(plan[1]), int(plan[3]), frames, lake.screen])
	lake.f.tug_mode = false
	lake.free()
	quit(0)
