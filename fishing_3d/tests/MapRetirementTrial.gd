extends SceneTree
## CI: Map retirement: 3 entries, 0 failures
## Real picker -> Enter -> playable world, with a private journal and no audio.
## Print both first visit and immediate revisit; wall times are renderer-specific.
var failures := 0
var transitions := 0
var pool_id := 0
var child_ids: Array[int] = []
var first_drops: Array = []
var ring_program: WeakRef
var old_ring_objects: Array[WeakRef] = []

func exercise_rings(life)->void:
	# The dummy tier normally skips visual life. Construct just its real ring
	# geometry; do not pin anything in this harness (including across await).
	if life._ring_mat==null: life._set_rings()
	if ring_program==null: ring_program=weakref(life._ring_mat.shader)
	check(life._ring_mat.shader==ring_program.get_ref(),'same water-ring program at reservoir re-entry')
	check(life._ring_mm.mesh.material==life._ring_mat and life._ring_mm.instance_count==28,'place owns its 28-ring mesh and material')
	life._ring(life._seen, 1.0, .7, 1.5)
	life._fade_rings()
	check(life._rings.has(life._clock+1.5) and is_equal_approx(life._ring_mat.get_shader_parameter('now'), fposmod(life._clock,64.0)),'local ring birth and clock')
	old_ring_objects=[weakref(life),weakref(life._ring_mat),weakref(life._ring_mm),weakref(life._ring_mm.mesh)]
# Exercise the real common pool even on CI's dummy renderer; only the call
# is opted into the scanned path. Never change the map build or travel tier.
func fire_at(world, at:Vector3, foam:bool)->void:
	var scanned:bool=world.scanned
	world.scanned=true
	check(world.splash_burst(at,.65,.7,foam),'map burst accepted')
	world.scanned=scanned

func exercise_pool(world)->void:
	if not world.scanned:
		# Match Forward+ arrival, including its offscreen sheet/foam slot.
		world.scanned=true
		world.warm_splash(Vector3(0,-14,0))
		world.scanned=false
	var at:=Vector3(.5,0,1.5)
	var slot:int=world._splash_fx._next if world._splash_fx!=null else 0
	fire_at(world,at,true)
	var fx=world._splash_fx
	if pool_id==0:
		pool_id=fx.get_instance_id()
		for child in fx.get_children(): child_ids.append(child.get_instance_id())
	var current:Array[int]=[]
	for child in fx.get_children(): current.append(child.get_instance_id())
	check(current==child_ids and current.size()==32 and fx.get_instance_id()==pool_id,'same pool and all 32 original render nodes')
	check(fx._map()==world and fx._sheets[slot].visible and fx._foams[slot].visible and fx._ages[slot]==0.0,'on-water phase uses current place')
	check(fx._drops[slot].visible and fx._mists[slot].visible,'freshly restarted emitters visible')
	var givens:Array=fx._drops[slot].process_material.get_shader_parameter('given')
	if first_drops.is_empty(): first_drops=givens.duplicate()
	check(givens.size()==fx.BIG and givens==first_drops,'first playable burst restores map seed')
	var patch:ShaderMaterial=fx._foams[slot].material_override
	check(patch.get_shader_parameter('swell')==fx._swell() and patch.get_shader_parameter('sea_offset')==fx._sea_offset(),'foam reads current water and offset')
	var air:int=fx._next
	fire_at(world,at+Vector3.UP*2.0,false)
	check(not fx._sheets[air].visible and fx._drops[air].process_material.get_shader_parameter('loose')==1.0,'airborne drops do not make a sheet')
	# Soil every slot including the special warmup sheet and foam.
	for i in 8: fire_at(world,at+Vector3.RIGHT*i,true)
	fx._process(fx.FOAM_LIFE+1.0)
	check(fx._sheets.all(func(n): return not n.visible) and fx._foams.all(func(n): return not n.visible),'rest hides all surfaces')
	fire_at(world,at,true) # Leave with a burst mid-flight.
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
		exercise_pool(lake.w)
		if lake.map_id=='sanbit_reservoir': exercise_rings(lake.w.life)
		var old_world:WeakRef=weakref(lake.w)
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
			var parked=lake._trip_splash
			check(parked!=null and parked.get_instance_id()==pool_id and parked.get_parent()==null and not parked.is_inside_tree(),'sole pool parked off-tree')
			check(parked.get_children().all(func(n): return not n.visible) and parked._next==0 and parked._map()==null,'no old-map rendering, timers or parent')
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
		check(not is_instance_id_valid(old_id) and old_world.get_ref()==null,'old graph fully destroyed')
		check(ring_program.get_ref()!=null and ring_program.get_ref()==lake._water_ring_shader,'only program stays across travel')
		check(old_ring_objects.all(func(r:WeakRef): return r.get_ref()==null),'old life, ring material, instances and mesh are released')
		check(lake._trip_splash==null and lake.w._splash_fx.get_parent()==lake.w and lake.w._splash_fx.get_instance_id()==pool_id,'new map owns same pool')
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
	check(ring_program.get_ref()==null,'closing Lake releases its shader reference')
	check(not is_instance_id_valid(pool_id) and child_ids.all(func(id:int): return not is_instance_id_valid(id)),'exit frees parked pool and its children')
	await process_frame
	var dir:=DirAccess.open(folder)
	if dir!=null:
		for file in dir.get_files(): dir.remove(file)
		DirAccess.remove_absolute(folder)
	print('Map retirement: ',transitions,' entries, ',failures,' failures')
	quit(1 if failures else 0)
