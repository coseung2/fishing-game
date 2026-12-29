extends "res://tools/CheckedTree.gd"
## CI: (?m)^BOAT_NET_WATER: [1-9]\d* checks, 0 failures$
## A terminal geometry fixture, not a complete native fight. Uses the real
## Lake/Walker/boat/Angling input and collision paths on the stern deck.
const DT:=1./60.
var g
var f
var p
var w
var checks:=0
var fails:=0
func _initialize():
	run.call_deferred()
func check(ok:bool, msg:String):
	checks+=1
	if not ok: fails+=1
	print("BOAT_NET_WATER ", "PASS " if ok else "FAIL ",msg)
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
func log_point(label:String):
	var feet:Vector3=p.global_position
	var fish:Vector3=f.bank_at+f.bank_away*f.gap
	var planar:=Vector2(fish.x-feet.x,fish.z-feet.z).length()
	var direct:=Vector2(planar,feet.y+.85-fish.y).length()
	print("BOAT_NET_WATER HOOK ",label," hook=",f.hook," hook_water=",f._bank_water_at(f.hook,p.eye.global_position.y,w,p.get_world_3d().direct_space_state)," bank_water=",f._bank_water_at(f.bank_at,p.eye.global_position.y,w,p.get_world_3d().direct_space_state))
	print("BOAT_NET_WATER ",label," feet=",feet," floor=",p.is_on_floor()," support=",p._supported_at(feet,true)," bank=",f.bank_at," fish=",fish," gap=",f.gap," planar=",planar," direct=",direct," reachable=",f._bank_reachable(feet)," within=",f._within_hand(true)," water=",f._bank_water_at(fish,p.eye.global_position.y,w,p.get_world_3d().direct_space_state))
func run():
	g=load("res://Lake.tscn").instantiate()
	root.add_child(g)
	await process_frame
	g.set_physics_process(false)
	check(g.travel("open_sea"),"actual Lake.travel open_sea")
	g.menu("play")
	g.pointer.mode="drag"
	w=g.w
	p=g.p
	f=g.f
	await ticks(20)
	print("BOAT_NET_WATER spawn ",p.global_position," yaw=",p.rotation.y," ladder=",w.helm_ladder_at())
	# Idle approach from spawn towards ladder; input injected through actual Walker.
	hold(KEY_D,true)
	await ticks(23)
	hold(KEY_D,false)
	hold(KEY_S,true)
	await ticks(15)
	hold(KEY_S,false)
	await ticks(6)
	print("BOAT_NET_WATER approached ",p.global_position," near=",w.helm_ladder_near(p.global_position))
	tap(KEY_E)
	check(g._helm_up,"real E climb")
	tap(KEY_E)
	check(not g._helm_up and p.global_position.distance_to(w.helm_ladder_at())<.05,"real E down at ladder")
	await ticks(25)
	check(p.is_on_floor() and p._supported_at(p.global_position,true),"ladder floor support")
	# Terminal geometry fixture only: no solver/real catch asserted.
	for i in f.catalog.size():
		if f.catalog[i].species_id=="busiri": f.index=i; break
	f.hooked_cm=110.
	check(f.needs_net(),"110cm busiri requires net")
	f.start=p.eye.global_position
	f.target=Vector3(p.global_position.x,0,p.global_position.z+30.)
	f._bank_m=f._bank_from(w,p)
	f.hook=Vector3(p.global_position.x,0,p.global_position.z+f._bank_m)
	f.phase="fight"
	f.state={"result":"caught","distance":f._bank_m,"tension":24.0,"fish":f.catalog[f.index],"stamina":0.0,"slack":0.0}
	f.stance=p.global_position
	print("BOAT_NET_WATER fixture native terminal geometry bank_m=",f._bank_m," hook=",f.hook)
	f._to_bank(p,w)
	check(f.phase=="land","existing ordinary bank enters land from ladder")
	log_point("ladder")
	tap(KEY_SPACE)
	check(f.net_in<0.0,"actual SPACE rejected at ladder")
	# Independent dry-input fixture: preserve the actual supported feet
	# and all distance predicates, but put the logical fish under the deck.
	# The former continuous remoor bug produced this very class of state.
	var saved_bank:Vector3=f.bank_at
	var saved_gap:float=f.gap
	var saved_reach:bool=f.in_reach
	f.bank_at=p.global_position+Vector3.BACK*f.BANK_M
	f.bank_at.y=0.0
	f.gap=0.0
	f.in_reach=true
	check(f._within_hand(true),"dry fixture still passes the distance gate")
	check(not f._bank_water_at(f.bank_at,p.eye.global_position.y,w,p.get_world_3d().direct_space_state),"dry fixture actual hull ray blocked")
	tap(KEY_SPACE)
	check(f.net_in<0.0,"real SPACE rejects reachable dry hull shortcut")
	f.use_net()
	check(f.net_in<0.0,"attached no-argument caller cannot bypass water")
	f.net_in=-1.0
	f.bank_at=saved_bank
	f.gap=saved_gap
	f.in_reach=saved_reach
	# Actual planted land-phase steps sternward. No position assignment.
	hold(KEY_S,true)
	for i in 80:
		await ticks(1)
		if i%10==9: log_point("step "+str(i+1))
		if f._within_hand(true) and f._bank_water_at(f.bank_at+f.bank_away*f.gap,p.eye.global_position.y,w,p.get_world_3d().direct_space_state): break
	hold(KEY_S,false)
	await ticks(3)
	log_point("stern end")
	hold(KEY_D,true)
	for i in 55:
		await ticks(1)
		if i%10==9: log_point("port "+str(i+1))
		if f._within_hand(true) and f._bank_water_at(f.bank_at+f.bank_away*f.gap,p.eye.global_position.y,w,p.get_world_3d().direct_space_state): break
	hold(KEY_D,false)
	await ticks(3)
	log_point("port end")
	check(p.is_on_floor() and p._supported_at(p.global_position,true),"stern supported")
	# Wind via actual mouse state in solver while at stern. Avoid forced net readiness.
	f.held=true
	f.bail_open=false
	for i in 180:
		await ticks(1)
		if f._within_hand(true) and f.raised<.05: break
	f.held=false
	log_point("wind end")
	check(f._bank_water_at(f.bank_at+f.bank_away*f.gap,p.eye.global_position.y,w,p.get_world_3d().direct_space_state),"actual ray-clear water at net point")
	check(f._bank_water_at(f.bank_at,p.eye.global_position.y,w,p.get_world_3d().direct_space_state),"actual ray-clear bank")
	tap(KEY_SPACE)
	check(f.net_in>=0.0,"actual SPACE accepted inside existing reach")
	# Ordinary sea rod: an obstacle arrives after SPACE, without granting
	# the native terminal route's hull crossing permission.
	f._mood=60.
	f.kicking=false
	await ticks(10)
	check(f.net_in>0.0 and f.netted<0.0 and not f._sea_net_terminal_route,"ordinary scoop underway")
	var old:Vector3=f.bank_at+f.bank_away*f.gap
	var blocker:=StaticBody3D.new()
	var shape:=CollisionShape3D.new()
	shape.shape=BoxShape3D.new()
	shape.shape.size=Vector3(.4,.4,.4)
	blocker.add_child(shape)
	blocker.position=Vector3(old.x,2.55,old.z)
	g.add_child(blocker)
	await physics_frame
	check(not f._bank_water_at(old,p.eye.global_position.y,w,p.get_world_3d().direct_space_state),"ordinary subsequent net ray obstructed")
	await ticks(1)
	check(f.net_in<0.0 and f.netted<0.0 and f.phase=="land","ordinary blocked scoop aborted")
	check((f.bank_at+f.bank_away*f.gap).distance_to(old)<.0001 and not f._sea_terminal_guiding and not f._sea_terminal_active,"ordinary abort neither moves fish nor grants native crossing")
	blocker.queue_free()
	await process_frame
	await physics_frame
	await ticks(3)
	check(f._within_hand(true) and f._bank_water_at(f.bank_at+f.bank_away*f.gap,p.eye.global_position.y,w,p.get_world_3d().direct_space_state),"ordinary retry wet and reachable")
	tap(KEY_SPACE)
	check(f.net_in>=0.0,"ordinary valid real SPACE retry")
	var scoop:=0.0
	while f.net_in>=0.0 and scoop<2.0:
		await ticks(1)
		scoop+=DT
	print("BOAT_NET_WATER interrupted ordinary retry scoop=",scoop," netted=",f.netted)
	check(f.netted>=0.0 and scoop>=f.NET_S and scoop<=f.NET_S+DT+.001,"ordinary valid scoop keeps original timing")
	print("BOAT_NET_WATER: %d checks, %d failures" % [checks,fails])
	g.queue_free()
	await process_frame
	await let_sounds_go()
	quit(1 if fails else 0)
