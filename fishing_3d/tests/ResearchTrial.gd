extends SceneTree
func _initialize(): run.call_deferred()
func run():
	var a=load('res://Lake.tscn').instantiate()
	a.save_path='user://survey_'+str(Time.get_ticks_usec())+'.json'
	root.add_child(a)
	await process_frame
	a.set_physics_process(false)
	a.menu('play')
	a.menu('museum')
	var selected=a.FishLibrary.scans.find_custom(func(x): return x.uid=='c93d3091110a4ae2aed67a2063e84b03')
	assert(selected>=0)
	a.browse(selected)
	if OS.get_cmdline_user_args().size():
		for frame in 6: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0]+'/museum.png')
	var e=InputEventKey.new()
	e.keycode=KEY_ENTER
	e.pressed=true
	a._input(e)
	var f=a.f
	assert(f.survey==selected+f.base_count)
	f.click(true,a.p,a.w)
	f.tick(.7,a.p)
	f.click(false,a.p,a.w)
	for n in 450:
		f.tick(.016,a.p)
		if f.phase=='bite': break
	assert(f.index==f.survey and f.phase=='bite')
	f.click(true,a.p,a.w)
	for n in 2400:
		if a.screen!='play': break
		a._physics_process(1./60.)
	assert(a.screen=='lift')
	a.landing._process(2.1)
	a.decide('tank')
	assert(f.survey==-1 and f.caught_count()==0)
	var b=load('res://Lake.tscn').instantiate()
	b.save_path=a.save_path
	root.add_child(b)
	await process_frame
	assert(b.records.size()==1 and b.records[0].id==selected+f.base_count and b.tank.get_child_count()==4)
	b.menu('bag')
	b.menu('book')
	b.page=24
	b.menu('book')
	DirAccess.remove_absolute(a.save_path)
	print('RESEARCH PASS')
	quit()
