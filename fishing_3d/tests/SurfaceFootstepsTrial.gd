extends "res://tools/CheckedTree.gd"
## CI: (?m)^Footsteps: wood dock, gravel, soil; walk/run, blocked, jump, reset, menus, M; 0 writes$
## Stock Lake at 60 Hz in the existing disposable CI checkout. Observe the
## actual player/PCM, not speaker quality. No forced surfaces or teleports.

const LAKE := preload("res://Lake.tscn")
var lake: Node
var player: AudioStreamPlayer
var walker: CharacterBody3D
var fault := ""
var sound_id := 0
var beats: Array[String] = []
var waves := {}


func _check(ok: bool, why: String) -> void:
	if not ok and fault.is_empty():
		fault = why
		printerr("FOOTSTEP_FAIL: ", why, " at ", walker.position, " beats=", beats)


func _key(code: Key, down: bool, physical := true) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	if physical:
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		_check(Input.is_physical_key_pressed(code) == down, "physical input")
	else:
		root.push_input(event, true)


func _tap(code: Key) -> void:
	_key(code, true, false)
	_key(code, false, false)


func _ticks(frames: int) -> void:
	for _frame in frames:
		await physics_frame
		if not player.playing:
			continue
		_check(walker.is_on_floor() and lake.audible and lake.screen == "play", "playback out of bounds")
		var voice := player.get_stream_playback()
		_check(voice != null, "real voice")
		if voice == null or voice.get_instance_id() == sound_id:
			continue
		sound_id = voice.get_instance_id()
		var clip := player.stream as AudioStreamWAV
		_check(clip != null, "missing PCM stream")
		if clip == null:
			return
		beats.append(clip.resource_name)
		waves[clip.resource_name] = clip.data
		_check(clip.format == AudioStreamWAV.FORMAT_16_BITS and clip.mix_rate == 22050
			and not clip.stereo and clip.loop_mode == AudioStreamWAV.LOOP_DISABLED and clip.data.size() == 7938, "one-shot format")


func _hold(code: Key, ticks: int) -> void:
	_key(code, true)
	await _ticks(ticks)
	_key(code, false)
	await _ticks(18)


func _reset() -> void:
	_tap(KEY_R)
	beats.clear()
	await _ticks(24)
	_check(beats.is_empty() and not player.playing and walker.is_on_floor()
		and absf(walker.position.z - 36.0) < 0.01, "R and settling are silent")


func _route() -> void:
	_tap(KEY_ENTER)
	await _reset()
	await _hold(KEY_S, 28)
	_check(walker.position.z > 37.0 and beats.is_empty() and not lake.audible, "moving muted")
	await _reset()
	_tap(KEY_M)
	_check(lake.audible and not player.playing, "M is not a footstep")
	await _hold(KEY_S, 54)
	_check(beats.size() >= 2 and beats.count("wood") == beats.size() and walker.position.z < 39.0, "timber pier")
	beats.clear()
	_key(KEY_D, true)
	_key(KEY_S, true)
	await _ticks(90)
	_key(KEY_D, false)
	_key(KEY_S, false)
	await _ticks(18)
	_check(beats.count("gravel") >= 2 and walker.position.x > 3.0 and walker.position.x < 4.0
		and absf(walker.position.z - 42.0) < 0.25, "gravel between dock and lodge")
	beats.clear()
	_key(KEY_D, true)
	await _ticks(70)
	var stuck := walker.position
	var count := beats.size()
	await _ticks(55)
	_check(stuck.x > 3.9 and stuck.x < 4.5 and walker.position.distance_to(stuck) < 0.01
		and not player.playing and count == beats.size(), "holding D against the shut door")
	_key(KEY_D, false)
	# Step back, face the door with the actual look input, and open E
	# mid-footfall. A visiting player should not bring a footstep inside.
	await _hold(KEY_A, 26)
	for _i in 3:
		var event := InputEventMouseMotion.new()
		event.position = Vector2(root.size) * 0.5
		event.global_position = event.position
		event.relative = Vector2(PI / (6.0 * 0.0024), 0)
		event.screen_relative = event.relative
		root.push_input(event, true)
	await _ticks(2)
	_key(KEY_W, true)
	await _ticks(18)
	_check(lake._can_open_shop() and player.playing, "approach the keeper's door")
	_tap(KEY_E)
	_check(lake.screen == "shop" and not player.playing and lake.audible, "visit cuts steps only")
	_key(KEY_W, false)
	_tap(KEY_ESCAPE)
	_check(lake.screen == "play" and lake.audible, "the shop lets out onto the water, sound still on")
	await _reset()
	await _hold(KEY_S, 156)
	_check(walker.position.z > 43.0 and absf(walker.position.x) < 0.1
		and beats.count("soil") >= 3 and beats[-1] == "soil", "earth beyond gravel shoulder")
	_check(waves.size() == 3 and waves.wood != waves.gravel and waves.gravel != waves.soil
		and waves.wood != waves.soil, "different sound data, not renamed tracks")
	for pcm: PackedByteArray in waves.values():
		var peak := 0
		for i in range(0, pcm.size(), 2):
			peak = maxi(peak, absi(pcm.decode_s16(i)))
		_check(peak > 6000 and peak <= 30000 and pcm.decode_s16(0) == 0
			and pcm.decode_s16(pcm.size() - 2) == 0, "bounded audible PCM")


func _cadence() -> void:
	await _reset()
	await _hold(KEY_W, 72)
	var walked := beats.size()
	var distance := 36.0 - walker.position.z
	await _reset()
	_key(KEY_SHIFT, true)
	await _hold(KEY_W, 72)
	_key(KEY_SHIFT, false)
	_check(walked >= 3 and beats.size() > walked and beats.size() <= 6
		and distance > 3.5 and 36.0 - walker.position.z > distance * 1.7, "running stride")
	await _reset()
	_key(KEY_SPACE, true)
	_key(KEY_W, true)
	await _ticks(20)
	_check(not walker.is_on_floor() and walker.position.z < 35.4 and beats.is_empty(), "moving in air")
	_key(KEY_SPACE, false)
	_key(KEY_W, false)
	await _ticks(45)
	_check(walker.is_on_floor() and beats.is_empty(), "landing without travel")
	for menu_key in [KEY_M, KEY_R, KEY_I, KEY_J, KEY_T, KEY_ESCAPE]:
		await _reset()
		if not lake.audible:
			_tap(KEY_M)
		_key(KEY_W, true)
		await _ticks(18)
		_check(beats.size() == 1 and player.playing, "active step before stop")
		_tap(menu_key)
		_check(not player.playing, "stop the live voice at once")
		await _ticks(24)
		_check(beats.size() == 1, "held W cannot leak through stop")
		_key(KEY_W, false)
		if lake.screen == "tank":
			_tap(KEY_ESCAPE)
		if lake.screen != "play":
			_tap(KEY_ENTER)
		await _ticks(15)
		_check(lake.screen == "play" and beats.size() == 1, "no deferred step on return")


func _run() -> void:
	var home := OS.get_environment("HOME")
	var data := OS.get_environment("XDG_DATA_HOME")
	if (DisplayServer.get_name() != "headless" or not OS.has_feature("linux")
			or Engine.get_version_info().hex != 0x040800 or Engine.physics_ticks_per_second != 60
			or not home.is_absolute_path() or data != home.path_join("data")
			or not OS.get_user_data_dir().begins_with(data + "/")
			or ProjectSettings.globalize_path("res://project.godot") != home.path_join("fishing_3d/project.godot")):
		quit(2)
		return
	var folder := DirAccess.create_temp("sanbit-step-" + Crypto.new().generate_random_bytes(12).hex_encode(), true)
	if folder == null or not folder.get_files().is_empty() or not folder.get_directories().is_empty():
		quit(2)
		return
	var path := folder.get_current_dir()
	lake = LAKE.instantiate()
	lake.save_path = path.path_join("journal.json")
	lake.aquarium_save_path = path.path_join("decor.json")
	lake._shop_profile_dir = path
	root.add_child(lake)
	walker = lake.p
	player = lake.p.footsteps
	await physics_frame
	await _route()
	if fault.is_empty():
		await _cadence()
	lake.set_audio(false)
	_check(lake.records.is_empty() and lake.f.phase == "idle" and Array(folder.get_files()) == ["settings.cfg"]
		and folder.get_directories().is_empty(), "no cast or write but the sound switch")
	folder.remove("settings.cfg")
	await create_timer(0.55).timeout
	lake.free()
	# A frog may be mid-call: the mixer lets go of its sound a few frames later.
	for _i in 12: await process_frame
	folder = null
	if DirAccess.remove_absolute(path) != OK or not fault.is_empty():
		quit(1)
		return
	print("Footsteps: wood dock, gravel, soil; walk/run, blocked, jump, reset, menus, M; 0 writes")
	quit(0)


func _initialize() -> void:
	_run.call_deferred()
