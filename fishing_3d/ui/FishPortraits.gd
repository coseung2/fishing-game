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
## Raised when the frame or the crop changes: a texture made by an older rule
## must not be handed out again from the in-memory portrait cache.
const CACHE_VERSION := 2
## The default orthographic frame; fish that would touch its edge get a wider
## one fitted to their model with this much breathing room on every side.
const FRAME_SIZE := 0.56
const FRAME_MARGIN := 0.06
## Catalog rows whose portrait reached the default frame's edge in the
## 160-species audit; they always use a fitted frame. Any other species keeps
## the default frame unless its own render still touches the edge.
const WIDE_ROWS := [11, 17, 22, 24, 33, 34, 35, 36, 38, 41, 53, 69, 71, 80, 124, 129, 135, 142, 147, 149, 154, 158]

var _spawn: Callable
var _made := {}
var _queue: Array = []
var _view: SubViewport
var _stage: Node3D
var _camera: Camera3D


func setup(spawn: Callable) -> void:
	_spawn = spawn


func _cache_key(key: String) -> String:
	return "%d|%s" % [CACHE_VERSION, key]


func picture(key: String) -> Texture2D:
	return _made.get(_cache_key(key))


## Forget what is still waiting, when the page it was for has been turned.
func drop_pending() -> void:
	# What is already being read is finished, so no request is left hanging.
	while _queue.size() > 1 and _queue.back()[2].is_empty():
		_queue.pop_back()


func want(key: String, rec: Dictionary) -> void:
	if _made.has(_cache_key(key)) or _queue.any(func(job: Array) -> bool: return job[0] == key):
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
		_reset_frame()
		if int(job[1].get("id", -1)) in WIDE_ROWS:
			_fit_fish(fish)
		_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		var raw := PackedByteArray()
		for attempt in 3:
			for i in 2: await get_tree().process_frame
			await RenderingServer.frame_post_draw
			if not is_inside_tree():
				return
			raw = await _taken()
			if not _raw_near_edge(raw):
				break
			if not _fit_fish(fish, 1.0 + .12 * (attempt + 1)):
				break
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
			_made[_cache_key(job[0])] = ImageTexture.create_from_image(finished[0])
		_queue.pop_front()
		ready_for.emit(job[0])
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _reset_frame() -> void:
	_camera.size = FRAME_SIZE
	_camera.position = Vector3(0, 0, 3)


## Widen the camera to the fish's own bounds, keeping FRAME_MARGIN of the
## frame clear on every side so fins and tails cannot meet the edge.
func _fit_fish(fish: Node3D, boost := 1.0) -> bool:
	var bounds := model_bounds(fish)
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return false
	var frame := frame_for(bounds)
	var center: Vector2 = frame.center
	_camera.size = maxf(FRAME_SIZE, float(frame.size) * boost)
	_camera.position = Vector3(center.x, center.y, _camera.position.z)
	return true


## A camera frame holding the model with the asked share of the frame's width
## and height left empty on every side.
static func frame_for(bounds: Rect2, margin := FRAME_MARGIN) -> Dictionary:
	var aspect := float(SIZE.x) / float(SIZE.y)
	var room := 1.0 - 2.0 * margin
	return {"center": bounds.get_center(), "size": maxf(bounds.size.y / room, bounds.size.x / (room * aspect))}


static func fits_frame(bounds: Rect2, frame: Dictionary, margin := 0.0) -> bool:
	var aspect := float(SIZE.x) / float(SIZE.y)
	var center: Vector2 = frame.center
	var half := Vector2(float(frame.size) * aspect * .5, float(frame.size) * .5)
	var inner := Rect2(center - half, half * 2.0).grow_individual(
		-half.x * 2.0 * margin, -half.y * 2.0 * margin,
		-half.x * 2.0 * margin, -half.y * 2.0 * margin)
	return inner.encloses(bounds)


## Whether the drawn model reaches within 1 px of the raw frame's edge.
static func _raw_near_edge(raw: PackedByteArray) -> bool:
	if raw.size() != SIZE.x * SIZE.y * 4:
		return false
	for x in SIZE.x:
		for y: int in [0, 1, SIZE.y - 2, SIZE.y - 1]:
			if raw[(y * SIZE.x + x) * 4 + 3] > 5:
				return true
	for y in SIZE.y:
		for x: int in [0, 1, SIZE.x - 2, SIZE.x - 1]:
			if raw[(y * SIZE.x + x) * 4 + 3] > 5:
				return true
	return false


## The bounds of the fish as currently drawn: skinned vertices in the
## skeleton's world space, in the camera's x/y plane.
static func model_bounds(fish: Node3D) -> Rect2:
	var have := false
	var rect := Rect2()
	for node in fish.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		var mesh := part.mesh
		if mesh == null:
			continue
		var skeleton: Skeleton3D = null
		if part.skeleton != NodePath(""):
			skeleton = part.get_node_or_null(part.skeleton) as Skeleton3D
		var skin := part.skin
		if skeleton == null or skin == null:
			var box := part.get_aabb()
			for corner in 8:
				var at: Vector3 = part.global_transform * box.get_endpoint(corner)
				if not have:
					rect = Rect2(at.x, at.y, 0.0, 0.0)
					have = true
				else:
					rect = rect.expand(Vector2(at.x, at.y))
			continue
		var binds := {}
		for bind in skin.get_bind_count():
			var bone := skin.get_bind_bone(bind)
			if bone < 0:
				bone = skeleton.find_bone(skin.get_bind_name(bind))
			if bone >= 0:
				binds[bone] = skin.get_bind_pose(bind)
		var matrices: Array[Transform3D] = []
		for bone in skeleton.get_bone_count():
			var bind: Transform3D = binds.get(bone, Transform3D.IDENTITY)
			matrices.append(skeleton.global_transform * skeleton.get_bone_global_pose(bone) * bind)
		for surface in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones = arrays[Mesh.ARRAY_BONES]
			var weights = arrays[Mesh.ARRAY_WEIGHTS]
			if not (bones is PackedInt32Array) or not (weights is PackedFloat32Array) \
					or bones.size() < vertices.size() * 4 or weights.size() < vertices.size() * 4:
				continue
			for index in vertices.size():
				var vertex: Vector3 = vertices[index]
				var point := Vector3.ZERO
				var at := index * 4
				for k in 4:
					var weight: float = weights[at + k]
					if weight <= 0.0:
						continue
					point += (matrices[bones[at + k]] * vertex) * weight
				if not have:
					rect = Rect2(point.x, point.y, 0.0, 0.0)
					have = true
				else:
					rect = rect.expand(Vector2(point.x, point.y))
	return rect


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
	camera.size = FRAME_SIZE
	camera.position = Vector3(0, 0, 3)
	camera.cull_mask = 0xFFFFF
	_camera = camera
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
