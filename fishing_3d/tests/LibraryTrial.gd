extends SceneTree
func _initialize(): run.call_deferred()
func run():
	var a=load('res://Lake.tscn').instantiate()
	a.save_path='user://fish_trial_'+str(Time.get_ticks_usec())+'.json'
	root.add_child(a)
	await process_frame
	a.set_physics_process(false)
	var seen={}
	var unique={}
	for site in a.Waters.MAPS.size():
		for id in a.f.at_site(site): seen[id]=true
	assert(seen.size()==a.f.base_count)
	for i in a.f.catalog.size():
		var data=a.f.catalog[i]
		if data.has('pack'): unique[data.pack]=true
		a.f.phase='bite'
		a.f.index=i
		a.f.start=a.p.eye.global_position
		a.f.target=Vector3(0,0,8)
		a.f.click(true,a.p,a.w)
		a.f.tick(.016,a.p)
		assert(a.f.state.has('tension'))
		a.f.cancel()
		a.stock({'id':i,'cm':data.length_cm})
		var fish=a.tank.get_child(a.tank.get_child_count()-1)
		assert(fish.mesh!=null and fish.mesh.get_surface_count()>0)
		if i%8==0: await process_frame
	assert(unique.size()==121)
	a.menu('museum')
	for i in a.FishLibrary.scans.size():
		a.browse(1)
		assert(a.sample.mesh.get_surface_count()==1)
		if i%12==0: await process_frame
	a.menu('play')
	assert(a.sample==null)
	print('LIBRARY PASS ',seen.size(),' catch slots, ',unique.size(),' atlas meshes, ',a.FishLibrary.scans.size(),' field models')
	quit()
