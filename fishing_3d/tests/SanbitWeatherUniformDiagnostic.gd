extends SceneTree
## Opt-in, headless exact diagnostic only, deliberately not auto-enrolled in CI.
## Never use as the smooth #75 feature test or proof of visible/GPU behavior.
## Real input and original asset closure only. No menu/travel/phase assignment.
const Places := preload("res://maps/MapCatalog.gd")
const Rigs := preload("res://scripts/fishing/Rigs.gd")
const JEJU := "jeju_rocks"
const SANBIT := "sanbit_reservoir"
const CLEAR := 0
const GOLDEN_HOUR := 1
const MORNING_FOG := 2
const DIAGNOSTIC := "sanbit-uniforms-v1"
const EXPECTED_CHECKS := 34
const DIAGNOSTIC_POSTS := {
  "res://Lake.gd": "460f1693dd0d9e925cbbf51a5a7de5a7df2cba12",
  "res://Reservoir.gd": "5c1bc100795f8cd8137a6a73e168e0ec0f931481",
}
const EXACT_STOCK_BLOBS := {
  "res://Angling.gd": "418ee6a373c727e4c2c86bbcb08334bfb5072af2",
  "res://Clouds.gdshader": "2f6de6cc99b493c171849da13b2c6216db6da8f4",
  "res://Hud.gd": "9e015eb98bd2d1cb3fdc36a2d52aafb1704ced2c",
  "res://Lake.gd.uid": "d3f92f73d79f77eaee673c2218914fc218614636",
  "res://Lake.tscn": "2212d91c6f9a8c7d5263c3de85cc83e73aa3ff6a",
  "res://Reservoir.gd.uid": "4b8857f975e28c4a9807a8710a7cd760f2d96ceb",
  "res://Tackle.gd": "3075e775088b8387aca6943b163b182fbd444dcf",
  "res://Walker.gd": "2b0aa1f2e4b85e33a220036b46b35fa59d8dd7ab",
  "res://Water.gdshader": "6dc411c4fc01bff52a210d6baebb81c7a17b29f9",
  "res://assets/AquariumPresentation.gd": "a6211d9841b52c021e41c8009f30c6371fba71a4",
  "res://maps/JejuRocks.gd": "e30f852ea8dd66255580135608378045918b9769",
  "res://maps/MapBase.gd": "8c2fdd43b29a3aa64e36718f529b984a7115f8d6",
  "res://maps/MapCatalog.gd": "0093239b0eba82eae9265a5947b40150e45ee568",
  "res://maps/MapPicker.gd": "f923a3f762f9c432d2b42b353105c3f5791e4ee3",
  "res://project.godot": "18ac07af987c9ebae1ca6a2f22d1feb2a3452287",
  "res://scripts/aquarium/AquariumNavigator.gd": "96398f3fc68b36ba7b6dd53b515fb415f3aee2be",
  "res://scripts/fishing/Rigs.gd": "dc962180d989c1b5a2c41f9bcc8a1d71b911145c",
  "res://scripts/input/FishingPointer.gd": "6bacd08f1b9eb06acc2c9c994e35650d3b8aaeaf",
  "res://scripts/shop/StationShop.gd": "e3d33139ca4425cf04b462fd8f27c178d99ad0bb",
}
const SKY_PARAMS := [&"horizon", &"zenith", &"cloud_light", &"cloud_dark", &"cover"]
const WATER_PARAMS := [&"deep", &"shallow", &"reflect_far", &"reflect_near"]

class UnhandledK extends Node:
	var shifted_presses: Array[bool] = []
	func _unhandled_key_input(event: InputEvent) -> void:
		var key := event as InputEventKey
		if key != null and key.pressed and not key.echo and key.physical_keycode == KEY_K:
			shifted_presses.append(key.shift_pressed)
		# Observe without marking handled; Z still goes to actual Angling.

var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, what: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("SANBIT_JEJU_WEATHER_FAIL: ", what)
	return ok

func key(code: Key, shifted := false, ctrl := false) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = down
		event.shift_pressed = shifted
		event.ctrl_pressed = ctrl
		Input.parse_input_event(event)
		Input.flush_buffered_events()

func left(down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.position = root.get_visible_rect().size * Vector2(.47,.48)
	event.global_position = event.position
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func frames(count: int) -> void:
	for i in count:
		await physics_frame

func at_weather(game, wanted: int, hidden := false) -> bool:
	return game.w.get("_weather_mode") == wanted and game.w.get("_weather_aquarium") == hidden \
		and game.w.get("_weather_applied") == (CLEAR if hidden else wanted)


func param_list(material: ShaderMaterial, names: Array) -> Array:
	var values: Array = []
	for param: StringName in names:
		values.append(material.get_shader_parameter(param))
	return values


func repeat_k() -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = KEY_K
		event.keycode = KEY_K
		event.pressed = down
		event.echo = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func native_key_guard() -> bool:
	var home := OS.get_environment("HOME")
	var data := OS.get_environment("XDG_DATA_HOME")
	var engine := Engine.get_version_info()
	return DisplayServer.get_name() == "headless" and engine.hex == 0x040601 and engine.status == "stable" \
		and String(engine.get("hash", "")).begins_with("14d19694e") \
		and Engine.physics_ticks_per_second == 60 and not OS.has_feature("web") \
		and home.is_absolute_path() and data == home.path_join("data") \
		and OS.get_user_data_dir().begins_with(data + "/") \
		and ProjectSettings.globalize_path("res://project.godot") == home.path_join("fishing_3d/project.godot")

func git_blob(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty() or bytes.size() > 200000:
		return ""
	var ctx := HashingContext.new()
	if ctx.start(HashingContext.HASH_SHA1) != OK:
		return ""
	ctx.update(("blob %d" % bytes.size()).to_utf8_buffer())
	ctx.update(PackedByteArray([0]))
	ctx.update(bytes)
	return ctx.finish().hex_encode()

func source_guard() -> bool:
	for pins: Dictionary in [DIAGNOSTIC_POSTS, EXACT_STOCK_BLOBS]:
		for path: String in pins:
			if git_blob(path) != pins[path]:
				printerr("SANBIT_JEJU_WEATHER_FAIL: exact diagnostic or stock blob mismatch: ", path)
				return false
	return String(ProjectSettings.get_setting("application/run/main_scene","")) == "res://Lake.tscn"


func render_signature(game) -> Dictionary:
	var environment: Environment
	for child in game.w.get_children():
		if child is WorldEnvironment:
			environment = child.environment
			break
	if not is_instance_valid(environment) or not is_instance_valid(environment.sky):
		return {}
	var sky := environment.sky.sky_material as ShaderMaterial
	var water := game.w.water.material_override as ShaderMaterial
	var sun: DirectionalLight3D = game.w.sun
	var reflection: SubViewport = game.w.reflection
	var mirror: Camera3D = game.w.mirror
	if not is_instance_valid(sun) or sky == null or water == null or sky.shader == null or water.shader == null:
		return {}
	# Fixed authored settings only, not animated waves, reflected frames or map time.
	return {"identity": game.w.get_instance_id(), "sky": sky.shader.resource_path, "water": water.shader.resource_path,
		"fog": environment.fog_density, "fog_color": environment.fog_light_color,
		"ambient": environment.ambient_light_color, "ambient_energy": environment.ambient_light_energy,
		"sun_angle": sun.rotation_degrees, "sun_light": sun.light_color, "sun_energy": sun.light_energy,
		"shadow": sun.shadow_enabled, "fog_sun_scatter": environment.fog_sun_scatter,
		"sky_params": param_list(sky, SKY_PARAMS), "water_params": param_list(water, WATER_PARAMS),
		"sky_material": sky.get_instance_id(), "water_material": water.get_instance_id(),
		"environment": environment.get_instance_id(), "sky_resource": environment.sky.get_instance_id(),
		"viewport": reflection.get_instance_id(), "mirror": mirror.get_instance_id(),
		"mirror_shape": [reflection.size, reflection.render_target_update_mode, mirror.cull_mask,
			mirror.current, reflection.get_child_count()], "surface": water.get_shader_parameter("surface"),
		"other_water": param_list(water, [&"flow", &"swell", &"murk", &"clarity"])}

func tackle_readout(game) -> Dictionary:
	var line: Dictionary = game.f._cast_loadout
	return {"bait": game.f.bait, "minnow": game.f.minnow_equipped, "bail": game.f.bail_open,
		"held": game.f.held, "loadout": line.duplicate(true)}

func transition_play(game, to_id: String) -> bool:
	# Navigation deliberately uses native Escape + one physical arrow + Enter.
	key(KEY_ESCAPE)
	await process_frame
	if game.screen != "pause":
		return false
	key(KEY_LEFT if to_id == JEJU else KEY_RIGHT)
	# The existing picker auto-travels after 350ms. Verify synchronous choice
	# before a slow software frame can consume that interval.
	return game.picker.chosen() == to_id and game.map_id != to_id and game.screen == "pause"

func _exercise(game, observer: UnhandledK) -> void:
	await frames(4)
	if not check(game.screen == "intro" and game.map_id == SANBIT and game.has_method("_sanbit_weather_world")
			and game.w.get_script().resource_path == "res://Reservoir.gd"
			and str(game.w.get_script().get_script_constant_map().get("SANBIT_WEATHER_VERSION", "")) == DIAGNOSTIC,
			"true Sanbit title and reviewed discrete diagnostic API"):
		return
	key(KEY_K)
	key(KEY_K, true)
	check(at_weather(game, CLEAR), "title rejects K and Shift+K without changing the stock look")
	key(KEY_ENTER)
	await frames(24)
	if not check(game.screen == "play" and game.map_id == SANBIT and game._sanbit_weather_world() != null and game.f.phase == "idle",
			"normal Enter reaches idle Sanbit through real input"):
		return
	var clear := render_signature(game)
	var viewport_size := root.get_visible_rect().size
	var stock_mirror_size := Vector2i(640, maxi(144, roundi(640 * viewport_size.y / viewport_size.x)))
	if not check(at_weather(game, CLEAR) and not clear.is_empty()
			and clear.sky_params == [null, null, null, null, null]
			and clear.water_params == [null, null, null, null]
			and is_equal_approx(float(clear.fog), .0056) and clear.fog_color == Color("97abb4")
			and is_equal_approx(float(clear.sun_energy), 1.04) and clear.sun_light == Color("ffe3ba")
			and clear.mirror_shape == [stock_mirror_size, SubViewport.UPDATE_ALWAYS, 1, true, 1],
			"fresh Sanbit owns stock raw defaults, ordinary light and one live mirror"):
		return
	var material := game.w.water.material_override as ShaderMaterial
	var live_ring: Variant = material.get_shader_parameter("ring")
	var old_keys: int = observer.shifted_presses.size()
	key(KEY_K)
	var gold := render_signature(game)
	if not check(at_weather(game, GOLDEN_HOUR) and gold.sky_params[0] == Vector3(.90,.65,.42)
			and is_equal_approx(float(gold.fog), .0073) and gold.sun_light == Color("ffbd7c")
			and observer.shifted_presses.size() == old_keys,
			"native K selects authored gold and consumes this admitted press once"):
		return
	check(gold.sky_material == clear.sky_material and gold.sky_resource == clear.sky_resource
		and gold.water_material == clear.water_material and gold.environment == clear.environment
		and gold.viewport == clear.viewport and gold.mirror == clear.mirror and gold.mirror_shape == clear.mirror_shape
		and gold.surface == clear.surface and gold.other_water == clear.other_water
		and gold.sun_angle == clear.sun_angle and gold.shadow == clear.shadow
		and material.get_shader_parameter("ring") == live_ring,
		"same world/materials and reflection path, untouched live ring and other water/shadow parameters")
	repeat_k()
	check(at_weather(game, GOLDEN_HOUR) and render_signature(game) == gold,
		"echo press cannot cycle again or alter the last visible look")

	key(KEY_ESCAPE)
	await frames(3)
	key(KEY_K)
	key(KEY_K, true)
	await frames(8)
	check(game.screen == "pause" and at_weather(game, GOLDEN_HOUR) and render_signature(game) == gold,
		"real Escape pause guards both weather keys")
	key(KEY_ENTER)
	await frames(4)
	if not check(game.screen == "play" and at_weather(game, GOLDEN_HOUR), "real resume preserves the existing gold state"):
		return

	if not game.f.bail_open:
		key(KEY_V)
	left(true)
	await frames(8)
	if not check(game.f.phase == "charge", "ordinary mouse press enters real charge; no forced phase"):
		left(false)
		return
	key(KEY_K)
	key(KEY_K, true)
	await frames(4)
	check(game.f.phase == "charge" and at_weather(game, GOLDEN_HOUR),
		"held cast guard blocks K and Shift+K during actual charge")
	key(KEY_Q)
	left(false)
	await frames(6)
	if game.f.bail_open:
		key(KEY_V)
	if not check(game.f.phase == "idle" and not game.f.held and not game.gear.bob.visible,
			"native Q cancels charge without throwing or making a catch"):
		return
	key(KEY_K, false, true)
	await frames(3)
	check(at_weather(game, GOLDEN_HOUR), "Ctrl+K is guarded in ordinary play")

	key(KEY_K)
	var fog := render_signature(game)
	if not check(at_weather(game, MORNING_FOG)
			and fog.sky_params[0] == Vector3(.65,.73,.77)
			and is_equal_approx(float(fog.fog), .019), "native second K selects authored morning fog"):
		return
	key(KEY_T)
	await frames(8)
	if not check(game.screen == "tank" and game.tank_cam.current and at_weather(game, MORNING_FOG, true)
			and render_signature(game) == clear,
			"ordinary T opens actual aquarium with exactly stock world state but retains selected fog"):
		return
	key(KEY_K)
	key(KEY_K, true)
	await frames(8)
	check(game.screen == "tank" and at_weather(game, MORNING_FOG, true) and render_signature(game) == clear,
		"both weather keys are guarded while in the tank")
	key(KEY_T)
	await frames(8)
	if not check(game.screen == "pause" and not game.tank_cam.current and game.p.eye.current
			and at_weather(game, MORNING_FOG) and render_signature(game) == fog,
			"the actual T exit ends in pause and restores the existing Sanbit presentation"):
		return
	key(KEY_ENTER)
	await frames(6)
	if not check(game.screen == "play" and at_weather(game, MORNING_FOG) and render_signature(game) == fog,
			"separate real Enter resumes play and leaves the fog presentation unchanged"):
		return

	key(KEY_K)
	if not check(at_weather(game, CLEAR) and render_signature(game) == clear,
			"third normal K restores the entire stock snapshot and raw/null shader distinction"):
		return
	key(KEY_K)
	check(at_weather(game, GOLDEN_HOUR) and render_signature(game) == gold, "a fresh K begins another gold cycle")
	key(KEY_K, true)
	check(at_weather(game, CLEAR) and render_signature(game) == clear,
		"diagnostic Shift+K immediately resets to the exact stock state")
	key(KEY_K)
	if not check(at_weather(game, GOLDEN_HOUR) and render_signature(game) == gold,
			"leave Sanbit from a demonstrably nonclear state"):
		return
	var old_world: int = game.w.get_instance_id()
	var jeju_pending: bool = await transition_play(game, JEJU)
	if not check(jeju_pending, "real pause menu Left wraps its pending place to Jeju before world commit"):
		return
	key(KEY_ENTER)
	await frames(24)
	if not check(game.screen == "play" and game.map_id == JEJU and game.w.place_id == JEJU
			and game.w.get_script().resource_path == "res://maps/JejuRocks.gd"
			and game.w.get_instance_id() != old_world and game._sanbit_weather_world() == null,
			"native Enter really travels to the current original Jeju isolated from Sanbit controls"):
		return
	var snapshot := render_signature(game)
	var stock_rig: String = game.f.rig
	var stock_tackle := tackle_readout(game)
	if not check(snapshot.get("sky") == "res://Clouds.gdshader" and snapshot.get("water") == "res://Water.gdshader"
			and game.f.phase == "idle", "actual Jeju still uses both stock ordinary shaders and starts idle"):
		return
	var fallthrough := observer.shifted_presses.size()
	key(KEY_K)
	await frames(3)
	check(render_signature(game) == snapshot and game.f.rig == stock_rig
		and tackle_readout(game) == stock_tackle
		and observer.shifted_presses.size() == fallthrough + 1 and not observer.shifted_presses[fallthrough],
		"real Jeju K is not consumed by weather, changes no stable weather or rig value")
	key(KEY_K, true)
	await frames(3)
	check(render_signature(game) == snapshot and game.f.rig == stock_rig
		and tackle_readout(game) == stock_tackle
		and observer.shifted_presses.size() == fallthrough + 2
		and not observer.shifted_presses[fallthrough] and observer.shifted_presses[fallthrough+1],
		"real Jeju Shift+K is not consumed and cannot reset weather or rig")
	key(KEY_Z)
	await frames(3)
	check(game.f.rig != stock_rig and game.f.rig == Rigs.next(stock_rig) and game.f.phase == "idle"
		and tackle_readout(game) == stock_tackle and render_signature(game) == snapshot and game._sanbit_weather_world() == null,
		"real native Z changes only the rig among weather and tackle state on Jeju")

	var sanbit_pending: bool = await transition_play(game, SANBIT)
	if not check(sanbit_pending, "real pause menu Right wraps from Jeju back to pending Sanbit"):
		return
	key(KEY_ENTER)
	await frames(24)
	if not check(game.map_id == SANBIT and game.w.get_instance_id() != old_world and game._sanbit_weather_world() != null
			and game.screen == "play" and game.w.get_script().resource_path == "res://Reservoir.gd",
			"normal Enter really returns to a fresh original Sanbit"):
		return
	var home := render_signature(game)
	check(at_weather(game, CLEAR) and not home.is_empty()
		and home.sky_params == [null, null, null, null, null] and home.water_params == [null, null, null, null]
		and is_equal_approx(float(home.fog), .0056) and home.fog_color == Color("97abb4")
		and home.identity != clear.identity and home.environment != clear.environment
		and home.water_material != clear.water_material and home.viewport != clear.viewport,
		"entirely new Sanbit starts with stock/unset weather state, no copy from prior world")
	key(KEY_K)
	check(at_weather(game, GOLDEN_HOUR)
		and render_signature(game).fog_color == Color("b39b84"),
		"native K becomes live again after returning")
	key(KEY_K, true)
	check(at_weather(game, CLEAR), "native Shift+K works again after returning")

func _no_profile_files(folder: String) -> bool:
	var directory := DirAccess.open(folder)
	return directory != null and directory.get_files().is_empty() and directory.get_directories().is_empty()

func _run() -> void:
	if not native_key_guard() or not source_guard():
		printerr("SANBIT_JEJU_WEATHER_FAIL: opt in with both reviewed diagnostic blobs and isolated official 4.6.1 project")
		quit(2)
		return
	var scene := load("res://Lake.tscn") as PackedScene
	if scene == null:
		printerr("SANBIT_JEJU_WEATHER_FAIL: exact original Lake scene unavailable")
		quit(3)
		return
	var folder := "user://sanbit-jeju-weather-qa-" + Crypto.new().generate_random_bytes(12).hex_encode()
	if DirAccess.make_dir_absolute(folder) != OK or not _no_profile_files(folder):
		printerr("SANBIT_JEJU_WEATHER_FAIL: test requires a new empty isolated area")
		quit(4)
		return
	var observer := UnhandledK.new()
	root.add_child(observer)
	var game = scene.instantiate()
	game.save_path = folder.path_join("journal.json")
	game.aquarium_save_path = folder.path_join("decor.json")
	game._shop_profile_dir = folder
	root.add_child(game)
	await _exercise(game, observer)
	left(false)
	var clean: bool = game.catch_view().is_empty() and game._shop_wallet == null
	game.queue_free()
	observer.queue_free()
	await process_frame
	await process_frame
	check(clean and _no_profile_files(folder) and DirAccess.remove_absolute(folder) == OK,
		"no real or disposable journal, aquarium, wallet or profile files were written")
	if failures != 0 or checks != EXPECTED_CHECKS:
		printerr("SANBIT_UNIFORM_DIAGNOSTIC_FAIL checks=%d expected=%d failures=%d" % [checks, EXPECTED_CHECKS, failures])
		quit(1)
		return
	print("SANBIT_UNIFORM_DIAGNOSTIC_OK checks=%d failures=0 fixture_gameplay_files=0" % checks)
	quit(0)
