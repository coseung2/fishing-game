extends "res://tools/CheckedTree.gd"
## CI: Catch trial: 5 journal entries, 2 in tank
const Land := preload("res://tests/Land.gd")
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
	f.hook_size=12 # The big fish here would fray a lighter leader.
	for i in 5:
		a.menu('play')
		f.toggle_bail()
		f.click(true,a.p,a.w)
		f.tick(.7,a.p)
		f.click(false,a.p,a.w)
		for step in 1800:
			if f.phase not in ['flight','wait']: break
			if f.phase=='wait' and f.timer < -0.1: Land.bite_soon(f)
			f.tick(.016,a.p)
		if f.phase!='bite': return 7
		f.index=i
		f.toggle_bail()
		Land.strike_ready(f)
		f.click(true,a.p,a.w)
		f.hooked_cm=[8,59,64,32,42][i]
		# Follow the gauge; forcing a large fish can now break the rig.
		var easing := 0
		for j in 6000:
			if a.screen!='play' or f.phase not in ['fight','land']: break
			if f.phase=='fight':
				if easing>0:
					easing-=1
					if easing==0: f.click(true,a.p,a.w)
				elif f.state.tension>84.0:
					f.click(false,a.p,a.w)
					easing=30
			a._physics_process(1./60.)
		if f.phase=='land': Land.finish(f,a.p,a.w)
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
	if b.records.size()!=5 or b.tank.get_child_count()-3!=2 or a.tank.get_child_count()!=b.tank.get_child_count(): return 4
	return review_recovery(a,path)

func caught(game, id, cm):
	game.f.index=id
	game.f.hooked_cm=cm
	game.landed(id,cm)
	game.landing._process(2.1)

func key(game, code, repeat=false):
	var event=InputEventKey.new()
	event.pressed=true
	event.echo=repeat
	event.keycode=code
	event.physical_keycode=code
	game._input(event)

func click(game, position, double_click=false):
	var event=InputEventMouseButton.new()
	event.button_index=MOUSE_BUTTON_LEFT
	event.position=position
	event.pressed=true
	event.double_click=double_click
	game._input(event)

func review_recovery(a,path):
	caught(a,4,64.2)
	var fish=a.pending.duplicate()
	var original=a.records.duplicate(true)
	var residents=a.tank.get_children()
	var other=preload('res://scripts/save/CatchJournal.gd').new(path,a.f.catalog.size())
	var other_fish={'id':1,'cm':42.7,'grams':900,'place':'tank'}
	if other.append(other_fish)!=OK: return 20
	var latest=FileAccess.get_sha256(path)
	# The real result button detects a stale save and keeps this catch visible.
	click(a,a.card.rect(2).get_center())
	if not a.card.note.contains('기록이 바뀌었어요') or not a.card.can_release_unrecorded: return 21
	if a.pending!=fish or a.records!=original or a.tank.get_children()!=residents: return 22
	if DirAccess.make_dir_absolute(path+'.tmp')!=OK: return 23
	key(a,KEY_3)
	key(a,KEY_3)
	if DirAccess.remove_absolute(path+'.tmp')!=OK: return 24
	if a.pending!=fish or a.records!=original or a.tank.get_children()!=residents: return 25
	if a.screen!='result' or FileAccess.get_sha256(path)!=latest: return 26
	key(a,KEY_3)
	key(a,KEY_3) # Repeated selection must not add or stock twice.
	if a.screen!='play' or not a.pending.is_empty() or a.records.size()!=7: return 27
	if a.records[5]!=JSON.parse_string(JSON.stringify(other_fish, "", true, true)) or a.records[6].id!=fish.id or not is_equal_approx(a.records[6].cm,fish.cm): return 28
	if a.tank.get_child_count()!=7: return 29
	if preload('res://scripts/save/CatchJournal.gd').new(path,5).records.size()!=7: return 30

	caught(a,3,31.2)
	fish=a.pending.duplicate()
	original=a.records.duplicate(true)
	residents=a.tank.get_children()
	key(a,KEY_X)
	if a.card.confirming_unrecorded or a.pending!=fish: return 31
	var damaged=FileAccess.open(path,FileAccess.WRITE)
	if not damaged or not damaged.store_string('malformed replacement'): return 32
	damaged.close()
	var saved_backup=FileAccess.get_sha256(path+'.bak')
	key(a,KEY_1)
	key(a,KEY_1)
	if a.screen!='result' or a.pending!=fish or not a.card.note.contains('이전 기록을 확인할 수 없어요'): return 33
	if a.records!=original or a.tank.get_children()!=residents: return 34
	key(a,KEY_ESCAPE)
	key(a,KEY_Y)
	if a.pending!=fish or a.card.confirming_unrecorded: return 35
	key(a,KEY_X)
	key(a,KEY_X,true)
	if not a.card.confirming_unrecorded or a.pending!=fish: return 36
	key(a,KEY_ESCAPE)
	if a.card.confirming_unrecorded or a.pending!=fish: return 37
	var skip=a.card.unrecorded_rect().get_center()
	click(a,skip)
	click(a,skip,true)
	if not a.card.confirming_unrecorded or a.pending!=fish: return 38
	click(a,a.card.confirmation_rect(0).get_center())
	if a.card.confirming_unrecorded or a.pending!=fish: return 39
	key(a,KEY_X)
	key(a,KEY_Y)
	key(a,KEY_Y)
	if a.screen!='release' or not a.pending.is_empty() or a.card.visible: return 40
	a.landing._process(1.2)
	if a.screen!='play' or a.landing.specimen!=null or not a.message.text.begins_with('기록 없이 방생했어요.'): return 41
	if FileAccess.get_file_as_string(path)!='malformed replacement': return 42
	if FileAccess.get_sha256(path+'.bak')!=saved_backup or FileAccess.file_exists(path+'.tmp'): return 43
	if a.records!=original or a.tank.get_children()!=residents: return 44
	print('Catch recovery: newer catch preserved, confirmation cancellable, unsaved release leaves disk and tank unchanged')
	return 0

