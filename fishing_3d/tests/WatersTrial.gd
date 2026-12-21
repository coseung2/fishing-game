extends SceneTree
func _initialize(): run.call_deferred()
func run():
	var lake=load('res://Lake.tscn').instantiate()
	lake.save_path='user://waters_%d.json'%Time.get_ticks_usec()
	root.add_child(lake)
	await process_frame
	var seen={}
	for id in lake.Waters.MAPS.size():
		lake.travel(id)
		lake.set_physics_process(false)
		lake.p.turn=0
		lake.f.click(true,lake.p,lake.w)
		lake.f.tick(.9,lake.p)
		lake.f.click(false,lake.p,lake.w)
		lake.f.tick(.71,lake.p)
		assert(lake.f.phase=='wait' and lake.f.index in lake.f.pool)
		lake.f.cancel()
		for kind in lake.f.pool:
			if not seen.has(kind): lake.stock({'id':kind,'cm':35.})
			seen[kind]=true
		for j in 18: await process_frame
		var start=Time.get_ticks_usec()
		for j in 30: await process_frame
		print('SITE ',id,' fps ',round(30000000./(Time.get_ticks_usec()-start)),' draws ',Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),' tris ',Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),' textureMiB ',round(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)/1048576.))
		if id in [0,5,10] and OS.get_cmdline_user_args().size():
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0]+'/view%d.png'%id)
	assert(seen.size()==lake.f.base_count)
	lake.queue_free()
	preload('res://assets/Props.gd').cache.clear()
	preload('res://assets/Props.gd').materials.clear()
	await process_frame
	await process_frame
	print('WATERS PASS')
	quit()
