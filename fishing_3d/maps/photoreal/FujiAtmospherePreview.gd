extends SceneTree
## Run this outside the game: --rendering-method forward_plus --audio-driver Dummy
## --script res://maps/photoreal/FujiAtmospherePreview.gd
## No save/profile, screenshot output, input remaps, time changes, or game scene.

const MapCatalog = preload("res://maps/MapCatalog.gd")
const Atmosphere = preload("res://maps/photoreal/FujiAtmosphere.gd")
const TITLE := "후지 호숫가 · Forward+ 안개 검수"
const MODES := ["맑음 (원본)", "호숫가 옅은 안개", "호숫가 짙은 안개"]

var _map: Node3D
var _pilot := Atmosphere.new()
var _camera: Camera3D
var _label: Label


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	if not Atmosphere.supported_renderer() or DisplayServer.get_name() == "headless":
		_fail("a desktop Forward+ window is required")
		return
	if not Atmosphere.source_assets_ready():
		_fail("authored Fuji panorama and terrain must already be present")
		return
	var place := MapCatalog.find(Atmosphere.FUJI_ID)
	if place.get("script") != Atmosphere.FUJI_SCRIPT:
		_fail("stock Fuji map contract changed")
		return
	# The catalogue enables the map's private construction RNG before _ready.
	_map = MapCatalog.create(Atmosphere.FUJI_ID)
	if not is_instance_valid(_map):
		_fail("stock Fuji map could not be built")
		return
	root.add_child(_map)
	if float(_map.get("view_far")) <= 420.0 or not _pilot.bind(_map):
		_fail("authored Fuji terrain or aligned Forward+ lighting was not admitted")
		return
	var spawn: Dictionary = _map.call("spawn")
	var position: Vector3 = spawn.position
	_camera = Camera3D.new()
	_camera.fov = 70.0
	_camera.far = maxf(420.0, float(_map.get("view_far")))
	root.add_child(_camera)
	_camera.position = position + Vector3(0.0, 1.6, 0.0)
	_camera.rotation = Vector3(float(spawn.pitch), float(spawn.yaw), 0.0)
	_camera.make_current()
	_sync_mirror()
	root.size_changed.connect(_sync_mirror)

	root.title = TITLE
	var layer := CanvasLayer.new()
	root.add_child(layer)
	_label = Label.new()
	_label.position = Vector2(20, 18)
	if ResourceLoader.exists("res://Gowun.ttf"):
		var stock_font := load("res://Gowun.ttf") as Font
		if stock_font != null:
			_label.add_theme_font_override("font", stock_font)
	_label.add_theme_font_size_override("font_size", 19)
	_label.add_theme_constant_override("outline_size", 5)
	layer.add_child(_label)
	root.window_input.connect(_input)
	root.close_requested.connect(_finish)
	_update_label()


func _sync_mirror() -> void:
	# The camera is fixed, so only setup and viewport resize need the same
	# existing transform/size/cull recipe Lake uses. Do not add a pass.
	if is_instance_valid(_map) and is_instance_valid(_camera) and root.get_visible_rect().size.x > 0:
		_map.call("reflect_lake", _camera)


func _update_label() -> void:
	_label.text = "%s\n%s\n1 맑음   2 옅은 안개   3 짙은 안개   H 안내 숨기기   Esc 종료" % [
		TITLE, MODES[_pilot.current_profile()]
	]


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	var mode := -1
	match key.physical_keycode:
		KEY_1: mode = Atmosphere.Profile.CLEAR
		KEY_2: mode = Atmosphere.Profile.SHORE_HAZE
		KEY_3: mode = Atmosphere.Profile.DENSE_MIST
		KEY_H: _label.visible = not _label.visible
		KEY_ESCAPE: _finish()
	if mode >= 0:
		if _pilot.set_profile(mode):
			_update_label()
		else:
			_label.text = TITLE + "\n원본 후지 환경을 확인하지 못해 안개를 끈 상태입니다. Esc 종료"


func _fail(reason: String) -> void:
	printerr("FUJI_ATMOSPHERE_PREVIEW_REFUSED: " + reason)
	_pilot.release()
	quit(2)


func _finish() -> void:
	_pilot.release()
	quit(0)
