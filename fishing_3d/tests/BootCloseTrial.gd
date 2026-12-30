extends SceneTree
## CI: (?m)^BOOT_CLOSE_TRIAL: [1-9]\d* checks, 0 failures$
## The window closed on the loading screen: nothing stops at once, the step in
## hand is finished first, it quits once, and the game gets the closing after.
var checks := 0
var failures := 0
var quits := 0

func ck(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("BOOT_CLOSE: " + what)

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var before := auto_accept_quit
	var one := Watched.new()
	one._quit_now = func() -> void: quits += 1
	root.add_child(one)
	one.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	ck(not one._closing, "not ours before the loading keeps it")
	one._keep_close()
	ck(not auto_accept_quit, "loading owns the window's closing")
	ck(not one._closed_meanwhile() and quits == 0, "goes on when nobody closed it")
	one.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	ck(one._closing and quits == 0, "closing waits for the step in hand")
	one.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	ck(quits == 0, "asked twice, still waits")
	ck(one._closed_meanwhile() and quits == 1, "quits between two steps")
	ck(auto_accept_quit == before, "the window's own closing is given back")
	one.free()
	var two := Watched.new()
	two._quit_now = func() -> void: quits += 1
	root.add_child(two)
	two._keep_close()
	two._leave_close()
	ck(auto_accept_quit == before, "given back before the game takes over")
	two.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	ck(not two._closing and quits == 1, "the game's own closing is left alone")
	two.free()
	# Closed after the loading broke off: nothing is left to come to a step.
	quits = 0
	var three := Watched.new()
	three._quit_now = func() -> void: quits += 1
	root.add_child(three)
	three._keep_close()
	three.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	three._reader = Thread.new()
	for i in 100: three._close_if_stuck()
	ck(quits == 0, "a thread at work is waited for, however long")
	three._reader = null
	for i in 60: three._close_if_stuck()
	ck(quits == 0, "a step between two threads is given its time")
	for i in 100: three._close_if_stuck()
	ck(quits == 1 and auto_accept_quit == before, "closes once when nobody works any more")
	three.free()
	await during_work(false)
	await during_work(true)
	for gap in [1, 2]: await between_steps(gap)
	print("BOOT_CLOSE_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

# Hold a real thread until the checks finish. Advance the recorded start
# instead of sleeping a fixed time: even a slow CI machine can cover both paths.
func during_work(is_builder: bool) -> void:
	var one := Watched.new()
	root.add_child(one)
	one._doing = Label.new()
	one.add_child(one._doing)
	one._doing.text = "원래 상태"
	one._keep_close()
	var release := Semaphore.new()
	var work := Thread.new()
	ck(work.start(release.wait) == OK, "start controlled worker")
	if is_builder: one._builder = work
	else: one._reader = work
	one.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	one._process(5.0) # deliberately large simulation delta is not wall time
	ck(one._doing.text == "원래 상태", "no immediate note despite a long simulated frame")
	one._close_started_ms = Time.get_ticks_msec() - 301
	one._process(0)
	ck(one._doing.text == "닫는 중" and one._close_shown, "note shown only with live worker after threshold")
	release.post()
	while work.is_alive(): await process_frame
	work.wait_to_finish()
	one._reader = null
	one._builder = null
	var count := [0]
	one._quit_now = func() -> void: count[0] += 1
	one._closed_meanwhile()
	one._closed_meanwhile()
	ck(count[0] == 1, "worker completes then quits once")
	one.free()

# Exercise the actual covered startup coroutine. A close in a frame gap
# should return at that checkpoint, not begin the next reader or builder.
func between_steps(gap: int) -> void:
	var one := Watched.new()
	root.add_child(one)
	one.close_in_gap = gap
	one._doing = Label.new()
	one.add_child(one._doing)
	var count := [0]
	one._quit_now = func() -> void: count[0] += 1
	await one._load_covered()
	ck(one.frame_gaps == gap and count[0] == 1 and not one._keeps_close,
		"close at idle frame gap %d exits at that checkpoint" % gap)
	ck(one.checkpoint_before_work and not one._close_shown and not one._hurried,
		"no new work, display change left behind or closing flash from gap %d" % gap)
	one.free()

class Watched extends "res://Boot.gd":
	var close_in_gap := 0
	var frame_gaps := 0
	var checkpoint_before_work := false
	func _frames(count: int) -> void:
		frame_gaps += 1
		await super(count)
		if frame_gaps == close_in_gap:
			notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	func _closed_meanwhile() -> bool:
		if _closing and close_in_gap != 0:
			# Gap 1 precedes the reader's rate change; gap 2 is after that
			# change, but before a builder can join and give it back.
			checkpoint_before_work = (_hurried == (close_in_gap == 2))
		return super()
	## Each step is driven by hand.
	func _ready() -> void: set_process(false)
	## Never shown here, so nobody else frees them.
	func _exit_tree() -> void:
		super()
		_cover.free()
		_layer.free()
