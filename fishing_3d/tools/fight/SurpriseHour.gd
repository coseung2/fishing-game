extends SceneTree
## Baseline diagnostic only; odd/rare/size policy and product unmodified.
const LAKE := preload("res://Lake.tscn")
const Purse := preload("res://scripts/shop/Purse.gd")
const SurpriseOdds := preload("res://tools/fight/SurpriseOdds.gd")
const SizeClass := preload("res://scripts/data/SizeClass.gd")
const GameClock := preload("res://scripts/fishing/GameClock.gd")
const DT := 1.0/60.0
const LIMIT := 216000
const PLACES := ["sanbit_reservoir","tidal_flat","open_sea"]
var location := ""
var g
var f
var ticks := 0
var play_ticks := 0
var keys: Array[Key] = []
var first_cast := -1
var first_splash := -1
var casts := 0
var failures: Dictionary = {}
var appearance_dice := RandomNumberGenerator.new()
var cast_rows: Array[Dictionary] = []
var event_rows: Array[Dictionary] = []
var cast_data: Dictionary = {}
var active_odd := ""
var expected_day := -1
var odds_only := false
var extra_odds := false

func _initialize() -> void:
	run.call_deferred()

func move_keys(want: Array[Key]) -> void:
	for code: Key in [KEY_W, KEY_A, KEY_S, KEY_D]:
		if (code in keys) == (code in want): continue
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = code in want
		Input.parse_input_event(event)
	Input.flush_buffered_events()
	keys = want

## Use the normal Walker controller for movement. Stationary time uses real
## Angling.tick, ground, clock and weather; no extra presentation frames.
func walking(goal: Vector3, radius: float, max_ticks: int, planted := false) -> bool:
	var steps := 0
	move_keys([])
	for j in 2:
		if ticks>=LIMIT: break
		await physics_frame
		g.p.step(DT,not planted,g.p.global_position if planted else null,planted)
		if planted: step()
		else: step_clock()
	while ticks < LIMIT and steps < max_ticks:
		var delta: Vector3 = (goal - g.p.position) * Vector3(1,0,1)
		if delta.length() <= radius: break
		# A deterministic mouse turn faces the next visible waypoint; then W
		# uses Walker's normal collision/speed, not a teleport.
		g.p.rotation.y=atan2(-delta.x,-delta.z)
		var want: Array[Key] = [KEY_W]
		move_keys(want)
		await physics_frame
		g.p.step(DT, not planted, g.p.global_position if planted else null, planted)
		if planted: step()
		else: step_clock()
		steps += 1
		if planted and f.phase!="land": break
	move_keys([])
	# Settle acceleration at a real supported foot, no position assignment.
	for j in 12:
		if ticks >= LIMIT: break
		await physics_frame
		g.p.step(DT, not planted, g.p.global_position if planted else null, planted)
		if planted: step()
		else: step_clock()
	return Vector2(goal.x-g.p.position.x,goal.z-g.p.position.z).length() <= radius + .35 and g.p.is_on_floor()

func step_clock():
	ticks += 1
	play_ticks += 1
	g._tick_conditions(DT)
	if location=="tidal_flat": g.w._tide_tick(DT)

func step():
	f.ground.tick(DT)
	g.chum_drift.tick(DT)
	f.tick(DT, g.p, g.gear.tip.global_position, g.w)
	if (f.phase=="fight" and not f.native_fight()) or f.phase=="retrieve": g.gear.update_gear(f,DT)
	if f.phase=="retrieve": g.haul.follow(DT)
	step_clock()

func delay(n: int, play := true):
	for j in n:
		if ticks >= LIMIT: break
		if play:
			f.ground.tick(DT)
			step_clock()
		else: ticks += 1

func count_failure(reason: String):
	failures[reason] = int(failures.get(reason,0))+1

func cast_one() -> bool:
	if not f.equipment.broken(f.hand_slot()).is_empty():
		# Existing free service action, not a stat override. Count menu time.
		f.equipment.renew(f.hand_slot())
		delay(180, false)
	if not f.bail_open: f.toggle_bail()
	f.click(true,g.p,g.w)
	for j in (52 if location=="sanbit_reservoir" else 42):
		if ticks >= LIMIT: return false
		step()
	f.click(false,g.p,g.w)
	if f.phase != "flight":
		count_failure("cast_refused")
		return false
	casts += 1
	if first_cast<0: first_cast=ticks
	while f.phase=="flight" and ticks<LIMIT: step()
	if f.phase=="wait":
		if first_splash<0: first_splash=ticks
		if f.bail_open: f.toggle_bail()
	return f.phase=="wait"


func fight() -> void:
	var turn := 0
	var until:=mini(LIMIT,ticks+7200)
	while f.phase=="fight" and ticks<until:
		var ratio: float = float(f.state.get("tension",0.0))/maxf(f.line_limit(),1.0)
		if f.native_fight(): ratio=f.tug.ratio
		# Fixed visible-load controller: keep winding at moderate load,
		# release under high load, resume once relaxed. Lift briefly.
		if ratio>.85 and f.held: f.click(false,g.p,g.w)
		elif ratio<.65 and not f.held: f.click(true,g.p,g.w)
		f.pull(turn%240<30 and ratio<.80,g.p,g.w)
		step()
		turn+=1
		if turn%600==0: await process_frame
	f.click(false,g.p,g.w)
	f.pull(false,g.p,g.w)
	if f.phase=="idle": count_failure("fight_"+str(f.state.get("result","lost")))
	# Natural bank stage: no forced reachable flags, fish position or net.
	while f.phase=="land" and ticks<until:
		if not f.in_reach:
			var target: Vector3 = f.bank_at
			await walking(target,1.2,30,true)
			if ticks>=LIMIT or f.phase!="land": break
		var within: bool = f._within_hand(f.needs_net())
		var winding: bool = not within and f.in_reach and f.net_in<0.0
		if winding!=f.held: f.click(winding,g.p,g.w)
		var lift: bool = within and not f.needs_net()
		f.pull(lift,g.p,g.w)
		if within and f.needs_net() and not f.kicking:
			f.use_net()
		step()
		if ticks%300==0: await process_frame
	f.click(false,g.p,g.w)
	f.pull(false,g.p,g.w)


	if ticks<LIMIT and ticks>=until and f.phase in ["fight","land"] and f.can_cut_line():
		delay(48)
		if ticks<LIMIT and f.cut_line(): count_failure("policy_line_cut")

func cast_context() -> Dictionary:
	var pool: Array = f._species_odds(f._cast_bait,f._cast_rig,true)
	var sparse: Array = []
	for i in pool.size():
		if float(pool[i])>0.0: sparse.append([i,float(pool[i])])
	var at: Vector3=f.target
	var conditions: Dictionary=f.bite_conditions.duplicate(true)
	var period:=str(conditions.get("time",""))
	var local_rows: Array = []
	var strangers: Array = []
	var applicable := false
	if location=="sanbit_reservoir":
		var shares: Dictionary=f.schools.shares(at.x,at.z,period)
		applicable=not shares.is_empty()
		for i: int in shares:
			if is_equal_approx(float(shares[i]),f.Schools.STRANGER): strangers.append(i)
	elif location=="tidal_flat":
		for row: Dictionary in f.schools.schools_near(at.x,at.z,period,g.clock.minute):
			if int(row.row) not in local_rows: local_rows.append(int(row.row))
		applicable=not local_rows.is_empty()
		if applicable:
			for pair: Array in sparse:
				if int(pair[0]) not in local_rows: strangers.append(int(pair[0]))
	return {"cast":casts,"splash_tick":ticks,"conditions":conditions,
		"period":period,"calendar_day":g._day_out(),"game_minute":g.clock.minute,
		"rig":str(f._cast_rig),"bait":str(f._cast_bait),"hook":int(f.hook_size),
		"spot":str(f.spot_conditions.get("spot","open")),"target":[at.x,at.y,at.z],
		"pool_kind":"post_splash_recomputed_hook_weight_not_realized_draw",
		"weights":sparse,"odds":SurpriseOdds.panel(f,strangers,extra_odds),"suits_hook":f.suits_hook,"outside_applicable":applicable,"outside_rows":strangers,
		"residents":local_rows,"assigned_row":int(f.index),"bite_row":-1,
		"odd_eligible":f._odd_may(),"learning":f.learning(),"odd_walk_drawn":f.visitor!=null,"odd_attempt":"","odd_up":false,"hooked":false}

func observe_retrieve(walk: bool) -> void:
	if f.clung==null: return
	active_odd="walk" if walk else "cling"
	cast_data["odd_attempt"]=active_odd
	cast_data["odd_kind"]=str(f.clung.kind)

func chosen_retrieve() -> void:
	var visitor_active: bool=f.visitor!=null and float(f._visit_in)<=0.0
	f.reel_up()
	observe_retrieve(visitor_active)

func wait_bite() -> bool:
	var due:=ticks+4500
	while ticks<LIMIT and g.screen=="play" and f.phase in ["wait","bite","retrieve"]:
		if f.phase=="bite" and f.timer>=float(f.strike_window().x)+.12:
			cast_data.bite_row=int(f.index)
			cast_data["bite_tick"]=ticks
			f.click(true,g.p,g.w)
			if f.phase=="fight":
				if f.known.is_empty(): f.appearance_seed=appearance_dice.randi_range(1,2147483647)
				cast_data.hooked=true
				cast_data["native"]=f.native_fight()
				cast_data["hooked_cm"]=float(f.hooked_cm)
				return true
			count_failure("missed_strike")
			f.click(false,g.p,g.w)
			if f.phase=="retrieve": observe_retrieve(false)
		elif f.phase=="wait" and (f.robbed or (f.visitor!=null and f.felt==&"knock" and float(f._visit_in)<=0.0) or ticks>=due):
			chosen_retrieve()
		step()
	return false

func record_catch() -> void:
	var fish: Dictionary=g.pending.duplicate(true)
	if fish.is_empty():
		count_failure("missing_landed")
		return
	var row:=int(fish.id)
	var kind: int=SizeClass.of(row,float(fish.cm))
	var species: Dictionary=f.catalog[row]
	var rare:=str(species.get("rarity","common"))=="rare"
	var large:=kind>=SizeClass.BIG
	var trophy:=kind==SizeClass.TROPHY
	var big_only:=kind==SizeClass.BIG
	var cardsizes:Array=[float(fish.cm)]
	for other:Dictionary in g.strung:
		var cls:int=SizeClass.of(int(other.id),float(other.cm))
		cardsizes.append(float(other.cm))
		large=large or cls>=SizeClass.BIG
		trophy=trophy or cls==SizeClass.TROPHY
		big_only=big_only or cls==SizeClass.BIG
	var outside: bool=bool(cast_data.outside_applicable) and row in cast_data.outside_rows
	var event := {"tick":ticks,"cast":casts,"kind":"fish","row":row,"species":str(species.species_id),
		"cm":float(fish.cm),"grams":int(fish.grams),"size":str(SizeClass.KEYS[kind]),"rare":rare,
		"big":large,"big_only":big_only,"trophy":trophy,"card_sizes_cm":cardsizes,"rare_big":rare and large,"outside":outside,
		"outside_applicable":cast_data.outside_applicable,"period":cast_data.period,"visible":false,
		"union":rare or trophy or outside,"bag_nominal_points":Purse.worth(species,float(fish.cm),"bag"),
		"disposition":"pending_at_deadline","cash_delta_points":0,"keepnet_delta":0,"bucket_delta":0}
	event_rows.append(event)
	while ticks<LIMIT and g.screen=="lift":
		g.landing._process(DT)
		ticks+=1
	if g.screen=="result":
		event.visible=true
		event["visible_tick"]=ticks
	if ticks>=LIMIT or g.screen!="result": return
	delay(60,false)
	if ticks>=LIMIT: return
	var cash_before: int=f.purse.points
	var kept_before: int=f.purse.keepnet.size()
	var bait_before: int=f.purse.left(f.Baits.LIVE)
	var decision: String="bag" if g.can_bag_current() else "release"
	g.decide(decision)
	event.disposition=decision if g.screen in ["play","release"] else "uncommitted"
	event.cash_delta_points=int(f.purse.points)-cash_before
	event.keepnet_delta=int(f.purse.keepnet.size())-kept_before
	event.bucket_delta=int(f.purse.left(f.Baits.LIVE))-bait_before
	while ticks<LIMIT and g.screen=="release":
		g.landing._process(DT)
		ticks+=1

func record_haul() -> void:
	if g.haul.thing==null:
		count_failure("missing_haul")
		return
	cast_data.odd_up=true
	var event := {"tick":ticks,"cast":casts,"kind":"bycatch","method":active_odd,
		"species":str(g.haul.thing.kind),"size_cm":float(g.haul.thing.size)*100.0,"kg":float(g.haul.thing.kg),
		"period":cast_data.period,"union":true,"visible":true,"disposition":"pending_at_deadline","cash_delta_points":0}
	event_rows.append(event)
	for j in 60:
		if ticks>=LIMIT: return
		g.haul._process(DT)
		ticks+=1
	if g.screen=="haul" and not g.haul._choices.is_empty() and g.haul._choices[0][0]=="go":
		g.haul._choose(0)
		event.disposition="go"

func one(s: int) -> Dictionary:
	ticks=0; play_ticks=0; first_cast=-1; first_splash=-1; casts=0; failures={}
	cast_rows=[]; event_rows=[]; cast_data={}; active_odd=""
	var folder: String="user://surprise-%s-%d"%[location,s]
	if DirAccess.dir_exists_absolute(folder) or DirAccess.make_dir_absolute(folder)!=OK:
		return {"seed":s,"error":"seed_profile_not_empty_or_unwritable"}
	seed(s)
	g=LAKE.instantiate()
	g.save_path=folder.path_join("catch.json")
	g.aquarium_save_path=folder.path_join("decor.json")
	g._shop_profile_dir=folder
	g.weather.rng.seed=s+900000
	g.w.enable_private_construction_rng()
	root.add_child(g)
	g.set_process(false)
	g.set_physics_process(false)
	g.landing.set_process(false)
	g.haul.set_process(false)
	g.set_audio(false)
	f=g.f
	var period: String=GameClock.PERIODS[floori(float(s-1)/50.0)]
	for n in 4:
		if g.clock.period()==period: break
		if not g.choose_outing(1): break
	if location!=g.map_id: g._travel_to=location
	await physics_frame
	g.start_from_title()
	g.set_physics_process(false)
	g.set_process(false)
	g.w.set_process(false)
	if location=="tidal_flat": g.w.settle_tide()
	seed(s)
	f._odd_dice.seed=s+800000
	appearance_dice.seed=s+700000
	g.home._dice.seed=s+600000
	f.by_chance=true
	if g.map_id!=location or g.clock.period()!=period or g.screen!="play" or not f.RustTug.rated_available() or not f.rust_enabled or f.purse.points!=0 or not f.purse.keepnet.is_empty():
		var opening_error: Dictionary={"seed":s,"error":"invalid_opening","place":g.map_id,"period":g.clock.period(),"rust_enabled":bool(f.rust_enabled),"native":f.RustTug.rated_available()}
		g.free(); await process_frame
		return opening_error
	if odds_only:
		g._midnights=posmod(s-1,10)*64
		f.schools.turn(g._day_out())
		g._turn_home()
		if location=="tidal_flat": g.w._tide_bind_clock(g.clock,g._day_out()/64)
		g._sync_bite_conditions()
		g._tend_boils()
	var date: int=g._day_out()
	if expected_day<0: expected_day=date
	if not odds_only and date!=expected_day:
		g.free(); await process_frame
		return {"seed":s,"error":"wall_calendar_changed_in_shard","day":date,"expected_day":expected_day}
	var chosen_rig: String="float" if location=="sanbit_reservoir" else "bottom"
	if f.chosen_bait()!=Purse.FREE or (f.rig!=chosen_rig and not f.set_rig(chosen_rig)):
		g.free(); await process_frame
		return {"seed":s,"error":"unexpected_bait_or_rig_refused"}
	var identity: Dictionary=g.w.spawn()
	var goal: Vector3=Vector3(0,0,23.72) if location=="sanbit_reservoir" else (Vector3(0,0,17.65) if location=="tidal_flat" else Vector3(.6,0,6.65))
	var reached: bool=await walking(goal,.12,600)
	if not reached:
		var bad: Dictionary={"seed":s,"error":"start_stance_unreachable","wanted":str(goal),"actual":str(g.p.position)}
		g.free(); await process_frame
		return bad
	var from: Vector3=g.p.position
	var opening: Dictionary={"date":date,"period":period,"minute":g.clock.minute,"rig":f.rig,"hook":f.hook_size,
		"bait":f.chosen_bait(),"gear":str(f.effective_gear_stages()),"weather":g.weather.current,"stance":[from.x,from.y,from.z],"native":f.RustTug.rated_available()}
	ticks=0; play_ticks=0
	if odds_only:
		g.p.rotation.y=0.0 if location=="sanbit_reservoir" else float(identity.yaw)
		g.p.eye.rotation.x=float(identity.pitch) if location!="sanbit_reservoir" else -.11
		if not cast_one():
			g.free(); await process_frame
			return {"seed":s,"error":"odds_cast_refused","place":location,"date":date,"period":period}
		var cell:Dictionary={"seed":s,"place":location,"date":date,"period":period,"opening":opening,"cast":cast_context()}
		f.cancel()
		g.free(); await process_frame
		return cell
	var consecutive_refused:=0
	while ticks<LIMIT and g.screen=="play" and f.phase=="idle":
		if Vector2(goal.x-g.p.position.x,goal.z-g.p.position.z).length()>.20:
			if not await walking(goal,.12,600):
				if ticks>=LIMIT: break
				count_failure("return_stance_unreachable")
				break
		elif location=="tidal_flat":
			move_keys([])
			for j in 12:
				if ticks>=LIMIT: break
				await physics_frame
				g.p.step(DT,true)
				step_clock()
			if ticks>=LIMIT: break
			if not g.p.is_on_floor():
				count_failure("tide_stance_unsupported")
				break
		g.p.rotation.y=0.0 if location=="sanbit_reservoir" else float(identity.yaw)
		g.p.eye.rotation.x=float(identity.pitch) if location!="sanbit_reservoir" else -.11
		var legal: bool=cast_one()
		if not legal:
			if ticks>=LIMIT: break
			consecutive_refused+=1
			if consecutive_refused>=3: break
			delay(120)
			await process_frame
			continue
		consecutive_refused=0
		active_odd=""
		cast_data=cast_context()
		cast_rows.append(cast_data)
		if wait_bite(): await fight()
		if g.screen=="lift": record_catch()
		elif g.screen=="haul": record_haul()
		if g.screen=="play" and f.phase=="idle":
			g._mind_purse()
			delay(90)
		await process_frame
	var sale: int=f.purse.sale_total(f.catalog)
	var cash: int=f.purse.points
	var out: Dictionary={"schema":1,"place":location,"seed":s,"opening":opening,"ticks":ticks,"play_ticks":play_ticks,
		"attempted_casts":casts,"casts":cast_rows,"events":event_rows,"failures":failures,"phase":str(f.phase),"screen":str(g.screen),
		"economy":{"wallet_net_points":cash,"carry_sale_quote_points":sale,"realized_sale_points":0,"bait_expense_points":0,
			"repair_expense_points":0,"carry_fish":f.purse.keepnet.size(),"keepnet_clock":f.purse.keepnet_clock,
			"immediate_cash_plus_quote_points":cash+sale}}
	if ticks!=LIMIT: out["error"]="unresolved_loop_before_horizon"
	move_keys([])
	g.set_audio(false)
	g.free()
	await process_frame
	return out

func run() -> void:
	var args:=OS.get_cmdline_user_args()
	var profile:=OS.get_environment("SURPRISE_PROFILE").simplify_path()
	var data:=ProjectSettings.globalize_path("user://").simplify_path()
	if DisplayServer.get_name()!="headless" or profile.is_empty() or not profile.is_absolute_path() or profile=="/" or profile!=OS.get_environment("XDG_DATA_HOME").simplify_path() or not data.begins_with(profile+"/") or not DirAccess.get_files_at("user://").is_empty():
		printerr("SURPRISE requires headless and a new isolated SURPRISE_PROFILE=XDG_DATA_HOME")
		quit(2); return
	if args.size()<4 or args[0] not in PLACES or not args[1].is_valid_int() or not args[2].is_valid_int() or not args.has("--rust-fight"):
		printerr("++ PLACE START COUNT --rust-fight, seeds 1..200")
		quit(2); return
	location=args[0]
	odds_only=args.has("--odds-only")
	extra_odds=args.has("--extra-odds")
	var start:=int(args[1])
	var count:=int(args[2])
	if start<1 or count<1 or start+count>201:
		quit(2); return
	for s in range(start,start+count):
		var row: Dictionary=await one(s)
		print("SURPRISE_ODDS " if odds_only else "SURPRISE_ROW ",JSON.stringify(row))
		if row.has("error"):
			quit(1); return
	quit(0)
