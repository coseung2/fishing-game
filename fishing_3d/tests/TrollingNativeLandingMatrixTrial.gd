extends "res://tests/TrollingNativeTrial.gd"
## Optional full real Lake native landing matrix. Intentionally not a CI gate:
## run ++ --rust-fight --matrix-from=0 --matrix-rounds=3 (headless, fixed 60Hz).
## Scope filters --matrix-only-rail=port and --matrix-only-species=chamdarangeo
## preserve the same deterministic weighted take/strike seed selection.
## Actual 60Hz terminal-to-first-wet-SPACE ≤300 ticks and supported walk ≤2m.
## Every landed case must finish the actual net, result and one journal row;
## physical terminal loss and setup miss are reported separately, never
## replaced by a forced bite, fish size, phase, position or catch result.

const RAILS:=["stern","port","starboard"]
const RAIL_GOALS:=[Vector3(-.05,1.04,6.90),Vector3(-1.65,1.04,5.85),Vector3(1.17,1.04,6.00)]
var last_take_seed:=0
var last_strike_seed:=0
var matrix_rows:Array[Dictionary]=[]

func _initialize()->void:
	run.call_deferred()

func matrix_take_species(id:String,skip:=0)->bool:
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
			if skip>0:
				skip-=1
				continue
			chosen=n
			break
	if not check(chosen>0,"real take/weighted species seed "+id):return false
	last_take_seed=chosen
	tr.rng.seed=chosen
	camp._troll_tick(current_slot,DT)
	var cast=camp.casts[current_slot]
	print("TROLL_TAKE species=",id," seed=",chosen," rate=",threshold," sea=",tr.at," lure_depth=",tr.depth," boil=",cast.kept.get("troll_boil"))
	return check(cast.phase=="bite" and str(f.catalog[cast.kept.index].species_id)==id,"actual _troll_tick minted selected species "+id)

func matrix_start(id:String,n:=0,great:=true,pay_out:=true,skip:=0)->bool:
	if not mount(n):return false
	if not locate_school(great,pay_out):return false
	return matrix_take_species(id,skip)

func matrix_strike(size_ratio:=0.0,expect_fight:=true,skip:=0)->bool:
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
				if skip>0:
					skip-=1
					continue
				strike_seed=n
				break
	strike_context=f._troll_native_context(w)
	strike_eye=g.p.eye.global_position
	strike_target=f.target
	check(w.boat_knots()>0.,"still moving at the fresh strike")
	last_strike_seed=strike_seed
	print("TROLL_STRIKE_INPUT species=",str(f.catalog[idx].species_id)," rng_seed=",strike_seed," wanted_size_ratio=",size_ratio," knots=",w.boat_knots())
	seed(strike_seed)
	mouse(true)
	mouse(false)
	if not expect_fight:
		return latched and check(f.phase=="idle" and not f.native_fight() and f.wear_slot==-1,"fresh LMB refuses broken native tackle")
	return latched and check(f.phase=="fight" and f.index==idx and f.hooked_cm>0.,"fresh LMB actual strike")

func matrix_walk_to(to:Vector3,max_ticks:int,preterminal:=false)->void:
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
	check(unsupported==0 and (preterminal or total<=2.05),"actual deck walk supported (strict distance applies post-terminal)")

func matrix_log(row:Dictionary,t:Variant=null)->void:
	if t!=null:
		row.merge({"native_time_s":t.time,"native_result":t.result,"native_line_m":t.line,"capacity_m":t.capacity_m})
	matrix_rows.append(row.duplicate(true))
	print("TROLL_MATRIX ",JSON.stringify(row))

func matrix_foot(rail:int)->bool:
	# Climb was the real E path. Leaving it via E and walking during the
	# actual on-stand bite is the player action, not a terminal teleport.
	tap(KEY_E)
	await ticks(12)
	if rail==2:
		await matrix_walk_to(Basis(Vector3.UP,w.helm.yaw)*Vector3(.85,1.04,6.),180,true)
	await matrix_walk_to(Basis(Vector3.UP,w.helm.yaw)*RAIL_GOALS[rail],170,true)
	var cast=camp.casts[current_slot]
	if cast==null or cast.phase!="bite" or cast.timer>Troll.HOLDS:
		print("TROLL_MATRIX_SETUP_MISS rail=",RAILS[rail]," actual held bite expired")
		return false
	var reached:bool=Vector2(g.p.global_position.x-RAIL_GOALS[rail].x,g.p.global_position.z-RAIL_GOALS[rail].z).length()<.20
	return reached and g.p.is_on_floor() and g.p._supported_at(g.p.global_position,true)

func logical_fish()->Vector3:
	return f.bank_at+f.bank_away*f.gap if f.phase=="land" else f.hook

func matrix_wet(at:Vector3)->bool:
	return f._bank_water_at(at,g.p.eye.global_position.y,w,g.p.get_world_3d().direct_space_state)

func matrix_record(row:Dictionary,t,signal_before:int)->bool:
	for i in 360:
		if g.screen=="result":break
		await process_frame
	if g.screen!="result" or landings!=signal_before+1:return false
	var count:int=g.ext_records.size()
	var id:int=g.pending.id
	tap(KEY_2)
	var reopened=g.collection.reopen()
	var digest:=FileAccess.get_sha256(g.collection._path)
	var saved:bool=g.ext_records.size()==count+1 and g.ext_records.back().id==id and g.ext_records.back().place=="release" and reopened.readable() and reopened.rows.size()==g.ext_records.size()
	tap(KEY_2)
	saved=saved and g.ext_records.size()==count+1 and FileAccess.get_sha256(g.collection._path)==digest and landings==signal_before+1
	row.merge({"journal_saved":saved,"journal_before":count,"journal_after":g.ext_records.size(),"journal_id":id,"journal_sha256":digest})
	for i in 180:
		if g.screen=="play":break
		await process_frame
	if saved:wear_saved(t,current_slot,"matrix "+str(row.species)+" "+str(row.rail))
	return saved

func matrix_net(row:Dictionary,t,rail:int)->bool:
	var origin:Vector3=g.p.global_position
	var foot:=origin
	var initial:Vector3=logical_fish()
	var wet:=matrix_wet(initial)
	var first_wet_tick:=0 if wet else -1
	var net_tick:=-1
	var total:=0.
	var unsupported:=0
	var redry:=0
	var dry_growth:=0
	var dry_bank_moves:=0
	var max_escape_step:=0.
	var max_guided_step:=0.
	var dry_nonhull:=0
	var dry_reach:=0
	var dry_net:=0
	var down:Dictionary={}
	var base:=Basis(Vector3.UP,w.helm.yaw)
	var local_foot:=base.inverse()*origin
	var local_bank:Vector3=base.inverse()*f.bank_at
	var local_goal:Vector3=RAIL_GOALS[rail]
	# A player can take a short supported side step on the same rail to
	# let the ordinary moving-bank search select the nearest wet opening.
	# Stay on the named rail and choose direction toward the actual fish.
	if rail==0:
		var dx:=clampf(local_bank.x-local_foot.x,-.55,.55)
		if absf(dx)<.22:dx=.28 if local_foot.x<.3 else -.28
		local_goal.x=clampf(local_foot.x+dx,-.75,.75)
	else:
		var dz:=clampf(local_bank.z-local_foot.z,-.55,.55)
		if absf(dz)<.22:dz=.28 if local_foot.z<6.5 else -.28
		local_goal.z=clampf(local_foot.z+dz,5.75,6.85)
	var waypoints:Array[Vector3]=[]
	# On the port rail a stern/opposite-side fish may need the player to
	# follow its visibly routed water toward the stern instead of walking
	# into the deck obstruction beside the port holder. Predeclared actual
	# inboard then aft steps are both under the same strict total2m bound.
	if rail==1 and (local_bank.x>0. or local_bank.z>6.8):
		var inboard:=Vector3(-.70,1.04,local_foot.z)
		var aft:=Vector3(-.70,1.04,6.65)
		waypoints.assign([base*inboard,base*aft])
	else:waypoints.assign([base*local_goal])
	var goal:Vector3=waypoints[0]
	row["post_terminal_walk_goal"]=str(waypoints[-1])
	row["post_terminal_walk_plan"]=str(waypoints)
	var waypoint_i:=0
	var signal_before:=landings
	row.merge({"terminal_guiding":f._sea_terminal_guiding,"terminal_active":f._sea_terminal_active,"terminal_escape":f._sea_terminal_escape,"terminal_in_reach":f.in_reach})
	if f.phase=="land" and not f._sea_terminal_guiding:
		row["blocked_segment"]=matrix_blocked_segment(initial,f.bank_at)
	var nearest:Vector3=f._sea_nearest_water(origin,g.p.eye.global_position.y,w,g.p,initial,f.POLE_M)
	var bank_planar:=Vector2(f.bank_at.x-origin.x,f.bank_at.z-origin.z).length()
	var nearest_planar:=Vector2(nearest.x-origin.x,nearest.z-origin.z).length() if nearest.is_finite() else -1.
	var nearest_viable:bool=nearest.is_finite() and f._sea_terminal_segment(initial,nearest,g.p.eye.global_position.y,w,g.p)
	var chosen_viable:bool=f._sea_terminal_segment(initial,f.bank_at,g.p.eye.global_position.y,w,g.p)
	row.merge({"terminal_nearest_wet":str(nearest),"terminal_nearest_planar_m":nearest_planar,"terminal_bank_planar_m":bank_planar,"terminal_bank_nearest_delta_m":f.bank_at.distance_to(nearest) if nearest.is_finite() else -1.,"terminal_nearest_route_viable":nearest_viable,"terminal_chosen_route_viable":chosen_viable})
	row.merge({"terminal_foot":str(origin),"terminal_fish":str(initial),"terminal_bank":str(f.bank_at),"terminal_gap":f.gap,"terminal_phase":f.phase,"terminal_wet":wet,"boat_abs":str(w.boat_at()),"boat_yaw":w.helm.yaw})
	mouse(true)
	for i in 301:
		if f.phase not in ["fight","land"]:break
		var fish:Vector3=logical_fish()
		wet=matrix_wet(fish)
		if wet and first_wet_tick<0:first_wet_tick=i
		if not wet and f.phase=="land":
			if not f._sea_hull_at(fish,g.p.eye.global_position.y,w,g.p):dry_nonhull+=1
			if f.in_reach or not f._sea_terminal_escape:dry_reach+=1
			if f.net_in>=0.:dry_net+=1
		if f.phase=="land" and f._within_hand(true) and not f.kicking and f.net_in<0. and f.netted<0. and wet:
			tap(KEY_SPACE)
			if f.net_in>=0.:
				net_tick=i
				row.merge({"net_foot":str(g.p.global_position),"net_fish":str(fish),"net_water":true,"net_bank":str(f.bank_at)})
				break
		if i==300:break
		# Same intended rail, a player correction if the fight pushed the
		# actual foot off its mark; never exceed two metres of post-terminal
		# movement. Actual physical W/A/S/D events determine the support.
		var delta:Vector3=goal-g.p.global_position
		if Vector2(delta.x,delta.z).length()<.075 and waypoint_i+1<waypoints.size():
			waypoint_i+=1
			goal=waypoints[waypoint_i]
			delta=goal-g.p.global_position
		var local:Vector3=g.p.global_basis.inverse()*delta
		var should_walk:=total<1.92 and Vector2(delta.x,delta.z).length()>.065
		var keys:Dictionary={KEY_D:should_walk and local.x>.04,KEY_A:should_walk and local.x<-.04,KEY_S:should_walk and local.z>.04,KEY_W:should_walk and local.z<-.04}
		for k in keys:
			if bool(down.get(k,false))!=keys[k]:physical_key(k,keys[k])
		down=keys
		var before_land:bool=f.phase=="land"
		var before_bank:Vector3=f.bank_at
		var before_gap:float=f.gap
		var before_guided:bool=f._sea_terminal_guiding and f._sea_terminal_active
		await ticks(1)
		total+=foot.distance_to(g.p.global_position)
		foot=g.p.global_position
		if not g.p.is_on_floor() or not g.p._supported_at(foot,true):unsupported+=1
		if before_land and f.phase=="land":
			var after_fish:Vector3=logical_fish()
			var after_wet:=matrix_wet(after_fish)
			if before_guided or (f._sea_terminal_guiding and f._sea_terminal_active):
				max_guided_step=maxf(max_guided_step,fish.distance_to(after_fish))
			if not wet:
				max_escape_step=maxf(max_escape_step,fish.distance_to(after_fish))
				if f.gap>before_gap+.0001:dry_growth+=1
				if before_bank.distance_to(f.bank_at)>.0001:dry_bank_moves+=1
			elif not after_wet and first_wet_tick>=0:redry+=1
	for k in down:
		if down[k]:physical_key(k,false)
	mouse(false)
	var timely:=net_tick>=0 and net_tick<=300 and total<=2.0 and unsupported==0 and dry_nonhull==0 and dry_reach==0 and dry_net==0 and max_guided_step<=2.2*DT+.00001 and max_escape_step<=2.2*DT+.00001
	row.merge({"space_tick":net_tick,"space_s":net_tick*DT if net_tick>=0 else -1.,"first_wet_tick":first_wet_tick,"first_wet_s":first_wet_tick*DT if first_wet_tick>=0 else -1.,"walk_m":total,"direct_m":origin.distance_to(g.p.global_position),"unsupported_ticks":unsupported,"max_dry_step_m":max_escape_step,"max_guided_step_m":max_guided_step,"dry_nonhull_ticks":dry_nonhull,"dry_reach_ticks":dry_reach,"dry_net_ticks":dry_net,"dry_growth_ticks":dry_growth,"dry_bank_moves":dry_bank_moves,"redry_ticks":redry,"timely_open_water_net":timely,"end_fish":str(logical_fish()),"end_bank":str(f.bank_at),"end_gap":f.gap,"end_wet":matrix_wet(logical_fish()),"end_guiding":f._sea_terminal_guiding,"end_active":f._sea_terminal_active,"end_escape":f._sea_terminal_escape,"end_in_reach":f.in_reach})
	if not timely:return false
	# The first real SPACE is timed above; the existing net animation may
	# fail on a kick, in which case the player legitimately tries again.
	mouse(true)
	var last_net_tick:=net_tick
	var net_abort_count:=0
	var net_bad_frames:=0
	var net_dry_abort_count:=0
	var net_reach_abort_count:=0
	for i in 300:
		if landings>signal_before or f.phase!="land":break
		if f._within_hand(true) and not f.kicking and f.net_in<0. and f.netted<0. and matrix_wet(logical_fish()):
			tap(KEY_SPACE)
			if f.net_in>=0.:last_net_tick=net_tick+i
		var was_net:bool=f.net_in>=0.
		await ticks(1)
		if f.phase=="land":
			var after_wet:=matrix_wet(logical_fish())
			var after_reach:bool=f._sea_net_geometry_valid(g.p,w)
			if f.net_in>=0. and (not after_wet or not after_reach):net_bad_frames+=1
			if was_net and f.net_in<0. and f.netted<0.:
				net_abort_count+=1
				if not after_wet:net_dry_abort_count+=1
				elif not after_reach:net_reach_abort_count+=1
	mouse(false)
	row.merge({"last_space_tick":last_net_tick,"last_space_s":last_net_tick*DT,"net_abort_count":net_abort_count,"net_dry_abort_count":net_dry_abort_count,"net_reach_abort_count":net_reach_abort_count,"net_bad_frames":net_bad_frames})
	row["landing_signals"]=landings-signal_before
	if landings!=signal_before+1 or net_bad_frames!=0:return false
	return await matrix_record(row,t,signal_before)

func matrix_case(id:String,rail:int,attempt:int)->String:
	cancel_and_reset()
	var row:Dictionary={"species":id,"rail":RAILS[rail],"seed_index":attempt,"mode":"full_lake_60hz"}
	var worn:=false
	for value in f.equipment.rows[rail]:
		if value>0.:worn=true
	if worn:f.equipment.renew(rail)
	if not matrix_start(id,rail,true,true,attempt):
		row["status"]="setup_miss"
		matrix_log(row)
		return "setup_miss"
	row["take_seed"]=last_take_seed
	if not await matrix_foot(rail):
		row["status"]="setup_miss"
		matrix_log(row)
		return "setup_miss"
	row["pre_pickup_foot"]=str(g.p.global_position)
	if not pickup() or not await matrix_strike(1.,true,attempt):
		row["status"]="setup_miss"
		matrix_log(row)
		return "setup_miss"
	if not check(f.native_fight(),"matrix genuine native "+id+" "+RAILS[rail]):return "setup_miss"
	var t=f.tug
	var drag:=18 if id==TARGETS[0] else 14
	if t.drag_step!=drag:
		wheel_to(drag)
		await ticks(1)
	check(t.drag_step==drag,"matrix actual selected wheel click")
	row.merge({"strike_seed":last_strike_seed,"cm":f.hooked_cm,"kg":t.weight,"drag":drag,"strike_foot":str(g.p.global_position)})
	var lift:=false
	var calm:=0
	var lowered:=false
	var prev_dist:=0.
	var outward:=0.
	mouse(true)
	for i in 21600:
		if f.phase!="fight" or not t.result.is_empty():break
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
	mouse(false,MOUSE_BUTTON_RIGHT)
	mouse(false)
	if t.result!="landed":
		row["status"]="terminal_loss" if not t.result.is_empty() else "terminal_timeout"
		matrix_log(row,t)
		if f.phase=="fight":await held_cut("matrix actual finite cap")
		return str(row.status)
	var landed:=await matrix_net(row,t,rail)
	row["status"]="accepted" if landed else "landed_net_failure"
	matrix_log(row,t)
	check(landed,"matrix genuine wet net and saved catch "+id+" "+RAILS[rail]+" seed="+str(attempt))
	return str(row.status)

func matrix_run(args:PackedStringArray)->void:
	var first:=0
	var rounds:=3
	var selected_rails:=[0,1,2]
	var selected_species:Array=TARGETS.duplicate()
	for arg:String in args:
		if arg.begins_with("--matrix-from="):first=arg.get_slice("=",1).to_int()
		if arg.begins_with("--matrix-rounds="):rounds=arg.get_slice("=",1).to_int()
		if arg.begins_with("--matrix-only-rail="):
			var rail:int=RAILS.find(arg.get_slice("=",1))
			if rail<0:
				check(false,"unknown matrix rail filter")
				return
			selected_rails=[rail]
		if arg.begins_with("--matrix-only-species="):
			var id:=arg.get_slice("=",1)
			if id not in TARGETS:
				check(false,"unknown matrix species filter")
				return
			selected_species=[id]
	if not check(native_expected and first>=0 and rounds>=1 and rounds<=3,"matrix explicit ABI3 and bounded seed rounds"):return
	for seed_index in range(first,first+rounds):
		for id:String in selected_species:
			for rail:int in selected_rails:
				var attempt:=seed_index
				# A setup miss/physical terminal loss is kept in the table,
				# never relabeled as landed. Supplemental seed tries are
				# bounded and cannot erase an observed landed net failure.
				for retry in 3:
					var result:=await matrix_case(id,rail,attempt)
					if result in ["accepted","landed_net_failure"]:break
					attempt+=10
					cancel_and_reset()
	var counts:Dictionary={}
	for row:Dictionary in matrix_rows:
		var status:String=row.status
		counts[status]=int(counts.get(status,0))+1
	var realized:int=int(counts.get("accepted",0))+int(counts.get("landed_net_failure",0))
	check(realized==rounds*selected_species.size()*selected_rails.size(),"matrix realized requested native landed count")
	print("TROLL_MATRIX_SUMMARY ",JSON.stringify({"from":first,"rounds":rounds,"rails":selected_rails,"species":selected_species,"counts":counts,"rows":matrix_rows.size(),"realized":realized}))


## Read-only real terminal segment diagnostics for unstarted guides.
func matrix_blocked_segment(a:Vector3,b:Vector3)->Array[Dictionary]:
	var out:Array[Dictionary]=[]
	var eye:float=g.p.eye.global_position.y
	var space=g.p.get_world_3d().direct_space_state
	var pieces:=maxi(1,ceili(a.distance_to(b)/.12))
	for i in pieces+1:
		var at:=a.lerp(b,float(i)/pieces)
		if matrix_wet(at) or f._sea_hull_at(at,eye,w,g.p):continue
		var ray:=PhysicsRayQueryParameters3D.create(Vector3(at.x,eye+.4,at.z),Vector3(at.x,-.02,at.z),0xffffffff,[g.p.get_rid()])
		var hit:Dictionary=space.intersect_ray(ray)
		var collider=hit.get("collider")
		out.append({"at":str(at),"height":w.height(at.x,at.z),"collider_path":str(collider.get_path()) if collider is Node else str(collider)})
	return out

func run()->void:
	var args:=OS.get_cmdline_user_args()
	native_expected=args.has("--rust-fight") and not args.has("--classic-fight") and Native.native_version()==3
	if not check(native_expected,"matrix demands actual ABI3 runtime, not Classic"):
		quit(2)
		return
	mode="ABI3_RUNTIME"
	print("TROLLING_NATIVE_LANDING_MATRIX_MODE ",mode," actual_abi=",Native.native_version())
	await prepare()
	await matrix_run(args)
	cancel_and_reset()
	await cleanup()
	print("TROLLING_NATIVE_LANDING_MATRIX: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)
