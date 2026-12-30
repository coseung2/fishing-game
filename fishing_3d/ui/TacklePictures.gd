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
var _work_epoch := 0 # Owns the lock and the staged item across awaits.
var _item: Node3D
var _warm_frames := 0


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
	if not _enabled or not is_inside_tree() or is_queued_for_deletion(): return false
	var owner_page := get_parent() as CanvasItem
	return owner_page == null or (not owner_page.is_queued_for_deletion() and owner_page.is_visible_in_tree())


## The shop or tackle page can leave mid-shot. Retain finished pictures
## and the staged job; neither render its studio nor read back a hidden frame.
func set_capture_enabled(enabled: bool) -> void:
	if enabled != _enabled:
		_enabled = enabled
		_visibility_epoch += 1
	if is_instance_valid(_view):
		_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if _capture_ready() and _working and not _queue.is_empty() else SubViewport.UPDATE_DISABLED
	if _capture_ready():
		_resumed.emit()
		_kick()


func want(id: StringName, state: Dictionary, fish: Callable) -> void:
	var key := key_of(id, state)
	if not _capture_ready() or _made.has(key) or DisplayServer.get_name() == "headless": return
	if not _queue.any(func(job: Array) -> bool: return job[0] == key):
		_queue.append([key, id, state.duplicate(), fish])
	# A retained duplicate must also be able to restart a released worker.
	_kick()


func _kick() -> void:
	if _working or _queue.is_empty() or not _capture_ready(): return
	_working = true
	_work_epoch += 1
	_work(_work_epoch)


func _current(epoch: int) -> bool:
	return _working and _work_epoch == epoch and is_inside_tree() and not is_queued_for_deletion()


func _studio_valid() -> bool:
	return is_instance_valid(_view) and not _view.is_queued_for_deletion() and _view.get_parent() == self \
		and _view.is_inside_tree() and is_instance_valid(_eye) and not _eye.is_queued_for_deletion() \
		and _eye.get_parent() == _view and _eye.is_inside_tree()


func _item_valid() -> bool:
	return is_instance_valid(_item) and not _item.is_queued_for_deletion() \
		and _item.get_parent() == _view and _item.is_inside_tree()


func _discard_item() -> void:
	if is_instance_valid(_item) and not _item.is_queued_for_deletion(): _item.queue_free()
	_item = null


func _finish_work(epoch: int) -> void:
	# A late frame/resume from an old worker cannot release a newer worker.
	if not _working or epoch != _work_epoch: return
	_discard_item()
	if is_instance_valid(_view): _view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_working = false


func _enter_tree() -> void:
	# A removed (not freed) page retains its pending jobs and completed shots.
	_kick.call_deferred()


func _exit_tree() -> void:
	_finish_work(_work_epoch)
	_work_epoch += 1
	_visibility_epoch += 1
	_warm_frames = 0
	# Wake any paused coroutine so it can observe its revoked ownership.
	_resumed.emit()


func _work(epoch: int) -> void:
	await _work_frames(epoch)
	_finish_work(epoch)


func _wait_visible(epoch: int) -> bool:
	while _current(epoch) and _studio_valid() and not _capture_ready():
		_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		await _resumed
	if not _current(epoch) or not _studio_valid(): return false
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	return true


func _work_frames(epoch: int) -> void:
	if not _current(epoch) or not _capture_ready(): return
	if not _studio_valid():
		if is_instance_valid(_view): _view.queue_free()
		_view = null
		_eye = null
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
		_warm_frames = 0
	# The mirrored sky takes a few visible frames to be ready. An aborted
	# worker has not finished warming even if the studio is still valid.
	while _warm_frames < 10:
		if not await _wait_visible(epoch): return
		var warm_epoch := _visibility_epoch
		await get_tree().process_frame
		if not _current(epoch) or not _studio_valid(): return
		if _capture_ready() and warm_epoch == _visibility_epoch: _warm_frames += 1
	while not _queue.is_empty():
		if not await _wait_visible(epoch): return
		var job: Array = _queue[0]
		if job[1] == &"rig": job[2]["bold"] = 2.2
		var item := Items.build(job[1], job[2], job[3])
		if not is_instance_valid(item): return
		if not _current(epoch) or not _studio_valid() or not _capture_ready():
			item.queue_free()
			return
		_item = item
		_view.add_child(_item)
		# A thing as thin as a rod or a hook would be a hair at this size.
		if job[1] == &"rod":
			if _item.get_child_count() == 0 or not _item.get_child(0) is Node3D: return
			_item.get_child(0).scale = Vector3(3.0, 3.0, 1)
		Items.frame(_eye, _item, job[1], float(SIZE.x) / SIZE.y, Vector2(.94, .90) * float(job[2].get("fill", 1.0)))
		while true:
			if not await _wait_visible(epoch): return
			if not _item_valid(): return
			var visibility := _visibility_epoch
			for i in 2:
				await get_tree().process_frame
				if not _current(epoch) or not _studio_valid() or not _item_valid(): return
			await RenderingServer.frame_post_draw
			if not _current(epoch) or not _studio_valid() or not _item_valid(): return
			if _capture_ready() and visibility == _visibility_epoch: break
		var texture := _view.get_texture()
		var shot := texture.get_image() if is_instance_valid(texture) else null
		if shot == null or shot.is_empty(): return
		shot.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_LANCZOS)
		shot.generate_mipmaps()
		var picture_texture := ImageTexture.create_from_image(shot)
		if not is_instance_valid(picture_texture): return
		_made[job[0]] = picture_texture
		_discard_item()
		_queue.pop_front()
		ready_for.emit(job[0])
		if not _current(epoch): return
