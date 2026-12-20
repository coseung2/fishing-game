extends SceneTree
## Jeju's coast kit (the sea cliff and the stacks, JejuRocks.coast_kit), with
## the place built whole as the game builds it (MapCatalog.create), on Forward+.
## godot --rendering-method forward_plus --audio-driver Dummy --path . --script tools/scenery/coast_rocks_preview.gd [++ <output.png>]
## Checks every piece in the group coast_kit: how many of its feet
## (MapBase.kit_feet) stand within 8 cm of the drawn ground or in it
## (ShoreLap, the ground mesh the shader draws), that it is wet to the water
## node's height with a splash line above it, and that it reaches from under
## the water to above it, so the water's own lapping edge foams round it; and
## that nothing is planted in the wave band (Blade or NatureFoliage plants
## where the shore distance is between -3 and 3 m). Given a PNG, it also
## draws each piece from the sea and the spawn view, one cell each, which
## takes minutes on a software renderer; without one it draws nothing (3D
## off), as the web gate runs it. Needs a window, so on a shared PC run it
## through tools/hidden.ps1. Prints
## COAST_ROCKS_PIECE <name> at=<x>,<z> touch=<n>/<feet> gaps=<m,...>,
## COAST_ROCKS jeju_rocks pieces=<n> least=<n> wet=<n> cross=<n> planted=<n>
## (it fails under 3 feet touching, with any piece dry, out of the water or
## clear of it, or with any plant in the wave band) and COAST_ROCKS OK.
const MapCatalog := preload('res://maps/MapCatalog.gd')
const ShoreLap := preload('res://tools/scenery/ShoreLap.gd')
const PLACE := 'jeju_rocks'
const CELL := Vector2i(800, 450)
const PLANTS := ['res://maps/Blade.gdshader', 'res://maps/photoreal/NatureFoliage.gdshader']


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 1:
		printerr("Pass at most an output PNG.")
		quit(2)
		return
	var draw := args.size() == 1
	root.size = CELL
	root.disable_3d = not draw
	var world = MapCatalog.create(PLACE)
	root.add_child(world)
	if not draw:
		for view: SubViewport in world.find_children("*", "SubViewport", true, false):
			view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	await process_frame
	world.process_mode = Node.PROCESS_MODE_DISABLED
	var ok := true
	if not world.scanned:
		printerr("coast_rocks_preview: not the photoreal tier; run it with --rendering-method forward_plus")
		ok = false
	var pieces: Array[Node] = world.get_tree().get_nodes_in_group(&'coast_kit')
	if ok and pieces.is_empty():
		printerr("coast_rocks_preview: ", PLACE, " has no coast kit (is assets/photoreal/nature checked out?)")
		ok = false
	var shore = ShoreLap.new()
	shore.index(world._land)
	var rest: float = world.water.position.y if world.water is Node3D else 0.0
	var least := 5
	var wet := 0
	var cross := 0
	for piece: Node3D in pieces:
		var feet: PackedVector3Array = world.kit_feet(piece)
		var touch := 0
		var gaps := PackedStringArray()
		for foot in feet:
			var gap: float = foot.y - shore.ground_y(world, Vector2(foot.x, foot.z))
			gaps.append("%.2f" % gap)
			if gap <= .08:
				touch += 1
		least = mini(least, touch)
		print("COAST_ROCKS_PIECE %s at=%.1f,%.1f touch=%d/%d gaps=%s" % [piece.name, piece.position.x, piece.position.z, touch, feet.size(), ",".join(gaps)])
		var low := INF
		var high := -INF
		var damp := true
		for mesh: MeshInstance3D in piece.find_children('*', 'MeshInstance3D', true, false):
			var box: AABB = mesh.global_transform * mesh.get_aabb()
			low = minf(low, box.position.y)
			high = maxf(high, box.end.y)
			var level = mesh.get_instance_shader_parameter('water_level')
			var reach = mesh.get_instance_shader_parameter('wet_reach')
			damp = damp and level != null and is_equal_approx(float(level), rest) and reach != null and float(reach) > 0.0
		if damp:
			wet += 1
		if low < rest - .3 and high > rest + 1.0:
			cross += 1
	var planted := 0
	for node: MultiMeshInstance3D in world.find_children('*', 'MultiMeshInstance3D', true, false):
		var mat := node.material_override as ShaderMaterial
		if mat == null or mat.shader == null or not PLANTS.has(mat.shader.resource_path) or node.multimesh == null:
			continue
		for i in node.multimesh.instance_count:
			var at: Vector3 = node.global_transform * node.multimesh.get_instance_transform(i).origin
			if absf(float(world.shore(at.x, at.z))) < 3.0:
				planted += 1
	print("COAST_ROCKS %s pieces=%d least=%d wet=%d cross=%d planted=%d" % [PLACE, pieces.size(), least, wet, cross, planted])
	if least < 3:
		printerr("coast_rocks_preview: a coast piece stands on fewer than 3 points of the drawn ground")
		ok = false
	if wet < pieces.size():
		printerr("coast_rocks_preview: a coast piece is not wet to the water's height")
		ok = false
	if cross < pieces.size():
		printerr("coast_rocks_preview: a coast piece does not reach from under the water to above it")
		ok = false
	if planted > 0:
		printerr("coast_rocks_preview: plants stand in the wave band")
		ok = false
	if ok and draw:
		ok = await _draw(world, pieces, args[0])
	root.remove_child(world)
	world.free()
	await process_frame
	if ok:
		print("COAST_ROCKS OK")
	quit(0 if ok else 1)


## One cell per piece, seen from the sea 28 m off it, and the spawn view.
func _draw(world, pieces: Array[Node], path: String) -> bool:
	var camera := Camera3D.new()
	camera.fov = 60.0
	world.add_child(camera)
	camera.current = true
	var views: Array = []
	var spawn: Dictionary = world.spawn()
	views.append([spawn.position + Vector3.UP * 1.6, spawn.position + Vector3.UP * 1.6 + Basis(Vector3.UP, float(spawn.yaw)) * Vector3(0, -.16, -1)])
	for piece: Node3D in pieces:
		var out := Basis(Vector3.UP, piece.rotation.y) * Vector3.FORWARD
		if piece.name.begins_with('JejuStack'):
			out = Vector3(piece.position.x * .02, 0, -1).normalized()
		var target := Vector3(piece.position.x, 2.5, piece.position.z)
		views.append([target + out * 28.0 + Vector3(-out.z, 0, out.x) * 8.0 + Vector3.UP * 3.0, target])
	var sheet := Image.create(CELL.x * 2, CELL.y * ceili(views.size() / 2.0), false, Image.FORMAT_RGBA8)
	for k in views.size():
		camera.look_at_from_position(views[k][0], views[k][1])
		world.reflect_lake(camera)
		for i in 6:
			await RenderingServer.frame_post_draw
		var shot := root.get_texture().get_image()
		shot.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(shot, Rect2i(Vector2i.ZERO, CELL), Vector2i((k % 2) * CELL.x, floori(k / 2.0) * CELL.y))
	return sheet.save_png(path) == OK
