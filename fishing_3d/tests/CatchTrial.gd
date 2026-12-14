extends SceneTree
func _initialize(): trial.call_deferred()
func trial():
	var a=load('res://Lake.tscn').instantiate()
	a.save_path='user://test_catch_'+str(Time.get_ticks_usec())+'.json'
	root.add_child(a)
	await process_frame
	var f=a.f
	for i in 5:
		a.menu('play')
		f.click(true,a.p,a.w)
		f.tick(.7,a.p)
		f.click(false,a.p,a.w)
		while f.phase in ['flight','wait']: f.tick(.016,a.p)
		f.index=i
		f.click(true,a.p,a.w)
		f.hooked_cm=[8,59,64,32,42][i]
		for j in 2400:
			if a.screen!='play': break
			a._physics_process(1./60.)
		if a.screen!='lift' or a.landing.netted!=(i in [1,2]): quit(1);return
		a.landing._process(2.1)
		if a.screen!='result' or a.records.size()!=i or not a.card.visible: quit(2);return
		a.decide(['bag','tank','release','tank','bag'][i])
		if a.screen=='release': a.landing._process(1.2)
		if a.screen!='play' or a.records.size()!=i+1 or a.audible: quit(3);return
		await process_frame
	var b=load('res://Lake.tscn').instantiate()
	b.save_path=a.save_path
	root.add_child(b)
	await process_frame
	print('Catch trial: ',b.records.size(),' journal entries, ',b.tank.get_child_count()-3,' in tank')
	DirAccess.remove_absolute(a.save_path)
	quit(0 if b.records.size()==5 and b.tank.get_child_count()-3==2 else 4)
