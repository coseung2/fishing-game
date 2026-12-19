extends SceneTree
## One authored stock Fuji desktop study. Standalone; never enters Lake.
## 1: Clear, 2: Moist Morning, H: hide labels, Esc: quit.

const StockAdmission = preload("res://maps/photoreal/FujiAtmosphere.gd")
const MapCatalog = preload("res://maps/MapCatalog.gd")
const MorningAir = preload("res://tests/FujiMorningAir.gdshader")
const WATER_SHADER := "res://maps/photoreal/WaterReal.gdshader"
const EYE := Vector3(-10.0, 3.22, 23.0)
const LOOK := Vector3(-5.0, -6.0, 0.0)
const FOV := 66.0
const CAPTURE_SIZE := Vector2i(1920, 1080)
const CAPTURE_FRAMES := 72
const CAPTURE_DIR := "res://.godot/fuji_morning_capture"
const MIST_CENTER := Vector3(0.0, 1.63, -42.5)
const MIST_SIZE := Vector3(152.0, 3.40, 109.0)
const CLEAR_NAME := "후지 호숫가 | 원본 맑은 날"
const MORNING_NAME := "후지 호숫가 | 물안개 어린 아침"

var _map: Node3D
var _camera: Camera3D
var _fog: FogVolume
var _label: Label
var _capture_name := ""


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	if not StockAdmission.supported_renderer() or DisplayServer.get_name() == "headless":
		_fail("desktop Forward+ display required")
		return
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		if args.size() != 1 or not (args[0] in ["--capture-clear", "--capture-morning"]):
			_fail("unknown study argument")
			return
		_capture_name = "fuji-clear.png" if args[0] == "--capture-clear" else "fuji-morning.png"
		if not _capture_slot_empty():
			_fail("capture requires an empty, precreated slot in the disposable imported checkout")
			return
	if not StockAdmission.source_assets_ready():
		_fail("original Fuji HDRI/DEM are absent or unverified")
		return
	var entry := MapCatalog.find(StockAdmission.FUJI_ID)
	if entry.get("script") != StockAdmission.FUJI_SCRIPT:
		_fail("stock Fuji map contract changed")
		return
	_map = MapCatalog.create(StockAdmission.FUJI_ID)
	if not is_instance_valid(_map):
		_fail("stock Fuji could not be built")
		return
	root.add_child(_map)
	var water := _map.get("water") as MeshInstance3D
	if not _stock_air_owns_scene() or float(_map.get("view_far")) <= 420.0 or not _stock_water_is_real(water):
		_fail("authored Fuji terrain, aligned air and original photoreal water are required")
		return
	if float(_map.call("shore", EYE.x, EYE.z)) <= 0.0:
		_fail("forecourt framing is no longer land")
		return
	_camera = Camera3D.new()
	_camera.fov = FOV
	_camera.far = float(_map.get("view_far"))
	root.add_child(_camera)
	_camera.position = EYE
	_camera.rotation_degrees = LOOK
	_camera.make_current()
	_sync_reflection()
	root.size_changed.connect(_sync_reflection)

	root.title = "후지 호숫가 | 아침 물안개"
	root.close_requested.connect(_finish)
	if not _capture_name.is_empty():
		if _capture_name == "fuji-morning.png" and not _set_morning(true):
			_fail("morning volume cannot be admitted")
			return
		_capture_one()
		return
	_add_label()
	root.window_input.connect(_key)
	_update_label()


func _stock_air_owns_scene() -> bool:
	var witness := StockAdmission.new()
	var admitted: bool = witness.bind(_map)
	witness.release()
	return admitted


func _stock_water_is_real(water: MeshInstance3D) -> bool:
	if water == null:
		return false
	var surface := water.material_override as ShaderMaterial
	return surface != null and surface.shader != null and surface.shader.resource_path == WATER_SHADER


func _sync_reflection() -> void:
	# Same stock mirrored camera and viewport for both treatments.
	if is_instance_valid(_map) and is_instance_valid(_camera) and root.get_visible_rect().size.x > 0:
		_map.call("reflect_lake", _camera)


func _set_morning(enabled: bool) -> bool:
	if not enabled:
		_remove_fog()
		return true
	if not _stock_air_owns_scene():
		_remove_fog()
		return false
	if is_instance_valid(_fog):
		if _fog.get_parent() == _map:
			return true
		_remove_fog()
		return false
	var layer := FogVolume.new()
	layer.name = &"FujiMorningWaterLayer"
	layer.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	layer.size = MIST_SIZE
	layer.position = MIST_CENTER
	var air := ShaderMaterial.new()
	air.shader = MorningAir
	layer.material = air
	_map.add_child(layer)
	_fog = layer
	return true


func _remove_fog() -> void:
	if is_instance_valid(_fog):
		var parent := _fog.get_parent()
		_fog.queue_free()
		if parent != null:
			parent.remove_child(_fog)
	_fog = null


func _add_label() -> void:
	var ui := CanvasLayer.new()
	root.add_child(ui)
	_label = Label.new()
	_label.position = Vector2(24, 20)
	var font := load("res://Gowun.ttf") as Font
	if font != null:
		_label.add_theme_font_override("font", font)
	_label.add_theme_font_size_override("font_size", 23)
	_label.add_theme_constant_override("outline_size", 6)
	ui.add_child(_label)


func _update_label() -> void:
	_label.text = (MORNING_NAME if is_instance_valid(_fog) else CLEAR_NAME) + "\n1 원본  ·  2 물안개  ·  H 안내  ·  Esc 종료"


func _key(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.physical_keycode:
		KEY_H:
			_label.visible = not _label.visible
		KEY_1:
			_set_morning(false)
			_update_label()
		KEY_2:
			if _set_morning(true):
				_update_label()
			else:
				_label.visible = true
				_label.text = CLEAR_NAME + "\n원본 후지의 빛을 확인하지 못해 물안개를 껐습니다. Esc 종료"
		KEY_ESCAPE:
			_finish()


func _capture_slot_empty() -> bool:
	# Only explicit captures in a lab. No arbitrary path or overwrite;
	# the operator owns the private scratch tree and creates the directory.
	var project_dir := DirAccess.open("res://")
	if project_dir == null or project_dir.is_link(".godot"):
		return false
	var import_dir := DirAccess.open("res://.godot")
	if import_dir == null or import_dir.is_link("fuji_morning_capture"):
		return false
	var slot := DirAccess.open(CAPTURE_DIR)
	return slot != null and not slot.file_exists(_capture_name) and not slot.dir_exists(_capture_name) and not slot.is_link(_capture_name)


func _capture_one() -> void:
	# A one-shot, identical view epoch for both fresh runs; no resizing,
	# forced game state, second pass, or mixed visual/performance claims.
	for _frame in CAPTURE_FRAMES:
		await RenderingServer.frame_post_draw
	if not _capture_slot_empty():
		_fail("capture slot changed")
		return
	var image := root.get_texture().get_image()
	if image == null or image.is_empty() or image.get_size() != CAPTURE_SIZE:
		_fail("capture requires a real 1920x1080 presentable viewport")
		return
	var file := CAPTURE_DIR.path_join(_capture_name)
	if image.save_png(file) != OK:
		_fail("capture write failed in the disposable checkout")
		return
	print("FUJI_MORNING_STUDY_FRAME ", _capture_name)
	_finish()


func _fail(reason: String) -> void:
	printerr("FUJI_MORNING_STUDY_REFUSED: " + reason)
	_remove_fog()
	quit(2)


func _finish() -> void:
	_remove_fog()
	quit(0)
