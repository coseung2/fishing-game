extends "res://tools/CheckedTree.gd"
## CI: (?m)^BUILDER DEFERRED PASS$
## MapBase.later: direct builds run immediately; builders keep an instance-local
## FIFO until the main thread has joined and attached the world. A discarded
## world neither executes its queued work nor retains its captured resources.

const Baked := preload("res://maps/Baked.gd")

class Probe extends "res://maps/MapBase.gd":
	var calls: Array[String] = []
	var on_main: Array[bool] = []
	var entered: Array[bool] = []
	var paused := false
	var queued := Semaphore.new()
	var resume := Semaphore.new()

	func _record(value: String) -> void:
		calls.append(value)
		on_main.append(OS.get_thread_caller_id() == OS.get_main_thread_id())
		entered.append(is_inside_tree())

	func build() -> void:
		# Own MapBase's unparented stock nodes so the fixture also frees them.
		add_child(sun)
		add_child(reflection)
		reflection.add_child(mirror)
		later(func():
			_record("first")
			later(func(): _record("nested")))
		later(func(): _record("second"))
		if paused:
			queued.post()
			resume.wait()

var checks := 0
var wrong := 0

func ok(right: bool, what: String) -> void:
	checks += 1
	if right: return
	wrong += 1
	printerr("BUILDER DEFERRED: " + what)

func _initialize() -> void:
	run.call_deferred()

func _probe() -> Probe:
	var result := Probe.new()
	result.scanned = false
	return result

func _order(p: Probe, in_tree: bool) -> bool:
	return p.calls == ["first", "nested", "second"] and p.on_main == [true, true, true] and p.entered == [in_tree, in_tree, in_tree]

func _wait_join(thread: Thread) -> void:
	while thread.is_alive():
		await process_frame
	thread.wait_to_finish()

func run() -> void:
	# Existing direct off-tree tools still build everything in one call.
	var direct := _probe()
	direct.make()
	ok(_order(direct, false), "direct make is immediate; nested later is immediate")
	ok(direct.later_pending() == 0, "direct make has no queued work")
	root.add_child(direct)
	ok(_order(direct, false), "attach does not repeat direct work")
	direct.free()

	# A normal standalone scene runs make from _ready, not a worker.
	var standalone := _probe()
	root.add_child(standalone)
	ok(_order(standalone, true), "standalone _ready has the original immediate order")
	ok(standalone.later_pending() == 0, "standalone has no queued work")
	standalone.free()

	# Stop a worker with work already enqueued. Real main process frames cannot
	# execute it; only joining and attaching the place can.
	var worker := _probe()
	worker.paused = true
	var thread := Thread.new()
	var started := thread.start(worker.make)
	ok(started == OK, "worker start")
	if started != OK:
		worker.paused = false
		worker.make() # Own and free the fixture's stock child nodes.
		worker.free()
		quit(1)
		return
	while not worker.queued.try_wait():
		await process_frame
	for i in 4:
		await process_frame
	ok(worker.calls.is_empty(), "main frames did not run worker callbacks")
	worker.resume.post()
	await _wait_join(thread)
	ok(worker.calls.is_empty(), "join alone did not run callbacks")
	ok(worker.later_pending() == 2, "two queued callbacks after join")
	root.add_child(worker)
	ok(_order(worker, true), "attach flushes FIFO and nested later runs immediately, all on main")
	ok(worker.later_pending() == 0, "flush leaves no callbacks")
	worker.later(func(): worker._record("after"))
	ok(worker.calls == ["first", "nested", "second", "after"], "runtime main call remains immediate")
	worker.free()

	# Each world keeps its own queue. Discard one without attaching it; the
	# surviving world's queue and the main-thread log must be unaffected.
	var discarded := _probe()
	var kept := _probe()
	var external: Array = []
	var capture_test := {}
	var worker_task := func():
		discarded.make()
		kept.make()
		var private_resource := RefCounted.new()
		capture_test["weak"] = weakref(private_resource)
		discarded.later(func(): external.append(private_resource))
	var discard_thread := Thread.new()
	var discard_started := discard_thread.start(worker_task)
	ok(discard_started == OK, "discard worker start")
	if discard_started != OK:
		discarded.make()
		kept.make()
		discarded.free()
		kept.free()
		quit(1)
		return
	await _wait_join(discard_thread)
	ok(discarded.later_pending() == 3 and kept.later_pending() == 2, "queues are per world")
	ok(capture_test["weak"].get_ref() != null, "queued callable owns captured RefCounted")
	discarded.free()
	ok(capture_test["weak"].get_ref() == null, "discard releases captured RefCounted")
	for i in 3:
		await process_frame
	ok(external.is_empty(), "discarded callbacks never run")
	root.add_child(kept)
	ok(_order(kept, true), "discard did not affect another world's FIFO")
	kept.free()

	# The keep result and the immediate path remain exact.
	var pure := _probe()
	var packet: Variant = pure.keep("outer", func(): return pure.keep("inner", func(): return 42))
	ok(packet == 42 and pure._keep_depth == 0, "nested keeps return the original value and unwind")
	pure.bake = Baked.new()
	pure.bake.parts["saved_0"] = {"seed": 37, "rows": [Vector2(1, 2)]}
	var unexpectedly_called: Array = []
	var saved: Variant = pure.keep("saved", func(): unexpectedly_called.append(true))
	ok(saved == {"seed": 37, "rows": [Vector2(1, 2)]} and unexpectedly_called.is_empty(), "baked hit keeps exact packet and skips callback")
	Baked.recording = true
	var made: Variant = pure.keep("new", func(): return {"seed": 61, "rows": [Vector2(3, 4)]})
	Baked.recording = false
	ok(made == pure.bake.parts["new_0"] and pure._keep_depth == 0, "recording keeps original output and unwinds")
	pure.make()
	pure.free()

	print("BUILDER DEFERRED CHECKS %d/%d" % [checks - wrong, checks])
	print("BUILDER DEFERRED PASS" if wrong == 0 else "BUILDER DEFERRED FAIL")
	quit(0 if wrong == 0 else 1)
