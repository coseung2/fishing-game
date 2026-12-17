extends SceneTree
## QA only: before/after comparisons share stock materials, environment, poses and scale.
const FISH := preload("res://Specimen.gd")
const FRAME := Vector2i(400, 333)
const COARSE_SIZE := 2.25
const FIT_GAP := 24.0
const MIN_GAP := 12
const LABELS := [
	"side", "quarter", "front", "top", "belly",
	"young", "adult", "big", "trophy",
	"adult_101", "adult_102", "adult_103", "adult_104", "adult_105",
]


func _initialize() -> void:
	_run.call_deferred()


func _reject(reason: String) -> void:
	printerr("ISOLATED_FISH_VIEW_REJECT ", reason)
	quit(2)


func _settle(viewport: SubViewport, transparent: bool) -> Image:
	viewport.transparent_bg = transparent
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	return viewport.get_texture().get_image()


func _view(area: Rect2i) -> Array[int]:
	return [area.position.x, area.position.y, area.end.x, area.end.y]


func _gap(area: Rect2i) -> int:
	return mini(mini(area.position.x, area.position.y), mini(FRAME.x - area.end.x, FRAME.y - area.end.y))


func _run() -> void:
	var user_args := OS.get_cmdline_user_args()
	if user_args.size() != 1:
		_reject("supply one fresh QA frames directory")
		return
	var dir := user_args[0]
	if not dir.is_absolute_path() or DirAccess.dir_exists_absolute(dir) or DirAccess.make_dir_absolute(dir) != OK:
		_reject("frames path is not a fresh directory")
		return
	var rows: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://catalog.json"))
	if not rows is Array or rows.size() != 1 or rows[0].get("model", "") != "yellow_perch":
		_reject("not an isolated one-row Yellow Perch fixture")
		return
	var usual: float = rows[0].nominal_cm
	var viewport := SubViewport.new()
	viewport.size = FRAME
	viewport.world_3d = World3D.new()
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var stage := Node3D.new()
	viewport.add_child(stage)
	var sky := WorldEnvironment.new()
	sky.environment = Environment.new()
	sky.environment.background_mode = Environment.BG_COLOR
	sky.environment.background_color = Color("5b6f74")
	sky.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.environment.ambient_light_color = Color("b8c8cc")
	sky.environment.ambient_light_energy = .8
	stage.add_child(sky)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 28, 0)
	stage.add_child(sun)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.size = COARSE_SIZE
	camera.position.z = 5
	stage.add_child(camera)
	camera.make_current()

	var angles := [Vector3.ZERO, Vector3(0, -.85, 0), Vector3(0, -PI / 2 + .12, 0),
		Vector3(PI / 2 - .2, 0, 0), Vector3(-PI / 2 + .3, 0, 0)]
	var grades := [.65, 1., 1.22, 1.55]
	var variants: Array[MeshInstance3D] = []
	var grade_classes: Array[int] = []
	var grade_requested_cm: Array[float] = []
	for i in LABELS.size():
		var fish := FISH.new()
		stage.add_child(fish)
		var nominal := usual * float(grades[i - 5]) if i >= 5 and i < 9 else usual
		var seed_value := 101 + i - 9 if i >= 9 else 101
		fish.setup(0, nominal, seed_value)
		if i >= 5 and i < 9:
			grade_requested_cm.push_back(nominal)
			grade_classes.push_back(fish.size_class)
			if fish.size_class != i - 5:
				_reject("unexpected stock size class " + LABELS[i])
				return
		fish._player.speed_scale = 0.
		fish._player.seek(0., true)
		fish.rotation = angles[i] if i < 5 else Vector3.ZERO
		fish.hide()
		variants.push_back(fish)

	var clear_mask := await _settle(viewport, true)
	if clear_mask == null or clear_mask.get_size() != FRAME or clear_mask.get_used_rect().has_area():
		_reject("clear render alpha not available")
		return
	var coarse_union := Rect2i()
	var coarse: Array = []
	for i in LABELS.size():
		variants[i].show()
		var mask := await _settle(viewport, true)
		if mask == null:
			_reject("calibration readback missing")
			return
		var area := mask.get_used_rect()
		if not area.has_area() or _gap(area) < MIN_GAP:
			_reject("coarse frame clipped or empty " + LABELS[i])
			return
		coarse_union = coarse_union.merge(area) if coarse_union.has_area() else area
		coarse.append(_view(area))
		variants[i].hide()
	# One shared, fixed camera size selected from the full coarse union, never per cell.
	var half := Vector2(FRAME) * .5
	var reach_x := maxf(half.x - coarse_union.position.x, coarse_union.end.x - half.x)
	var reach_y := maxf(half.y - coarse_union.position.y, coarse_union.end.y - half.y)
	var factor := maxf((reach_x + 1.) / (half.x - FIT_GAP), (reach_y + 1.) / (half.y - FIT_GAP))
	camera.size = clampf(COARSE_SIZE * factor, .8, COARSE_SIZE)
	var evidence: Array = []
	for i in LABELS.size():
		variants[i].show()
		var mask := await _settle(viewport, true)
		if mask == null:
			_reject("final alpha missing " + LABELS[i])
			return
		var area := mask.get_used_rect()
		var gap := _gap(area)
		if not area.has_area() or gap < MIN_GAP:
			_reject("final foreground margin " + LABELS[i])
			return
		var frame := await _settle(viewport, false)
		if frame == null or frame.get_size() != FRAME or mask.get_size() != FRAME:
			_reject("frame readback missing " + LABELS[i])
			return
		mask.convert(Image.FORMAT_RGBA8)
		frame.convert(Image.FORMAT_RGBA8)
		if mask.save_png(dir.path_join(LABELS[i] + "_mask.png")) != OK or frame.save_png(dir.path_join(LABELS[i] + ".png")) != OK:
			_reject("frame save failure " + LABELS[i])
			return
		evidence.append({"label": LABELS[i], "bbox": _view(area), "margin": gap})
		variants[i].hide()
	var file := FileAccess.open(dir.path_join("capture.json"), FileAccess.WRITE)
	if file == null:
		_reject("camera receipt unavailable")
		return
	file.store_string(JSON.stringify({
		"frames": evidence, "coarse_boxes": coarse, "coarse_union": _view(coarse_union),
		"coarse_size": COARSE_SIZE, "camera_size": camera.size, "common_scale": true,
		"nominal_cm": usual, "grade_multipliers": grades, "grade_requested_cm": grade_requested_cm,
		"grade_classes": grade_classes, "normalized_model_length_not_cm_scaled": true,
		"individual_seeds": [101, 102, 103, 104, 105]
	}))
	file.close()
	print("ISOLATED_FISH_VIEW_CAPTURE 14 shared-scale independent frames")
	quit(0)
