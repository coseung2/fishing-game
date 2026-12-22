extends SceneTree
## Photographs the game's own things for the hotbar: ui/art/icon_rod.png and
## icon_stool.png, the bite bell and alarms, a hook, a leader and the tackle box, 256 px with a clear background.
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
	# Its reel alone, from the side the handle is on.
	for piece in gear.pieces: piece.hide()
	for child in gear.rod.get_children():
		if child != gear.reel: child.hide()
	eye.size = .205
	middle = gear.reel.to_global(Vector3(-.012, -.075, -.215))
	eye.position = middle + Vector3(-1.3, .42, .55)
	eye.look_at(middle)
	await _take(view, 'spinning')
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
	# Pale things next, so the lamps go down.
	for lamp in view.find_children('*', 'DirectionalLight3D', true, false): lamp.light_energy *= .55
	env.ambient_light_energy = .5
	# The page's own: a hook on its leader, a hank of leader, the tackle box.
	var hook: Node3D = load('res://assets/HookRig.gd').build(12)
	view.add_child(hook)
	# No sky here for steel to mirror: a paler, duller one stands in.
	var pale: Material = load('res://assets/Props.gd').finish('c3c9cc', .38, .35)
	for mesh: MeshInstance3D in hook.find_children('*', 'MeshInstance3D', true, false):
		if mesh.material_override != hook.get_meta('line'): mesh.material_override = pale
	load('res://assets/Props.gd').bar(hook, [Vector3(0, 0, .003), Vector3(-.0004, 0, -.004), Vector3(.0010, 0, -.011)], .00060, hook.get_meta('line'), 8)
	eye.size = .048
	eye.position = Vector3(.0070, .3, .0125)
	eye.look_at(Vector3(.0070, 0, .0125), Vector3(-.45, 0, -1))
	await _take(view, 'hook')
	hook.free()
	var hank := Node3D.new()
	view.add_child(hank)
	var coil := []
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var wide := Vector2(.030, .026)
	for i in 14 * 40 + 1:
		var a := TAU * i / 40.0
		if i % 40 == 0: wide = Vector2(.030, .026) + Vector2(rng.randf_range(-.0045, .0045), rng.randf_range(-.0045, .0045))
		coil.append(Vector3(cos(a) * wide.x, i * .0000105 + .0008 * sin(a * 3.1), sin(a) * wide.y))
	var clear: Material = load('res://assets/Props.gd').finish('b9aa82', .35, 0.0)
	load('res://assets/Props.gd').bar(hank, coil, .00042, clear, 8)
	var wrap := []
	for i in 7 * 14 + 1:
		var a := TAU * i / 14.0
		wrap.append(Vector3(.030 + cos(a) * .0042, .003 + sin(a) * .0042, -.004 + i * .000085))
	load('res://assets/Props.gd').bar(hank, wrap, .00055, clear, 8)
	eye.size = .078
	eye.position = Vector3(.05, .20, .12)
	eye.look_at(Vector3(0, .002, 0))
	await _take(view, 'leader')
	hank.free()
	var box: Node3D = load('res://assets/models/metal_toolbox.glb').instantiate()
	view.add_child(box)
	var bounds := AABB()
	for mesh: MeshInstance3D in box.find_children('*', 'MeshInstance3D', true, false):
		var at := mesh.global_transform * mesh.get_aabb()
		bounds = at if bounds.size == Vector3.ZERO else bounds.merge(at)
	eye.size = bounds.size.length() * .92
	eye.position = bounds.get_center() + Vector3(.8, .75, 1.3)
	eye.look_at(bounds.get_center())
	await _take(view, 'gear')
	box.free()
	place.free()
	print('ICONS done')
	quit(0)


## Only the ids named after "++", or all of them.
func _take(view: SubViewport, id: String) -> void:
	var only := OS.get_cmdline_user_args()
	if not only.is_empty() and id not in only: return
	for i in 12: await process_frame
	await RenderingServer.frame_post_draw
	var shot := view.get_texture().get_image()
	shot.convert(Image.FORMAT_RGBA8)
	shot.resize(SIZE, SIZE, Image.INTERPOLATE_LANCZOS)
	shot.save_png('res://ui/art/icon_%s.png' % id)
