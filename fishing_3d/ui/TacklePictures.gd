extends Node
## Small pictures of single pieces of tackle for the list: each drawn once
## from its own model (TackleItems) and kept.
signal ready_for(key: String)
signal _resumed

const Items := preload("res://assets/TackleItems.gd")
const SIZE := Vector2i(176, 176)

var _made := {}
var _queue: Array = []
var _view: SubViewport
var _eye: Camera3D
var _enabled := true
var _visibility_epoch := 0
var _working := false


static func key_of(id: StringName, state: Dictionary) -> String:
	match id:
		&"rig": return "rig:%s" % (state.rig if state.rig in ["lure", "wakasagi", "gyeonji"] else "float")
		&"bait": return "bait:%s" % ("lure" if state.rig == "lure" else state.bait)
		&"alarm": return "alarm:%s" % state.alarm
		&"line": return "line:%s" % state.strong
		&"leader": return "leader:wire" if state.get("wire", false) else "leader"
		# On the shop's shelf each size has its own picture, filled by its size.
		&"hook": return "hook:%d" % state.hook if state.has("fill") else "hook"
	return String(id)


func picture(key: String) -> Texture2D:
	return _made.get(key)


# The owners close/hide synchronously; also check effective tree visibility
# at every capture boundary, including when a parent is hidden.
func _capture_ready() -> bool:
	if not _enabled or not is_inside_tree(): return false
	var owner_page := get_parent() as CanvasItem
	return owner_page == null or owner_page.is_visible_in_tree()


## The shop or tackle page can leave mid-shot. Retain finished pictures
## and the staged job; neither render its studio nor read back a hidden frame.
func set_capture_enabled(enabled: bool) -> void:
	if enabled == _enabled: return
	_enabled = enabled
	_visibility_epoch += 1
	if _view != null:
		_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if _capture_ready() and not _queue.is_empty() else SubViewport.UPDATE_DISABLED
	if enabled: _resumed.emit()


func want(id: StringName, state: Dictionary, fish: Callable) -> void:
	var key := key_of(id, state)
	if not _capture_ready() or _made.has(key) or DisplayServer.get_name() == "headless" or _queue.any(func(job: Array) -> bool: return job[0] == key): return
	_queue.append([key, id, state.duplicate(), fish])
	if not _working:
		_working = true
		_work()


func _work() -> void:
	if _view == null:
		_view = SubViewport.new()
		_view.size = SIZE * 2
		_view.own_world_3d = true
		_view.transparent_bg = true
		_view.msaa_3d = Viewport.MSAA_8X
		_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(_view)
		Items.studio(_view)
		_eye = Camera3D.new()
		_view.add_child(_eye)
		_eye.projection = Camera3D.PROJECTION_ORTHOGONAL
		_eye.current = true
		# The mirrored sky takes a few frames to be ready.
		var visible_frames := 0
		while visible_frames < 10:
			while not _capture_ready(): await _resumed
			var warm_epoch := _visibility_epoch
			await get_tree().process_frame
			if _capture_ready() and warm_epoch == _visibility_epoch: visible_frames += 1
	while not _queue.is_empty():
		while not _capture_ready(): await _resumed
		_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		var job: Array = _queue[0]
		if job[1] == &"rig": job[2]["bold"] = 2.2
		var item := Items.build(job[1], job[2], job[3])
		_view.add_child(item)
		# A thing as thin as a rod or a hook would be a hair at this size.
		if job[1] == &"rod": item.get_child(0).scale = Vector3(3.0, 3.0, 1)
		Items.frame(_eye, item, job[1], float(SIZE.x) / SIZE.y, Vector2(.94, .90) * float(job[2].get("fill", 1.0)))
		while true:
			while not _capture_ready(): await _resumed
			var epoch := _visibility_epoch
			for i in 2: await get_tree().process_frame
			await RenderingServer.frame_post_draw
			if _capture_ready() and epoch == _visibility_epoch: break
		if not is_inside_tree(): return
		var shot := _view.get_texture().get_image()
		shot.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_LANCZOS)
		shot.generate_mipmaps()
		_made[job[0]] = ImageTexture.create_from_image(shot)
		item.queue_free()
		_queue.pop_front()
		ready_for.emit(job[0])
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_working = false
