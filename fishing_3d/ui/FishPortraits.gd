extends Node
## Side portraits of single fish for the book and the aquarium: the fish's own model,
## size class and markings, drawn once each off screen and kept as a texture.
signal ready_for(key: String)

## Drawn at twice the size it is kept at, so fins cut out per pixel come out
## with soft edges.
const SIZE := Vector2i(1024, 512)
const MOST := 96
const AHEAD := 4
const Catalog := preload("res://scripts/data/SanbitCatchProfile.gd")
const SizeClass := preload("res://scripts/data/SizeClass.gd")

var _spawn: Callable
var _made := {}
var _queue: Array = []
var _view: SubViewport
var _stage: Node3D


func setup(spawn: Callable) -> void:
	_spawn = spawn


func picture(key: String) -> Texture2D:
	return _made.get(key)


## Forget what is still waiting, when the page it was for has been turned.
func drop_pending() -> void:
	# What is already being read is finished, so no request is left hanging.
	while _queue.size() > 1 and _queue.back()[2].is_empty():
		_queue.pop_back()


func want(key: String, rec: Dictionary) -> void:
	if _made.has(key) or _queue.any(func(job: Array) -> bool: return job[0] == key):
		return
	if DisplayServer.get_name() == "headless":
		return
	_queue.append([key, rec, []]) # The files being read come last.
	if _queue.size() == 1:
		_work()


func _work() -> void:
	if _view == null:
		_build()
	while not _queue.is_empty():
		for next: Array in _queue.slice(0, AHEAD):
			if next[2].is_empty():
				next[2] = _read_ahead(next[1])
		var job: Array = _queue[0]
		# Reading a model takes a while: let it finish behind the screen.
		while job[2].any(func(path: String) -> bool: return ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS):
			await get_tree().process_frame
			if not is_inside_tree():
				return
		var kept: Array = job[2].map(func(path: String) -> Resource: return ResourceLoader.load_threaded_get(path))
		var fish: Node3D = _spawn.call(_stage, job[1])
		fish.scale = Vector3.ONE
		fish.rotation.y = 0.16
		_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		for i in 2: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		if not is_inside_tree():
			return
		var raw: PackedByteArray = await _taken()
		fish.queue_free()
		kept.clear()
		if not is_inside_tree():
			return
		var finished: Array = []
		var trim := WorkerThreadPool.add_task(func() -> void: finished.append(_trimmed(raw)))
		while not WorkerThreadPool.is_task_completed(trim):
			await get_tree().process_frame
		WorkerThreadPool.wait_for_task_completion(trim)
		if not is_inside_tree():
			return
		if finished[0] != null:
			if _made.size() >= MOST:
				_made.erase(_made.keys()[0])
			_made[job[0]] = ImageTexture.create_from_image(finished[0])
		_queue.pop_front()
		ready_for.emit(job[0])
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED


## The view as it was last drawn. The graphics card hands it over a few frames
## later, when it gets to it; waiting on the spot would hold the whole game up.
func _taken() -> PackedByteArray:
	var got: Array[PackedByteArray] = []
	var drawn := RenderingServer.texture_get_rd_texture(_view.get_texture().get_rid())
	var device := RenderingServer.get_rendering_device()
	if device == null or device.texture_get_data_async(drawn, 0, func(data: PackedByteArray) -> void: got.append(data)) != OK:
		return PackedByteArray()
	while got.is_empty():
		await get_tree().process_frame
		if not is_inside_tree():
			break
	return got[0] if not got.is_empty() else PackedByteArray()


## Cut out, halved and given its smaller sizes; runs off the main thread.
static func _trimmed(raw: PackedByteArray) -> Image:
	if raw.size() != SIZE.x * SIZE.y * 4:
		return null
	var image := _cropped(Image.create_from_data(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8, raw))
	image.fix_alpha_edges()
	image.resize(maxi(1, image.get_width() / 2), maxi(1, image.get_height() / 2), Image.INTERPOLATE_BILINEAR)
	image.generate_mipmaps()
	return image


## Only the fish, with 4% of its size kept as breathing room.
static func _cropped(image: Image) -> Image:
	var used := image.get_used_rect()
	if used.size.x <= 0 or used.size.y <= 0:
		return image
	var pad := Vector2i(roundi(used.size.x * .04), roundi(used.size.y * .04))
	var box := used.grow_individual(pad.x, pad.y, pad.x, pad.y).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	return image.get_region(box)


## Start reading what Specimen will load for this fish, off the main thread.
static func _read_ahead(rec: Dictionary) -> Array:
	var id := int(rec.id)
	var model := Catalog.model_for(id)
	if SizeClass.of(id, float(rec.cm)) == SizeClass.YOUNG and Catalog.young_model_for(id) != "":
		model = Catalog.young_model_for(id)
	var paths := []
	for tail: String in [".glb", "_body.webp", "_normal.webp", "_fins.webp"]:
		var path := "res://catch/models/" + model + tail
		if ResourceLoader.exists(path) and ResourceLoader.load_threaded_request(path) == OK:
			paths.append(path)
	return paths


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
