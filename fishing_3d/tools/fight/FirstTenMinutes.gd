extends SceneTree
## Diagnostic only: 200 reproducible fresh-save outings, no gameplay parameter changes.
## Run in an isolated XDG profile after import and ABI3 build:
## godot --headless --audio-driver Dummy --fixed-fps 60 --script tools/fight/FirstTenMinutes.gd ++ 1 200 --rust-fight
const LAKE := preload("res://Lake.tscn")
const Purse := preload("res://scripts/shop/Purse.gd")
const Requests := preload("res://scripts/records/Requests.gd")
const DT := 1.0 / 60.0
const LIMIT := 36000
const CHARGE := 52
var g
var f
var ticks := 0
var keys: Array[Key] = []
var first_cast := -1
var first_splash := -1
var first_bite := -1
var first_land := -1
var first_fish := {}
var casts := 0
var landings := 0
var failures := {}
var native_fights := 0
var classic_fights := 0
var quote_first := -1
var actual_first := -1
var gear_fish := -1
var sale_amount := 0
var first_gear_points := 0
var gear_options: Array = []
# Optional replay input: keep fishing to 600s without the station detour.
# This arm measures quotes only, not a real purchase button.
var full_window:=false
var appearance_dice := RandomNumberGenerator.new()
var trace: Array = []


func _initialize():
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
	g._tick_conditions(DT)

func step():
	f.ground.tick(DT)
	f.tick(DT, g.p, g.gear.tip.global_position, g.w)
	if f.phase=="fight" and not f.native_fight(): g.gear.update_gear(f,DT)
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
	for j in CHARGE:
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

func wait_bite() -> bool:
	while ticks<LIMIT and f.phase in ["wait","bite","retrieve"]:
		if f.phase=="bite":
			if first_bite<0: first_bite=ticks
			# Follow the float's normal strike window, with 120 ms reaction.
			if f.timer>=float(f.strike_window().x)+.12:
				f.click(true,g.p,g.w)
				if f.phase=="fight":
					# Individual.new_seed() randomizes independently of seed().
					# Fix only that uniformly drawn appearance/bank-kick stream in
					# the diagnostic; no species, length, price or fight override.
					if f.known.is_empty(): f.appearance_seed=appearance_dice.randi_range(1,2147483647)
					native_fights+=int(f.native_fight())
					classic_fights+=int(not f.native_fight())
					return true
				count_failure("missed_strike")
				f.click(false,g.p,g.w)
		elif f.phase=="wait" and f.robbed:
			f.reel_up()
		step()
		if g.screen=="haul": break
	return false

func fight() -> void:
	var turn := 0
	while f.phase=="fight" and ticks<LIMIT:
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
	while f.phase=="land" and ticks<LIMIT:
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

func keep_caught():
	if g.screen!="lift": return
	landings+=1
	if first_land<0:
		first_land=ticks
		var rec: Dictionary = g.pending
		var row: Dictionary = f.catalog[int(rec.id)]
		first_fish={"name":row.name,"species":row.species_id,"cm":float(rec.cm),"grams":int(rec.grams),"appearance_seed":int(rec.get("appearance_seed",0)),
			"bag_quote_won":Purse.worth(row,float(rec.cm),"bag")*Purse.WON,
			"release_quote_won":Purse.worth(row,float(rec.cm),"release")*Purse.WON}
	while g.screen=="lift" and ticks<LIMIT:
		g.landing._process(DT)
		ticks+=1
	if g.screen!="result" or ticks>=LIMIT: return
	var species: String = str(f.catalog[int(g.pending.id)].species_id)
	var cm: float=float(g.pending.cm)
	var nominal: int=Purse.worth(f.catalog[int(g.pending.id)],cm,"bag")
	var before_bait: int=f.purse.left(f.Baits.LIVE)
	var before_sale: int = f.purse.sale_total(f.catalog)
	var before_cash: int = f.purse.points
	# Always keep into the bag. The normal small-fish bait exception still applies.
	delay(60,false)
	if ticks>=LIMIT: return
	g.decide("bag")
	if g.screen!="play":
		count_failure("save_or_admission")
		return
	var sale_delta: int = f.purse.sale_total(f.catalog)-before_sale
	if landings==1:
		first_fish["sellable_won"]=sale_delta*Purse.WON
		first_fish["immediate_cash_won"]=(f.purse.points-before_cash)*Purse.WON
	trace.append({"t":ticks,"species":species,
		"sale_quote":f.purse.sale_total(f.catalog),"cash":f.purse.points,"cm":cm,"nominal_points":nominal,
		"bucket_delta":f.purse.left(f.Baits.LIVE)-before_bait,"half_points":int(g.card._live_value) if f.purse.left(f.Baits.LIVE)>before_bait else 0})
	# The point at which the bag could pay for the cheapest unowned equipment.
	if quote_first<0 and f.purse.points+f.purse.sale_total(f.catalog)>=60:
		quote_first=ticks
		gear_fish=landings

func station():
	# Route from dock towards the lodge step. Keep real walking and gate.
	if not await walking(Vector3(0,0,36),.30,1000): count_failure("walk_dock")
	print("ROUTE_DOCK ",g.p.position," tick=",ticks)
	if not await walking(Vector3(0,0,40.5),.35,600): count_failure("walk_shore")
	print("ROUTE_SHORE ",g.p.position," tick=",ticks)
	if not await walking(Vector3(3.15,0,42),.30,600): count_failure("walk_lodge")
	if ticks>=LIMIT: return
	var at: Vector3 = g.p.position
	print("FIRST10_STATION ",at," tick=",ticks," deadline=",LIMIT)
	var toward: Vector3 = (Vector3(g.w.DOOR.x+.4,at.y,g.w.DOOR.z)-at).normalized()
	g.p.rotation.y=atan2(-toward.x,-toward.z)
	await physics_frame
	g.p.step(DT,true)
	if not g._can_open_shop():
		count_failure("shop_gate")
		print("FIRST10_GATE ",g.p.position," floor=",g.p.is_on_floor()," yaw=",g.p.rotation.y)
		return
	g._open_shop()
	if g.screen!="shop":
		count_failure("shop_open")
		return
	delay(120,false)
	if ticks>=LIMIT: return
	# Same atomic transaction as StationShop's sell-all callback.
	var result: Dictionary=f.purse.sell_all(f.catalog)
	if not str(result.get("why","")).is_empty():
		count_failure("sale_failed")
		return
	sale_amount=int(result.get("points",0))
	first_gear_points=f.purse.points
	g.station_shop.show_tab(&"goods")
	g.station_shop.shelf.refresh()
	for id: Variant in g.station_shop.shelf._rows:
		if str(id).begins_with("gear:"):
			var button: Button=g.station_shop.shelf._rows[id].buy
			if button.visible and not button.disabled: gear_options.append(str(id))
	if not gear_options.is_empty(): actual_first=ticks

func one(s: int) -> Dictionary:
	ticks=0;first_cast=-1;first_splash=-1;first_bite=-1;first_land=-1;first_fish={};casts=0;landings=0;failures={};native_fights=0;classic_fights=0
	quote_first=-1;actual_first=-1;gear_fish=-1;sale_amount=0;first_gear_points=0;gear_options=[];trace=[]
	var folder: String="user://first10-seed-%d"%s
	if DirAccess.dir_exists_absolute(folder): return {"seed":s,"error":"profile_not_empty"}
	DirAccess.make_dir_absolute(folder)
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
	g.set_audio(false)
	f=g.f
	await physics_frame
	g.start_from_title()
	g.set_physics_process(false)
	g.set_process(false)
	seed(s)
	f._odd_dice.seed=s+800000
	appearance_dice.seed=s+700000
	g.home._dice.seed=s+600000
	# A scripted run normally disables chance objects; use ordinary game setting.
	f.by_chance=true
	var opening: Dictionary={"map":g.map_id,"gear":str(f.effective_gear_stages()),"hook":f.hook_size,"bait":f.chosen_bait(),"rig":f.rig,"weather":g.weather.current,"minute":g.clock.minute,"day":g._day_out(),"points":f.purse.points,"records":g.records.size(),"native":f.RustTug.rated_available()}
	if g.map_id!="sanbit_reservoir" or f.purse.points!=0 or g.records.size()!=0 or not f.RustTug.rated_available():
		g.free()
		return {"seed":s,"error":"invalid_new_profile","opening":opening}
	# Stand on the normal dock head, not at a fabricated cast/landing position.
	var reached: bool=await walking(Vector3(0,0,23.72),.12,600)
	if not reached: count_failure("dock_route")
	g.p.rotation.y=0.0
	g.p.eye.rotation.x=-.11
	if OS.get_cmdline_user_args().has("--route-only"):
		await station()
		var result: Dictionary={"seed":s,"gate":g.screen=="shop","ticks":ticks,"position":str(g.p.position),"failures":failures}
		g.free()
		await process_frame
		return result
	while reached and ticks<LIMIT and g.screen=="play" and (quote_first<0 or full_window):
		if f.phase!="idle": break
		if not cast_one():
			if ticks>=LIMIT: break
			delay(120)
			if casts==0: break
			continue
		var hooked: bool=await wait_bite()
		if hooked: await fight()
		if g.screen=="lift": keep_caught()
		elif g.screen=="haul":
			g.haul_done(g.haul.thing,"go")
		if f.phase!="idle" or g.screen!="play": break
		delay(90)
		await process_frame
	if not full_window and quote_first>=0 and ticks<LIMIT and g.screen=="play": await station()
	var out: Dictionary={"seed":s,"opening":opening,"ticks":ticks,"full_window":full_window,"first_cast_tick":first_cast,"first_splash_tick":first_splash,"first_bite_tick":first_bite,"first_land_tick":first_land,
		"first_fish":first_fish,"casts":casts,"landings":landings,"native_fights":native_fights,"classic_fights":classic_fights,
		"quote_first_tick":quote_first,"gear_first_tick":actual_first,"gear_fish":gear_fish,"sale_amount_points":sale_amount,
		"gear_points":first_gear_points,"gear_options":gear_options,"failures":failures,"final_screen":g.screen,"final_phase":f.phase,"trace":trace}
	move_keys([])
	g.set_audio(false)
	g.free()
	await process_frame
	return out

func run():
	var args=OS.get_cmdline_user_args()
	var profile: String=OS.get_environment("FIRST10_PROFILE").simplify_path()
	var xdg: String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	var data: String=ProjectSettings.globalize_path("user://").simplify_path()
	if profile.is_empty() or profile!=xdg or not data.begins_with(profile+"/") or not DirAccess.get_files_at("user://").is_empty():
		printerr("FIRST10 requires FIRST10_PROFILE=XDG_DATA_HOME and a new isolated user://")
		quit(2)
		return
	if args.size()<2 or not args[0].is_valid_int() or not args[1].is_valid_int() or not args.has("--rust-fight"):
		printerr("Use ++ START COUNT --rust-fight, with empty isolated XDG_DATA_HOME")
		quit(2)
		return
	full_window=args.has("--full-window")
	if int(args[0])<0 or int(args[1])<1 or int(args[1])>200:
		quit(2)
		return
	for s in range(int(args[0]),int(args[0])+int(args[1])):
		var result: Dictionary=await one(s)
		print("FIRST10_ROW ",JSON.stringify(result))
		if result.has("error"):
			quit(1)
			return
	quit(0)
