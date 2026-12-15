extends SceneTree
## Scratch-only original-world capture. Both variants share this fixture.
## godot --path fishing_3d --resolution 1280x720 --audio-driver Dummy \
##   --script /absolute/water-shots.gd -- /absolute/output before|after SHA40
## Append logic to exercise real cast/impact and shader uniforms headlessly.

const STEP := 1.0 / 60.0
const VIEWPORT := Vector2i(1280, 720)
const STATIC_VIEWS := {
	"A-dock": [Vector3(0.03, 2.165, 38.72), Vector3(0.02, 1.74, 25.0), 2.4],
	"B-bank-down": [Vector3(0.40, 2.165, 36.0), Vector3(-3.70, 0.03, 34.15), 2.4],
	"C-grazing": [Vector3(2.85, 2.16, 39.68), Vector3(-5.50, 1.80, 13.30), 2.4],
	"D-dock-phase2": [Vector3(0.03, 2.165, 38.72), Vector3(0.02, 1.74, 25.0), 8.1],
}
var lake
var camera: Camera3D
var water: ShaderMaterial
var logic := false
var output := ""
var variant := ""
var photos := {}
var splash := {}
var signals := {}


func _initialize() -> void:
	_run.call_deferred()


func _fail(reason: String) -> void:
	push_error("WATER_SHOTS_FAIL " + reason)
	quit(1)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var version := Engine.get_version_info()
	if (args.size() not in [3, 4] or not args[0].is_absolute_path()
			or args[1] not in ["before", "after"] or args[2].length() != 40
			or not args[2].is_valid_hex_number() or (args.size() == 4 and args[3] != "logic")):
		_fail("Expected output directory, before|after and water baseline SHA40, optional logic.")
		return
	logic = args.size() == 4
	if ([version.major, version.minor, version.patch] != [4, 6, 1]
			or (not logic and (DisplayServer.get_name() == "headless"
			or RenderingServer.get_current_rendering_method() != "gl_compatibility"))):
		_fail("Expected pinned Godot 4.6.1 and real Compatibility renderer for images.")
		return
	output = args[0]
	variant = args[1]
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		_fail("Cannot create photo output directory.")
		return

	# Keep the background nearly frozen too. Only the water clock is explicitly
	# replaced: animations and clock paths in the shipped project stay untouched.
	Engine.time_scale = 0.000001
	lake = load("res://Lake.tscn").instantiate()
	lake.save_path = "user://water-photo-%s.json" % Time.get_ticks_usec()
	root.add_child(lake)
	lake.set_physics_process(false)
	lake.set_process_input(false)
	lake.landing.set_process(false)
	lake.menu("play")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	camera = lake.p.eye
	camera.fov = 68.0
	var source := (lake.w.water.material_override as ShaderMaterial).shader
	var token := RegEx.create_from_string("\\bTIME\\b")
	if source == null or token.search(source.code) == null:
		_fail("Expected a Water shader with the production TIME token.")
		return
	var instrumented := Shader.new()
	instrumented.code = token.sub(source.code, "qa_water_clock", true).replace(
			"shader_type spatial;", "shader_type spatial;\nuniform float qa_water_clock = 0.0;")
	water = ShaderMaterial.new()
	water.shader = instrumented
	water.set_shader_parameter("surface", lake.w.reflection.get_texture())
	water.set_shader_parameter("ring", Vector3(0, 0, 10))
	lake.w.water.material_override = water
	await physics_frame
	await physics_frame

	for tag in STATIC_VIEWS:
		var pose: Array = STATIC_VIEWS[tag]
		if not await _shot(tag, pose[0], pose[1], pose[2]):
			return

	if not _cast():
		return
	# The wait HUD draws separate wall-clock screen rings, not shader reflections.
	# Hide only that overlay in the disposable splash measurements.
	lake.hud.hide()
	if lake.hud.visible:
		_fail("Unable to isolate the in-world splash.")
		return
	splash["wait_hud_hidden"] = true
	var eye := camera.global_position
	var impact: Vector3 = lake.ring_at
	var focus := Vector3(impact.x, 0, impact.z)
	var centre := camera.unproject_position(focus)
	splash["eye"] = [eye.x, eye.y, eye.z]
	splash["ages_s"] = {}
	for ticks in [18, 37]:
		var tag := "E-splash-early" if ticks == 18 else "F-splash-late"
		var previous_ticks := 0 if ticks == 18 else 18
		for i in range(previous_ticks, ticks):
			lake._physics_process(STEP)
		var age: float = lake.ring_time
		if absf(age - ticks * STEP) > 0.0001:
			_fail("Splash age not controlled by production ring time.")
			return
		splash["ages_s"][tag] = age
		if not await _shot(tag, eye, focus, 11.2 + age):
			return
		centre = camera.unproject_position(focus)
		splash["impact_screen"] = [centre.x, centre.y]
		if not Rect2(Vector2(8, 8), Vector2(1264, 704)).has_point(centre):
			_fail("Impact is not in the frame.")
			return

	var meta := FileAccess.open(output.path_join(variant + "-audit.json"), FileAccess.WRITE)
	if meta == null:
		_fail("Cannot write photo metadata.")
		return
	meta.store_string(JSON.stringify({"main": args[2], "variant": variant, "engine": version.string,
			"viewport": [VIEWPORT.x, VIEWPORT.y], "adapter": RenderingServer.get_video_adapter_name(),
			"logic_only": logic, "poses": photos, "splash": splash, "signals": signals}, "\t") + "\n")
	meta.close()
	print("WATER_SHOTS_OK ", variant, " poses ", photos.size(), " splash ", JSON.stringify(splash))
	quit()


func _cast() -> bool:
	lake.p.position = Vector3(0.06, 0.5658, 35.98)
	lake.p.velocity = Vector3.ZERO
	lake.p.rotation.y = 0.39
	camera.rotation = Vector3(-0.11, 0.0, 0.0)
	lake.f.click(true, lake.p, lake.w)
	for i in 33:
		lake._physics_process(STEP)
	lake.f.click(false, lake.p, lake.w)
	if lake.f.phase != "flight":
		_fail("Standard cast rejected.")
		return false
	var target: Vector3 = lake.f.target
	var ticks := 0
	while lake.f.phase == "flight" and ticks < 90:
		lake._physics_process(STEP)
		ticks += 1
	var impact: Vector3 = lake.ring_at
	if (lake.f.phase != "wait" or absf(lake.ring_time) > 0.0001
			or Vector2(impact.x, impact.z).distance_to(Vector2(target.x, target.z)) > 0.05
			or impact.x >= -3.0 or lake.w.height(impact.x, impact.z) >= -0.12
			or lake.audible):
		_fail("Actual cast did not reach open water and start the muted production ring.")
		return false
	splash = {"transition": "flight→wait", "ticks": ticks,
			"landed_xz": [impact.x, impact.z], "target_xz": [target.x, target.z]}
	return true


func _shot(tag: String, eye: Vector3, focus: Vector3, clock: float) -> bool:
	lake.p.position = eye - Vector3.UP * camera.position.y
	camera.look_at(focus, Vector3.UP)
	water.set_shader_parameter("qa_water_clock", clock)
	if not tag.begins_with("E-") and not tag.begins_with("F-"):
		water.set_shader_parameter("ring", Vector3(0, 0, 10))
	lake.w.reflect_lake(camera)
	var direction := (-camera.global_basis.z).normalized()
	if (root.get_camera_3d() != camera or not camera.global_position.is_equal_approx(eye)
			or direction.dot((focus - eye).normalized()) < 0.999 or lake.screen != "play"
			or lake.audible):
		_fail("Unexpected active camera or audio for " + tag)
		return false
	var name := "%s-%s.png" % [variant, tag]
	photos[name] = {"eye": [eye.x, eye.y, eye.z], "target": [focus.x, focus.y, focus.z],
			"fov": camera.fov, "fixed_time": clock}
	if logic:
		return true
	for i in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if (image == null or image.get_size() != VIEWPORT or not _has_content(image)
			or image.save_png(output.path_join(name)) != OK):
		_fail("Empty or wrong-size image for " + tag)
		return false
	if tag.begins_with("E-") or tag.begins_with("F-"):
		if not await _ring_signal(tag, image, focus):
			return false
	print("WATER_SHOT ", name)
	return true


func _has_content(image: Image) -> bool:
	var origin := image.get_pixel(70, 340)
	for pixel in [Vector2i(200, 425), Vector2i(120, 600), Vector2i(1070, 570),
			Vector2i(890, 300), Vector2i(620, 498)]:
		if not image.get_pixelv(pixel).is_equal_approx(origin):
			return true
	return false


func _ring_signal(tag: String, active: Image, focus: Vector3) -> bool:
	var actual: Vector3 = water.get_shader_parameter("ring")
	water.set_shader_parameter("ring", Vector3(actual.x, actual.y, 10.0))
	for i in 2:
		await process_frame
		await RenderingServer.frame_post_draw
	var calm := root.get_texture().get_image()
	water.set_shader_parameter("ring", actual)
	if calm == null or calm.get_size() != VIEWPORT:
		_fail("Missing temporary no-ring readback for " + tag)
		return false
	var centre := Vector2i(camera.unproject_position(focus).round())
	var sum := 0.0
	var max_delta := 0.0
	var count := 0
	var above_three := 0
	for y in range(maxi(0, centre.y - 10), mini(VIEWPORT.y, centre.y + 11)):
		for x in range(maxi(0, centre.x - 34), mini(VIEWPORT.x, centre.x + 35)):
			var rgb := active.get_pixel(x, y) - calm.get_pixel(x, y)
			var delta := 255.0 * absf(rgb.r * 0.2126 + rgb.g * 0.7152 + rgb.b * 0.0722)
			sum += delta * delta
			max_delta = maxf(max_delta, delta)
			count += 1
			above_three += int(delta >= 3)
	signals[tag] = {"ring_luma_rms": sqrt(sum / maxi(count, 1)),
			"ring_luma_peak": max_delta, "ring_pixels_at_least_3": above_three}
	if max_delta < 3.0 or above_three < 3:
		_fail("Production ring not readable against same-phase no-ring ROI for " + tag)
		return false
	return true
