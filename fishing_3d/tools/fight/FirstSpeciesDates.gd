extends SceneTree
## First species assigned at splash, NOT first fish successfully landed.
## From an empty Linux XDG_DATA_HOME=FIRST_SPECIES_PROFILE:
## godot --headless --audio-driver Dummy --fixed-fps 60 --script tools/fight/FirstSpeciesDates.gd ++ 200 --rust-fight
const LAKE := preload("res://Lake.tscn")
const DT := 1.0/60.0
const BASE_DAY := 1332224 # #4366 recorded Lake._day_out(); each real calendar date is 64 ticks.
const SITES := ["dock","west_bank","east_bank"]
var g
var f
var steps := 0
var moving := false
func _initialize():
	run.call_deferred()
func move(want: bool):
	if moving==want: return
	moving=want
	var key:=InputEventKey.new()
	key.keycode=KEY_W
	key.physical_keycode=KEY_W
	key.pressed=want
	Input.parse_input_event(key)
	Input.flush_buffered_events()
func advance():
	await physics_frame
	g.p.step(DT,true)
	g._tick_conditions(DT)
	steps+=1
func walk(goal:Vector3,radius:float)->bool:
	move(false)
	for j in 2: await advance()
	for j in 1600:
		var delta:Vector3=(goal-g.p.position)*Vector3(1,0,1)
		if delta.length()<=radius: break
		g.p.rotation.y=atan2(-delta.x,-delta.z)
		move(true)
		await advance()
	move(false)
	for j in 12: await advance()
	return Vector2(goal.x-g.p.position.x,goal.z-g.p.position.z).length() <= radius+.35 and g.p.is_on_floor()
func go(site:String)->bool:
	if site=="dock":
		if not await walk(Vector3(0,0,23.72),.12): return false
		g.p.rotation.y=0.0
	else:
		if not await walk(Vector3(0,0,36),.30): return false
		if not await walk(Vector3(0,0,40.5),.35): return false
		var side:float=-1 if site=="west_bank" else 1
		# Stay south of the lake and the shop, approach the shore on actual terrain.
		var route:Array[Vector3]=[Vector3(side*2,0,39.3),Vector3(side*7,0,38.8),Vector3(side*10,0,36.8)]
		for p in route:
			if not await walk(p,.3):
				print("ROUTE_BLOCKED ",site," ",p," current ",g.p.position)
				return false
		var aim:Vector3=Vector3(side*20,0,15)-g.p.position
		g.p.rotation.y=atan2(-aim.x,-aim.z)
	g.p.eye.rotation.x=-.11
	return true
func frame():
	f.ground.tick(DT)
	f.tick(DT,g.p,g.gear.tip.global_position,g.w)
	g._tick_conditions(DT)
func sample(s:int,minute:float)->bool:
	if f.phase!="idle": return false
	g.clock.set_minute(minute)
	g.weather._spell=minute-320.0 # independent first outings, never pool elapsed weather time
	g.weather.rng.seed=s+900000
	g._sync_bite_conditions()
	f.ground.clear()
	f.casts_made=0
	seed(s)
	f._odd_dice.seed=s+800000
	g.home._dice.seed=s+600000
	if not f.bail_open: f.toggle_bail()
	f.click(true,g.p,g.w)
	for j in 52: frame()
	f.click(false,g.p,g.w)
	if f.phase!="flight" or f.casts_made!=1: return false
	for j in 180:
		if f.phase!="flight": break
		frame()
	return f.phase=="wait" and not g.w.cast_blocked(f.target) and g.w.height(f.target.x,f.target.z)<=-.12 and f.gathered==0.0 and f.index>=0 and f._owed.is_empty() and f._cast_rig=="float" and f._cast_bait=="worm" and g.weather.current=="clear" and g.clock.period()=="dawn" and f.hook_size==5 and f.learning() and g.home.fish.is_empty() and g.records.is_empty() and g.p.is_on_floor()
func cell(site:String,day:int,minute:float,n:int)->bool:
	f.schools.turn(day)
	var idxs:Array[int]=[]
	var meta:Dictionary={}
	for s in range(1,n+1):
		if not sample(s,minute):
			printerr("CAST_OR_GUARD_FAIL ",site," ",day," ",s," ",f.phase," ",f.target," ",f.gathered)
			return false
		var idx:int=f.index
		idxs.append(idx)
		if s==1:
			var spot:Dictionary=f.Spots.conditions(g.w,f.target,Time.get_ticks_msec(),"clear")
			var weights:Array=f._species_odds(f._cast_bait,f._cast_rig,true)
			var ws:Dictionary={}
			var names:Dictionary={}
			for i in weights.size():
				if float(weights[i])==0: continue
				ws[i]=float(weights[i])
				names[i]=f.catalog[i].name
			var st:int=f.schools.station_at(f.target.x,f.target.z)
			if st<0 or not f.spot_conditions.has("school") or not f._hook_condition(f._cast_rig).size(): return false
			var residents:Array=f.schools.kept("dawn")[st]
			meta={"site":site,"day":day,"date":Time.get_date_string_from_unix_time((day/64)*86400),"feet":str(g.p.position),"target":str(f.target),"depth":f.cast_depth_m,"walk_ticks":steps,"on_floor":g.p.is_on_floor(),"station":st,"residents":residents,"spot":spot,"conditions":f.bite_conditions,"weights":ws,"school_factors":f.schools.shares(f.target.x,f.target.z,"dawn"),"names":names,"minute":minute}
		if str(f.target)!=meta.target: return false
		f.cancel()
	meta["first_drawn_rows_seed_1_to_n"]=idxs
	print("FIRST_SPECIES_CELL ",JSON.stringify(meta))
	return true
func run():
	var args:=OS.get_cmdline_user_args()
	var rootdir:=OS.get_environment("FIRST_SPECIES_PROFILE").simplify_path()
	if rootdir.is_empty() or rootdir!=OS.get_environment("XDG_DATA_HOME").simplify_path() or not ProjectSettings.globalize_path("user://").simplify_path().begins_with(rootdir+"/") or not DirAccess.get_files_at("user://").is_empty():
		printerr("Reject: requires explicit blank XDG profile")
		quit(2); return
	if args.size()<2 or not args[0].is_valid_int() or int(args[0])<1 or int(args[0])>200 or not args.has("--rust-fight"):
		quit(2); return
	for site in SITES:
		var folder:String="user://first-species-"+site
		if DirAccess.dir_exists_absolute(folder): quit(2); return
		DirAccess.make_dir_absolute(folder)
		steps=0
		seed(1)
		g=LAKE.instantiate()
		g.save_path=folder.path_join("catch.json")
		g.aquarium_save_path=folder.path_join("decor.json")
		g._shop_profile_dir=folder
		g.weather.rng.seed=900001
		g.w.enable_private_construction_rng()
		root.add_child(g)
		g.set_process(false);g.set_physics_process(false);g.landing.set_process(false);g.set_audio(false)
		f=g.f
		await physics_frame
		g.start_from_title()
		g.set_process(false);g.set_physics_process(false)
		f.by_chance=true
		if g.map_id!="sanbit_reservoir" or g.records.size()!=0 or f.purse.points!=0 or not f.RustTug.rated_available(): quit(1); return
		if not await go(site): printerr("WALK_FAIL ",site," ",g.p.position);quit(1); return
		f.schools.settle(g.w,f.catalog,f.species_weights,BASE_DAY,f.reach_of(f.POWER_CAST))
		for offset in 10:
			g.home.turn(BASE_DAY/64+offset,0)
			if not cell(site,BASE_DAY+offset*64,320.0+79*DT*.2,int(args[0])): quit(1); return
		g.free()
		await process_frame
	quit(0)
