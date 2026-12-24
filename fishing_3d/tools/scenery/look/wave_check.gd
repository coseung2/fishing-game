extends SceneTree
## Measures the answering water on the graphics card (LiveWater.gd): how fast a
## ring runs out, that it comes back off a wall, that it dies, that nothing
## blows up under a crowd of strikes, and what a step costs.
## Forward+ through tools/hidden.ps1 with --fixed-fps 60.
const Live := preload("res://maps/photoreal/LiveWater.gd")
var live


func _initialize() -> void: run.call_deferred()


func run() -> void:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(1, 4, 40)
	wall.add_child(shape)
	wall.position = Vector3(2.0, 0, 0) # Its face stands 1.5 m from the strike.
	root.add_child(wall)
	var eye := Camera3D.new()
	root.add_child(eye)
	live = Live.new()
	root.add_child(live)
	print("WAVE runs: ", live.setup(ShaderMaterial.new()))
	for i in 10: await process_frame
	live.strike(Vector3.ZERO, .02)
	for i in 60: await process_frame
	live.strike(Vector3.ZERO, 1.0)
	var middle: int = Live.N / 2
	for i in 361:
		await process_frame
		if i % 45: continue
		var h := await _heights()
		var front := 0.0
		var most := 0.0
		for x in middle:
			var there := absf(h[middle * Live.N + middle - x])
			most = maxf(most, there)
			if there > .0006: front = x * Live.CELL
		# The same metre and a half on either side: only one has a wall at its end.
		var walled := 0.0
		var free_side := 0.0
		var behind := 0.0
		for x in range(2, 29):
			walled = maxf(walled, absf(h[middle * Live.N + middle + x]))
			free_side = maxf(free_side, absf(h[middle * Live.N + middle - x]))
			behind = maxf(behind, absf(h[middle * Live.N + middle + 51 + x]))
		print("WAVE %.2f s: front %.2f m, highest %.4f m, towards the wall %.5f, away from it %.5f, behind it %.5f" % [i / 60.0, front, most, walled, free_side, behind])
	for i in 240:
		if i % 3 == 0: live.strike(Vector3(randf_range(-3, 2), 0, randf_range(-3, 3)), 1.6)
		live.draw_through(Vector2(sin(i * .1), 0), Vector2(sin(i * .1 + .1), 0), .3)
		await process_frame
	var rough := await _heights()
	var top := 0.0
	var bad := 0
	for v in rough:
		if is_nan(v) or is_inf(v): bad += 1
		else: top = maxf(top, absf(v))
	print("WAVE crowd: highest %.3f m, not numbers %d" % [top, bad])
	RenderingServer.call_on_render_thread(_time)
	for i in 8:
		await process_frame
		RenderingServer.call_on_render_thread(_told)
	for i in 700: await process_frame
	var last := await _heights()
	top = 0.0
	for v in last: top = maxf(top, absf(v))
	print("WAVE at rest: highest %.5f m" % top)
	# Places made ahead and thrown away, left as they are built, and stayed in.
	live.free()
	for i in 8: await process_frame
	var before := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)
	var held := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)
	for i in 60:
		var made := Live.new()
		made.setup(ShaderMaterial.new())
		if i % 3 > 0: root.add_child(made)
		for k in (0 if i % 3 < 2 else 5): await process_frame
		if made.ready_to_run: made.strike(Vector3.ZERO, 1.0)
		if i % 3 == 2: await process_frame
		made.free()
	for i in 12: await process_frame
	print("WAVE sixty places come and gone: textures %+.2f MB, video memory %+.2f MB" % [(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) - before) / 1048576.0, (Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) - held) / 1048576.0])
	quit(0)


func _heights() -> PackedFloat32Array:
	await RenderingServer.frame_post_draw
	var got := {}
	RenderingServer.call_on_render_thread(func() -> void: got.data = live._card.rd.texture_get_data(live._card.heights[live._card.turn], 0))
	while not got.has("data"): await process_frame
	var pairs: PackedFloat32Array = (got.data as PackedByteArray).to_float32_array()
	var out := PackedFloat32Array()
	out.resize(Live.N * Live.N)
	for i in out.size(): out[i] = pairs[i * 2]
	return out


func _time() -> void:
	var rd: RenderingDevice = live._rd
	var steps: Array[PackedFloat32Array] = []
	for i in 40: steps.append(PackedFloat32Array([200, 200, 3, .001]))
	rd.capture_timestamp("wave from")
	Live._run(live._card, steps, Vector2i.ZERO, Vector2.ONE * 1e6, Vector2i.ONE * -1, Vector2.ZERO)
	rd.capture_timestamp("wave to")


func _told() -> void:
	var rd: RenderingDevice = live._rd
	var at := {}
	for i in rd.get_captured_timestamps_count(): at[rd.get_captured_timestamp_name(i)] = rd.get_captured_timestamp_gpu_time(i)
	if at.has("wave from") and at.has("wave to"): print("WAVE cost: %.3f ms a step" % ((at["wave to"] - at["wave from"]) / 1000000.0 / 40.0))
