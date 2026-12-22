extends Node
## Side portraits of single fish for the aquarium's cards: the fish's own model,
## size class and markings, drawn once each off screen and kept as a texture.
signal ready_for(key: String)

const SIZE := Vector2i(512, 256)
const MOST := 80

var _spawn: Callable
var _made := {}
var _queue: Array = []
var _view: SubViewport
var _stage: Node3D


func setup(spawn: Callable) -> void:
	_spawn = spawn


func picture(key: String) -> Texture2D:
	return _made.get(key)


func want(key: String, rec: Dictionary) -> void:
	if _made.has(key) or _queue.any(func(job: Array) -> bool: return job[0] == key):
		return
	if DisplayServer.get_name() == "headless":
		return
	_queue.append([key, rec])
	if _queue.size() == 1:
		_work()


func _work() -> void:
	if _view == null:
		_build()
	while not _queue.is_empty():
		var job: Array = _queue[0]
		var fish: Node3D = _spawn.call(_stage, job[1])
		fish.scale = Vector3.ONE
		fish.rotation.y = 0.16
		_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		for i in 2: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		if not is_inside_tree():
			return
		var image := _view.get_texture().get_image()
		fish.free()
		if image != null and not image.is_empty():
			if _made.size() >= MOST:
				_made.erase(_made.keys()[0])
			image.generate_mipmaps()
			_made[job[0]] = ImageTexture.create_from_image(image)
		_queue.pop_front()
		ready_for.emit(job[0])
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _build() -> void:
	_view = SubViewport.new()
	_view.size = SIZE
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_4X
	add_child(_view)
	_stage = Node3D.new()
	_view.add_child(_stage)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 0.56
	camera.position = Vector3(0, 0, 3)
	camera.cull_mask = 0xFFFFF
	var air := Environment.new()
	air.background_mode = Environment.BG_CLEAR_COLOR
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = Color("dfe8ea")
	air.ambient_light_energy = 0.75
	camera.environment = air
	_view.add_child(camera)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.85, 0.35, 0)
	sun.light_energy = 1.25
	sun.light_cull_mask = 0xFFFFF
	_view.add_child(sun)
