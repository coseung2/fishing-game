extends SceneTree
## Photographs the game's own things for the hotbar: ui/art/icon_rod.png and
## icon_stool.png and the bite bell and alarms, 256 px with a clear background.
##
##   pwsh tools/hidden.ps1 40 icons.log <godot> --path . --rendering-method forward_plus --script res://tools/ui/object_icons.gd
const SIZE := 256


func _initialize() -> void: run.call_deferred()


func run() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(SIZE, SIZE) * 3
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color('ffeeda')
	env.ambient_light_energy = .9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world := WorldEnvironment.new()
	world.environment = env
	view.add_child(world)
	for lamp in [[Vector3(-42, 38, 0), 2.6, 'fff0d8'], [Vector3(-20, -130, 0), 1.3, 'c8dcff'], [Vector3(20, 150, 0), .8, 'ffffff']]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = lamp[0]
		sun.light_energy = lamp[1]
		sun.light_color = Color(lamp[2])
		view.add_child(sun)
	var eye := Camera3D.new()
	eye.projection = Camera3D.PROJECTION_ORTHOGONAL
	eye.far = 20
	view.add_child(eye)
	eye.current = true
	var place: Node3D = load('res://maps/MapBase.gd').new()
	# The rod: its handle, reel and first rings, leaning across the picture.
	var held := Node3D.new()
	view.add_child(held)
	var gear = load('res://Tackle.gd').new()
	view.add_child(gear)
	gear.setup(place, held, true)
	var idle = load('res://scripts/fishing/LaidCast.gd').new()
	gear.update_gear(idle, 0.0)
	for mesh: GeometryInstance3D in held.find_children('*', 'GeometryInstance3D', true, false): mesh.layers = 1
	eye.size = .33
	var middle: Vector3 = held.to_global(gear.rod.transform * Vector3(0, -.03, -.21))
	eye.position = middle + Vector3(1.6, .35, .5)
	eye.look_at(middle)
	eye.rotate_object_local(Vector3.BACK, -.72)
	await _take(view, 'rod')
	held.free()
	gear.free()
	var stool: Node3D = load('res://Camp.gd')._stool()
	view.add_child(stool)
	eye.size = .84
	eye.position = Vector3(1.1, 1.0, 1.5)
	eye.look_at(Vector3(0, .21, 0))
	await _take(view, 'stool')
	stool.free()
	const BiteAlarm := preload('res://assets/BiteAlarm.gd')
	var bell: Node3D = load('res://assets/RodStand.gd').bell()
	view.add_child(bell)
	eye.size = .058
	eye.position = Vector3(.12, .05, .30)
	eye.look_at(Vector3(0, -.016, 0))
	await _take(view, 'bell')
	bell.free()
	for kind in [BiteAlarm.ALARM, BiteAlarm.WIRELESS]:
		var alarm := BiteAlarm.build(0)
		alarm.get_meta('aerial').visible = kind == BiteAlarm.WIRELESS
		BiteAlarm.light(alarm, .5)
		view.add_child(alarm)
		var high := .025 if kind == BiteAlarm.WIRELESS else -.018
		eye.size = .20 if kind == BiteAlarm.WIRELESS else .115
		eye.position = Vector3(.14, high + .08, .34)
		eye.look_at(Vector3(0, high, 0))
		await _take(view, kind)
		alarm.free()
	place.free()
	print('ICONS done')
	quit(0)


func _take(view: SubViewport, id: String) -> void:
	for i in 12: await process_frame
	await RenderingServer.frame_post_draw
	var shot := view.get_texture().get_image()
	shot.convert(Image.FORMAT_RGBA8)
	shot.resize(SIZE, SIZE, Image.INTERPOLATE_LANCZOS)
	shot.save_png('res://ui/art/icon_%s.png' % id)
