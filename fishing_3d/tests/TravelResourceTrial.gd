extends SceneTree
## CI: (?m)^TRAVEL_RESOURCE_TRIAL: [1-9]\d* checks, 0 failures$
## Actual picker/Enter travel. On the dummy tier create ONLY the common FX
## and ring geometry explicitly; no change to the map or travel tier.
var checks:=0
var failures:=0
var pool_id:=0
var node_ids:Array[int]=[]
var rid_ids:Array[RID]=[]
var ring_program:WeakRef
var old_rings:Array[WeakRef]=[]
var first_drops:Array=[]

func _initialize()->void: run.call_deferred()

func check(ok:bool,note:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("TRAVEL_RESOURCE_FAIL ",note)

func warm(world)->void:
	if world.scanned: return # Warmup.arrive already did it.
	var scanned:bool=world.scanned
	world.scanned=true
	world.warm_splash(Vector3(0,-14,0))
	world.scanned=scanned

func fire(world,at:Vector3,foam:bool)->void:
	var scanned:bool=world.scanned
	world.scanned=true
	check(world.splash_burst(at,.65,.7,foam),"splash accepted")
	world.scanned=scanned

func pool(world)->void:
	var fx=world._splash_fx
	var kids:Array[int]=[]
	var rids:Array[RID]=[]
	for child:VisualInstance3D in fx.get_children():
		kids.append(child.get_instance_id())
		rids.append(child.get_instance())
	if pool_id==0:
		pool_id=fx.get_instance_id()
		node_ids=kids
		rid_ids=rids
	check(pool_id==fx.get_instance_id() and kids==node_ids and rids==rid_ids and kids.size()==32,
		"same common pool, 32 nodes and rendering instance RIDs")
	check(fx._map()==world and fx.get_parent()==world,"pool belongs only to current world")
	var at:=Vector3(.5,world.swell_at(.5,1.5),1.5)
	var slot:int=fx._next
	fire(world,at,true)
	var given:Array=fx._drops[slot].process_material.get_shader_parameter("given")
	if first_drops.is_empty(): first_drops=given.duplicate()
	check(given==first_drops and given.size()==fx.BIG,"first playable splash repeats the seeded stream")
	check(fx._drops[slot].visible and fx._mists[slot].visible and fx._foams[slot].visible and fx._ages[slot]==0.0,
		"current water burst visible")
	check(fx._foams[slot].material_override.get_shader_parameter("swell")==fx._swell()
		and fx._foams[slot].material_override.get_shader_parameter("sea_offset")==fx._sea_offset(),
		"foam uses current map water/offset")
	var air:int=fx._next
	fire(world,at+Vector3.UP*2,false)
	check(not fx._sheets[air].visible and fx._drops[air].process_material.get_shader_parameter("loose")==1.0,
		"airborne splash does not form sheet")
	# Dirty all slots, including the special warmup sheet/foam; depart mid-burst.
	for i in fx.POOL: fire(world,at+Vector3.RIGHT*i,true)

func exercise_rings(life)->void:
	if life._ring_mat==null: life._set_rings()
	if ring_program==null: ring_program=weakref(life._ring_mat.shader)
	check(life._ring_mat.shader==ring_program.get_ref(),"same water-ring shader on return")
	check(life._ring_mm.mesh.material==life._ring_mat and life._ring_mm.instance_count==28,
		"separate actual ring material and MultiMesh")
	life._ring(life._seen,1.0,.7,1.5)
	life._fade_rings()
	check(life._rings.has(life._clock+1.5),"local ring birth/clock")
	old_rings=[weakref(life),weakref(life._ring_mat),weakref(life._ring_mm),weakref(life._ring_mm.mesh)]

func run()->void:
	var folder:="user://test-travel-resources-"+Crypto.new().generate_random_bytes(12).hex_encode()
	DirAccess.make_dir_recursive_absolute(folder)
	var lake=load("res://Lake.tscn").instantiate()
	lake.save_path=folder.path_join("journal.json")
	root.add_child(lake)
	lake.set_audio(false)
	await process_frame
	warm(lake.w)
	for id in ["solgae_bend","sanbit_reservoir","tidal_flat","sanbit_reservoir"]:
		lake.menu("pause")
		lake.chrome.open_travel()
		var ids:Array=lake.MapCatalog.ids()
		lake.choose_place(ids.find(id)-ids.find(lake.map_id))
		pool(lake.w)
		if lake.map_id=="sanbit_reservoir": exercise_rings(lake.w.life)
		var old:WeakRef=weakref(lake.w)
		var enter:=InputEventKey.new()
		enter.physical_keycode=KEY_ENTER
		enter.keycode=KEY_ENTER
		enter.pressed=true
		var started:=Time.get_ticks_usec()
		lake._input(enter)
		print("TRAVEL_RESOURCE_ENTRY id=",id," us=",Time.get_ticks_usec()-started)
		check(lake.map_id==id and lake.screen=="play" and lake.w.blocks!=null and lake.gear.world==lake.w,
			"actual picker Enter arrives")
		check(old.get_ref()==null,"old map freed")
		check(ring_program.get_ref()!=null and ring_program.get_ref()==lake._water_ring_shader,"only shader survives")
		check(old_rings.all(func(ref:WeakRef): return ref.get_ref()==null),"old ring life/material/mesh/instances gone")
		check(lake.w._splash_fx!=null and lake.w._splash_fx.get_instance_id()==pool_id,"common FX handed to new map")
		# At this point no normal gameplay splash has occurred on the new map.
		var fx=lake.w._splash_fx
		check(fx._foams.slice(0,fx.POOL-1).all(func(n): return not n.visible)
			and fx._sheets.slice(0,fx.POOL-1).all(func(n): return not n.visible),"no old visible foam or sheets")
		check(fx._drops.slice(1).all(func(n): return not n.visible)
			and fx._mists.slice(1).all(func(n): return not n.visible),"old emitters hidden until restart")
		warm(lake.w)
		# Actual warmup uses the last slot only; previous map data must not be
		# retained by it (foam scale and swell from an active tide, for example).
		check(fx._foams[fx.POOL-1].scale==Vector3.ONE,"hidden warmup uses fresh foam scale")
		check(lake.p.position.distance_to(lake.w.spawn().position)<.11,"spawn unchanged")
	# Same-map and invalid destination must not detach/reseed the pool.
	var next:int=lake.w._splash_fx._next
	check(lake.travel(lake.map_id) and not lake.travel("absent-id")
		and lake.w._splash_fx.get_instance_id()==pool_id and lake.w._splash_fx._next==next,"no-op/invalid trip preserves pool")
	lake.free()
	check(not is_instance_id_valid(pool_id) and node_ids.all(func(id:int):return not is_instance_id_valid(id)),
		"closing Lake frees pool and all render nodes")
	check(ring_program.get_ref()==null,"closing Lake releases retained shader")
	await process_frame
	var dir:=DirAccess.open(folder)
	if dir!=null:
		for name in dir.get_files(): dir.remove(name)
		DirAccess.remove_absolute(folder)
	print("TRAVEL_RESOURCE_TRIAL: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)
