extends SceneTree
func _initialize(): trial.call_deferred()
func trial():
	var folder='user://test-catch-'+Crypto.new().generate_random_bytes(12).hex_encode()
	if DirAccess.make_dir_absolute(folder)!=OK: quit(5);return
	var result=await exercise(folder.path_join('journal.json'))
	var directory=DirAccess.open(folder)
	for filename in directory.get_files():
		if directory.remove(filename)!=OK: result=6
	if DirAccess.remove_absolute(folder)!=OK: result=6
	quit(result)

func exercise(path):
	var a=load('res://Lake.tscn').instantiate()
	a.save_path=path
	root.add_child(a)
	await process_frame
	var f=a.f
	for i in 5:
		a.menu('play')
		f.click(true,a.p,a.w)
		f.tick(.7,a.p)
		f.click(false,a.p,a.w)
		for step in 600:
			if f.phase not in ['flight','wait']: break
			f.tick(.016,a.p)
		if f.phase!='bite': return 7
		f.index=i
		f.click(true,a.p,a.w)
		f.hooked_cm=[8,59,64,32,42][i]
		for j in 2400:
			if a.screen!='play': break
			a._physics_process(1./60.)
		if a.screen!='lift' or a.landing.netted!=(i in [1,2]): return 1
		a.landing._process(2.1)
		if a.screen!='result' or a.records.size()!=i or not a.card.visible: return 2
		if i==1:
			# Force repeated write failures with the real pending fish on screen.
			var pending=a.pending.duplicate()
			var residents=a.tank.get_child_count()
			var before=FileAccess.get_sha256(path)
			if DirAccess.make_dir_absolute(path+'.tmp')!=OK: return 8
			a.decide('tank')
			a.decide('tank')
			if DirAccess.remove_absolute(path+'.tmp')!=OK: return 9
			if a.screen!='result' or not a.card.visible or a.card.note.is_empty(): return 10
			if a.pending!=pending or a.records.size()!=i or a.tank.get_child_count()!=residents: return 11
			if FileAccess.get_sha256(path)!=before: return 12
		var place=['bag','tank','release','tank','bag'][i]
		a.decide(place)
		a.decide(place) # A repeated input after commit must be a no-op.
		if a.screen=='release': a.landing._process(1.2)
		if a.screen!='play' or a.records.size()!=i+1 or a.audible: return 3
		await process_frame
	var b=load('res://Lake.tscn').instantiate()
	b.save_path=a.save_path
	root.add_child(b)
	await process_frame
	print('Catch trial: ',b.records.size(),' journal entries, ',b.tank.get_child_count()-3,' in tank')
	return 0 if b.records.size()==5 and b.tank.get_child_count()-3==2 and a.tank.get_child_count()==b.tank.get_child_count() else 4
