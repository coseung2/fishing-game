extends SceneTree
## CI: (?m)^Footsteps: wood dock/lodge, gravel, soil; walk/run, blocked, jump, reset, menus, M; 0 writes$
## CI: (?m)^Footstep guards: stock ground fallback, restored gravel, malformed surface data, true M help$
## Stock Lake at 60 Hz in the existing disposable CI checkout. Observe the
## actual player/PCM, not speaker quality. No forced surfaces or teleports.

const LAKE := preload("res://Lake.tscn")
const FOOTSTEPS := preload("res://scripts/audio/SurfaceFootsteps.gd")
var lake: Node
var player: FOOTSTEPS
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


func _check_help(context: String) -> void:
	var caption: String = lake.hint.text
	_check(lake.screen == context and lake.hint.visible
		and caption.count("M 게임 소리 켜기/끄기(발소리 포함)") == 1
		and not caption.contains("M 새소리"), context + ": accurate audio help")
	_tap(KEY_M)
	_check(not lake.audible and not player.playing, context + ": guidance does not change input")


func _test_mesh_guards() -> void:
	# At the normal diagonal path's centre, not a relocated player or a mock.
	var path := lake.w.get_node_or_null("HeroApproach/WeatheredGravel") as MeshInstance3D
	var source: ArrayMesh = path.mesh as ArrayMesh if path != null else null
	_check(source != null and walker.is_on_floor() and player._underfoot(walker) == &"gravel",
		"actual authored gravel on the walking route")
	if source == null:
		return

	var data := source.surface_get_arrays(0)
	_check(FOOTSTEPS._valid_gravel_surface(data), "imported stock triangle arrays")
	# Unsafe array shapes go to the same validator as the mesh, never through
	# ArrayMesh.add_surface_from_arrays (which itself reports native errors).
	var wrong := [
		[Mesh.ARRAY_VERTEX, null], [Mesh.ARRAY_VERTEX, PackedVector2Array()],
		[Mesh.ARRAY_COLOR, null], [Mesh.ARRAY_COLOR, PackedColorArray()],
		[Mesh.ARRAY_COLOR, PackedColorArray([Color.WHITE])],
		[Mesh.ARRAY_INDEX, null], [Mesh.ARRAY_INDEX, PackedInt32Array()],
		[Mesh.ARRAY_INDEX, PackedInt32Array([0, 1])],
		[Mesh.ARRAY_INDEX, PackedInt32Array([0, 1, 2, 0])],
		[Mesh.ARRAY_INDEX, PackedInt32Array([0, -1, 2])],
		[Mesh.ARRAY_INDEX, PackedInt32Array([0, data[Mesh.ARRAY_VERTEX].size(), 2])],
		[Mesh.ARRAY_INDEX, PackedInt32Array([0, 0, 0])],
	]
	_check(not FOOTSTEPS._valid_gravel_surface([]), "empty surface descriptor")
	for i in wrong.size():
		var broken := data.duplicate()
		broken[wrong[i][0]] = wrong[i][1]
		_check(not FOOTSTEPS._valid_gravel_surface(broken), "malformed surface case %d" % i)
	var opacity := data.duplicate(true)
	var colors: PackedColorArray = opacity[Mesh.ARRAY_COLOR].duplicate()
	colors[0] = Color(1, 1, 1, NAN)
	opacity[Mesh.ARRAY_COLOR] = colors
	_check(not FOOTSTEPS._valid_gravel_surface(opacity), "nonfinite opacity")

	path.name = &"UnboundWeatheredGravel"
	player.bind_terrain(lake.w)
	_check(player._underfoot(walker) == &"soil", "missing path falls back to its real soil")
	path.name = &"WeatheredGravel"
	path.mesh = null
	player.bind_terrain(lake.w)
	_check(player._underfoot(walker) == &"soil", "null mesh falls back to soil")
	path.mesh = ArrayMesh.new()
	player.bind_terrain(lake.w)
	_check(player._underfoot(walker) == &"soil", "zero surfaces falls back to soil")
	var unpainted := ArrayMesh.new()
	var unpainted_data := data.duplicate()
	unpainted_data[Mesh.ARRAY_COLOR] = null
	unpainted.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, unpainted_data)
	path.mesh = unpainted
	player.bind_terrain(lake.w)
	_check(player._underfoot(walker) == &"soil", "mesh without painted colors falls back to soil")
	path.mesh = source
	player.bind_terrain(lake.w)
	_check(player._underfoot(walker) == &"gravel", "restored authored gravel")
	path.mesh = null
	_check(player._underfoot(walker) == &"soil", "changed mesh cannot reuse cached gravel")
	path.mesh = source


func _route() -> void:
	_check_help("intro")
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
	await _ticks(76)
	_test_mesh_guards()
	await _ticks(14)
	_key(KEY_D, false)
	_key(KEY_S, false)
	await _ticks(18)
	_check(beats.count("gravel") >= 2 and walker.position.x > 3.0 and walker.position.x < 4.0
		and absf(walker.position.z - 42.0) < 0.25, "gravel between dock and lodge")
	beats.clear()
	await _hold(KEY_D, 80)
	_check(beats.count("wood") >= 2 and walker.position.x > 6.3 and walker.position.y > 0.6, "lodge plank floor")
	_key(KEY_D, true)
	await _ticks(50)
	var stuck := walker.position
	var count := beats.size()
	await _ticks(55)
	_check(stuck.x > 8.3 and stuck.x < 8.85 and walker.position.distance_to(stuck) < 0.01
		and not player.playing and count == beats.size(), "holding D against the actual counter")
	_key(KEY_D, false)
	# Step back, face the counter with the actual look input, and open E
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
	_check(lake._can_open_shop() and player.playing, "approach service counter")
	_tap(KEY_E)
	_check(lake.screen == "shop" and not player.playing and lake.audible, "visit cuts steps only")
	_key(KEY_W, false)
	_tap(KEY_ESCAPE)
	_tap(KEY_ENTER)
	_tap(KEY_M)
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
		if menu_key == KEY_ESCAPE:
			_check_help("pause")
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
			or Engine.get_version_info().hex != 0x040601 or Engine.physics_ticks_per_second != 60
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
	_check(lake.records.is_empty() and lake.f.phase == "idle" and folder.get_files().is_empty()
		and folder.get_directories().is_empty(), "no cast or write")
	await create_timer(0.55).timeout
	lake.free()
	folder = null
	if DirAccess.remove_absolute(path) != OK or not fault.is_empty():
		quit(1)
		return
	print("Footstep guards: stock ground fallback, restored gravel, malformed surface data, true M help")
	print("Footsteps: wood dock/lodge, gravel, soil; walk/run, blocked, jump, reset, menus, M; 0 writes")
	quit(0)


func _initialize() -> void:
	_run.call_deferred()
