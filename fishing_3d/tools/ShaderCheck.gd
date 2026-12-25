extends SceneTree
## Compiles every .gdshader in the project on a real renderer and draws it,
## so a shader that breaks shows up as an ERROR line before anyone opens the
## game. The headless trials never compile shaders (their renderer is a dummy).
##
## godot --path fishing_3d --audio-driver Dummy --rendering-method forward_plus --script res://tools/ShaderCheck.gd
##
## CI runs it under a virtual display with software rendering (Mesa
## lavapipe). Sky shaders take the sky in turn; spatial shaders each cover a
## quad in front of the camera; fog shaders (Forward+ only, volumetric fog)
## each fill a FogVolume in front of the camera; canvas shaders each cover a
## tile in the corner of the screen. Prints one line:
## SHADER_CHECK <method> drawn=<n> skipped=<n> files=<n>

const FRAMES := 12
const SWELL := 0.2
const SPLASH := "res://maps/photoreal/Splash.gd"
const SKIP_DIRS := [".godot", ".git", "addons", "export", "build"]


func _initialize() -> void:
	var method := RenderingServer.get_current_rendering_method()
	var files: Array[String] = []
	_collect("res://", files)
	files.sort()
	var root3d := Node3D.new()
	root.add_child(root3d)
	var camera := Camera3D.new()
	camera.position = Vector3(0, 0, 6)
	camera.current = true
	root3d.add_child(camera)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	sun.shadow_enabled = true
	root3d.add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = ProceduralSkyMaterial.new()
	var world := WorldEnvironment.new()
	world.environment = env
	root3d.add_child(world)
	# A floor under the quads, so depth and screen reads see something.
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40, 40)
	floor_mesh.mesh = plane
	floor_mesh.position = Vector3(0, -3, 0)
	root3d.add_child(floor_mesh)

	var drawn := 0
	var skipped := 0
	var canvas := 0
	var quads: Array[MeshInstance3D] = []
	var fogs: Array[FogVolume] = []
	for path in files:
		var code := FileAccess.get_file_as_string(path)
		if code.substr(0, 400).contains("// renderer: forward_plus") and method != "forward_plus":
			skipped += 1
			continue
		var shader := load(path) as Shader
		if shader == null:
			push_error("SHADER_CHECK could not load %s" % path)
			continue
		var material := ShaderMaterial.new()
		material.shader = shader
		# Water and foam lift their vertices only where the sea has a swell,
		# so give them one: otherwise that branch compiles but never runs.
		for u in shader.get_shader_uniform_list():
			if u.name == "swell":
				material.set_shader_parameter("swell", SWELL)
		var mode := shader.get_mode()
		if mode == Shader.MODE_SKY:
			# Each sky shader takes the sky for a couple of frames below.
			_skies.append(material)
			drawn += 1
		elif mode == Shader.MODE_SPATIAL:
			var quad := MeshInstance3D.new()
			var mesh := QuadMesh.new()
			mesh.size = Vector2(0.9, 0.9)
			mesh.subdivide_width = 4
			mesh.subdivide_depth = 4
			quad.mesh = mesh
			quad.material_override = material
			quads.append(quad)
			root3d.add_child(quad)
			drawn += 1
		elif mode == Shader.MODE_FOG and method == "forward_plus":
			# Fog shaders run only inside volumetric fog, which only Forward+
			# has: fill a volume in front of the camera with each one.
			env.volumetric_fog_enabled = true
			var volume := FogVolume.new()
			volume.size = Vector3(2, 2, 2)
			volume.material = material
			fogs.append(volume)
			root3d.add_child(volume)
			drawn += 1
		elif mode == Shader.MODE_PARTICLES and method == "forward_plus":
			var spray := GPUParticles3D.new()
			spray.amount = 16
			spray.process_material = material
			spray.draw_pass_1 = QuadMesh.new()
			spray.position = Vector3(0, 0, 1)
			root3d.add_child(spray)
			drawn += 1
		elif mode == Shader.MODE_CANVAS_ITEM:
			# Small, so the quads behind stay in view.
			var tile := ColorRect.new()
			tile.size = Vector2(24, 24)
			tile.position = Vector2(26 * canvas, 0)
			tile.material = material
			canvas += 1
			root.add_child(tile)
			drawn += 1
		else:
			skipped += 1
	# Photoreal effect nodes whose particle and foam shaders are built in
	# code: run one splash so they compile and draw too.
	if method == "forward_plus" and ResourceLoader.exists(SPLASH):
		var splash = load(SPLASH).new()
		root3d.add_child(splash)
		splash.burst(Vector3(0, 0, 2), 1.0)
	# Seven quads to a row, centred, with the camera far enough back to see
	# every row: a quad off screen is never rasterised, so it would count as
	# drawn without its fragment shader ever running.
	var rows := ceili(quads.size() / 7.0)
	for slot in quads.size():
		quads[slot].position = Vector3(-3.0 + float(slot % 7), (rows - 1) * .5 - floorf(slot / 7.0), 0.0)
	var half_height := tan(deg_to_rad(camera.fov * .5))
	camera.position.z = maxf(6.0, (rows * .5 + .6) / half_height)
	floor_mesh.position.y = -rows * .5 - 1.0
	# Fog volumes between the camera and the quads, inside the froxel range.
	for slot in fogs.size():
		fogs[slot].position = Vector3(-1.5 + float(slot % 3) * 1.5, 0.0, camera.position.z - 3.0)
	_report = "SHADER_CHECK %s drawn=%d skipped=%d files=%d" % [method, drawn, skipped, files.size()]
	_sky = env.sky


var _skies: Array[ShaderMaterial] = []
var _sky: Sky
var _report := ""
var _frame := 0
var _began := Time.get_ticks_msec()
var _compiled := 0


func _process(_delta: float) -> bool:
	_frame += 1
	# The first frames compile, the rest only draw: which of them is slow.
	if _frame == 4: _compiled = Time.get_ticks_msec()
	# Show each sky shader for a couple of frames so it compiles too.
	var index := int(_frame / 2.0) - 1
	if index >= 0 and index < _skies.size():
		_sky.sky_material = _skies[index]
	if _frame >= FRAMES + 2 * _skies.size():
		print("SHADER_CHECK_TIME to frame 4 %.0f s, the other %d frames %.0f s" % [
			(_compiled - _began) / 1000.0, _frame - 4, (Time.get_ticks_msec() - _compiled) / 1000.0])
		print(_report)
		quit(0)
	return false


func _collect(dir_path: String, out: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while not entry.is_empty():
		if dir.current_is_dir():
			if not entry.begins_with(".") and not (entry in SKIP_DIRS):
				_collect(dir_path.path_join(entry), out)
		elif entry.get_extension() == "gdshader":
			out.append(dir_path.path_join(entry))
		entry = dir.get_next()
	dir.list_dir_end()
