extends "res://tools/CheckedTree.gd"
## CI: (?m)^BOAT_TERMINAL_WATER: [1-9]\d* checks, 0 failures$
## Reproduce the actual terminal geometry of the bluefin that stopped
## beneath the open-sea deck. This is a geometry fixture, not a native fight.
const DT:=1.0/60.0
const WaterBlocks:=preload("res://maps/WaterBlocks.gd")
const Hull:=preload("res://maps/photoreal/CharterBoat.gd")
var g
var f
var p
var w
var checks:=0
var fails:=0

func _initialize():
	run.call_deferred()

func check(ok:bool,msg:String):
	checks+=1
	if not ok:
		fails+=1
		printerr("BOAT_TERMINAL_FAIL: ",msg)

func hold(code:Key,down:bool):
	var e:=InputEventKey.new()
	e.keycode=code
	e.physical_keycode=code
	e.pressed=down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func tap(code:Key):
	var e:=InputEventKey.new()
	e.keycode=code
	e.physical_keycode=code
	e.pressed=true
	root.push_input(e,true)
	e.pressed=false
	root.push_input(e,true)

func ticks(n:int):
	for i in n:
		await physics_frame
		g._physics_process(DT)

func fish_at()->Vector3:
	return f.bank_at+f.bank_away*f.gap

func wet(at:Vector3)->bool:
	return f._bank_water_at(at,p.eye.global_position.y,w,p.get_world_3d().direct_space_state)

func walk_to(to:Vector3,max_ticks:int)->float:
	var down:Dictionary={}
	var walked:=0.0
	for i in max_ticks:
		var delta:Vector3=to-p.global_position
		if Vector2(delta.x,delta.z).length()<.065: break
		var local:Vector3=p.global_basis.inverse()*delta
		var keys:Dictionary={KEY_D:local.x>.04,KEY_A:local.x<-.04,KEY_S:local.z>.04,KEY_W:local.z<-.04}
		for key in keys:
			if bool(down.get(key,false))!=keys[key]: hold(key,keys[key])
		down=keys
		var old:Vector3=p.global_position
		await ticks(1)
		walked+=p.global_position.distance_to(old)
		if not p.is_on_floor() or not p._supported_at(p.global_position,true): check(false,"unsupported land step")
	for key in down:
		if down[key]: hold(key,false)
	await ticks(5)
	return walked

## The port cases previously chose the opposite rail/stern and timed out.
## Start at a real walked port foot; retain the exact recorded fish centre.
func port_case(id:String,cm:float,center:Vector3,starts_dry:bool):
	f.cancel()
	await walk_to(Vector3(-1.76,1.04,5.85),180)
	check(p.is_on_floor() and p._supported_at(p.global_position,true),id+" actual port support")
	for i in f.catalog.size():
		if f.catalog[i].species_id==id:
			f.index=i
			break
	f.hooked_cm=cm
	f.start=p.eye.global_position
	f.target=Vector3(20,0,-15)
	f.hook=center
	f._bank_m=f._bank_from(w,p)
	f.phase="fight"
	f.state={"result":"caught","distance":.746,"tension":24.0,"fish":f.catalog[f.index],"stamina":0.0,"slack":0.0}
	f.stance=p.global_position
	f._native_to_bank(p,w)
	print("BOAT_TERMINAL port initial ",id," feet=",p.global_position," bank=",f.bank_at," fish=",fish_at())
	check(f.phase=="land" and f._sea_terminal_guiding,id+" nearest native terminal route")
	check(fish_at().distance_to(center)<.001,id+" preserves exact terminal fish")
	check(wet(f.bank_at) and f.bank_at.x< -2.25 and f._bank_reachable(p.global_position),id+" nearest actual port bank in reach")
	check(wet(fish_at())!=starts_dry,id+" expected original terminal wet/dry")
	var elapsed:=0.0
	var maximum:=0.0
	var dry_ticks:=0
	var invalid:=0
	var visible_under_hull:=0
	var net_while_dry:=0
	while elapsed<5.0 and not (wet(fish_at()) and f._within_hand(true)):
		var old:=fish_at()
		await ticks(1)
		elapsed+=DT
		maximum=maxf(maximum,fish_at().distance_to(old))
		if not wet(fish_at()):
			dry_ticks+=1
			if not f._sea_hull_at(fish_at(),p.eye.global_position.y,w,p): invalid+=1
			if g.landing.specimen!=null and g.landing.specimen.visible: visible_under_hull+=1
			tap(KEY_SPACE)
			if f.net_in>=0.0: net_while_dry+=1
	tap(KEY_SPACE)
	print("BOAT_TERMINAL port final ",id," seconds=",elapsed," max_step=",maximum," dry_ticks=",dry_ticks," invalid=",invalid," dry_visible=",visible_under_hull," dry_net=",net_while_dry," bank=",f.bank_at," fish=",fish_at()," gap=",f.gap)
	check(elapsed<=5.0 and f.net_in>=0.0 and wet(fish_at()),id+" wet SPACE accepted within 5 seconds without another step")
	check(maximum<=2.2*DT+.001 and invalid==0 and visible_under_hull==0 and net_while_dry==0,id+" continuous actual hull/water path, no warp or wrong net")
	check(dry_ticks>0,id+" actual hull crossing exercised")
	await ticks(2)
	var drawn:Node3D=g.landing.specimen
	check(drawn!=null and drawn.visible,id+" the fish shows while the net goes in")
	if drawn!=null:
		check(absf(drawn.global_position.y-w.swell_at(drawn.global_position.x,drawn.global_position.z))<.12,id+" it floats on the wave where it lies")
		# Where the line from the eye to the fish leaves the boat, it passes
		# over the capping (the fence that keeps one aboard is not seen).
		var turned:=Basis(Vector3.UP,-w.helm.yaw)
		var eye:Vector3=turned*p.eye.global_position
		var goal:Vector3=turned*drawn.global_position
		var part:=1.0
		if absf(goal.x)>Hull.HALF: part=minf(part,(Hull.HALF-eye.x*signf(goal.x))/absf(goal.x-eye.x))
		if goal.z>Hull.STERN: part=minf(part,(Hull.STERN-eye.z)/(goal.z-eye.z))
		var passes:=eye.lerp(goal,part)
		print("BOAT_TERMINAL port seen ",id," line over the side at ",passes.y," capping ",Hull.sheer(Hull.along(passes.z)))
		check(part<1.0 and passes.y>Hull.sheer(Hull.along(passes.z)),id+" and the boat's side does not hide it from the angler")
	if id=="chamdarangeo": await interrupt_native_net()

## The real scoop has started but a subsequent physics ray can no longer
## reach the fish. Reject this frame before it increments the scoop timer.
func interrupt_native_net():
	var caught:Array=[]
	var on_catch:=func(i,cm): caught.append([i,cm])
	f.landed.connect(on_catch)
	f._mood=60.
	f.kicking=false
	f.held=false
	await ticks(10)
	check(f.net_in>0.0 and f.netted<0.0 and f._sea_net_terminal_route,"native scoop underway before obstruction")
	var old:=fish_at()
	var blocker:=StaticBody3D.new()
	var shape:=CollisionShape3D.new()
	shape.shape=BoxShape3D.new()
	shape.shape.size=Vector3(.4,.4,.4)
	blocker.add_child(shape)
	blocker.position=Vector3(old.x,2.55,old.z)
	g.add_child(blocker)
	await physics_frame
	check(not wet(old),"subsequent real net ray obstructed")
	await ticks(1)
	check(f.net_in<0.0 and f.netted<0.0 and caught.is_empty(),"blocked scoop aborts before netted or catch")
	check(fish_at().distance_to(old)<.0001 and f._sea_terminal_guiding and not f._sea_terminal_path_valid,"abort preserves fish and rearms only native terminal")
	blocker.queue_free()
	await process_frame
	await physics_frame
	for i in 120:
		await ticks(1)
		if wet(fish_at()) and f._within_hand(true): break
	check(wet(fish_at()) and f._within_hand(true),"native retry genuinely wet and reachable")
	f._mood=60.
	f.kicking=false
	tap(KEY_SPACE)
	check(f.net_in>=0.0,"native real SPACE retry")
	var scoop:=0.0
	while f.net_in>=0.0 and scoop<2.0:
		await ticks(1)
		scoop+=DT
	print("BOAT_TERMINAL interrupted native retry scoop=",scoop," netted=",f.netted," catches=",caught.size())
	check(f.netted>=0.0 and scoop>=f.NET_S and scoop<=f.NET_S+DT+.001 and caught.is_empty(),"native valid scoop retains original timing before lift")
	f.landed.disconnect(on_catch)

## Exact seed1 port failure: the old WaterBlocks proxy was generated
## from the boat-following TravelSign rather than a BoatBody child.
func seed1_owned_proxy_fallback():
	f.cancel()
	await walk_to(Vector3(-1.760628,1.039295,5.848948),180)
	check(p.is_on_floor() and p._supported_at(p.global_position,true),"seed1 actual port support")
	var center:=Vector3(-.137141,0,6.62631)
	var reported_bank:=Vector3(-2.397024,0,6.485344)
	var probe:=Vector3(-.612906,0,6.596633)
	var eye:float=p.eye.global_position.y
	var space=p.get_world_3d().direct_space_state
	var ray:=PhysicsRayQueryParameters3D.create(Vector3(probe.x,eye+.4,probe.z),Vector3(probe.x,-.02,probe.z))
	var hit:Dictionary=space.intersect_ray(ray)
	var proxy=hit.get("collider")
	var src=instance_from_id(int(proxy.get_meta("boat_source_id",0))) if is_instance_valid(proxy) else null
	check(proxy is CollisionObject3D and proxy.get_parent()==w.blocks and proxy.collision_layer==w.blocks.LAYER and proxy.collision_mask==0,"seed1 actual line-only proxy")
	check(src is Node and is_instance_valid(w.get_node_or_null('TravelSign')) and w.get_node('TravelSign').is_ancestor_of(src) and WaterBlocks.boat_owns_collision(w,proxy),"actual generated proxy retains boat travel-sign owner")
	check(not wet(probe) and f._sea_hull_at(probe,eye,w,p),"owned proxy counts as hull, never nettable water")
	check(f._sea_terminal_segment(center,reported_bank,eye,w,p),"exact previously blocked 20-sample segment now valid")
	print("BOAT_TERMINAL seed1 proxy source=",str(src.get_path()) if src is Node else "missing"," actual feet=",p.global_position)

	# The right parent, layer, mask and copied source metadata are not
	# sufficient. This body was not created by the WaterBlocks registry.
	var forged:=StaticBody3D.new()
	forged.collision_layer=w.blocks.LAYER
	forged.collision_mask=0
	forged.set_meta("boat_source_id",proxy.get_meta("boat_source_id"))
	var forged_shape:=CollisionShape3D.new()
	forged_shape.shape=BoxShape3D.new()
	forged_shape.shape.size=Vector3(.18,.4,.18)
	forged.add_child(forged_shape)
	w.blocks.add_child(forged)
	forged.global_position=Vector3(probe.x,2.55,probe.z)
	await physics_frame
	check(not WaterBlocks.boat_owns_collision(w,forged) and not f._sea_hull_at(probe,eye,w,p),"copied valid boat metadata cannot confer hull ownership")
	check(not f._sea_terminal_segment(center,reported_bank,eye,w,p),"forged proxy blocks actual terminal path")
	forged.queue_free()
	await process_frame
	await physics_frame
	check(WaterBlocks.boat_owns_collision(w,proxy) and f._sea_terminal_segment(center,reported_bank,eye,w,p),"real registered proxy still allows actual hull path")

	# An unrelated object over the terminal centre blocks all possible
	# routes. Dry reach/SPACE stay false while the guide waits safely.
	var all_blocker:=StaticBody3D.new()
	var all_shape:=CollisionShape3D.new()
	all_shape.shape=BoxShape3D.new()
	all_shape.shape.size=Vector3(.3,.4,.3)
	all_blocker.add_child(all_shape)
	all_blocker.position=Vector3(center.x,2.55,center.z)
	g.add_child(all_blocker)
	await physics_frame
	for i in f.catalog.size():
		if f.catalog[i].species_id=="chamdarangeo": f.index=i; break
	f.hooked_cm=150.
	f.start=p.eye.global_position
	f.target=Vector3(20,0,-15)
	f.hook=center
	f._bank_m=f._bank_from(w,p)
	f.phase="fight"
	f.state={"result":"caught","distance":.746,"tension":24.0,"fish":f.catalog[f.index],"stamina":0.0,"slack":0.0}
	f.stance=p.global_position
	f._native_to_bank(p,w)
	check(f.phase=="land" and f._sea_terminal_guiding and not f._sea_terminal_path_valid and not f.in_reach,"seed1 all-blocked terminal has no dry reach")
	tap(KEY_SPACE)
	await ticks(5)
	check(fish_at().distance_to(center)<.001 and f.net_in<0.0 and f.netted<0.0 and not f.in_reach,"seed1 all-blocked no movement/net or dry cue")
	all_blocker.queue_free()
	await process_frame
	await physics_frame

	# Block only the nearest candidate's line with a real unowned
	# line-only proxy over the deck. It must not be mistaken for a boat
	# attachment or skipped; another compatible candidate should win.
	var raw:Vector3=f._sea_nearest_water(p.global_position,eye,w,p,center,f.POLE_M)
	var pieces:=maxi(1,ceili(center.distance_to(raw)/.12))
	var mid:=center.lerp(raw,float(pieces/2)/pieces)
	var unrelated:=StaticBody3D.new()
	unrelated.collision_layer=w.blocks.LAYER
	unrelated.collision_mask=0
	var narrow:=CollisionShape3D.new()
	narrow.shape=BoxShape3D.new()
	narrow.shape.size=Vector3(.16,.4,.16)
	unrelated.add_child(narrow)
	w.blocks.add_child(unrelated)
	unrelated.global_position=Vector3(mid.x,2.55,mid.z)
	await physics_frame
	check(not WaterBlocks.boat_owns_collision(w,unrelated) and not f._sea_hull_at(mid,eye,w,p),"unowned line-only proxy over hull is not boat")
	check(not f._sea_terminal_segment(center,raw,eye,w,p),"unowned proxy blocks nearest direct route")
	var alternative:Vector3=f._sea_terminal_anchor(p.global_position,eye,w,p,center)
	check(alternative.is_finite() and alternative.distance_to(raw)>.01 and wet(alternative) and f._sea_terminal_segment(center,alternative,eye,w,p),"next-nearest compatible wet candidate exists")
	print("BOAT_TERMINAL seed1 fallback raw=",raw," alternative=",alternative," raw_distance=",raw.distance_to(p.global_position)," alt_distance=",alternative.distance_to(p.global_position))
	var elapsed:=0.0
	var max_step:=0.0
	var dry_ticks:=0
	var invalid:=0
	var dry_reach:=0
	var dry_visible:=0
	while elapsed<5.0 and not (wet(fish_at()) and f._within_hand(true)):
		var old:=fish_at()
		await ticks(1)
		elapsed+=DT
		max_step=maxf(max_step,fish_at().distance_to(old))
		if not wet(fish_at()):
			dry_ticks+=1
			if not f._sea_hull_at(fish_at(),eye,w,p): invalid+=1
			if f.in_reach: dry_reach+=1
			if g.landing.specimen!=null and g.landing.specimen.visible: dry_visible+=1
			tap(KEY_SPACE)
			if f.net_in>=0.0: invalid+=1
	tap(KEY_SPACE)
	print("BOAT_TERMINAL seed1 fallback seconds=",elapsed," max_step=",max_step," dry_ticks=",dry_ticks," invalid=",invalid," dry_reach=",dry_reach," dry_visible=",dry_visible," bank=",f.bank_at," fish=",fish_at())
	check(elapsed<=5.0 and f.net_in>=0.0 and wet(fish_at()),"seed1 stationary fallback genuine wet SPACE within 5 seconds")
	check(max_step<=2.2*DT+.001 and dry_ticks>0 and invalid==0 and dry_reach==0 and dry_visible==0,"seed1 bounded hull-only path, no dry reach/net/visual")
	unrelated.queue_free()

func run():
	g=load("res://Lake.tscn").instantiate()
	root.add_child(g)
	await process_frame
	g.set_physics_process(false)
	check(g.travel("open_sea"),"actual open sea")
	g.menu("play")
	g.pointer.mode="drag"
	w=g.w
	p=g.p
	f=g.f
	await ticks(20)
	await walk_to(w.helm_ladder_at(),100)
	tap(KEY_E)
	check(g._helm_up,"actual E climb")
	tap(KEY_E)
	await ticks(20)
	check(not g._helm_up and p.is_on_floor() and p._supported_at(p.global_position,true),"actual supported ladder foot")
	for i in f.catalog.size():
		if f.catalog[i].species_id=="chamdarangeo":
			f.index=i
			break
	f.hooked_cm=129.6
	f.start=p.eye.global_position
	f.target=Vector3(20.0,0,-15.0)
	f._bank_m=f._bank_from(w,p)
	f.hook=Vector3(1.052501,0,3.974714)
	f.phase="fight"
	f.state={"result":"caught","distance":.746,"tension":24.0,"fish":f.catalog[f.index],"stamina":0.0,"slack":0.0}
	f.stance=p.global_position
	f._native_to_bank(p,w)
	print("BOAT_TERMINAL initial feet=",p.global_position," bank=",f.bank_at," fish=",fish_at()," gap=",f.gap)
	check(f.phase=="land" and f._sea_terminal_escape and not f.in_reach,"native terminal below real hull begins escape without reach cue")
	check(fish_at().distance_to(Vector3(1.052501,0,3.974714))<.001,"terminal fish is not warped to water")
	check(wet(f.bank_at) and not wet(fish_at()),"wet anchor and dry terminal fish")
	check(f._sea_hull_at(fish_at(),p.eye.global_position.y,w,p),"actual blocker is boat collision tree")

	# A ray hitting an unrelated body cannot use the hull exception.
	var blocker:=StaticBody3D.new()
	var shape:=CollisionShape3D.new()
	shape.shape=BoxShape3D.new()
	shape.shape.size=Vector3(.4,.4,.4)
	blocker.add_child(shape)
	blocker.position=Vector3(fish_at().x,2.55,fish_at().z)
	g.add_child(blocker)
	await physics_frame
	var blocked:Vector3=fish_at()
	check(not f._sea_hull_at(blocked,p.eye.global_position.y,w,p),"nonboat collision never qualifies")
	await ticks(1)
	check(fish_at().distance_to(blocked)<.0001,"no escape through unrelated obstruction")
	blocker.queue_free()
	await process_frame
	await physics_frame

	var elapsed:=0.0
	var max_step:=0.0
	var dry_ticks:=0
	var bad_visibility:=0
	var bad_net:=0
	var monotone:=true
	f.held=false
	while f._sea_terminal_escape and elapsed<3.0:
		tap(KEY_SPACE)
		if f.net_in>=0.0: bad_net+=1
		var old:Vector3=fish_at()
		var old_gap:float=f.gap
		await ticks(1)
		elapsed+=DT
		max_step=maxf(max_step,fish_at().distance_to(old))
		monotone=monotone and f.gap<=old_gap+.0001
		if not wet(fish_at()):
			dry_ticks+=1
			if (g.landing.specimen!=null and g.landing.specimen.visible) or g.landing.net.visible or g.gear.line.visible or g.gear.leader_line.visible or g.gear.leader_fuzz.visible or g.gear.wire_line.visible or (g.gear._hook_rig!=null and g.gear._hook_rig.visible): bad_visibility+=1
			if f.net_in>=0.0: bad_net+=1
	print("BOAT_TERMINAL escape seconds=",elapsed," max_step=",max_step," dry_ticks=",dry_ticks," bad_visibility=",bad_visibility," bad_net=",bad_net," remaining_gap=",f.gap)
	check(not f._sea_terminal_escape and wet(fish_at()),"automatic bounded escape reaches actual water")
	check(elapsed<=2.5 and max_step<=2.2*DT+.001 and monotone,"monotone bounded escape, no winding or teleport")
	check(dry_ticks>0 and bad_visibility==0 and bad_net==0,"no visible fish or net while truly under hull")
	# The same terminal fish now follows the ordinary wet route to the side.
	var walked:=await walk_to(Vector3(.85,1.04,6.0),100)
	var extra:=await walk_to(Vector3(1.17,1.04,6.0),60)
	var wait:=0.0
	f.held=true
	f.bail_open=false
	var legitimate_after:=true
	while not f._within_hand(true) and wait<5.0:
		await ticks(1)
		wait+=DT
		legitimate_after=legitimate_after and wet(f.bank_at) and (wet(fish_at()) or f._sea_hull_at(fish_at(),p.eye.global_position.y,w,p))
	f.held=false
	print("BOAT_TERMINAL final walk=",walked," extra=",extra," wait=",wait," bank=",f.bank_at," fish=",fish_at()," gap=",f.gap)
	check(p.is_on_floor() and p._supported_at(p.global_position,true),"actual supported final feet")
	check(legitimate_after and wet(f.bank_at) and wet(fish_at()) and not f._sea_terminal_escape,"relocated native route crosses only real hull or water")
	tap(KEY_SPACE)
	check(f.net_in>=0.0,"actual SPACE accepted only in wet reach")

	# Unrelated open-sea dry collision, with no boat overlap. This is a
	# visual fixture, not a second fight/landing. Do not hide it by the new
	# hull-only guard; other visual policies are unchanged.
	f.net_in=-1.0
	f.bank_at=Vector3(5.0,0,3.0)
	f.gap=0.0
	f.bob=f.bank_at
	f.hook=f.bob
	var other:=StaticBody3D.new()
	var other_shape:=CollisionShape3D.new()
	other_shape.shape=BoxShape3D.new()
	other_shape.shape.size=Vector3(.4,.4,.4)
	other.add_child(other_shape)
	other.position=Vector3(f.bank_at.x,2.55,f.bank_at.z)
	g.add_child(other)
	await physics_frame
	check(not wet(fish_at()) and not f._sea_hull_at(fish_at(),p.eye.global_position.y,w,p),"unrelated visual ray is not hull")
	g.landing.follow(DT)
	check(g.landing.specimen!=null and g.landing.specimen.visible,"nonboat dry visual remains unchanged")
	other.queue_free()
	await process_frame
	await physics_frame
	await port_case("chamdarangeo",129.6,Vector3(.021267,0,4.208289),true)
	await port_case("dotsaechi",160.0,Vector3(-.7477,0,8.0466),false)
	await seed1_owned_proxy_fallback()
	print("BOAT_TERMINAL_WATER: %d checks, %d failures" % [checks,fails])
	g.queue_free()
	await process_frame
	await let_sounds_go()
	quit(1 if fails else 0)
