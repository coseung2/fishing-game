extends "res://tools/CheckedTree.gd"
## CI: (?m)^BOAT_REMOOR: [1-9]\d* checks, 0 failures$
## Ordinary bank geometry only (not the native terminal route). The same fish stays in logical water as the real
## Walker walks to stern, port and starboard on the deck; no simulated fight
## outcome or visual lip is used to claim a catch.
const DT:=1./60.
var g
var f
var p
var w
var checks:=0
var measuring:=false
var walk_m:=0.0
var dry_ticks:=0
var supports_lost:=0
var max_bank_step:=0.0
var measured_ticks:=0
var fails:=0
func _initialize():
	run.call_deferred()
func check(ok:bool, msg:String):
	checks+=1
	if not ok: fails+=1
	print("BOAT_REMOOR ", "PASS " if ok else "FAIL ",msg)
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
		var old_feet:Vector3=p.global_position if measuring else Vector3.ZERO
		var old_bank:Vector3=f.bank_at if measuring else Vector3.ZERO
		g._physics_process(DT)
		if measuring:
			measured_ticks+=1
			walk_m+=p.global_position.distance_to(old_feet)
			max_bank_step=maxf(max_bank_step,f.bank_at.distance_to(old_bank))
			if not p.is_on_floor() or not p._supported_at(p.global_position,true): supports_lost+=1
			if not clear_water(): dry_ticks+=1
func log_point(label:String):
	var feet:Vector3=p.global_position
	var fish:Vector3=f.bank_at+f.bank_away*f.gap
	var planar:=Vector2(fish.x-feet.x,fish.z-feet.z).length()
	var direct:=Vector2(planar,feet.y+.85-fish.y).length()
	print("BOAT_REMOOR HOOK ",label," hook=",f.hook," hook_water=",f._bank_water_at(f.hook,p.eye.global_position.y,w,p.get_world_3d().direct_space_state)," bank_water=",f._bank_water_at(f.bank_at,p.eye.global_position.y,w,p.get_world_3d().direct_space_state))
	print("BOAT_REMOOR ",label," feet=",feet," floor=",p.is_on_floor()," support=",p._supported_at(feet,true)," bank=",f.bank_at," fish=",fish," gap=",f.gap," planar=",planar," direct=",direct," reachable=",f._bank_reachable(feet)," within=",f._within_hand(true)," water=",f._bank_water_at(fish,p.eye.global_position.y,w,p.get_world_3d().direct_space_state))

func walk_to(to:Vector3,max_ticks:int, planted:bool)->void:
	var down:Dictionary={}
	for i in max_ticks:
		var delta:Vector3=to-p.global_position
		if Vector2(delta.x,delta.z).length()<.065: break
		var local:Vector3=p.global_basis.inverse()*delta
		var keys:Dictionary={KEY_D:local.x>.04,KEY_A:local.x<-.04,KEY_S:local.z>.04,KEY_W:local.z<-.04}
		for key in keys:
			if bool(down.get(key,false))!=keys[key]: hold(key,keys[key])
		down=keys
		await ticks(1)
		if not p.is_on_floor() or not p._supported_at(p.global_position,true):
			print("BOAT_REMOOR unsupported tick ",i," ",p.global_position," planted=",planted)
	for key in down:
		if down[key]: hold(key,false)
	await ticks(5)

func clear_water()->bool:
	var eye:float=p.eye.global_position.y
	var space=p.get_world_3d().direct_space_state
	return f._bank_water_at(f.bank_at,eye,w,space) and f._bank_water_at(f.bank_at+f.bank_away*f.gap,eye,w,space)

func fixture(label:String,goal:Vector3,fish:Vector3):
	f.cancel()
	await walk_to(w.helm_ladder_at(),140,false)
	tap(KEY_E)
	check(g._helm_up,label+" E climb")
	tap(KEY_E)
	await ticks(12)
	check(p.is_on_floor() and p._supported_at(p.global_position,true),label+" ladder support")
	for i in f.catalog.size():
		if f.catalog[i].species_id=="busiri": f.index=i; break
	f.hooked_cm=110.
	f.start=p.eye.global_position
	var dir:Vector3=(fish-p.global_position)*Vector3(1,0,1)
	f.target=p.global_position+dir.normalized()*30.
	f.target.y=0.
	f._bank_m=f._bank_from(w,p)
	f.hook=p.global_position+dir.normalized()*f._bank_m
	f.hook.y=0.
	f.phase="fight"
	f.state={"result":"caught","distance":f._bank_m,"tension":24.0,"fish":f.catalog[f.index],"stamina":0.0,"slack":0.0}
	f.stance=p.global_position
	f._to_bank(p,w)
	check(f.phase=="land",label+" terminal fixture enters land")
	log_point(label+" initial")
	walk_m=0.0
	dry_ticks=0
	supports_lost=0
	max_bank_step=0.0
	measured_ticks=0
	measuring=true
	var terminal:Vector3=p.global_position
	await walk_to(goal,170,true)
	var first_walk:=walk_m
	var first_ticks:=measured_ticks
	if label=="starboard":
		# The opposite rail is farther than 2 m from the original ladder.
		# Once on that side, walk the remaining real supported short step.
		await walk_to(Vector3(1.17,1.04,6.00),70,true)
	var extra_walk:=walk_m-first_walk
	var walking_ticks:=measured_ticks
	f.held=true
	f.bail_open=false
	for i in 180:
		await ticks(1)
		if f._within_hand(true) and f.raised<.05 and clear_water(): break
	f.held=false
	log_point(label+" final")
	print("BOAT_REMOOR ",label," localfeet=",Basis(Vector3.UP,-w.helm.yaw)*p.global_position," localbank=",Basis(Vector3.UP,-w.helm.yaw)*f.bank_at)
	check(p.is_on_floor() and p._supported_at(p.global_position,true),label+" supported")
	measuring=false
	print("BOAT_REMOOR metrics ",label," walk_m=",walk_m," first_walk=",first_walk," additional=",extra_walk," direct=",p.global_position.distance_to(terminal)," dry_ticks=",dry_ticks," unsupported=",supports_lost," max_bank_step=",max_bank_step," first_seconds=",first_ticks*DT," walking_seconds=",walking_ticks*DT," wait_seconds=",(measured_ticks-walking_ticks)*DT)
	check(first_walk<=2.05 and extra_walk<=2.0,label+" first move and additional eligible net approach bounded")
	check(dry_ticks==0 and supports_lost==0,label+" continuous supported feet and logical water")
	check(max_bank_step<=2.2*DT+.001,label+" no bank teleport")
	check(clear_water(),label+" actual bank/fish ray clear")
	var local:Vector3=Basis(Vector3.UP,-w.helm.yaw)*f.bank_at
	check((label=="stern" and local.z>7.4) or (label=="port" and local.x< -2.25) or (label=="starboard" and local.x>2.25),label+" correct rail water")
	tap(KEY_SPACE)
	check(f.net_in>=0.,label+" real SPACE accepted")
	f.cancel()
	await ticks(3)

func run():
	g=load("res://Lake.tscn").instantiate()
	root.add_child(g)
	await process_frame
	g.set_physics_process(false)
	check(g.travel("open_sea"),"Lake.travel open_sea")
	g.menu("play")
	g.pointer.mode="drag"
	w=g.w
	p=g.p
	f=g.f
	await ticks(20)
	await fixture("stern",Vector3(-.05,1.04,6.90),Vector3(.6,0,9.0))
	await fixture("port",Vector3(-1.65,1.04,6.35),Vector3(-3.5,0,6.2))
	await fixture("starboard",Vector3(.85,1.04,6.00),Vector3(3.5,0,6.2))
	print("BOAT_REMOOR: %d checks, %d failures" % [checks,fails])
	g.queue_free()
	await process_frame
	await let_sounds_go()
	quit(1 if fails else 0)
