extends SceneTree
## Films a line, a lure and a fish being drawn past what stands in the water, in
## the real game, and says what it costs. Forward+ through tools/hidden.ps1 with
## --fixed-fps 30. ++ <place> <out dir>
const LAKE := preload("res://Lake.tscn")
var lake


func _initialize() -> void: run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(args[1])
	root.size = Vector2i(1920, 1080)
	lake = LAKE.instantiate()
	lake.save_path = "user://stones-film/save.json"
	DirAccess.make_dir_recursive_absolute("user://stones-film")
	root.add_child(lake)
	for i in 10: await process_frame
	lake.travel(args[0])
	for i in 30: await process_frame
	var t := Time.get_ticks_usec()
	var stones = lake.w.ready_blocks(lake.p)
	print("STONES %s listed in %.1f ms, %d meshes to read" % [args[0], (Time.get_ticks_usec() - t) / 1000.0, stones._unread.size()])
	lake.menu("play")
	var frames := 0
	var waits: Array[float] = []
	while not stones.ready_all and frames < 2000:
		var began := Time.get_ticks_usec()
		await process_frame
		waits.append((Time.get_ticks_usec() - began) / 1000.0)
		frames += 1
	waits.sort()
	print("STONES %d made in %d frames, median %.1f ms, longest %.1f ms" % [stones.count, frames, waits[waits.size() / 2], waits[-1]])
	lake._landed_once = true
	lake.f.log_landed(5, 20.0)
	# The nearest stone before the angler that the line can be thrown past.
	var from: Vector3 = lake.p.position
	var best := Vector3.INF
	var high := 0.0
	for body in stones.get_children():
		var shape = body.get_child(0).shape
		if not shape is ConvexPolygonShape3D: continue
		var c := Vector3.ZERO
		for q in shape.points: c += q
		c /= shape.points.size()
		var top: float = stones.top(c.x, c.z)
		var far := Vector2(c.x - from.x, c.z - from.z).length()
		if far < 3.5 or far > 18.0 or top < -.9 or top > 1.4: continue
		var beyond: Vector3 = c + ((c - from) * Vector3(1, 0, 1)).normalized() * 3.0
		if lake.w.height(beyond.x, beyond.z) > -.3 or lake.w.cast_blocked(beyond) or stones.stands(beyond.x, beyond.z): continue
		if best == Vector3.INF or far < Vector2(best.x - from.x, best.z - from.z).length():
			best = c
			high = top
	if best == Vector3.INF:
		print("STONES none to throw past")
		quit()
		return
	print("STONES past %s, top %.2f" % [best, high])
	var way := ((best - from) * Vector3(1, 0, 1)).normalized()
	lake.p.rotation.y = atan2(-way.x, -way.z)
	lake.p.eye.rotation.x = -.16
	var f = lake.f
	var Spinning := load("res://scripts/fishing/Spinning.gd")
	f.phase = "wait"
	f.timer = -500.0
	f.target = (best + way * 3.0) * Vector3(1, 0, 1)
	f.start = lake.p.eye.global_position
	f.stance = lake.p.position
	f._spot_place = args[0]
	f._cast_rig = "lure"
	f._cast_bait = "lure"
	f.spin = Spinning.new()
	f.spin.drop(f.target)
	f.bob = f.spin.at
	f.bail_open = false
	f.held = true
	var shot := 0
	var took: Array[float] = []
	for i in 420:
		var was := Time.get_ticks_usec()
		await process_frame
		took.append((Time.get_ticks_usec() - was) / 1000.0)
		f.held = i > 40
		if f.phase != "wait" or f.spin == null: break
		if i % 10: continue
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg(args[1].path_join("%03d.jpg" % shot), .9)
		var bent = stones.bends(lake.gear.tip.global_position, f.bob)
		var path: PackedVector3Array = PackedVector3Array([lake.gear.tip.global_position]) + bent + PackedVector3Array([f.bob])
		var cut := 0
		for k in path.size() - 1: cut += int(not stones._hit(path[k], path[k + 1].move_toward(path[k], .10 if k == path.size() - 2 else 0.0), stones.LAYER).is_empty())
		if cut > 0: print("STONES cut %03d %s" % [shot, path])
		if shot % 4 == 0: print("STONES %03d lure %s, stone top there %.2f, %d bends" % [shot, f.bob, stones.top(f.bob.x, f.bob.z), bent.size()])
		shot += 1
	took.sort()
	var a: Vector3 = lake.gear.tip.global_position
	t = Time.get_ticks_usec()
	var kept := {}
	for i in 200: stones.bends(a, best * Vector3(1, 0, 1) + way * 1.5 + Vector3.DOWN, kept)
	print("STONES a bent line costs %.3f ms, frames median %.1f ms" % [(Time.get_ticks_usec() - t) / 200000.0, took[took.size() / 2]])
	lake.free()
	await process_frame
	quit()
