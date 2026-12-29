extends "res://tools/CheckedTree.gd"
## CI: (?m)^TACKLE_PICTURES_LOCK_TRIAL: [1-9]\d* checks, 0 failures$
## Ownership/lifecycle test only: never read a headless viewport texture. The
## real capture coroutine runs with a disposable already-warmed dummy studio.
const Pictures := preload('res://ui/TacklePictures.gd')
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr('TACKLE_PICTURES_LOCK_FAIL ', why)

func frames(n: int) -> void:
	for i in n: await process_frame

func studio(pictures: Node, warm := 0) -> void:
	var view := SubViewport.new()
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	pictures.add_child(view)
	var eye := Camera3D.new()
	view.add_child(eye)
	pictures._view = view
	pictures._eye = eye
	pictures._warm_frames = warm

func run() -> void:
	var owner := Control.new()
	root.add_child(owner)
	var pictures := Pictures.new()
	owner.add_child(pictures)
	pictures.set_capture_enabled(false)
	owner.hide()
	pictures.want(&'hook', {'hook':5}, Callable())
	check(pictures._queue.is_empty() and pictures._view == null and not pictures._working, 'hidden want makes no queue/viewport/worker')
	# The normal want() deliberately rejects headless. For ownership checks
	# seed one valid unfinished job, and avoid the real renderer warmup helper.
	pictures._queue.append(['hook:5', &'hook', {'hook':5, 'fill':.5}, Callable()])
	pictures._kick()
	check(not pictures._working and pictures._view == null, 'hidden retained queue cannot create studio')
	studio(pictures)
	await frames(2)
	owner.show()
	pictures.set_capture_enabled(true)
	var first: int = pictures._work_epoch
	check(pictures._working and pictures._studio_valid() and pictures._item == null, 'visible retained queue starts exactly one warmup worker')
	pictures.set_capture_enabled(true)
	pictures._kick()
	check(pictures._work_epoch == first, 'quick repeat resume does not start another worker')
	pictures.set_capture_enabled(false)
	owner.hide()
	var warm: int = pictures._warm_frames
	await frames(3)
	check(pictures._working and pictures._warm_frames == warm and pictures._item == null, 'pause does not warm or create a hidden item')
	check(pictures._view.render_target_update_mode == SubViewport.UPDATE_DISABLED and pictures._queue.size() == 1, 'hidden capture disabled, original job retained')
	owner.show()
	pictures.set_capture_enabled(true)
	check(pictures._working and pictures._work_epoch == first, 'reopen resumes same worker')
	await frames(2)
	pictures.set_capture_enabled(false)
	owner.hide()
	await frames(2)
	# This is the original permanent-lock path: leave during an await.
	owner.remove_child(pictures)
	check(not pictures._working and pictures._queue.size() == 1 and pictures.picture('hook:5') == null, 'exit releases lock without losing or falsely completing job')
	owner.add_child(pictures)
	owner.show()
	pictures.set_capture_enabled(true)
	var second: int = pictures._work_epoch
	check(pictures._working and second > first, 'reenter gets a fresh work owner')
	pictures._finish_work(first)
	check(pictures._working and pictures._work_epoch == second, 'stale callback cannot unlock new job')
	# Lose the studio while the coroutine is suspended at a process frame.
	pictures._view.free()
	await frames(2)
	check(not pictures._working and pictures._queue.size() == 1, 'invalid viewport returns through ownership release')
	studio(pictures,10)
	pictures.set_capture_enabled(true)
	var third: int = pictures._work_epoch
	check(pictures._working and third > second and is_instance_valid(pictures._item), 'resume after early return starts staged item job')
	# Drop the staged item before the two frame/readback boundary.
	if is_instance_valid(pictures._item): pictures._item.free()
	await frames(3)
	check(not pictures._working and pictures._queue.size() == 1 and pictures.picture('hook:5') == null, 'invalid staged item releases lock without readback or lost job')
	check(pictures._view.render_target_update_mode == SubViewport.UPDATE_DISABLED, 'invalid capture disables viewport')
	# New visible resume after failed job must start, then quick exit/reopen
	# during the staged frame must release only that owner, not its successor.
	pictures.set_capture_enabled(true)
	var fourth: int = pictures._work_epoch
	check(pictures._working and fourth > third and is_instance_valid(pictures._item), 'same-visible retry recovers retained job')
	# Exact baseline regression: destroy the viewport with a staged item.
	# The old code later called get_texture on this freed object and stayed busy.
	pictures._view.free()
	await frames(3)
	RenderingServer.frame_post_draw.emit()
	check(not pictures._working and pictures._queue.size() == 1 and pictures.picture('hook:5') == null, 'freed active viewport releases the old lock')
	studio(pictures,10)
	pictures.set_capture_enabled(true)
	var visible_owner: int = pictures._work_epoch
	check(pictures._working and visible_owner > fourth and is_instance_valid(pictures._item), 'new valid studio recovers staged viewport failure')
	# Wait at post-draw, hide, then simulate that draw notification. The
	# captured visibility epoch must reject it without reading an image.
	await frames(2)
	var staged_id: int = pictures._item.get_instance_id() if is_instance_valid(pictures._item) else 0
	pictures.set_capture_enabled(false)
	owner.hide()
	RenderingServer.frame_post_draw.emit()
	check(pictures._working and is_instance_valid(pictures._item) and pictures._item.get_instance_id() == staged_id \
		and pictures.picture('hook:5') == null and pictures._queue.size() == 1, 'hidden post-draw retains stage and rejects readback')
	owner.show()
	pictures.set_capture_enabled(true)
	check(pictures._working and pictures._work_epoch == visible_owner and pictures._item.get_instance_id() == staged_id, 'resume after hidden post-draw keeps stage and owner')
	await frames(2)
	pictures.set_capture_enabled(false)
	owner.hide()
	owner.remove_child(pictures)
	check(not pictures._working and pictures._item == null and pictures._queue.size() == 1, 'detach active staged item releases lock and drops only temporary node')
	owner.add_child(pictures)
	owner.show()
	pictures.set_capture_enabled(true)
	var fifth: int = pictures._work_epoch
	RenderingServer.frame_post_draw.emit() # old owner is still awaiting this
	await frames(2)
	check(pictures._working and fifth > visible_owner and pictures._work_epoch == fifth, 'late frame from previous owner cannot stop new warmup')
	pictures.set_capture_enabled(false)
	owner.hide()
	owner.queue_free()
	await frames(4)
	check(not is_instance_valid(pictures), 'owner destruction with paused coroutine completes')
	print('TACKLE_PICTURES_LOCK_TRIAL: %d checks, %d failures' % [checks,failures])
	quit(1 if failures else 0)
