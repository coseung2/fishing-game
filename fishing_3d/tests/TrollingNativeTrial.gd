extends "res://tools/CheckedTree.gd"
## CI: (?m)^TROLLING_NATIVE_TRIAL: [1-9]\d* checks, 0 failures$
## A real OpenSea trolling take: the fixture chooses a generated feeding school
## and a safe boat pose, but does not assign bite phase, fish index or length.
## Two RNG draws in Camp._troll_tick choose the take and species. Number key,
## latch/release/fresh LMB, wheel and Q are delivered through Lake input.
## Default headless CI verifies the ordinary Classic fallback. ++ --rust-fight
## requires an actual ABI3 extension; ++ --expect-abi2 --rust-fight requires ABI2
## and its Classic trolling fallback. ++ --long-bluefin is an additional bounded
## live fight diagnostic, not part of default CI.
const LakeScene:=preload("res://Lake.tscn")
const Troll:=preload("res://scripts/fishing/Troll.gd")
const Helm:=preload("res://scripts/fishing/Helm.gd")
const Boils:=preload("res://scripts/fishing/Boils.gd")
const Native:=preload("res://scripts/fishing/RustTug.gd")
const Size:=preload("res://scripts/data/SizeClass.gd")
const Wear:=preload("res://scripts/fishing/TackleWear.gd")
const Admission:=preload("res://scripts/shop/ShopWalletAdmission.gd")
const Wallet:=preload("res://scripts/shop/ShopWallet.gd")
const DT:=1.0/60.0
const TARGETS:=["chamdarangeo","dotsaechi"]
const OFFSHORE:=Vector3i(5,4,3)
var g
var f
var w
var camp
var checks:=0
var failures:=0
var landings:=0
var mode:="CLASSIC_FALLBACK"
var native_expected:=false
var current_slot:=0
var strike_context:Dictionary={}
var strike_eye:=Vector3.ZERO
var strike_target:=Vector3.ZERO

func _initialize()->void:
	run.call_deferred()

func check(ok:bool,what:String)->bool:
	checks+=1
	if not ok:
		failures+=1
		printerr("TROLLING_NATIVE_FAIL: ",what)
	return ok

func key(code:Key,down:bool)->void:
	var e:=InputEventKey.new()
	e.keycode=code
	e.physical_keycode=code
	e.pressed=down
	root.push_input(e,true)

func tap(code:Key)->void:
	key(code,true)
	key(code,false)

func physical_key(code:Key,down:bool)->void:
	var e:=InputEventKey.new()
	e.keycode=code
	e.physical_keycode=code
	e.pressed=down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func mouse(down:bool,button:=MOUSE_BUTTON_LEFT)->void:
	var e:=InputEventMouseButton.new()
	e.button_index=button
	e.pressed=down
	e.position=Vector2(root.size)*.5
	e.global_position=e.position
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if down and button==MOUSE_BUTTON_LEFT else 0
	root.push_input(e,true)

func slot(n:int)->void:
	camp.settle_hands()
	tap(KEY_1+n)
	camp.settle_hands()

func ticks(n:int)->void:
	for i in n:
		await physics_frame
		g._physics_process(DT)

func row_id()->String:
	return str(f.catalog[f.index].species_id) if f.index>=0 and f.index<f.catalog.size() else ""

func prepare(protected:=false)->void:
	var folder:="user://trolling-native-"+Crypto.new().generate_random_bytes(8).hex_encode()
	check(DirAccess.make_dir_absolute(folder)==OK,"unique disposable user profile")
	g=LakeScene.instantiate()
	g.save_path=folder.path_join("catches.json")
	g.aquarium_save_path=folder.path_join("decor.json")
	# A previous ordinary catch loaded by the real save reader makes this an
	# experienced-angler fixture. It is not the new catch or a reward receipt.
	var prior:=FileAccess.open(g.save_path,FileAccess.WRITE)
	prior.store_string('[{"id":0,"cm":20.0,"grams":100,"place":"release"}]')
	prior.close()
	if protected:
		var admission:=Admission.new(folder,true)
		var established:Dictionary=admission.establish()
		check(established.get("status")==Admission.READY,"establish actual disposable protected wallet")
		check(g.configure_shop_profile(func()->bool: return true,folder),"disposable protected profile")
	root.add_child(g)
	g.set_physics_process(false)
	await process_frame
	check(g.travel("open_sea"),"real Lake travels to open sea")
	g.menu("play")
	g.pointer.mode="locked"
	f=g.f
	w=g.w
	camp=g.camp
	f.landed.connect(func(_i,_cm):landings+=1)
	check(not g.needs_lesson(),"loaded prior-experience fixture")
	# Test fixture funding is not a catch or a reward. Purchase and equip
	# through the actual ownership API, never assign equipped grade state.
	if not protected:
		check(f.purse.earn(3000),"fixture funds")
		check(f.purse.buy_hook(16)=="","buy real 16 hook")
		check(f.purse.buy_gear(&"line",5)=="" and f.purse.buy_gear(&"rod",4)=="" and f.purse.buy_gear(&"reel",3)=="","buy real offshore grades")
		check(f.set_hook(16) and f.set_gear_stages(5,4,3),"equip owned offshore grades")

func cleanup()->void:
	g.queue_free()
	await process_frame
	await process_frame

func mount(n:int)->bool:
	f.cancel()
	camp.gather()
	# A different idle hand is stowed, not implicitly mounted on the stern.
	if camp.hand>=0 and camp.hand!=n:f.set_rig("float")
	if camp.hand!=n: slot(n)
	if not check(camp.hand==n,"selected hand slot %d"%n):return false
	if f.purse!=null:
		check(f.set_hook(16) and f.set_gear_stages(5,4,3),"selected slot legal offshore equipment")
	if not check(f.set_rig("lure") and f.casts_lure(),"actual lure rig"):return false
	f.bail_open=true
	slot(n)
	current_slot=n
	return check(camp.hand==-1 and camp.trolls[n]!=null and camp.casts[n].phase=="wait","actual number mounts slot %d"%n)

## A deterministic, generated feeding school with the lure on its front
## edge and the boat clear of the obstacles. Boat pose and steady throttle
## are environmental fixtures; all bite/strike state comes from game code.
func locate_school(great:bool,pay_out:=true)->bool:
	var tr=camp.trolls[current_slot]
	var school:Dictionary={}
	var boat:=Vector2.ZERO
	var desired_out:=Troll.line_at(5.5) if pay_out else Troll.PAY*DT
	var heading:=Vector2(0,-1)
	for day in range(1,25):
		for one:Dictionary in Boils.plan(w,day):
			if bool(one.great)!=great:continue
			var s:=Boils.state(one,one.half)
			if s.stage!=Boils.FEEDING:continue
			var lure:Vector2=s.at+s.way*(float(s.wide)+4.)
			var candidate:=lure+heading*(Troll.STERN+desired_out)
			if candidate.length()>w.EDGE_M-100. or w.sea_blocked(candidate.x,candidate.y) or w.sea_blocked(lure.x,lure.y):continue
			if candidate.distance_to(s.at)<float(s.wide)+2.:continue
			var clear:=true
			for obstacle:Array in w._obstacles():
				if candidate.distance_to(obstacle[0])<float(obstacle[1])+Helm.BOAT_R+20.:
					clear=false
					break
			if not clear:continue
			school=s
			school["one"]=one
			boat=candidate
			break
		if not school.is_empty():break
	if not check(not school.is_empty(),"generated feasible feeding school"):return false
	w.helm_place(boat,0.)
	w.helm.throttle=5.5/Helm.AHEAD_KN
	w.helm.speed=5.5*Helm.KNOT
	# Pay line out via the real Camp tick, without a premature take. A fixed
	# separate seed is selected to reject the next 360 take rolls.
	var safe_seed:=1
	while true:
		var dice:=RandomNumberGenerator.new()
		dice.seed=safe_seed
		var safe:=true
		for i in 360:
			if dice.randf()<Troll.OPEN_RATE*Troll.EDGE_MULT*DT:
				safe=false
				break
		if safe:break
		safe_seed+=1
	tr.rng.seed=safe_seed
	f.boils.now=school
	if pay_out:
		for i in 360:
			camp._troll_tick(current_slot,DT)
		if not check(camp.casts[current_slot].phase=="wait" and absf(tr.out-desired_out)<.01,"line actually paid out at 5.5 kn"):return false
		var conditions:Dictionary=camp.troll_boil(current_slot)
		check((str(conditions.get("boil","")).begins_with("great ")==great),"actual lure feeding condition")
	else:
		check(is_zero_approx(tr.out),"early mounted lure has not paid out")
	# Put player at helm ladder fixture, climb via real E. This is not a
	# claim that the fixture navigated to the feeding school.
	g.p.position=w.helm_ladder_at()
	g.p.velocity=Vector3.ZERO
	tap(KEY_E)
	check(g._helm_up,"actual E climbs to helm")
	return true

func weighted_index(odds:Array,roll:float)->int:
	var total:=0.
	for weight in odds:total+=maxf(0.,float(weight))
	var value:=roll*total
	for i in odds.size():
		value-=maxf(0.,float(odds[i]))
		if value<0.:return i
	return -1

func take_species(id:String)->bool:
	var tr=camp.trolls[current_slot]
	# Compute the exact next lure location without mutating the actual Troll.
	var next_out:=move_toward(float(tr.out),Troll.line_at(w.boat_knots()),Troll.PAY*DT)
	var next_at:Vector2=w.boat_at()-w.boat_forward()*(Troll.STERN+next_out)
	var sea:Dictionary=f.boils.trailed(Vector3(next_at.x,0,next_at.y),str(f.Rigs.info("lure").column),str(f.bite_conditions.get("time","day")))
	var odds:Array=camp._troll_odds(current_slot,sea)
	var threshold:=Troll.take_rate(w.boat_knots(),w.boat_at(),f.boils.now)*DT
	var chosen:=0
	if not check(threshold>0.,"positive actual take rate"):return false
	var dice:=RandomNumberGenerator.new()
	for n in range(1,2000000):
		dice.seed=n
		if dice.randf()>=threshold:continue
		var idx:=weighted_index(odds,dice.randf())
		if idx>=0 and str(f.catalog[idx].species_id)==id:
			chosen=n
			break
	if not check(chosen>0,"real take/weighted species seed "+id):return false
	tr.rng.seed=chosen
	camp._troll_tick(current_slot,DT)
	var cast=camp.casts[current_slot]
	print("TROLL_TAKE species=",id," seed=",chosen," rate=",threshold," sea=",tr.at," lure_depth=",tr.depth," boil=",cast.kept.get("troll_boil"))
	return check(cast.phase=="bite" and str(f.catalog[cast.kept.index].species_id)==id,"actual _troll_tick minted selected species "+id)

func start(id:String,n:=0,great:=true,pay_out:=true)->bool:
	if not mount(n):return false
	if not locate_school(great,pay_out):return false
	return take_species(id)

func pickup()->bool:
	slot(current_slot)
	return check(camp.hand==current_slot and not g._helm_up and f.phase=="bite","actual number take, deck disembark")

func strike(size_ratio:=0.0,expect_fight:=true)->bool:
	var idx:int=f.index
	check(f.cast_depth_m==0.,"pre-strike ordinary float depth remains zero")
	mouse(true)
	await ticks(4)
	var latched:=check(f.phase=="bite" and f.index==idx and not f.bail_open and not f.held and not f.tech.winding,"first held LMB only latches")
	mouse(false)
	# A seed for the ordinary size/appearance/fight draw, no forced length.
	var strike_seed:=4748
	if size_ratio>0.:
		var cm:float=f.catalog[idx].nominal_cm
		for n in range(1,10000):
			seed(n)
			var natural:=Size.length_for(idx,randf())
			if absf(natural/cm-size_ratio)<.007:
				strike_seed=n
				break
	strike_context=f._troll_native_context(w)
	strike_eye=g.p.eye.global_position
	strike_target=f.target
	check(w.boat_knots()>0.,"still moving at the fresh strike")
	print("TROLL_STRIKE_INPUT species=",str(f.catalog[idx].species_id)," rng_seed=",strike_seed," wanted_size_ratio=",size_ratio," knots=",w.boat_knots())
	seed(strike_seed)
	mouse(true)
	mouse(false)
	if not expect_fight:
		return latched and check(f.phase=="idle" and not f.native_fight() and f.wear_slot==-1,"fresh LMB refuses broken native tackle")
	return latched and check(f.phase=="fight" and f.index==idx and f.hooked_cm>0.,"fresh LMB actual strike")

func verify_route(id:String,expected:bool)->void:
	if not await strike():return
	check(row_id()==id,"same species after input strike")
	check(f.native_fight()==expected,"correct solver "+id+" expected="+str(expected))
	check(f._troll_handoff.is_empty(),"strike consumes handoff once")
	if not expected:
		check(f.cast_depth_m==0. and f.tug==null,"Classic ordinary depth unchanged, no native core")
		return
	var t=f.tug
	check(t.core.abi_version()==3 and t.gear_stages==OFFSHORE and t.capacity_m==250.,"actual ABI3 frozen offshore snapshot")
	check(t.weight>0. and is_equal_approx(t.weight,float(f.catalog[f.index].grams_per_cm3)*pow(f.hooked_cm,3.)*.001),"actual catalog mass")
	check(t.depth_max>t.fz and t.fz>0. and t.line>0. and t.remaining_m>0. and f.wear_slot==current_slot,"actual water depth/lure start/line and slot")
	if check(not strike_context.is_empty(),"actual strike proof before latch consumption"):
		var cast_m:=Vector2(strike_target.x-strike_eye.x,strike_target.z-strike_eye.z).length()
		var away:=Vector3(strike_target.x-strike_eye.x,0.,strike_target.z-strike_eye.z).normalized()
		var moved:Vector3=g.p.global_position-strike_eye
		var feet:=Vector2(moved.dot(away.cross(Vector3.UP)),moved.dot(away))
		var at:=Vector3(-feet.x,-float(strike_context.lure_depth_m),feet.y-cast_m)
		check(is_equal_approx(t.depth_max,float(strike_context.water_depth_m)) and is_equal_approx(f.cast_depth_m,t.depth_max) and is_equal_approx(t.fz,float(strike_context.lure_depth_m)),"exact captured water column and initial lure depth")
		check(is_equal_approx(t.fy,cast_m) and is_equal_approx(f._tug_cast_m,cast_m) and is_equal_approx(t.line,Native.initial_line_m(at)),"exact real strike planar distance and straight initial line")
		check(f._cast_loadout==strike_context.loadout and t.gear_stages==strike_context.gear_stages,"actual frozen loadout/stages")
	await ticks(2)
	check(f.tug==t and t.time>0. and t.line<=t.capacity_m,"actual native frame, single authority")
	print("TROLL_CORE species=",id," cm=",f.hooked_cm," kg=",t.weight," cast_m=",f._tug_cast_m," depth=",t.depth_max," start_depth=",t.fz," capacity=",t.capacity_m," drag=",t.drag_step)

func cancel_and_reset()->void:
	if g._helm_up:tap(KEY_E)
	f.cancel()
	camp.gather()
	if camp.hand<0:slot(0)

# An explicitly optional, bounded native physics diagnostic. The initial
# handoff, drag adjustment, supported deck and first Lake frames are real
# input/game updates. The long stable fight uses the same production Angling
# tick at fixed 60Hz, clearly not a rendered wall-clock travel benchmark.
func wheel_to(click:int)->void:
	var delta:int=click-int(f.tug.drag_step)
	for i in absi(delta):
		mouse(true,MOUSE_BUTTON_WHEEL_UP if delta>0 else MOUSE_BUTTON_WHEEL_DOWN)

func wear_saved(t,slot_id:int,label:String)->void:
	var stored:=Wear.new()
	stored.load_for(g.save_path)
	var err:=0.
	for part in stored.PARTS.size():err=maxf(err,absf(stored.rows[slot_id][part]-f.equipment.rows[slot_id][part]))
	check(f.wear_slot==-1 and FileAccess.file_exists(stored.path) and err<1e-12,label+" wear stored once")
	print("TROLL_WEAR_READBACK ",label," max_abs_error=",err," saved=",stored.rows[slot_id])
	var digest:=FileAccess.get_sha256(stored.path)
	var row:PackedFloat64Array=f.equipment.rows[slot_id].duplicate()
	f.cancel()
	check(f.equipment.rows[slot_id]==row and FileAccess.get_sha256(stored.path)==digest,label+" second cancel no wear write")
	print("TROLL_WEAR ",label," parts=",row," result=",t.result)

func held_cut(label:String)->void:
	var gen:int=g.line_cut_generation()
	var before:PackedFloat64Array=f.equipment.rows[current_slot].duplicate()
	physical_key(KEY_Q,true)
	var started:=Time.get_ticks_usec()
	while Time.get_ticks_usec()-started<1500000 and g.line_cut_generation()==gen:
		await ticks(1)
	physical_key(KEY_Q,false)
	check(g.line_cut_generation()==gen+1 and f.phase=="idle" and f.state.get("result")=="line_cut",label+" real held-Q releases once")
	check(f.equipment.rows[current_slot][2]==1. and f.equipment.rows[current_slot][0]>=before[0],label+" actual leader consumed")

func walk_to(to:Vector3,max_ticks:int)->void:
	var down:Dictionary={}
	var last:Vector3=g.p.global_position
	var total:=0.
	var unsupported:=0
	for i in max_ticks:
		var delta:Vector3=to-g.p.global_position
		if Vector2(delta.x,delta.z).length()<.065:break
		var local:Vector3=g.p.global_basis.inverse()*delta
		var keys:Dictionary={KEY_D:local.x>.04,KEY_A:local.x<-.04,KEY_S:local.z>.04,KEY_W:local.z<-.04}
		for k in keys:
			if bool(down.get(k,false))!=keys[k]:physical_key(k,keys[k])
		down=keys
		await ticks(1)
		total+=last.distance_to(g.p.global_position)
		last=g.p.global_position
		if not g.p.is_on_floor() or not g.p._supported_at(last,true):unsupported+=1
	for k in down:
		if down[k]:physical_key(k,false)
	await ticks(5)
	print("TROLL_DECK_WALK metres=",total," unsupported_ticks=",unsupported," actual_feet=",g.p.global_position)
	check(unsupported==0,"all actual deck walking ticks supported")

func land_real()->bool:
	if f.phase!="land":return false
	var before:=landings
	var local_bank:Vector3=Basis(Vector3.UP,-w.helm.yaw)*f.bank_at
	var goal:=Vector3(-.05,1.04,6.90)
	if absf(local_bank.x)>w.HALF_BEAM and local_bank.z<w.STERN_Z:
		goal=Vector3(-1.65 if local_bank.x<0 else .85,1.04,6.35 if local_bank.x<0 else 6.)
	await walk_to(Basis(Vector3.UP,w.helm.yaw)*goal,220)
	check(g.p.is_on_floor() and g.p._supported_at(g.p.global_position,true),"actual supported landing walk")
	mouse(true)
	for i in 600:
		if f.phase!="land":break
		if f._within_hand(true) and not f.kicking and f.net_in<0. and f.netted<0.:
			var fish:Vector3=f.bank_at+f.bank_away*f.gap
			var wet:bool=f._bank_water_at(fish,g.p.eye.global_position.y,w,g.p.get_world_3d().direct_space_state)
			if not check(wet,"real clear logical water at net"):break
			tap(KEY_SPACE)
			if f.net_in>=0.:
				print("TROLL_NET actual SPACE accepted feet=",g.p.global_position," bank=",f.bank_at," fish=",fish," planar_m=",Vector2(fish.x-g.p.position.x,fish.z-g.p.position.z).length()," wet=",wet)
		await ticks(1)
	mouse(false)
	if landings==before+1:
		check(g.screen in ["lift","result"] and g.pending.get("id",-1)==f.index,"one real landing signal and pending catch")
		for i in 360:
			if g.screen=="result":break
			await process_frame
		check(g.screen=="result","actual lift settles into result")
		if g.screen=="result":
			var count:int=g.ext_records.size()
			var idx:int=g.pending.id
			tap(KEY_2)
			check(g.ext_records.size()==count+1 and g.ext_records.back().id==idx and g.ext_records.back().place=="release","actual release disposition writes exactly one extended journal row")
			var reopened=g.collection.reopen()
			check(reopened.readable() and reopened.rows.size()==g.ext_records.size(),"actual journal reopens exact committed count")
			var digest:=FileAccess.get_sha256(g.collection._path)
			print("TROLL_JOURNAL id=",idx," count_before=",count," count_after=",g.ext_records.size()," disposition=release digest=",digest)
			tap(KEY_2)
			check(g.ext_records.size()==count+1 and FileAccess.get_sha256(g.collection._path)==digest,"repeat result key cannot duplicate journal")
			for i in 180:
				if g.screen=="play":break
				await process_frame
		check(landings==before+1,"no duplicate landing")
		return true
	print("TROLL_LAND_BLOCKED phase=",f.phase," feet=",g.p.global_position," bank=",f.bank_at," gap=",f.gap," within=",f._within_hand(true))
	return false

func long_bluefin(recover:bool)->void:
	if not start(TARGETS[0],1 if recover else 0):return
	if not pickup() or not await strike(1.0):return
	if not check(f.native_fight(),"actual nominal bluefin ABI3 entry"):return
	var t=f.tug
	check(t.capacity_m==250. and absf(f.hooked_cm/float(f.catalog[f.index].nominal_cm)-1.)<.01,"nominal bluefin and real 250m spool")
	print("TROLL_LONG_BEGIN recovery=",recover," cm=",f.hooked_cm," kg=",t.weight," actual_abi=",t.core.abi_version()," cast=",f._tug_cast_m," capacity=",t.capacity_m)
	# Loose click4, actual wheel and crank. No direct core advance or
	# injected outcome. First landed or failed frame is left untouched.
	wheel_to(4)
	mouse(true)
	await ticks(1)
	check(t.drag_step==4,"actual loose drag click4")
	var initial_feet:Vector3=g.p.global_position
	check(g.p.is_on_floor() and g.p._supported_at(initial_feet,true),"supported deck at start")
	var bound_time:=-1.
	var max_line:float=t.line
	var rewind:=0.
	var adjustment:=false
	var snapshots:=0
	var began:=landings
	for i in 21600: # 360 simulated seconds, explicit diagnostic limit
		if f.phase!="fight":break
		if recover and bound_time>=0. and not adjustment:
			wheel_to(14)
			adjustment=true
		var lift:bool=i%240<30 and (not adjustment or t.line>8.)
		if i%240==0 or i%240==30:
			mouse(lift,MOUSE_BUTTON_RIGHT)
		# The first second of actual Lake updates checks the deck/sea
		# handoff; subsequent solver ticks keep the real player/water.
		if i<60:await ticks(1)
		else:f.tick(DT,g.p,g.gear.tip.global_position,w)
		max_line=maxf(max_line,t.line)
		if t.spool_bound or t.remaining_m<.001:
			if bound_time<0.:
				bound_time=t.time
				print("TROLL_BOUND t=",t.time," line=",t.line," remaining=",t.remaining_m," stamina=",t.stamina," drag=",t.drag_step)
		if adjustment:rewind=maxf(rewind,250.-t.line)
		if i%1800==0:
			snapshots+=1
			print("TROLL_LONG t=",t.time," line=",t.line," stamina=",t.stamina," tension=",t.tension," result=",t.result," drag=",t.drag_step)
	mouse(false,MOUSE_BUTTON_RIGHT)
	mouse(false)
	print("TROLL_LONG_END recovery=",recover," phase=",f.phase," result=",t.result," t=",t.time," bound_t=",bound_time," max_line=",max_line," remaining=",t.remaining_m," stamina=",t.stamina," rewind=",rewind," snapshots=",snapshots)
	if not recover:
		check(bound_time>=0. and max_line>=249.99,"actual bluefin reaches 250m bound")
		check(t.result=="spool_out" and f.phase=="idle" and t.broken_part=="leader" and t.wear[2]==1.,"actual grace terminal spool_out / leader once")
		check(landings==began,"spool loss emits no false catch")
		if f.phase=="idle":wear_saved(t,current_slot,"bluefin exhausted")
		elif f.phase=="fight":await held_cut("bluefin diagnostic timeout")
	else:
		check(adjustment and t.drag_step==14 and rewind>=25.,"real wheel recovery changes native drag and rewinds at least 25m")
		if f.phase=="land":
			var landed:=await land_real()
			check(landed,"actual physical native landing")
			if landed:wear_saved(t,current_slot,"bluefin recovered")
		elif f.phase=="idle":
			check(not t.result.is_empty() and landings==began,"recovery has actual terminal loss, not fabricated catch")
			wear_saved(t,current_slot,"bluefin adjusted")
		elif f.phase=="fight":
			print("TROLL_LONG_LIVE: actual 360s cap, not a terminal outcome")
			await held_cut("bluefin adjusted after diagnostic cap")
			wear_saved(t,current_slot,"bluefin recovery Q")
	cancel_and_reset()

func wear_fixture(n:int)->void:
	var rows:PackedFloat64Array=f.equipment.rows[n].duplicate()
	rows[2]=1.
	f.equipment.record(n,rows)
	check(f.equipment.flush(),"disposable fixture broken leader saved")

func broken_mount_cases()->void:
	cancel_and_reset()
	if not mount(1):return
	var other=camp.casts[1]
	var other_tr=camp.trolls[1]
	slot(0)
	check(camp.hand==0 and f.set_rig("lure"),"other stand retained with fresh held lure")
	f.bail_open=true
	wear_fixture(0)
	var prior:Dictionary=f.purse._data()
	slot(0)
	check(camp.hand==0 and camp.trolls[0]==null and camp._troll_mounts[0].is_empty() and camp._troll_bites[0].is_empty(),"broken new troll mount rejected before stand/hand state")
	check(camp.casts[1]==other and camp.trolls[1]==other_tr and f.purse._data()==prior,"other rod and wallet unchanged")
	check(f.equipment.renew(0)!="" and f.equipment.broken(0).is_empty(),"actual equipment renewal")
	slot(0)
	check(camp.hand==-1 and camp.trolls[0]!=null,"serviced rod can really mount")
	# Broken after laying, ordinary off-fish retrieval is still allowed.
	wear_fixture(1)
	slot(1)
	check(camp.hand==1 and camp.trolls[1]==null and f.phase=="idle","already laid broken rod still retrieved")
	check(f.equipment.renew(1)!="" and f.equipment.broken(1).is_empty(),"renew retrieved fixture")
	cancel_and_reset()
	if native_expected and start(TARGETS[0],1):
		wear_fixture(1)
		if pickup():
			check(await strike(0.,false),"genuine eligible take, broken before strike, refuses native fight")
		check(f.equipment.renew(1)!="" and f.equipment.broken(1).is_empty(),"renew after failed strike")
	cancel_and_reset()

func sailfish_landing()->void:
	cancel_and_reset()
	if not start(TARGETS[1],2):return
	if not pickup() or not await strike(1.):return
	if not check(f.native_fight(),"real nominal sailfish native strike"):return
	var t=f.tug
	var chosen_drag:=int(t.drag_step)
	check(chosen_drag==14,"actual nominal sailfish standard initial click14")
	var before:=landings
	var calm:=0
	var lowered:=false
	var prev_dist:=0.
	var outward:=0.
	var lift:=false
	mouse(true)
	for i in 14400: # 240 seconds of real Lake physics at fixed 60 Hz
		if f.phase!="fight":break
		var dist:=Vector3(t.fx-t.stance.x,t.fz+1.4,t.fy-t.stance.y).length()
		if i>1:outward=.9*outward+.1*(dist-prev_dist)/DT
		prev_dist=dist
		if t.mode=="rest" and dist<=8. and outward<=.05 and t.slip<=.05 and t.ratio<.65:calm+=1
		else:calm=0
		if calm>=12:lowered=true
		var new_lift:bool=not lowered and i%240<30
		if new_lift!=lift:
			mouse(new_lift,MOUSE_BUTTON_RIGHT)
			lift=new_lift
		await ticks(1)
		if i%1800==0:print("TROLL_SAILFISH t=",t.time," line=",t.line," stamina=",t.stamina," drag=",t.drag_step," result=",t.result)
	mouse(false,MOUSE_BUTTON_RIGHT)
	mouse(false)
	print("TROLL_SAILFISH_END phase=",f.phase," result=",t.result," time=",t.time," kg=",t.weight," cm=",f.hooked_cm," line=",t.line)
	if f.phase=="land":
		var caught:=await land_real()
		check(caught and landings==before+1,"genuine fully stepped sailfish landing")
		if caught:wear_saved(t,current_slot,"sailfish landed")
	else:
		check(false,"actual sailfish route did not reach landing; no simulated catch")
		if f.phase=="fight":await held_cut("sailfish diagnostic cap")
		if f.phase=="idle" and not t.result.is_empty():wear_saved(t,current_slot,"sailfish terminal")
	cancel_and_reset()

func run()->void:
	var args:=OS.get_cmdline_user_args()
	var abi2:=args.has("--expect-abi2")
	if args.has("--rust-fight") and not args.has("--classic-fight"):
		check(Native.native_version()==(2 if abi2 else 3),"explicit runtime ABI matches requested mode")
		mode="ABI2_FALLBACK" if abi2 else "ABI3_RUNTIME"
		native_expected=not abi2
	else:
		mode="CLASSIC_FALLBACK"
	print("TROLLING_NATIVE_MODE ",mode," actual_abi=",Native.native_version())
	await prepare()
	for id:String in TARGETS:
		if not start(id):break
		if not pickup():break
		check(not f._troll_native_context(w).is_empty(),"real handoff available before strike")
		await verify_route(id,native_expected)
		cancel_and_reset()
	# Ordinary species stays Classic even with real proof; great-only fish
	# pulled from an expired/relaid/Q/other-slot proof must not inherit it.
	if start("samchi",0,false) and pickup():
		await verify_route("samchi",false)
	cancel_and_reset()
	if start(TARGETS[0]):
		var old=camp.casts[current_slot]
		for i in int(Troll.HOLDS/DT)+2:
			camp._troll_tick(current_slot,DT)
		check(old.phase=="wait" and camp._troll_bites[current_slot].is_empty(),"real elapsed holder expiry")
		slot(current_slot)
		check(f.phase=="idle" and f._troll_handoff.is_empty(),"expired pickup cannot strike")
	cancel_and_reset()
	if start(TARGETS[0]) and pickup():
		slot(0)
		check(camp._troll_bites[0].is_empty(),"relaid old take cannot mint")
		slot(0)
		check(f.phase=="bite" and f._troll_native_context(w).is_empty(),"relaid pickup no provenance")
		await verify_route(TARGETS[0],false)
	cancel_and_reset()
	if start(TARGETS[1]) and pickup():
		tap(KEY_Q)
		check(f.phase=="retrieve" and f._troll_handoff.is_empty(),"Q before strike clears proof")
	cancel_and_reset()
	if start(TARGETS[0]):
		slot(1)
		check(camp.hand==1 and f._troll_handoff.is_empty() and not camp._troll_bites[0].is_empty(),"other slot never receives bite proof")
	cancel_and_reset()
	# The first paid-out step can still lie under the stern's clear-water
	# margin: real take permitted, native provenance intentionally denied.
	if start(TARGETS[0],0,true,false):
		var at:Vector3=camp.casts[0].target
		check(w.cast_blocked(at) and camp._troll_bites[0].is_empty(),"early blocked real take cannot mint")
		if pickup():await verify_route(TARGETS[0],false)
	cancel_and_reset()
	await broken_mount_cases()
	check(landings==0,"no invented landing on cancel/negative cases")
	if args.has("--long-bluefin"):
		if check(native_expected,"long diagnostic requires actual ABI3"):
			await long_bluefin(false)
			# The terminal leader is spent: install a real replacement on a
			# different slot with the same owned equipment.
			await long_bluefin(true)
			await sailfish_landing()
	await cleanup()
	await prepare(true)
	var wallet_before:Dictionary=g._shop_wallet.snapshot() if g._shop_wallet!=null else {}
	check(wallet_before.get("status")==Wallet.READY,"protected real wallet ready before mount")
	if start(TARGETS[0]) and pickup():
		check(f._troll_native_context(w).is_empty(),"protected idle mount never gains native proof")
		await verify_route(TARGETS[0],false)
		check((g._shop_wallet.snapshot() if g._shop_wallet!=null else {})==wallet_before,"protected mount/take/strike no wallet mutation")
	cancel_and_reset()
	await cleanup()
	print("TROLLING_NATIVE_TRIAL: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)
