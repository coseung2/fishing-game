extends Node3D
## The cosy room the tanks stand in, side by side, and the camera's ways of
## looking at them: down the row, close through one tank's glass, or from a
## little above while decorating.
##
## The camera and the current tank's fish stay where they always were (Lake's
## tank node, fish after its three fixed children); the room and the other
## tanks slide past instead. Only the current tank and its two neighbours are
## kept alive.

const Tank := preload("res://scripts/aquarium/AquariumTank.gd")
const Meshes := preload("res://assets/AquariumMeshes.gd")
const Presentation := preload("res://assets/AquariumPresentation.gd")

const ROW := &"row"
const CLOSE := &"close"
const EDIT := &"edit"
const CLOSE_VIEW := Transform3D(Basis.IDENTITY, Vector3(0, 0, 3.6))
const CLOSE_FOV := 48.0
const ROW_FOV := 32.0
const FLOOR_Y := -3.89
const WALL_Z := -2.45
const WIDEST := 6.4
const FLIGHT := 0.55
## Fish follow the three fixed children of the showcase node.
const FIXED := 3
## Where the fish being looked at swims: just behind the front glass.
const FRONT := 0.80

signal arrived(view: StringName)

var view := ROW
## Distance between neighbouring tanks; narrower in a tall window.
var spacing := WIDEST
## Sideways shift of the row view, to make room for a panel beside the tank.
var _pan := 0.0

var _showcase: Node3D
var _backdrop: MeshInstance3D
var _camera: Camera3D
var _decor: Node3D
var _spawn: Callable # (parent, record) -> fish node
var _kit := {}
var _strip := Node3D.new()
var _between: Array = [] # [node, gap index]
var _shells := {} # tank index -> AquariumTank
var _fish := {} # fish key -> node
var _tanks: Array = []
var _ornament_rows: Callable # (tank id) -> saved decor rows
var _current := 0
var _scroll := 0.0
var _drag := 0.0 # finger offset in tanks, while swiping
var _built := false
var _active := false
var _flying := 1.0
var _from := Transform3D.IDENTITY
var _from_fov := CLOSE_FOV
## fish key -> how far it has come forward into the light, 0 to 1.
var _near := {}
var _marked := ""
var _clock := 0.0


func setup(showcase: Node3D, camera: Camera3D, backdrop: MeshInstance3D, decor: Node3D,
		spawn: Callable, ornament_rows: Callable) -> void:
	_showcase = showcase
	_camera = camera
	_backdrop = backdrop
	_decor = decor
	_spawn = spawn
	_ornament_rows = ornament_rows
	name = &"AquariumRoom"
	position = showcase.position
	_camera.environment = Presentation.environment()
	_camera.attributes = CameraAttributesPractical.new()
	_camera.cull_mask = Presentation.MASK
	_camera.far = 90.0
	# The showcase's own light: a soft front fill that stays with the camera.
	var fill := showcase.get_child(2) as OmniLight3D
	fill.position = Vector3(0.6, 0.9, 2.9)
	fill.omni_range = 6.0
	fill.light_color = Color(0.90, 0.93, 1.0)
	fill.light_energy = 0.30
	fill.light_specular = 0.15
	fill.light_cull_mask = Presentation.MASK
	add_child(_strip)
	visible = false
	set_process(false)
	_camera.get_viewport().size_changed.connect(_resized)


## Build the room's heavy parts the first time the aquarium is shown.
func _build() -> void:
	if _built:
		return
	_built = true
	_kit = Tank.make_kit(_decor.ornament_resources())
	_build_wall()
	_build_floor()
	for gap: int in range(-1, 6):
		var node := _wall_shelf() if posmod(gap, 2) == 0 else _framed_picture(gap)
		_strip.add_child(node)
		_between.append([node, gap])
	var sun := DirectionalLight3D.new()
	sun.name = "RoomLight"
	sun.rotation = Vector3(deg_to_rad(-34.0), deg_to_rad(-28.0), 0)
	sun.light_color = Color(1.0, 0.82, 0.64)
	sun.light_energy = 1.15
	sun.light_cull_mask = Presentation.MASK
	add_child(sun)
	_layout_between()


func set_active(active: bool) -> void:
	_active = active
	if active:
		_build()
		_resized()
	visible = active
	set_process(active)
	if not active:
		settle()


## The wall is the showcase's backdrop, which also carries AquariumDecor.
func _build_wall() -> void:
	var left := -12.0
	var right := 5.0 * WIDEST + 12.0
	var mid := (left + right) * 0.5
	var wide := right - left
	# The backdrop slides with the row, so build around its resting place.
	var origin := Vector3(0, _backdrop.position.y, _backdrop.position.z)
	var mesh := ArrayMesh.new()
	var boards := Meshes.surface()
	# Panelling: upright boards, each a little proud with rounded edges.
	var x := left
	while x < right:
		Meshes.box(boards, Vector3(x + 0.31, -2.58, WALL_Z) - origin, Vector3(0.615, 2.62, 0.09), 0.016, 0.30)
		x += 0.62
	var rails := Meshes.surface()
	Meshes.box(rails, Vector3(mid, -1.22, WALL_Z + 0.06) - origin, Vector3(wide, 0.12, 0.16), 0.040, 0.6)
	Meshes.box(rails, Vector3(mid, -3.80, WALL_Z + 0.07) - origin, Vector3(wide, 0.18, 0.14), 0.030, 0.6)
	var plaster := Meshes.surface()
	Meshes.box(plaster, Vector3(mid, 2.45, WALL_Z - 0.06) - origin, Vector3(wide, 7.2, 0.08), 0.01, 0.16)
	for part: Array in [
			[boards, Tank._scan("dark_wooden_planks", Color(0.95, 0.80, 0.68), 0.45)],
			[rails, _kit.trim],
			[plaster, _plaster()]]:
		var tool: SurfaceTool = part[0]
		tool.index()
		tool.generate_tangents()
		tool.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, part[1])
	_backdrop.mesh = mesh
	_backdrop.layers = Presentation.MASK


func _plaster() -> StandardMaterial3D:
	var m := Tank._scan("concrete_wall_007", Color(0.36, 0.55, 0.54), 0.60)
	m.clearcoat_enabled = false
	m.normal_scale = 0.55
	return m


func _build_floor() -> void:
	var tool := Meshes.surface()
	Meshes.box(tool, Vector3(16, FLOOR_Y - 0.1, 3.5), Vector3(60, 0.2, 12), 0.02, 0.24)
	var floor_node := MeshInstance3D.new()
	floor_node.mesh = Meshes.finish(tool)
	floor_node.material_override = Tank._scan("old_wood_floor", Color(0.95, 0.80, 0.66), 0.40)
	floor_node.layers = Presentation.MASK
	_strip.add_child(floor_node)


func _wood(mesh: Mesh, material: Material, parent: Node3D) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.layers = Presentation.MASK
	parent.add_child(node)
	return node


## A small shelf between two tanks with a lit lantern on it.
func _wall_shelf() -> Node3D:
	var root := Node3D.new()
	_wood(Meshes.boxes([
		[Vector3(0, 0, WALL_Z + 0.30), Vector3(0.95, 0.09, 0.48), 0.026],
		[Vector3(-0.32, -0.17, WALL_Z + 0.20), Vector3(0.08, 0.28, 0.26), 0.030],
		[Vector3(0.32, -0.17, WALL_Z + 0.20), Vector3(0.08, 0.28, 0.26), 0.030]], 0.3), _kit.cabinet, root)
	var lantern: Node3D = load("res://assets/models/wooden_lantern_01.glb").instantiate()
	lantern.position = Vector3(0.0, 0.05, WALL_Z + 0.32)
	lantern.scale = Vector3.ONE * 2.1
	lantern.rotation.y = 0.5
	for part: MeshInstance3D in lantern.find_children("*", "MeshInstance3D", true, false):
		part.layers = Presentation.MASK
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# The model's second surface is its window glass; light it from within.
		var pane := part.mesh.surface_get_material(1).duplicate() as StandardMaterial3D
		pane.emission_enabled = true
		pane.emission = Color(1.0, 0.56, 0.20)
		pane.emission_energy_multiplier = 2.6
		part.set_surface_override_material(1, pane)
	root.add_child(lantern)
	var light := OmniLight3D.new()
	light.position = Vector3(0.0, 0.55, WALL_Z + 0.75)
	light.omni_range = 4.6
	light.omni_attenuation = 1.3
	light.light_color = Color(1.0, 0.62, 0.30)
	light.light_energy = 3.4
	light.light_cull_mask = Presentation.MASK
	root.add_child(light)
	root.position.y = -0.20
	return root


## A framed picture of one of the fishing places.
func _framed_picture(gap: int) -> Node3D:
	var root := Node3D.new()
	var places := ["sanbit_reservoir", "mist_valley", "jeju_rocks", "fuji_lake"]
	var picture := MeshInstance3D.new()
	var canvas := QuadMesh.new()
	canvas.size = Vector2(1.02, 0.66)
	picture.mesh = canvas
	var paint := StandardMaterial3D.new()
	paint.albedo_texture = load("res://ui/art/place_%s.webp" % places[posmod(gap, places.size())])
	paint.albedo_color = Color(0.82, 0.78, 0.72)
	paint.roughness = 0.55
	paint.normal_enabled = true
	paint.normal_texture = load(Tank.SCAN + "concrete_wall_007_nor.webp")
	paint.normal_scale = 0.2
	paint.uv1_scale = Vector3.ONE
	picture.material_override = paint
	picture.position = Vector3(0, 0, WALL_Z + 0.075)
	picture.layers = Presentation.MASK
	root.add_child(picture)
	_wood(Meshes.boxes([
		[Vector3(0, 0.37, WALL_Z + 0.08), Vector3(1.20, 0.09, 0.09), 0.030],
		[Vector3(0, -0.37, WALL_Z + 0.08), Vector3(1.20, 0.09, 0.09), 0.030],
		[Vector3(-0.56, 0, WALL_Z + 0.08), Vector3(0.09, 0.66, 0.09), 0.030],
		[Vector3(0.56, 0, WALL_Z + 0.08), Vector3(0.09, 0.66, 0.09), 0.030]], 0.3), _kit.cabinet, root)
	var light := OmniLight3D.new()
	light.position = Vector3(0.0, 0.75, WALL_Z + 0.65)
	light.omni_range = 2.2
	light.light_color = Color(1.0, 0.82, 0.58)
	light.light_energy = 1.1
	light.light_cull_mask = Presentation.MASK
	root.add_child(light)
	root.position.y = 0.55
	return root


# --- Tanks and fish ----------------------------------------------------------

func tank_count() -> int:
	return _tanks.size()


func current() -> int:
	return _current


## Take a new layout. `index` is the tank to show; `glide` slides there.
func show_tanks(tanks: Array, index: int, glide := false) -> void:
	_tanks = tanks
	_current = clampi(index, 0, maxi(0, tanks.size() - 1))
	_drag = 0.0
	if not glide or not _active:
		_scroll = _current
	_populate()
	_place()


func go_to(index: int) -> void:
	index = clampi(index, 0, maxi(0, _tanks.size() - 1))
	_current = index
	_drag = 0.0
	_populate()
	_place()


## While a finger swipes: how many tanks the row is pulled from the current one.
func drag(amount: float) -> void:
	var low := -0.25 if _current == 0 else -1.0
	var high := 0.25 if _current == _tanks.size() - 1 else 1.0
	_drag = clampf(amount, low, high)
	_scroll = _current + _drag
	_populate()
	_place()


func release_drag() -> void:
	_drag = 0.0


func _live() -> Array:
	var low := int(floor(_scroll + 0.001)) - 1
	var high := int(ceil(_scroll - 0.001)) + 1
	low = mini(low, _current - 1)
	high = maxi(high, _current + 1)
	var out := []
	for i: int in range(maxi(0, low), mini(_tanks.size(), high + 1)):
		# A long jump keeps only what is on screen or about to be.
		if absi(i - _current) <= 1 or absf(i - _scroll) < 1.5:
			out.append(i)
	return out


## Make the shells and fish match the layout. Fish keep their nodes; only the
## current tank's fish sit in the showcase node.
func _populate() -> void:
	if not _built:
		# Before the room is first shown, only the current fish are needed.
		_stock([_current] if _current < _tanks.size() else [])
		return
	var live := _live()
	for index: int in _shells.keys():
		var shell: Node3D = _shells[index]
		if index not in live or index >= _tanks.size() or shell.tank_id != _tanks[index].id:
			for fish: Node in shell.get_node("Fish").get_children():
				_forget(fish)
			shell.free()
			_shells.erase(index)
	for index: int in live:
		if not _shells.has(index):
			var shell := Tank.new()
			shell.build(_kit, _tanks[index].id)
			var holder := Node3D.new()
			holder.name = "Fish"
			shell.add_child(holder)
			_strip.add_child(shell)
			_shells[index] = shell
		_shells[index].position.x = index * spacing
		_shells[index].show_ornaments(_kit, [] if index == _current else _ornament_rows.call(_tanks[index].id))
	_stock(live)


func _stock(indices: Array) -> void:
	var wanted := {}
	for index: int in indices:
		for entry: Dictionary in _tanks[index].fish:
			wanted[entry.key] = true
	for key: String in _fish.keys():
		if not wanted.has(key) or not is_instance_valid(_fish[key]):
			if is_instance_valid(_fish[key]):
				_fish[key].free()
			_fish.erase(key)
			_near.erase(key)
	for index: int in indices:
		var holder: Node3D = _showcase if index == _current else _shells[index].get_node("Fish")
		var base := FIXED if index == _current else 0
		var entries: Array = _tanks[index].fish
		for i: int in entries.size():
			var entry: Dictionary = entries[i]
			var node: Node3D = _fish.get(entry.key)
			if node == null:
				node = _spawn.call(holder, entry.rec)
				_fish[entry.key] = node
			elif node.get_parent() != holder:
				node.reparent(holder, false)
			holder.move_child(node, base + i)
			node.set_meta(&"lane", i)
			node.set_meta(&"tank", index)
	_animate(0.0)


func _forget(fish: Node) -> void:
	for key: String in _fish.keys():
		if _fish[key] == fish:
			_fish.erase(key)


func fish_node(key: String) -> Node3D:
	return _fish.get(key)


func mark(key: String) -> void:
	_marked = key
	_animate(0.0)


func shell(index: int) -> Node3D:
	return _shells.get(index)


func _process(delta: float) -> void:
	var step := clampf(delta, 0.0, 0.1)
	_clock += step
	var target := _current + _drag
	if not is_equal_approx(_scroll, target):
		_scroll = lerpf(_scroll, target, 1.0 - exp(-step * 9.0))
		if absf(_scroll - target) < 0.002:
			_scroll = target
			_populate()
		_place()
	if _flying < 1.0:
		_flying = minf(1.0, _flying + step / FLIGHT)
		var k := ease(_flying, -2.2)
		_camera.transform = _from.interpolate_with(target_view(view), k)
		_camera.fov = lerpf(_from_fov, target_fov(view), k)
		if _flying >= 1.0:
			arrived.emit(view)
	_animate(step)


func _animate(step: float) -> void:
	var chosen := _fish.has(_marked)
	var now := Time.get_ticks_msec() * 0.00055
	for key: String in _fish:
		var fish: Node3D = _fish[key]
		if not is_instance_valid(fish):
			continue
		var i: int = fish.get_meta(&"lane", 0)
		var index: int = fish.get_meta(&"tank", _current)
		var size := fish.scale.x
		var a := now * (1.0 + 0.07 * sin(i * 2.3)) + i * 1.68 + index * 0.9
		var reach := minf(1.84, Meshes.IN_X - 0.60 * size - 0.10)
		var at := Vector3(reach * sin(a), 0.70 * sin(a * 0.48 + i) - 0.06,
			0.40 * cos(a) + 0.16 * sin(i * 4.1))
		if index == _current:
			at.x += (index - _scroll) * spacing
		var near: float = move_toward(_near.get(key, 0.0), 1.0 if key == _marked else 0.0, step * 2.2)
		_near[key] = near
		# The one looked at swims up to the glass, clear of the others, and
		# keeps to the middle with its side to us.
		var forward := smoothstep(0.0, 1.0, near)
		at.z = lerpf(at.z, FRONT, forward)
		at.x -= reach * sin(a) * 0.55 * forward
		at.y = lerpf(at.y, 0.30 * sin(a * 0.48 + i) + 0.05, forward)
		fish.position = at
		var light := near if key == _marked or near > 0.0 else (-1.0 if chosen and index == _current else 0.0)
		var was: float = fish.get_meta(&"light", 0.0)
		if light < was and near <= 0.0 or light > was and was < 0.0:
			light = move_toward(was, light, step * 2.6) # Shade comes and goes gently.
		if light != was and fish.has_method(&"regard"):
			fish.set_meta(&"light", light)
			fish.regard(light)
		fish.rotation.y = atan2(lerpf(0.40, 0.07, forward) * sin(a), reach * cos(a))


## Call after AquariumDecor changes tank, so its ornaments sit in place.
func place_decor() -> void:
	_place()


func _place() -> void:
	_strip.position.x = -_scroll * spacing
	_backdrop.position.x = -_scroll * spacing
	for index: int in _shells:
		_shells[index].position.x = index * spacing
	if _decor != null:
		_decor.position = Vector3((_current - _scroll) * spacing, 0, 0) - _backdrop.position
	_animate(0.0)


func _layout_between() -> void:
	for item: Array in _between:
		item[0].position.x = (item[1] + 0.5) * spacing


# --- Camera -------------------------------------------------------------------

func _aspect() -> float:
	var size := _camera.get_viewport().get_visible_rect().size
	return size.x / maxf(1.0, size.y)


## Height of the picture at the tanks' front glass in the row view.
func _row_height() -> float:
	return maxf(6.45, 6.0 / _aspect())


func target_view(kind: StringName) -> Transform3D:
	match kind:
		CLOSE:
			return CLOSE_VIEW
		EDIT:
			return Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-15.0)), Vector3(-0.62, 0.66, 4.45))
	var tall := _row_height()
	var away := tall * 0.5 / tan(deg_to_rad(ROW_FOV * 0.5))
	var pitch := deg_to_rad(4.5)
	# The tank sits above the middle, leaving the cabinet for the name plate;
	# in a tall window it comes down toward the middle.
	var lift := lerpf(0.02, 0.105, clampf((_aspect() - 0.6) / 1.1, 0.0, 1.0))
	var middle := -0.20 - tall * lift
	return Transform3D(Basis(Vector3.RIGHT, -pitch), Vector3(_pan, middle + away * tan(pitch), 1.3 + away))


func target_fov(kind: StringName) -> float:
	return ROW_FOV if kind == ROW else CLOSE_FOV


## True when there is room for a panel beside the tank.
func wide() -> bool:
	return _aspect() >= 1.4


## Shift the row view so the current tank stands left of a side panel.
func make_way(on: bool) -> void:
	var pan := _row_height() * _aspect() * 0.175 if on and wide() else 0.0
	if is_equal_approx(pan, _pan):
		return
	_pan = pan
	if view == ROW:
		look(ROW)


## Move the camera there, gliding unless `cut`.
func look(kind: StringName, cut := false) -> void:
	view = kind
	_from = _camera.transform
	_from_fov = _camera.fov
	_flying = 0.0
	if cut or not _active:
		_flying = 1.0
		_camera.transform = target_view(kind)
		_camera.fov = target_fov(kind)
		arrived.emit(kind)


func flying() -> bool:
	return _flying < 1.0


## Finish every glide at once (input during a flight, and tests).
func settle() -> void:
	if _built and not is_equal_approx(_scroll, float(_current)):
		_drag = 0.0
		_scroll = _current
		_populate()
		_place()
	if _flying < 1.0:
		_flying = 1.0
		_camera.transform = target_view(view)
		_camera.fov = target_fov(view)
		arrived.emit(view)


func _resized() -> void:
	var half := _row_height() * _aspect() * 0.5
	spacing = clampf(half + 1.7, 5.15, WIDEST)
	if not _built:
		return
	_layout_between()
	_place()
	if view == ROW and _flying >= 1.0 and _active:
		_camera.transform = target_view(ROW)
		_camera.fov = ROW_FOV
