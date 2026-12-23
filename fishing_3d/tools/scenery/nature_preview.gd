extends SceneTree
## Contact sheet of the nature kit (assets/photoreal/nature) on Forward+.
## godot --rendering-method forward_plus --audio-driver Dummy --path . --script tools/scenery/nature_preview.gd ++ <output.png>
## Top: the trees in kit.json order, each at its baked height. Middle: cover,
## deadwood and rocks, the rocks half in water to show the wet line. Bottom:
## the coast's sea stacks and cliff modules (rocks over 4 m), wet too. A grey
## 1.75 m post stands at the left of each row for scale. Needs a window, so
## on a shared PC run it through tools/hidden.ps1. Prints NATURE_PREVIEW OK.
const NatureKit := preload("res://maps/photoreal/NatureKit.gd")
const SIZE := Vector2i(2000, 1400)
const TREE_ROW := 560
const SMALL_ROW := 440
## Rocks taller than this go on the coast row.
const COAST_TALL := 4.0
const WATER_Y := 0.35


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		printerr("Pass an output PNG.")
		quit(2)
		return
	if NatureKit.ids().is_empty():
		printerr("No nature kit in ", NatureKit.DIR)
		quit(1)
		return
	root.size = SIZE
	var trees: Array = []
	var small: Array = []
	var coast: Array = []
	for id in NatureKit.ids():
		var kind: String = NatureKit.kit().pieces[id].kind
		if kind == "tree":
			trees.append(id)
		elif kind == "rock" and NatureKit.height_of(id) > COAST_TALL:
			coast.append(id)
		else:
			small.append(id)
	var top := _stage(Vector2i(SIZE.x, TREE_ROW), trees, 15.0, 30.0, 42.0, false)
	var middle := _stage(Vector2i(SIZE.x, SMALL_ROW), small, 2.6, 3.2, 30.0, true)
	var bottom := _stage(Vector2i(SIZE.x, SIZE.y - TREE_ROW - SMALL_ROW), coast, 12.0, 10.0, 30.0, true)
	for i in 8:
		await RenderingServer.frame_post_draw
	await create_timer(.5).timeout
	await RenderingServer.frame_post_draw
	var sheet := Image.create(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
	var y := 0
	for view: SubViewport in [top, middle, bottom]:
		var shot := view.get_texture().get_image()
		shot.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(shot, Rect2i(Vector2i.ZERO, view.size), Vector2i(0, y))
		y += view.size.y
	var error := sheet.save_png(args[0])
	print("NATURE_PREVIEW ", trees.size() + small.size() + coast.size(), " pieces ", error_string(error))
	quit(0 if error == OK else 1)


## One row in its own world: pieces side by side `gap` metres apart, seen
## from a camera that fits `frame_height` metres of it.
func _stage(size: Vector2i, ids: Array, gap: float, frame_height: float, fov: float, water: bool) -> SubViewport:
	var view := SubViewport.new()
	view.size = size
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.msaa_3d = Viewport.MSAA_4X
	root.add_child(view)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color("4f78a8")
	sky.sky_horizon_color = Color("b9c7cf")
	sky.ground_horizon_color = Color("8d8f86")
	sky.ground_bottom_color = Color("3d3b33")
	env.sky.sky_material = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = .9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world := WorldEnvironment.new()
	world.environment = env
	view.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -35, 0)
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 120.0
	view.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400, 400)
	ground.mesh = plane
	var dirt := StandardMaterial3D.new()
	dirt.albedo_color = Color("5d5a44")
	dirt.roughness = 1.0
	ground.material_override = dirt
	view.add_child(ground)
	if water:
		var pool := MeshInstance3D.new()
		var sheet := PlaneMesh.new()
		sheet.size = Vector2(gap * 3.4, 6.0)
		pool.mesh = sheet
		var wet := StandardMaterial3D.new()
		wet.albedo_color = Color(0.12, 0.17, 0.16, 0.72)
		wet.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		wet.roughness = 0.05
		wet.metallic_specular = 0.6
		pool.material_override = wet
		pool.position = Vector3((ids.size() - 2) * gap * .5, WATER_Y, 0)
		view.add_child(pool)
	var width := (ids.size()) * gap
	var x0 := -width * .5
	var post := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = .22
	capsule.height = 1.75
	post.mesh = capsule
	post.position = Vector3(x0, .875, 0)
	view.add_child(post)
	for k in ids.size():
		var piece := NatureKit.piece(ids[k])
		if piece == null:
			push_error("NATURE_PREVIEW missing piece " + str(ids[k]))
			continue
		piece.position = Vector3(x0 + (k + 1) * gap, 0, 0)
		piece.rotation.y = .5 * k
		view.add_child(piece)
		if water and NatureKit.kit().pieces[ids[k]].kind == "rock":
			piece.position.y = -.25
			NatureKit.wet(piece, WATER_Y)
	var camera := Camera3D.new()
	camera.fov = fov
	var aspect := float(size.x) / size.y
	var fit_height := frame_height / (2.0 * tan(deg_to_rad(fov) * .5))
	# Room for a gap at each end: the last piece is turned, and a long slab
	# reaches further than its spacing.
	var fit_width := (width + 3.0 * gap) / (2.0 * tan(deg_to_rad(fov) * .5) * aspect)
	var distance := maxf(fit_height, fit_width)
	camera.position = Vector3(0, frame_height * .5, distance)
	camera.rotation_degrees.x = -4.0
	view.add_child(camera)
	camera.current = true
	return view
