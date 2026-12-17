extends SceneTree
## CI: (?m)^Weather phase 1: 51 checks, 0 failures, no writes$
## Isolated Linux Godot 4.6.1 with the same HOME/layout as ci/godot_web_gate.py.
## Native dispatched input and direct spatial queries. No renderer or FPS claim.

const MODEL := preload("res://WeatherState.gd")
const PRESETS := preload("res://WeatherPresets.gd")
const LAKE := preload("res://Lake.tscn")
const CLEAR := PRESETS.CLEAR_WEIGHTS
const GOLD := Vector3(0.0, 1.0, 0.0)
const MIST := Vector3(0.0, 0.0, 1.0)
const TICK := 1.0 / 60.0
var checks := 0
var failures := 0
var lake: Node

func _initialize() -> void:
	_run.call_deferred()

func _need(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("WEATHER_FAIL: ", why)

func _key(code: Key, down: bool, modifiers: int = 0, echo: bool = false) -> void:
	var e := InputEventKey.new()
	e.keycode=code
	e.physical_keycode=code
	e.pressed=down
	e.echo=echo
	e.shift_pressed=bool(modifiers & 1)
	e.ctrl_pressed=bool(modifiers & 2)
	e.alt_pressed=bool(modifiers & 4)
	e.meta_pressed=bool(modifiers & 8)
	root.push_input(e, true)

func _tap(code: Key, modifiers: int = 0) -> void:
	_key(code, true, modifiers)
	_key(code, false, modifiers)

func _left(down: bool, canceled: bool = false) -> void:
	var e := InputEventMouseButton.new()
	e.button_index=MOUSE_BUTTON_LEFT
	e.pressed=down
	e.canceled=canceled
	e.position=Vector2(root.size) * 0.5
	e.global_position=e.position
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(e, true)

func _right(down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index=MOUSE_BUTTON_RIGHT
	e.pressed=down
	e.position=Vector2(root.size) * 0.5
	e.global_position=e.position
	e.button_mask=MOUSE_BUTTON_MASK_RIGHT if down else 0
	root.push_input(e, true)

func _step(count: int, dt: float) -> void:
	for _i in count:
		lake._process(dt)

func _weight() -> Vector3:
	return lake.w._weather.weights()

func _applied() -> Vector3:
	return lake.w._weather_applied

func _below() -> Dictionary:
	var at: Vector3=lake.p.global_position
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2.0, at - Vector3.UP * 3.0)
	q.exclude=[lake.p.get_rid()]
	return lake.w.get_world_3d().direct_space_state.intersect_ray(q)

func _stock() -> bool:
	var env: Environment=lake.w._weather_env
	var lamp: DirectionalLight3D=lake.w.sun
	return (_applied() == CLEAR and env.fog_enabled
		and env.ambient_light_source == Environment.AMBIENT_SOURCE_COLOR
		and env.background_mode == Environment.BG_SKY
		and is_equal_approx(env.ambient_light_energy, 0.73)
		and env.ambient_light_color.is_equal_approx(Color("c3d2dc"))
		and is_equal_approx(env.fog_density, 0.0056) and env.fog_sun_scatter == 0.0
		and env.fog_light_color.is_equal_approx(Color("97abb4"))
		and lamp.rotation_degrees.is_equal_approx(Vector3(-32.0,72.0,0.0))
		and lamp.light_color.is_equal_approx(Color("ffe3ba"))
		and is_equal_approx(lamp.light_energy, 1.04)
		and is_equal_approx(lamp.light_angular_distance, 0.25)
		and lamp.directional_shadow_max_distance == 48.0)

func _pure() -> void:
	var state := MODEL.new()
	_need(state.weights() == CLEAR and state.target() == PRESETS.Id.CLEAR, "initial exact clear")
	_need(not state.select(-1) and not state.select(PRESETS.COUNT) and state.weights() == CLEAR, "invalid selection is inert")
	var invalid := not state.advance(TICK)
	for dt in [INF, NAN, -1.0, 0.0]:
		invalid=invalid and not state.advance(dt)
	_need(invalid and state.weights() == CLEAR, "stable/invalid ticks are inert")
	var stock := PRESETS.sample(CLEAR)
	_need(stock.sky_payload == Vector4.ZERO and stock.wind == PRESETS.OLD_WIND
		and stock.wave == 1.0 and stock.water_tint == Vector3.ONE, "exact neutral uniforms")
	var gold := PRESETS.sample(GOLD)
	var fog := PRESETS.sample(MIST)
	_need(PRESETS.HOURS == [18.0, 19.5, 6.5] and gold.sun_rotation.x == -6.0
		and fog.sun_rotation.x == -14.0 and stock.sun_rotation.x == -32.0, "authored keyframe hours and sun elevations")
	_need(gold.fog_density < stock.fog_density and fog.fog_density > stock.fog_density
		and fog.wave < gold.wave and gold.wave < stock.wave and fog.sun_energy < gold.sun_energy,
		"preset lighting and wind are distinct")
	for v in [stock, gold, fog]:
		_need(v.wind.length() > 0.99 and v.wind.length() < 1.01 and v.fog_density > 0.0
			and v.fog_density <= 0.02 and v.sun_energy > 0.0 and v.sun_energy <= 1.1
			and v.ambient_energy > 0.0 and v.ambient_energy <= 1.0, "palette bounds")
	_need(state.cycle() == PRESETS.Id.GOLDEN_HOUR and state.weights() == CLEAR, "K target does not pop")
	_need(not state.advance(INF) and not state.advance(NAN) and state.weights() == CLEAR, "active transition rejects nonfinite time")
	var smooth := true
	var before := state.weights()
	for _i in 180:
		state.advance(TICK)
		var after := state.weights()
		smooth=smooth and after.x<=before.x and after.y>=before.y and after.z==0.0
		smooth=smooth and absf(after.x+after.y+after.z-1.0)<0.00001 and (after-before).length()<0.013
		before=after
	_need(smooth and state.weights() == GOLD and not state.advance(TICK), "bounded smooth monotonic transition with exact endpoint")
	_need(state.cycle() == PRESETS.Id.MORNING_FOG and state.weights() == GOLD, "gold to morning C0 continuity")
	state.advance(120.0)
	_need(state.weights().z > 0.0 and state.weights().z < 0.004, "long gap is capped, not fast-forwarded")
	before=state.weights()
	_need(state.cycle() == PRESETS.Id.CLEAR and state.weights() == before, "mid-blend retarget interpolates the currently visible blend")
	for _i in 60:
		state.advance(0.05)
	_need(state.weights() == CLEAR and state.target() == PRESETS.Id.CLEAR, "normal cycle restores exact neutral")
	var same := MODEL.new()
	state.cycle()
	same.cycle()
	for _i in 90:
		state.advance(TICK)
	for _i in 30:
		same.advance(0.05)
	_need(state.weights().is_equal_approx(same.weights()) and state.weights().is_equal_approx(Vector3(0.5,0.5,0.0)), "partition-stable elapsed blend")
	state.reset()
	_need(state.target() == PRESETS.Id.CLEAR and state.weights() == CLEAR and not state.advance(TICK), "emergency reset retires active blend")

func _exercise() -> void:
	var view: SubViewport=lake.w.reflection
	var mirror: Camera3D=lake.w.mirror
	var env: Environment=lake.w._weather_env
	var water: ShaderMaterial=lake.w.water.material_override
	var dock := _below()
	_need(lake.screen == "intro" and lake.f.phase == "idle" and _stock(), "unmodified title weather")
	_need(not dock.is_empty() and is_equal_approx(dock.position.y, 0.575), "actual stock pier collider")
	_need(lake.w.get_children().filter(func(node): return node is SubViewport).size() == 1
		and mirror.get_parent() == view and mirror.cull_mask == 1
		and water.get_shader_parameter(&"surface") == view.get_texture()
		and view.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "exact original single mirror path")
	_tap(KEY_K)
	_need(lake.screen == "intro" and lake.w._weather.target() == PRESETS.Id.CLEAR, "inactive title does not accept K")
	_tap(KEY_ENTER)
	_need(lake.screen == "play" and lake.pointer.mode == "locked", "normal existing play entry")
	for mask in [2, 4, 8]:
		_tap(KEY_K, mask)
	_key(KEY_K, true, 0, true)
	_key(KEY_K, false)
	_need(lake.w._weather.target() == PRESETS.Id.CLEAR, "modifier/echo controls ignored")
	lake.pointer.mode="pending" # Pure native fixture; not a browser lock claim.
	_tap(KEY_K)
	_need(lake.w._weather.target() == PRESETS.Id.CLEAR and lake.screen == "play", "unconfirmed pointer is inert")
	lake.pointer.mode="locked"
	seed(54787)
	var expected := randi()
	seed(54787)
	_tap(KEY_K)
	_key(KEY_K, true, 0, true)
	_key(KEY_K, false)
	_need(_weight() == CLEAR and lake.w._weather.target() == PRESETS.Id.GOLDEN_HOUR
		and lake.f.phase == "idle" and not lake.f.held and not lake.pointer.down, "K targets once with no cast/pull")
	_step(20, 0.05)
	var sky := _weight()
	_need(sky.y > 0.0 and _applied() == sky and env.fog_density < 0.0056
		and lake.w.sun.light_energy < 1.04 and water.get_shader_parameter(&"weather_wave") < 1.0,
		"same live blend binds fog, light and water")
	_need(randi() == expected, "key, visual tick and binding do not consume gameplay RNG")
	_tap(KEY_ESCAPE)
	_tap(KEY_K)
	_step(2, 0.05)
	_need(lake.screen == "pause" and _weight() == sky and _applied() == sky
		and lake.w._weather.target() == PRESETS.Id.GOLDEN_HOUR, "pause freezes weather; K does not resume or retarget")
	_tap(KEY_ENTER)
	_step(1, 0.05)
	_need(lake.screen == "play" and _weight().y > sky.y, "deliberate re-entry resumes smoothly")
	lake.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	_tap(KEY_K)
	_need(lake.screen == "pause" and lake.w._weather.target() == PRESETS.Id.GOLDEN_HOUR, "normal focus-loss pause blocks K")
	_tap(KEY_ENTER)
	lake.pointer.mode="lost"
	_tap(KEY_K)
	_need(lake.screen == "pause" and lake.w._weather.target() == PRESETS.Id.GOLDEN_HOUR, "normal pointer loss blocks K")
	_tap(KEY_ENTER)
	_right(true)
	_tap(KEY_K)
	_need(lake._right_down and lake.p.zoom and lake.w._weather.target() == PRESETS.Id.GOLDEN_HOUR,
		"held right keeps original zoom and excludes K")
	_right(false)
	_need(not lake._right_down and not lake.p.zoom, "normal right release remains intact")
	_left(true)
	_need(lake.f.phase == "charge" and lake.pointer.down, "ordinary left click still starts the real charge")
	_tap(KEY_K)
	_tap(KEY_K, 1)
	_need(lake.f.phase == "charge" and lake.w._weather.target() == PRESETS.Id.GOLDEN_HOUR, "K and Shift+K cannot affect an owned cast")
	_left(false, true)
	_need(lake.f.phase == "idle" and not lake.pointer.down, "ordinary canceled mouse release keeps stock behavior")
	sky=_weight()
	_tap(KEY_T)
	_need(lake.screen == "tank" and lake.tank_cam.current and _weight() == sky and _stock()
		and water.get_shader_parameter(&"weather_tint") == Vector3.ONE, "real aquarium entry keeps stock tank light")
	_tap(KEY_K)
	_step(2, 0.05)
	_need(_weight() == sky and _applied() == CLEAR, "tank freezes time and does not route K to lake")
	_tap(KEY_ESCAPE)
	_need(lake.screen == "pause" and _applied() == sky and not lake.tank_cam.current, "tank exit restores exact pre-visit lake blend")
	_tap(KEY_ENTER)
	_tap(KEY_G)
	_step(1, 0.05)
	_need(not lake.w.sun.shadow_enabled and view.size.x == 384, "original G shadow-off resolution remains")
	_tap(KEY_G)
	_step(1, 0.05)
	_need(lake.w.sun.shadow_enabled and view.size.x == 640, "original G shadow-on resolution remains")
	_tap(KEY_K)
	_step(60, 0.05)
	_need(_applied() == MIST and env.fog_density > 0.012 and env.fog_sun_scatter == 0.0, "morning binds actual denser fog")
	_need(is_equal_approx(lake.w.sun.light_energy, 0.55)
			and water.get_shader_parameter(&"weather_wave") < 0.65, "morning binds energy and calm water")
	_tap(KEY_K)
	_step(60, 0.05)
	_need(_weight() == CLEAR and _stock() and water.get_shader_parameter(&"weather_wind") == PRESETS.OLD_WIND
		and water.get_shader_parameter(&"weather_wave") == 1.0, "normal cycle restores original values")
	_tap(KEY_K)
	_step(10, 0.05)
	_need(_weight() != CLEAR and not _stock(), "emergency reset has a non-clear positive control")
	_tap(KEY_K, 1)
	_need(_weight() == CLEAR and _stock() and lake.screen == "play", "Shift+K immediately restores clear without leaving play")
	lake.pointer.mode="drag"
	_tap(KEY_K)
	_need(lake.w._weather.target() == PRESETS.Id.GOLDEN_HOUR and lake.pointer.mode == "drag",
		"ordinary confirmed drag fallback accepts keyboard weather without relocking")
	var after := _below()
	_need(not after.is_empty() and after.get("position") == dock.get("position")
		and after.get("rid") == dock.get("rid") and water.get_shader_parameter(&"surface") == view.get_texture()
		and lake.w.reflection == view and lake.w.mirror == mirror, "stock collision and sole reflection unchanged")

func _run() -> void:
	var home := OS.get_environment("HOME")
	var data := OS.get_environment("XDG_DATA_HOME")
	if (DisplayServer.get_name() != "headless" or not OS.has_feature("linux")
			or Engine.get_version_info().hex != 0x040601
			or not str(Engine.get_version_info().hash).begins_with("14d19694e")
			or not home.is_absolute_path() or data != home.path_join("data")
			or not OS.get_user_data_dir().begins_with(data + "/")
			or ProjectSettings.globalize_path("res://project.godot") != home.path_join("fishing_3d/project.godot")):
		printerr("WEATHER_FAIL: use isolated official Linux headless 4.6.1 CI layout")
		quit(2)
		return
	_pure()
	var folder := DirAccess.create_temp("sanbit-weather-" + Crypto.new().generate_random_bytes(12).hex_encode(), true)
	if folder == null or not folder.get_files().is_empty() or not folder.get_directories().is_empty():
		quit(2)
		return
	var path := folder.get_current_dir()
	lake=LAKE.instantiate()
	lake.save_path=path.path_join("catch.json")
	lake.aquarium_save_path=path.path_join("tank.json")
	lake._shop_profile_dir=path
	root.add_child(lake)
	lake.set_process(false)
	lake.set_physics_process(false)
	await physics_frame
	_exercise()
	_need(folder.get_files().is_empty() and folder.get_directories().is_empty() and lake.records.is_empty(), "no game save, aquarium or wallet files ever produced")
	lake.free()
	folder=null
	_need(DirAccess.remove_absolute(path) == OK, "only generated empty fixture directory removed")
	if failures != 0 or checks != 51:
		printerr("WEATHER_FAIL: ", checks, " checks, ", failures, " failures")
		quit(1)
		return
	print("Weather phase 1: ", checks, " checks, 0 failures, no writes")
	quit(0)
