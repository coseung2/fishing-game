extends SceneTree
## Separate no-merge native-only trial. No auto-enrolment, renderer or FPS proof.
## Driver emits standard engine physical inputs. No game clock or sample writes.
const Rigs := preload("res://scripts/fishing/Rigs.gd")
const SANBIT := "sanbit_reservoir"
const JEJU := "jeju_rocks"
const CLEAR := 0
const GOLD := 1
const FOG := 2
const HZ := 60
const CURVE_TICKS := 180
const DT_EPS := 1e-9
const EXPECTED_CHECKS := 39
const SMOOTH_POSTS := {
	"res://Lake.gd": "2c6aab46d8ff7541d2b0920212a1e93b3509d0e2",
	"res://Reservoir.gd": "b19867f0a871b29ebc8caac3a8cbf66e24ed7923",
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
  "res://Water.gdshader": "12f3614e115628f3f67fe3ccf0cb3382f7307f40",
  "res://assets/AquariumPresentation.gd": "a6211d9841b52c021e41c8009f30c6371fba71a4",
  "res://maps/JejuRocks.gd": "68d7161a104140fe1522fbfaf28c768fcea5dffa",
  "res://maps/MapBase.gd": "b447f1fa1e767c5901d5e37a55e3045b4476287c",
  "res://maps/MapCatalog.gd": "0093239b0eba82eae9265a5947b40150e45ee568",
  "res://maps/MapPicker.gd": "f923a3f762f9c432d2b42b353105c3f5791e4ee3",
  "res://project.godot": "6732e774325e39b4e26deb5709a78534481db6c9",
  "res://scripts/aquarium/AquariumNavigator.gd": "96398f3fc68b36ba7b6dd53b515fb415f3aee2be",
  "res://scripts/fishing/Rigs.gd": "dc962180d989c1b5a2c41f9bcc8a1d71b911145c",
  "res://scripts/input/FishingPointer.gd": "6bacd08f1b9eb06acc2c9c994e35650d3b8aaeaf",
  "res://scripts/shop/StationShop.gd": "e3d33139ca4425cf04b462fd8f27c178d99ad0bb",
  "res://maps/Fidelity.gd": "fe5a54438b8fcd23763badc5df4d506e561ea0a0",
  "res://maps/RockKit.gd": "f60419d5f10d50089c764d927e7221e52aca00d4",
  "res://export_presets.cfg": "d278c72ef930667ce2288bd4ba14f3ef81f1cc85",
}
const SKY_PARAMS := [&"horizon", &"zenith", &"cloud_light", &"cloud_dark", &"cover"]
const WATER_PARAMS := [&"deep", &"shallow", &"reflect_far", &"reflect_near"]

class ObserveAfterLake extends Node:
	var take: Callable
	var sample: Dictionary = {}
	var serial := 0
	var engine_frame := -1
	var seconds := 0.0
	var passed_k: Array[bool] = []

	func _physics_process(delta: float) -> void:
		# Read only, also on menu ticks; product still owns any scene changes.
		if not take.is_valid():
			return
		seconds=delta
		engine_frame=Engine.get_physics_frames()
		serial+=1
		sample=take.call()

	func _unhandled_key_input(event: InputEvent) -> void:
		var press := event as InputEventKey
		if press!=null and press.pressed and not press.echo and press.physical_keycode==KEY_K:
			passed_k.append(press.shift_pressed)

var checks := 0
var failures := 0
var complete_curves := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, what: String) -> bool:
	checks+=1
	if not ok:
		failures+=1
		printerr("SANBIT_SMOOTH_NATIVE_FAIL: ",what)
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
	return DisplayServer.get_name()=="headless" and engine.hex==0x040601 and engine.status=="stable" \
		and String(engine.get("hash","")).begins_with("14d19694e") \
		and RenderingServer.get_current_rendering_method()=="gl_compatibility" \
		and Engine.physics_ticks_per_second==HZ and Engine.time_scale==1.0 \
		and not OS.has_feature("web") and home.is_absolute_path() and data==home.path_join("data") \
		and OS.get_user_data_dir()==data.path_join("godot/app_userdata/Evening Angler") \
		and ProjectSettings.globalize_path("res://project.godot")==home.path_join("fishing_3d/project.godot")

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
	for pins: Dictionary in [SMOOTH_POSTS, EXACT_STOCK_BLOBS]:
		for path: String in pins:
			if git_blob(path) != pins[path]:
				printerr("SANBIT_SMOOTH_NATIVE_FAIL: exact smooth or stock blob mismatch: ", path)
				return false
	return String(ProjectSettings.get_setting("application/run/main_scene","")) == "res://Lake.tscn"


func lake_environment(game) -> Environment:
	for child in game.w.get_children():
		if child is WorldEnvironment:
			return child.environment
	return null

func env_fields(env: Environment) -> Array:
	return [env.fog_density,env.fog_light_color,env.fog_sky_affect,env.ambient_light_color,env.ambient_light_energy]

func lighting(game) -> Array:
	var env := lake_environment(game)
	var sun: DirectionalLight3D = game.w.sun
	if not is_instance_valid(env) or not is_instance_valid(sun):
		return []
	return env_fields(env)+[sun.light_color,sun.light_energy]

func scene_fingerprint(game) -> Dictionary:
	var env := lake_environment(game)
	var w = game.w
	if env==null or not is_instance_valid(env.sky) or not is_instance_valid(w.water):
		return {}
	var sky := env.sky.sky_material as ShaderMaterial
	var water := w.water.material_override as ShaderMaterial
	var sun: DirectionalLight3D = w.sun
	var reflection: SubViewport = w.reflection
	var mirror: Camera3D = w.mirror
	if sky==null or water==null or sky.shader==null or water.shader==null or not is_instance_valid(sun):
		return {}
	return {"world":w.get_instance_id(),"env":env.get_instance_id(),"sky":env.sky.get_instance_id(),
		"sky_shader":sky.shader.resource_path,"sky_shader_id":sky.shader.get_instance_id(),
		"sky_material":sky.get_instance_id(),"sky_raw":param_list(sky,SKY_PARAMS),
		"water_shader":water.shader.resource_path,"water_shader_id":water.shader.get_instance_id(),
		"water_material":water.get_instance_id(),"water_raw":param_list(water,WATER_PARAMS),
		"water_fixed":param_list(water,[&"flow",&"swell",&"murk",&"clarity"]),
		"surface":water.get_shader_parameter("surface"),"water_layers":w.water.layers,
		"sun":sun.get_instance_id(),"sun_rotation":sun.rotation_degrees,"shadow":sun.shadow_enabled,
		"ambient_source":env.ambient_light_source,"fog_enabled":env.fog_enabled,
		"fog_mode":env.fog_mode,"fog_sun_scatter":env.fog_sun_scatter,
		"mirror":mirror.get_instance_id(),"reflection":reflection.get_instance_id(),
		"mirror_path":[reflection.size,reflection.render_target_update_mode,mirror.cull_mask,mirror.current,
			reflection.get_child_count()]}

func sample_after_lake(game) -> Dictionary:
	var w: Node = game.w
	var engine_ready: bool = game.screen=="play" and game.p.eye.current and not game.tank_cam.current \
		and game.pointer.mode in ["locked","drag"] and not paused
	var match_sanbit: bool = game._sanbit_weather_world()!=null
	return {"id":w.get_instance_id(),"values":lighting(game),"play":engine_ready and match_sanbit,
		"mode":w.get("_weather_mode") if match_sanbit else -1,
		"elapsed":w.get("_weather_elapsed") if match_sanbit else -1.0,
		"curve":w.get("_weather_transition") if match_sanbit else false,
		"epoch":w.get("_weather_epoch") if match_sanbit else -1,
		"live":w.get("_weather_play_epoch") if match_sanbit else -1}

func observe_one(probe: ObserveAfterLake) -> Dictionary:
	var before_count := probe.serial
	var before_frame := probe.engine_frame
	# SceneTree emits this before Node physics callbacks. This resumes at the
	# NEXT boundary and reads a completed tick sampled after Lake by priority.
	await physics_frame
	if before_count<1 or probe.serial!=before_count+1 or probe.engine_frame!=before_frame+1 \
			or absf(probe.seconds-1.0/HZ)>DT_EPS:
		return {}
	return probe.sample

func f32(n: float) -> float:
	return PackedFloat32Array([n])[0]

func f32_bits(n: float) -> int:
	var bytes := PackedByteArray()
	bytes.resize(4)
	bytes.encode_float(0,n)
	return bytes.decode_u32(0)

func close_one_float_step(a: float, b: float) -> bool:
	# All authored/observed channels here are finite and nonnegative. At most
	# one binary32 step for independent interpolation arithmetic, never at ends.
	return is_finite(a) and is_finite(b) and a>=0 and b>=0 and absi(f32_bits(a)-f32_bits(b))<=1

func independent_endpoint(mode: int, clear: Array) -> Array:
	if mode==CLEAR:
		return clear
	if mode==GOLD:
		return [f32(.0073),Color("b39b84"),f32(.58),Color("d6c8bb"),f32(.69),Color("ffbd7c"),f32(.94)]
	return [f32(.019),Color("b8c9ce"),f32(.91),Color("d7e3e6"),f32(.71),Color("f0f3f1"),f32(.62)]

func components(values: Array) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	for val: Variant in values:
		if val is Color:
			var c: Color = val
			out.append_array(PackedFloat64Array([c.r,c.g,c.b,c.a]))
		else:
			out.append(float(val))
	return out

func expected_midpoint(a: Array, b: Array, tick: int) -> Array:
	var u := float(tick)/CURVE_TICKS
	var smooth := u*u*(3.0-2.0*u)
	var by: Array = []
	for i in a.size():
		if a[i] is Color:
			var src: Color = a[i]
			var dest: Color = b[i]
			by.append(src.lerp(dest,smooth))
		else:
			by.append(f32(lerpf(float(a[i]),float(b[i]),smooth)))
	return by

func match_step(actual: Array, expected: Array, previous: Array, start: Array, target: Array) -> bool:
	if actual.size()!=7 or previous.size()!=7:
		return false
	var a := components(actual)
	var e := components(expected)
	var p := components(previous)
	var s := components(start)
	var b := components(target)
	for i in a.size():
		if not close_one_float_step(a[i],e[i]) or a[i]<minf(s[i],b[i]) or a[i]>maxf(s[i],b[i]) \
				or (a[i]-p[i])*(b[i]-s[i])<0.0:
			return false
	return true

func same_lighting(game, look: Array, stamp: int) -> bool:
	return lighting(game)==look and Engine.get_physics_frames()==stamp

func curve(game, probe: ObserveAfterLake, start: Array, target: Array, mode: int,
		from_tick: int, to_tick: int, want_epoch: int, tag: String) -> bool:
	var previous := lighting(game)
	var id: int = game.w.get_instance_id()
	for tick in range(from_tick,to_tick+1):
		var observed: Dictionary = await observe_one(probe)
		var endpoint := tick==CURVE_TICKS
		if observed.is_empty() or observed.get("id")!=id or not observed.get("play",false) \
				or observed.get("mode")!=mode or observed.get("curve")!=(not endpoint):
			printerr("SANBIT_SMOOTH_NATIVE_FAIL: bad observed boundary ",tag," tick ",tick)
			return false
		if int(observed.get("epoch",-1))!=int(observed.get("live",-2)) \
				or (want_epoch>=0 and observed.get("epoch")!=want_epoch):
			printerr("SANBIT_SMOOTH_NATIVE_FAIL: stale play epoch ",tag," tick ",tick)
			return false
		want_epoch=int(observed.get("epoch"))
		var elapsed_expected := 0.0 if endpoint and mode==CLEAR else float(tick)/HZ
		var now: Array = observed["values"]
		if absf(float(observed["elapsed"])-elapsed_expected)>DT_EPS \
				or (endpoint and now!=target) \
				or (not endpoint and (now==target or not match_step(now,expected_midpoint(start,target,tick),previous,start,target))):
			printerr("SANBIT_SMOOTH_NATIVE_FAIL: light/fog mismatch ",tag," tick ",tick,
				" elapsed ",observed["elapsed"])
			return false
		previous=now
	if to_tick==CURVE_TICKS:
		complete_curves+=1
	return true

func stock_clear(game, visible: Array, scene: Dictionary) -> bool:
	var size := root.get_visible_rect().size
	var mirror_size := Vector2i(640,maxi(144,roundi(640*size.y/size.x)))
	return visible==[f32(.0056),Color("97abb4"),f32(1.0),Color("c3d2dc"),f32(.73),Color("ffe3ba"),f32(1.04)] \
		and not scene.is_empty() and scene.get("sky_shader")=="res://Clouds.gdshader" \
		and scene.get("water_shader")=="res://Water.gdshader" \
		and scene.get("sky_raw")==[null,null,null,null,null] and scene.get("water_raw")==[null,null,null,null] \
		and scene.get("fog_enabled")==true and scene.get("fog_sun_scatter")==0.0 \
		and scene.get("mirror_path")==[mirror_size,SubViewport.UPDATE_ALWAYS,1,true,1] \
		and game.w.get("_weather_mode")==CLEAR and game.w.get("_weather_transition")==false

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

func _exercise(game, probe: ObserveAfterLake) -> void:
	await frames(4)
	if not check(game.screen=="intro" and game.map_id==SANBIT and game._sanbit_weather_world()!=null
			and game.w.get_script().resource_path=="res://Reservoir.gd", "actual verified Sanbit title"):
		return
	var title_clear := lighting(game)
	var title_fp := scene_fingerprint(game)
	key(KEY_K)
	key(KEY_K,true)
	check(lighting(game)==title_clear and game.w.get("_weather_mode")==CLEAR, "title blocks both weather keys")
	key(KEY_ENTER)
	await frames(24)
	if not check(game.screen=="play" and game.map_id==SANBIT and game.f.phase=="idle"
			and probe.sample.get("play",false), "real Enter opens eligible native idle play"):
		return
	var clear := lighting(game)
	var fp := scene_fingerprint(game)
	if not check(stock_clear(game,clear,fp) and clear==title_clear and fp.get("env")==title_fp.get("env"),
			"stock Clear CPU state, raw unset shader defaults and single mirror"):
		return

	if not game.f.bail_open:
		key(KEY_V)
	left(true)
	await frames(8)
	if not check(game.f.phase=="charge", "real held mouse charge reached"):
		left(false)
		return
	var denied_epoch: int = game.w.get("_weather_epoch")
	key(KEY_K)
	key(KEY_K,true)
	await frames(4)
	check(game.f.phase=="charge" and game.w.get("_weather_epoch")==denied_epoch and lighting(game)==clear,
		"both keys are ignored during real charge, no weather action")
	key(KEY_Q)
	left(false)
	await frames(6)
	if game.f.bail_open:
		key(KEY_V)
	if not check(game.f.phase=="idle" and not game.f.held and not game.gear.bob.visible,
			"ordinary Q cancels without a cast"):
		return

	var frame := Engine.get_physics_frames()
	var passed := probe.passed_k.size()
	key(KEY_K)
	var epoch: int = game.w.get("_weather_epoch")
	if not check(same_lighting(game,clear,frame) and probe.passed_k.size()==passed
			and game.w.get("_weather_mode")==GOLD and game.w.get("_weather_from")==clear
			and game.w.get("_weather_play_epoch")==-1, "real K activates gold with no synchronous color jump or stale ticket"):
		return
	repeat_k()
	key(KEY_K,false,true)
	check(game.w.get("_weather_epoch")==epoch and lighting(game)==clear, "echo and Ctrl+K never retarget")
	var gold := independent_endpoint(GOLD,clear)
	var good: bool = await curve(game,probe,clear,gold,GOLD,1,CURVE_TICKS,epoch,"clear-gold")
	if not check(good and lighting(game)==gold and scene_fingerprint(game)==fp,
			"first 180 actual eligible 60Hz ticks, strict gold endpoint and unchanged resources"):
		return

	key(KEY_K)
	epoch=int(game.w.get("_weather_epoch"))
	var fog := independent_endpoint(FOG,clear)
	good=await curve(game,probe,gold,fog,FOG,1,73,epoch,"gold-fog-before-pause")
	if not check(good, "first 73 genuine fog-transition ticks"):
		return
	var held := lighting(game)
	var held_time: float = game.w.get("_weather_elapsed")
	key(KEY_ESCAPE)
	if not check(game.screen=="pause" and game.w.get("_weather_play_epoch")==-1
			and game.w.get("_weather_epoch")!=epoch and lighting(game)==held,
			"native Escape cancels old play epoch without moving the visible sample"):
		return
	var paused_epoch: int = game.w.get("_weather_epoch")
	key(KEY_K)
	key(KEY_K,true)
	await frames(12)
	check(game.screen=="pause" and lighting(game)==held and game.w.get("_weather_elapsed")==held_time
		and game.w.get("_weather_epoch")==paused_epoch, "pause keeps scene and active elapsed bit-for-bit while keys are ignored")
	frame=Engine.get_physics_frames()
	key(KEY_ENTER)
	if not check(game.screen=="play" and same_lighting(game,held,frame)
			and game.w.get("_weather_elapsed")==held_time and game.w.get("_weather_play_epoch")==-1,
			"actual play handoff cannot replay old tick or move time at the input boundary"):
		return
	good=await curve(game,probe,gold,fog,FOG,74,CURVE_TICKS,paused_epoch,"gold-fog-after-pause")
	if not check(good and lighting(game)==fog and scene_fingerprint(game)==fp,
			"exactly 107 fresh observed ticks complete fog at aggregate 180"):
		return

	key(KEY_K)
	epoch=int(game.w.get("_weather_epoch"))
	good=await curve(game,probe,fog,clear,CLEAR,1,CURVE_TICKS,epoch,"fog-clear")
	if not check(good and lighting(game)==clear and scene_fingerprint(game)==fp,
			"ordinary third K takes a full 180 ticks to exact stock property values"):
		return

	key(KEY_K)
	epoch=int(game.w.get("_weather_epoch"))
	good=await curve(game,probe,clear,gold,GOLD,1,53,epoch,"gold-before-retarget")
	if not check(good, "known incomplete gold before genuine input retarget"):
		return
	var live_before := lighting(game)
	frame=Engine.get_physics_frames()
	key(KEY_K)
	var new_epoch: int = game.w.get("_weather_epoch")
	if not check(new_epoch!=epoch and same_lighting(game,live_before,frame)
			and game.w.get("_weather_from")==live_before and game.w.get("_weather_elapsed")==0.0
			and game.w.get("_weather_play_epoch")==-1, "retarget rereads measured Environment/Light props in a no-await slice"):
		return
	good=await curve(game,probe,live_before,fog,FOG,1,CURVE_TICKS,new_epoch,"native-retarget")
	if not check(good and lighting(game)==fog, "new entry uses only fresh epoch and exact retargeted endpoint at 180"):
		return

	frame=Engine.get_physics_frames()
	key(KEY_K,true)
	if not check(same_lighting(game,clear,frame) and scene_fingerprint(game)==fp
			and game.w.get("_weather_mode")==CLEAR and game.w.get("_weather_transition")==false,
			"Shift+K is deliberately immediate and restores exact Clear in the same actual tick"):
		return
	key(KEY_K)
	epoch=int(game.w.get("_weather_epoch"))
	good=await curve(game,probe,clear,gold,GOLD,1,59,epoch,"gold-before-tank")
	if not check(good, "actual mid-curve gold before entering aquarium"):
		return
	key(KEY_T)
	if not check(game.screen=="tank" and game.tank_cam.current and not game.p.eye.current
			and lighting(game)==clear and scene_fingerprint(game)==fp and game.w.get("_weather_aquarium")==true
			and game.w.get("_weather_return_mode")==GOLD and game.w.get("_weather_play_epoch")==-1
			and game.w.get("_weather_elapsed")==0.0 and game.w.get("_weather_epoch")!=epoch,
			"tank uses stock Clear at real camera switch and old progression is revoked"):
		return
	var tank_epoch: int = game.w.get("_weather_epoch")
	key(KEY_K)
	key(KEY_K,true)
	await frames(11)
	check(game.screen=="tank" and lighting(game)==clear and game.w.get("_weather_elapsed")==0.0
		and game.w.get("_weather_epoch")==tank_epoch and game.w.get("_weather_return_mode")==GOLD,
		"tank weather controls and hidden ticks cannot consume the return selection")
	key(KEY_T)
	await frames(8)
	if not check(game.screen=="pause" and not game.tank_cam.current and game.p.eye.current
			and lighting(game)==clear and game.w.get("_weather_elapsed")==0.0
			and game.w.get("_weather_play_epoch")==-1 and game.w.get("_weather_return_mode")==GOLD,
			"exit returns to real pause with Clear, not an instant jump or pre-tank sample"):
		return
	var tank_exit_epoch: int = game.w.get("_weather_epoch")
	frame=Engine.get_physics_frames()
	key(KEY_ENTER)
	if not check(same_lighting(game,clear,frame) and game.screen=="play"
			and game.w.get("_weather_play_epoch")==-1 and game.w.get("_weather_return_mode")==GOLD,
			"normal resume requests the remembered curve, but does not recolor on input"):
		return
	good=await curve(game,probe,clear,gold,GOLD,1,CURVE_TICKS,tank_exit_epoch+1,"fresh-play-after-tank")
	if not check(good and lighting(game)==gold and scene_fingerprint(game)==fp,
			"actual valid play starts a new 180-tick curve from restored Clear"):
		return

	key(KEY_K)
	epoch=int(game.w.get("_weather_epoch"))
	good=await curve(game,probe,gold,fog,FOG,1,41,epoch,"leave-mid-curve")
	if not check(good, "leave a demonstrably incomplete nonclear curve"):
		return
	var old_world: WeakRef = weakref(game.w)
	var old_id: int = game.w.get_instance_id()
	var old_env: Environment = lake_environment(game)
	var retired_values := env_fields(old_env)
	var jeju_pending: bool = await transition_play(game,JEJU)
	if not check(jeju_pending, "normal Escape/Left selects actual Jeju without direct travel invocation"):
		return
	key(KEY_ENTER)
	await frames(24)
	if not check(game.screen=="play" and game.map_id==JEJU and game.w.place_id==JEJU
			and game.w.get_script().resource_path=="res://maps/JejuRocks.gd" and game._sanbit_weather_world()==null
			and old_world.get_ref()==null and int(game.w.get_instance_id())!=old_id and env_fields(old_env)==retired_values,
			"real Jeju entry freed the old map; its retained Environment was not changed by old work"):
		return
	var jeju := lighting(game)
	var jeju_fp := scene_fingerprint(game)
	var rig: String = game.f.rig
	var tackle := tackle_readout(game)
	var fallthrough := probe.passed_k.size()
	key(KEY_K)
	await frames(3)
	check(lighting(game)==jeju and scene_fingerprint(game)==jeju_fp and game.f.rig==rig
		and tackle_readout(game)==tackle and probe.passed_k.size()==fallthrough+1 and not probe.passed_k[fallthrough],
		"ordinary Jeju K falls through with exact original weather/rig/tackle")
	key(KEY_K,true)
	await frames(3)
	check(lighting(game)==jeju and scene_fingerprint(game)==jeju_fp and game.f.rig==rig
		and tackle_readout(game)==tackle and probe.passed_k.size()==fallthrough+2 and probe.passed_k[fallthrough+1],
		"ordinary Jeju Shift+K falls through with exact original weather/rig/tackle")
	key(KEY_Z)
	await frames(3)
	check(game.f.rig!=rig and game.f.rig==Rigs.next(rig) and game.f.phase=="idle" and tackle_readout(game)==tackle
		and lighting(game)==jeju and scene_fingerprint(game)==jeju_fp,
		"real native Z changes the ordinary rig and nothing measured about weather/tackle")
	var sanbit_pending: bool = await transition_play(game,SANBIT)
	if not check(sanbit_pending, "real Escape/Right selects original Sanbit back"):
		return
	key(KEY_ENTER)
	await frames(24)
	var home := lighting(game)
	var home_fp := scene_fingerprint(game)
	if not check(game.screen=="play" and game.map_id==SANBIT and game._sanbit_weather_world()!=null
			and stock_clear(game,home,home_fp) and home==clear and home_fp["world"]!=fp["world"]
			and home_fp["env"]!=fp["env"] and home_fp["water_material"]!=fp["water_material"]
			and home_fp["reflection"]!=fp["reflection"] and old_world.get_ref()==null and env_fields(old_env)==retired_values,
			"fresh actual Sanbit has independent stock Clear and no stale retirement writes"):
		return
	await frames(CURVE_TICKS+1)
	check(lighting(game)==home and scene_fingerprint(game)==home_fp and env_fields(old_env)==retired_values
		and game.w.get("_weather_transition")==false, "fresh world stays Clear beyond the retired fog curve duration")
	key(KEY_K)
	epoch=int(game.w.get("_weather_epoch"))
	good=await curve(game,probe,home,independent_endpoint(GOLD,home),GOLD,1,5,epoch,"returned-fresh-input")
	if not check(good, "actual new-world ordinary K advances five measured fresh ticks"):
		return
	frame=Engine.get_physics_frames()
	key(KEY_K,true)
	check(same_lighting(game,home,frame) and stock_clear(game,home,scene_fingerprint(game))
		and env_fields(old_env)==retired_values, "return Shift+K restores exactly and retired old environment remains frozen")

func _no_profile_files(folder: String) -> bool:
	var directory := DirAccess.open(folder)
	return directory!=null and directory.get_files().is_empty() and directory.get_directories().is_empty()

func _run() -> void:
	if not native_key_guard() or not source_guard():
		printerr("SANBIT_SMOOTH_NATIVE_FAIL: requires exact approved smooth source, project Compatibility setting, isolated HOME and official native 4.6.1")
		quit(2)
		return
	var scene := load("res://Lake.tscn") as PackedScene
	if scene==null:
		printerr("SANBIT_SMOOTH_NATIVE_FAIL: exact original Lake scene unavailable")
		quit(3)
		return
	var folder := "user://sanbit-smooth-weather-qa-"+Crypto.new().generate_random_bytes(12).hex_encode()
	if DirAccess.make_dir_absolute(folder)!=OK or not _no_profile_files(folder):
		printerr("SANBIT_SMOOTH_NATIVE_FAIL: no fresh isolated directory")
		quit(4)
		return
	var game=scene.instantiate()
	game.save_path=folder.path_join("journal.json")
	game.aquarium_save_path=folder.path_join("decor.json")
	game._shop_profile_dir=folder
	root.add_child(game)
	var probe := ObserveAfterLake.new()
	probe.process_mode=Node.PROCESS_MODE_ALWAYS
	probe.process_physics_priority=game.process_physics_priority+1
	probe.take=sample_after_lake.bind(game)
	root.add_child(probe)
	if check(probe.process_physics_priority==game.process_physics_priority+1
			and not game._points_requested and game._points_port==null, "after-Lake priority and no Points authority"):
		await _exercise(game,probe)
	left(false)
	var clean: bool = game.catch_view().is_empty() and game._shop_wallet==null and game._points_port==null
	probe.set_physics_process(false)
	probe.take=Callable()
	probe.queue_free()
	game.queue_free()
	await process_frame
	await process_frame
	check(clean and _no_profile_files(folder) and DirAccess.remove_absolute(folder)==OK,
		"no gameplay files, wallet, receipts, journal or decor; teardown removes the empty folder")
	if failures!=0 or checks!=EXPECTED_CHECKS or complete_curves!=5:
		printerr("SANBIT_SMOOTH_NATIVE_FAIL checks=%d expected=%d failures=%d full_curves=%d" %
			[checks,EXPECTED_CHECKS,failures,complete_curves])
		quit(1)
		return
	print("SANBIT_SMOOTH_NATIVE_OK checks=%d failures=0 physics_hz=60 full_curves=5 fixture_gameplay_files=0" % checks)
	quit(0)
