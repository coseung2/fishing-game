extends SceneTree
## The nature kit where a place sets it, on Forward+.
## godot --rendering-method forward_plus --audio-driver Dummy --path . --script tools/scenery/place_kit_preview.gd ++ [<place id>] <output.png>
## Builds only the place's photoreal ground and its kit layer
## (MapBase.waterside_kit: reeds, cover, boulders, deadwood and trees, by the
## "kit" rows in maps/photoreal/<place id>.json), not the whole place, so it
## draws in seconds even on a software renderer, under a plain sky and sun
## over flat water. Top: a long reach of bank seen from the water. Bottom:
## two stretches of bank seen from a boat. The place defaults to 산빛 저수지.
## Needs a window, so on a shared PC run it through tools/hidden.ps1. Prints
## PLACE_PREVIEW <place id> cover=<instances> pieces=<nodes> OK.
const SIZE := Vector2i(2000, 1000)
## Each place: its script, construction seed, wind and [eye, target] for the
## three views, in the place's metres.
const PLACES := {
	'sanbit_reservoir': {
		'script': 'res://Reservoir.gd', 'seed': 45678, 'wind': [Vector2(.72, .68), .4],
		'views': [
			[Vector3(0.0, 2.4, 24.0), Vector3(0.0, 2.0, -40.0)],
			[Vector3(-18.0, 1.6, -8.0), Vector3(-38.0, 2.6, -18.0)],
			[Vector3(16.0, 1.6, -12.0), Vector3(34.0, 2.6, -26.0)],
		],
	},
	'solgae_bend': {
		'script': 'res://maps/SolgaeBend.gd', 'seed': 147070311, 'wind': [Vector2(-.6, .8), .35],
		'views': [
			[Vector3(0.0, 2.4, 20.0), Vector3(-6.0, 2.0, -50.0)],
			[Vector3(-8.0, 1.6, -6.0), Vector3(-34.0, 2.6, -10.0)],
			[Vector3(10.0, 1.6, -20.0), Vector3(34.0, 2.6, -30.0)],
		],
	},
	'mist_valley': {
		'script': 'res://maps/MistValley.gd', 'seed': 70421, 'wind': [Vector2(.25, 1.0), .5],
		'views': [
			[Vector3(14.2, 2.6, -4.0), Vector3(4.0, 2.0, 45.0)],
			[Vector3(4.8, 1.6, 10.0), Vector3(-14.0, 2.6, 16.0)],
			[Vector3(6.4, 1.6, 55.0), Vector3(24.0, 2.6, 62.0)],
		],
	},
	'fuji_lake': {
		'script': 'res://maps/FujiLake.gd', 'seed': 3776, 'wind': [Vector2(.4, .9), .3],
		'views': [
			[Vector3(-30.0, 2.8, -30.0), Vector3(-105.0, 4.0, -70.0)],
			[Vector3(-60.0, 1.6, -70.0), Vector3(-96.0, 3.0, -80.0)],
			[Vector3(66.0, 1.6, -56.0), Vector3(100.0, 3.0, -48.0)],
		],
	},
}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 1 or args.size() > 2 or (args.size() == 2 and not PLACES.has(args[0])):
		printerr("Pass [place id] and an output PNG; places: ", PLACES.keys())
		quit(2)
		return
	var id: String = args[0] if args.size() == 2 else 'sanbit_reservoir'
	var out: String = args[-1]
	var setup: Dictionary = PLACES[id]
	root.size = SIZE
	var stage := Node3D.new()
	root.add_child(stage)
	var place = load(setup['script']).new()
	place.place_id = id
	# Outside the tree _enter_tree() never runs, so read the place's look
	# (its ground scans and tints and its kit rows) the way the game does.
	place._enter_tree()
	place._seed_construction(setup['seed'])
	place.set_wind(setup['wind'][0], setup['wind'][1])
	place.terrain()
	var ground: int = place.get_child_count()
	place.waterside_kit()
	var cover := 0
	var pieces := 0
	var k := 0
	for child: Node in place.get_children():
		place.remove_child(child)
		stage.add_child(child)
		if k >= ground:
			if child is MultiMeshInstance3D:
				cover += (child as MultiMeshInstance3D).multimesh.instance_count
			elif child is Node3D and not child is StaticBody3D:
				pieces += 1
		k += 1
	# MapBase makes its sun, reflection viewport and mirror camera up front and
	# only parents them when the whole place is built, so free them here too.
	for own: Node in [place.mirror, place.reflection, place.sun]:
		if own.get_parent() == null:
			own.free()
	place.free()
	_light(stage)
	var shots: Array[SubViewport] = []
	var views: Array = setup['views']
	for i in views.size():
		var size := Vector2i(SIZE.x, SIZE.y / 2) if i == 0 else Vector2i(SIZE.x / 2, SIZE.y / 2)
		shots.append(_view(size, views[i][0], views[i][1], 50.0 if i == 0 else 60.0))
	for i in 8:
		await RenderingServer.frame_post_draw
	await create_timer(.5).timeout
	await RenderingServer.frame_post_draw
	var sheet := Image.create(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
	var at := [Vector2i.ZERO, Vector2i(0, SIZE.y / 2), Vector2i(SIZE.x / 2, SIZE.y / 2)]
	for i in shots.size():
		var shot := shots[i].get_texture().get_image()
		shot.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(shot, Rect2i(Vector2i.ZERO, shots[i].size), at[i])
	var error := sheet.save_png(out)
	print("PLACE_PREVIEW %s cover=%d pieces=%d %s" % [id, cover, pieces, error_string(error)])
	quit(0 if error == OK and cover > 0 and pieces > 0 else 1)


## Sky, an evening sun raised a little so the bank is lit, and still water
## at y 0.
func _light(stage: Node3D) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = ProceduralSkyMaterial.new()
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	var world := WorldEnvironment.new()
	world.environment = env
	stage.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-32, -62, 0)
	sun.light_color = Color("ffe4cc")
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 80.0
	stage.add_child(sun)
	var water := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(320, 320)
	water.mesh = plane
	var wet := StandardMaterial3D.new()
	wet.albedo_color = Color(0.06, 0.1, 0.09)
	wet.roughness = 0.04
	wet.metallic_specular = 0.7
	water.material_override = wet
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage.add_child(water)


func _view(size: Vector2i, eye: Vector3, target: Vector3, fov: float) -> SubViewport:
	var view := SubViewport.new()
	view.size = size
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.msaa_3d = Viewport.MSAA_4X
	root.add_child(view)
	var camera := Camera3D.new()
	camera.fov = fov
	camera.far = 400.0
	view.add_child(camera)
	camera.look_at_from_position(eye, target)
	camera.current = true
	return view
