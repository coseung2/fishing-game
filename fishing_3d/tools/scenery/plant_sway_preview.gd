extends SceneTree
## Photoreal tier: the Poly Haven plants that MapBase.scenery() bends in the
## place's wind (MapBase.SWAYING), one to a cell, each drawn twice a third of
## a second apart in a full gust. The sheet is the first frame, with every
## pixel that changed by the second tinted red; the log names each plant and
## how many of its pixels moved. Fails when a plant was not dressed in
## NatureFoliage, was not handed to windy(), or did not move.
## godot --rendering-method forward_plus --audio-driver Dummy --path . --script tools/scenery/plant_sway_preview.gd ++ <output.png>

const MapBase := preload("res://maps/MapBase.gd")
const SIZE := Vector2i(1998, 999)
const COLUMNS := 3
## A pixel counts as moved when a channel changed by this much.
const CHANGED := .08
## The fewest moved pixels a plant must show, as a share of its cell: 150 of
## the 666x333 cells nine plants had. Each camera fits its plant to the cell,
## so a plant covers, and moves, pixels in proportion to the cell's area, and
## the bar has to shrink with the cells as plants are added.
const LEAST_SHARE := 150.0 / (666 * 333)

var _maps: Array[Node3D] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		printerr("Pass an output PNG.")
		quit(2)
		return
	if not MapBase.Fidelity.photoreal():
		printerr("Run it on the Forward+ renderer: the plants only sway on the photoreal tier.")
		quit(2)
		return
	root.size = SIZE
	var ids: Array = MapBase.SWAYING.keys()
	ids.sort()
	var rows := ceili(float(ids.size()) / COLUMNS)
	var cell := Vector2i(SIZE.x / COLUMNS, SIZE.y / rows)
	var views: Array[SubViewport] = []
	var bad := 0
	for id: String in ids:
		var made := _cell(cell, id)
		views.append(made[0])
		if not made[1]:
			bad += 1
	for place in MapBase.STILL_PLANTS:
		if not _stays_still(place):
			bad += 1
	for i in 8:
		await RenderingServer.frame_post_draw
	var first := _shots(views)
	await create_timer(.33).timeout
	await RenderingServer.frame_post_draw
	var second := _shots(views)
	var sheet := Image.create(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
	var least := ceili(LEAST_SHARE * cell.x * cell.y)
	for k in ids.size():
		var moved := 0
		var a: Image = first[k]
		var b: Image = second[k]
		for y in cell.y:
			for x in cell.x:
				var p := a.get_pixel(x, y)
				var q := b.get_pixel(x, y)
				if maxf(maxf(absf(p.r - q.r), absf(p.g - q.g)), absf(p.b - q.b)) > CHANGED:
					moved += 1
					a.set_pixel(x, y, p.lerp(Color(1, .1, .1), .6))
		sheet.blit_rect(a, Rect2i(Vector2i.ZERO, cell), Vector2i(k % COLUMNS * cell.x, k / COLUMNS * cell.y))
		print("PLANT_SWAY %s moved=%dpx" % [ids[k], moved])
		if moved < least:
			printerr("PLANT_SWAY %s barely moved (%d px, at least %d)" % [ids[k], moved, least])
			bad += 1
	var error := sheet.save_png(args[0])
	# MapBase makes its sun, reflection viewport and mirror camera up front and
	# only parents them when a whole place is built, so free them here.
	for map in _maps:
		for own: Node in [map.mirror, map.reflection, map.sun]:
			if own.get_parent() == null:
				own.free()
	if bad == 0 and error == OK:
		print("PLANT_SWAY %d plants OK" % ids.size())
	quit(0 if bad == 0 and error == OK else 1)


func _shots(views: Array[SubViewport]) -> Array:
	var out := []
	for view in views:
		var shot := view.get_texture().get_image()
		shot.convert(Image.FORMAT_RGBA8)
		out.append(shot)
	return out


## One plant in its own world, set down by MapBase.scenery() as a place sets
## it down, in a full gust, seen square on by a camera that fits it. Returns
## [the cell, whether the plant was dressed and handed to the wind].
func _cell(size: Vector2i, id: String) -> Array:
	var view := SubViewport.new()
	view.size = size
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.msaa_3d = Viewport.MSAA_4X
	root.add_child(view)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("9fb3c2")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c8d2d8")
	env.ambient_light_energy = .7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world := WorldEnvironment.new()
	world.environment = env
	view.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -30, 0)
	sun.light_energy = 1.3
	view.add_child(sun)
	var map: Node3D = MapBase.new()
	view.add_child(map)
	_maps.append(map)
	map.set_wind(Vector2(1, .25), 1.0)
	var pivot: Node3D = map.scenery(id, Vector3.ZERO, 1.4)
	pivot.position = Vector3.ZERO
	var meshes := pivot.find_children("*", "MeshInstance3D", true, false)
	var bounds := AABB()
	var dressed := not meshes.is_empty()
	for k in meshes.size():
		var mesh: MeshInstance3D = meshes[k]
		var b := mesh.global_transform * mesh.get_aabb()
		bounds = b if k == 0 else bounds.merge(b)
		for s in mesh.mesh.get_surface_count():
			var m := mesh.get_surface_override_material(s) as ShaderMaterial
			if m == null or m.shader == null or m.shader.resource_path != MapBase.FOLIAGE:
				printerr("PLANT_SWAY %s surface %d is not NatureFoliage" % [id, s])
				dressed = false
			elif not map._windy.has(m) or not is_equal_approx(float(m.get_shader_parameter("gust")), 1.0):
				printerr("PLANT_SWAY %s surface %d is not in the place's wind" % [id, s])
				dressed = false
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	var aspect := float(size.x) / size.y
	# Room for the tips to swing out downwind.
	camera.size = maxf(bounds.size.y * 1.5, bounds.size.x * 1.5 / aspect)
	camera.position = bounds.get_center() + Vector3(0, 0, 20)
	view.add_child(camera)
	camera.current = true
	return [view, dressed]


## A place kept as it was: the same plant set down there keeps its own material.
func _stays_still(place: String) -> bool:
	var map: Node3D = MapBase.new()
	map.place_id = place
	# In the tree, as in the plant cells: scenery() reads the pivot's global
	# transform.
	root.add_child(map)
	map.set_wind(Vector2(1, .25), 1.0)
	var pivot: Node3D = map.scenery("fern_02", Vector3.ZERO, 1.4)
	var still := true
	for mesh: MeshInstance3D in pivot.find_children("*", "MeshInstance3D", true, false):
		var mats: Array = [mesh.material_override]
		for s in mesh.mesh.get_surface_count():
			mats.append(mesh.get_surface_override_material(s))
		for mat in mats:
			# No override at all, and above all no swaying foliage shader.
			if mat != null:
				var swaying: bool = mat is ShaderMaterial and mat.shader != null and mat.shader.resource_path == MapBase.FOLIAGE
				printerr("PLANT_SWAY %s plants should stay still%s" % [place, " (they got the swaying foliage shader)" if swaying else ""])
				still = false
				break
	for own: Node in [map.mirror, map.reflection, map.sun]:
		if own.get_parent() == null:
			own.free()
	root.remove_child(map)
	map.free()
	if still:
		print("PLANT_SWAY %s stays still" % place)
	return still
