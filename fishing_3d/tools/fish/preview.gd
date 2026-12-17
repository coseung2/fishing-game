extends SceneTree
## Contact sheet for one species.
## godot --audio-driver Dummy --path . --script tools/fish/preview.gd ++ <catalog ID> <output.png>
## Row 1: side, quarter, front, top, belly. Row 2: young, adult, big, trophy.
## Row 3: five adults of identical length. Needs a window, so on a shared PC run
## it through tools/hidden.ps1.
const Specimen := preload("res://Specimen.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var catalog: Array = JSON.parse_string(FileAccess.get_file_as_string("res://catalog.json"))
	if args.size() != 2 or not args[0].is_valid_int() or int(args[0]) < 0 or int(args[0]) >= catalog.size():
		printerr("Pass a catalog ID and an output PNG.")
		quit(2)
		return
	var id := int(args[0])
	var usual: float = catalog[id].nominal_cm
	root.size = Vector2i(2000, 1000)
	var stage := Node3D.new()
	root.add_child(stage)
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
	camera.size = 2.7
	camera.position.z = 5
	stage.add_child(camera)
	camera.make_current()
	var views := [Vector3.ZERO, Vector3(0, -.85, 0), Vector3(0, -PI / 2 + .12, 0), Vector3(PI / 2 - .2, 0, 0), Vector3(-PI / 2 + .3, 0, 0)]
	for k in 5:
		_place(stage, id, usual, Vector2(k, 0), views[k])
	for k in 4:
		_place(stage, id, usual * [.65, 1., 1.22, 1.55][k], Vector2(k, 1), Vector3.ZERO)
	for k in 5:
		_place(stage, id, usual, Vector2(k, 2), Vector3.ZERO, 101 + k)
	await create_timer(.5).timeout
	await RenderingServer.frame_post_draw
	var error := root.get_texture().get_image().save_png(args[1])
	print("PREVIEW ", catalog[id].name, " ", error_string(error))
	quit(0 if error == OK else 1)


func _place(stage: Node3D, id: int, cm: float, cell: Vector2, turn: Vector3, appearance_seed := 101) -> void:
	var fish := Specimen.new()
	stage.add_child(fish)
	fish.setup(id, cm, appearance_seed)
	fish._player.speed_scale = 0.
	fish._player.seek(0., true)
	fish.position = Vector3(-2.1 + cell.x * 1.04, .84 - cell.y * .84, 0)
	fish.rotation = turn
