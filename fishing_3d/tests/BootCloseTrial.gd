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
	print("BOOT_CLOSE_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

class Watched extends "res://Boot.gd":
	## Each step is driven by hand.
	func _ready() -> void: set_process(false)
	## Never shown here, so nobody else frees them.
	func _exit_tree() -> void:
		super()
		_cover.free()
		_layer.free()
