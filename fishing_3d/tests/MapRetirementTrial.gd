extends SceneTree
## CI: Map retirement: 3 entries, 0 failures
## Real picker -> Enter -> playable world, with a private journal and no audio.
## Print both first visit and immediate revisit; wall times are renderer-specific.
var failures := 0
var transitions := 0
func _initialize() -> void:
	run.call_deferred()
func check(ok:bool, note:String)->void:
	if not ok:
		printerr('TRAVEL_FAIL: ',note)
		failures+=1
func run()->void:
	var lake=load('res://Lake.tscn').instantiate()
	var folder:='user://test-retirement-'+Crypto.new().generate_random_bytes(12).hex_encode()
	DirAccess.make_dir_recursive_absolute(folder)
	lake.save_path=folder.path_join('journal.json')
	root.add_child(lake)
	await process_frame
	for id in ['solgae_bend','sanbit_reservoir','solgae_bend']:
		lake.menu('pause')
		lake.chrome.open_travel()
		var ids:Array=lake.MapCatalog.ids()
		lake.choose_place(ids.find(id)-ids.find(lake.map_id))
		var old_id:int=lake.w.get_instance_id()
		if transitions==0:
			check(not lake.travel('absent-id') and lake.w.get_instance_id()==old_id and lake.w.is_inside_tree(),'bad destination keeps old world')
			lake.choose_place(ids.find(id)-ids.find(lake.map_id))
		var begin:=Time.get_ticks_usec()
		var enter:=InputEventKey.new()
		enter.physical_keycode=KEY_ENTER
		enter.keycode=KEY_ENTER
		enter.pressed=true
		lake._input(enter)
		if lake._departure!=null:
			check(not lake.travel('mist_valley'),'second commit rejected while draining')
			lake.menu('play')
			check(lake.screen=='pause','deferred UI close cannot enter a retiring map')
		var longest:=Time.get_ticks_usec()-begin
		var last:=Time.get_ticks_usec()
		var frames:=0
		while lake.screen!='play' or lake.map_id!=id:
			if Time.get_ticks_usec()-begin>120000000: break
			await process_frame
			var now:=Time.get_ticks_usec()
			longest=maxi(longest,now-last)
			last=now
			frames+=1
		var elapsed:=Time.get_ticks_usec()-begin
		print('TRAVEL_ENTRY: renderer=', RenderingServer.get_current_rendering_method(),' display=',DisplayServer.get_name(),' target=',id,' elapsed_us=',elapsed,' longest_us=',longest,' frame_yields=',frames, ' video_bytes=',RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED))
		print('TRAVEL_PHASE: ',lake._trip_timings)
		check(lake.map_id==id and lake.screen=='play','playable at '+id)
		check(not is_instance_id_valid(old_id),'old graph fully destroyed')
		check(lake.gear.world==lake.w and lake.w.is_inside_tree() and lake.w.blocks!=null,'fresh world, tackle and cast solids')
		check(lake.p.position.distance_to(lake.w.spawn().position)<.11,'spawn')
		transitions+=1
		await process_frame
	lake.menu('pause')
	lake.chrome.open_travel()
	lake.choose_place(1)
	lake.set_audio(true)
	lake.start_from_title()
	lake._notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	lake._notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	while lake._departure!=null: await process_frame
	check(lake.screen=='pause' and lake.audible,'regaining focus during travel keeps sound but does not capture the pointer')
	lake.set_audio(false)
	lake.chrome.open_travel()
	lake.choose_place(1)
	var retiring:int=lake.w.get_instance_id()
	lake.start_from_title()
	check(lake._departure!=null,'quit while a trip is in progress')
	lake.free()
	check(not is_instance_id_valid(retiring),'exit drains detached map')
	await process_frame
	var dir:=DirAccess.open(folder)
	if dir!=null:
		for file in dir.get_files(): dir.remove(file)
		DirAccess.remove_absolute(folder)
	print('Map retirement: ',transitions,' entries, ',failures,' failures')
	quit(1 if failures else 0)
