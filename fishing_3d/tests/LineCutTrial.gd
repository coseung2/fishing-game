extends "res://tools/CheckedTree.gd"
## CI: (?m)^LINE_CUT checks=[1-9]\d* failures=0 cuts=[1-9]\d* native=false$
## Actual Lake/Angling/Camp with synthetic physical-key injection (not OS
## device input). The cut clock is real elapsed time even under fixed-step
## physics; only the bite/species/seeds are fixtures.
const Land:=preload("res://tests/Land.gd")
const DT:=1.0/60.0
var g
var checks:=0
var failures:=0
var captures:=0
var cuts:=0

func set_fixture_drag(f, step:int) -> void:
	if f.rust_enabled and f.RustTug.rated_available():
		f._reset_rated_drag()
		f._rated_drag=step
	else:
		f.tug_drag=step

func _initialize(): run.call_deferred()

func check(ok:bool,what:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("LINE_CUT_FAIL ",what)

func q(down:bool,echo:=false)->void:
	var e:=InputEventKey.new()
	e.keycode=KEY_Q
	e.physical_keycode=KEY_Q
	e.pressed=down
	e.echo=echo
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	check(Input.is_physical_key_pressed(KEY_Q)==down,"synthetic physical Q poll")

func tick()->void:
	await physics_frame
	g._physics_process(DT)

func until_elapsed(s:float)->void:
	var start:=Time.get_ticks_usec()
	while Time.get_ticks_usec()-start<int(s*1000000):
		await tick()

func slot()->int: return g.camp.hand

func repair()->void:
	var f=g.f
	for part in f.equipment.PARTS.size():
		if f.equipment.rows[slot()][part]>0.0:
			f.equipment.service(slot(),part,true)

func cast(rig:String)->bool:
	var f=g.f
	f.cancel()
	if not f.set_rig(rig):return false
	seed(1221)
	if not f.bail_open:f.toggle_bail()
	f.click(true,g.p,g.w)
	f.tick(.72,g.p)
	f.click(false,g.p,g.w)
	if f.phase!='flight':return false
	for i in 180:
		f.tick(DT,g.p,g.gear.tip.global_position,g.w)
		if f.phase=='wait':return true
	return false

func strike(id:String,cm:float,roll:=123)->bool:
	var f=g.f
	f.index=f.catalog.find_custom(func(row):return row.species_id==id)
	if f.index<0:return false
	if f.spin!=null:
		# A real completed lure cast, then deterministic take.
		f.phase='bite';f.timer=.20
	else:
		f._tell_bite(0)
		Land.bite_soon(f)
		for i in 600:
			f.tick(DT,g.p,g.gear.tip.global_position,g.w)
			if f.phase=='bite':break
		if f.phase!='bite':return false
		Land.strike_ready(f)
	f.tug_seed=roll
	f.tug_length_cm=cm
	if f.bail_open:f.toggle_bail()
	seed(roll)
	if f.spin!=null:f.pull(true,g.p,g.w)
	else:f.click(true,g.p,g.w)
	return f.phase=='fight'

func start(held:=true)->void:
	g.f.held=held
	g.f.pulling=false
	q(true)

func ledger()->Dictionary:
	var f=g.f
	return {'bait':f.purse.bait.duplicate(true) if f.purse!=null else {},
		'paid':f.purse.paid.duplicate() if f.purse!=null else [],
		'points':f.purse.points if f.purse!=null else 0,
		'records':g.records.duplicate(true),'ext':g.ext_records.duplicate(true),
		'log':f.catch_log.count(),'pending':g.pending.duplicate(true),'captures':captures}

func finish_cut(label:String,begin_us:int,before_ledger:Dictionary,prior_wear:PackedFloat64Array)->void:
	var f=g.f
	var gen:int=g.line_cut_generation()
	while f.phase in ['fight','land'] and Time.get_ticks_usec()-begin_us<1600000:
		await tick()
	var elapsed:=Time.get_ticks_usec()-begin_us
	check(f.phase=='idle' and f.state.get('result')=='line_cut' and g.line_cut_generation()==gen+1,label+": actual emergency cut")
	check(elapsed>=800000 and elapsed<1600000,label+": real elapsed threshold (not .5s)")
	check(not g.line_cut_active() and g.line_cut_progress()==0.0,label+": timer zero / completion receipt")
	check(not f.held and not f.pulling and not g.gear.line.visible and not f.in_hand(),label+": existing slack/release path")
	check(ledger()==before_ledger and f._spent=='',label+": no catch, credit, request, or second debit/refund")
	var wear:PackedFloat64Array=f.equipment.rows[slot()]
	var preserves:bool=wear[2]==1.0 and f.wear_slot==-1
	for part in wear.size():
		if part!=2:
			preserves=preserves and wear[part]>=prior_wear[part] and wear[part]<1.0
	check(preserves,label+": only leader terminal, accrued wear retained")
	if f.tug!=null and f.tug.has_method('advance_native'):
		check(wear==f.tug.wear and f.tug.broken_part=='leader',label+": exact live native wear vector")
	var restored=load("res://scripts/fishing/TackleWear.gd").new()
	restored.load_for(g.save_path)
	var err:=0.0
	for part in wear.size():err=maxf(err,absf(restored.rows[slot()][part]-wear[part]))
	check(err<1e-12,label+": saved wear roundtrip")
	var digest:=FileAccess.get_sha256(restored.path)
	var committed:int=g.line_cut_generation()
	var kind:StringName=g.tackle_news
	check(kind==&"cut",label+": one dedicated sound")
	for i in 5:await tick()
	check(g.line_cut_generation()==committed and FileAccess.get_sha256(restored.path)==digest,label+": same hold no second cut/write")
	q(false)
	check(not g.line_cut_active() and g.line_cut_progress()==0.0,label+": release cleared")
	print("LINE_CUT_CASE ",label," elapsed_us=",elapsed," wear=",wear)
	cuts+=1

func interrupt(kind:String)->void:
	start()
	await until_elapsed(.20)
	check(g.line_cut_active() and g.line_cut_progress()>0.0,kind+": armed")
	if kind=='focus': g._notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	else:g.menu('pause')
	check(g.line_cut_progress()==0.0 and not g.line_cut_active(),kind+": reset")
	g.menu('play');g.pointer.mode='drag'
	g.f.held=true
	await until_elapsed(.86)
	check(g.f.phase=='fight' and g.line_cut_progress()==0.0 and not g.line_cut_active(),kind+": held Q never auto-rearms on resume")
	q(false)

func secured_finish()->void:
	var f=g.f
	if f.rust_enabled and f.RustTug.rated_available(): set_fixture_drag(f,6)
	check(cast('float') and strike('crucian_carp',35.0),"small fish continue")
	for i in 4800:
		f.held=true;f.pulling=false
		f.tick(DT,g.p,g.gear.tip.global_position,g.w)
		if f.phase!='fight': break
	check(f.phase=='land',"small fish really reaches bank")
	if f.phase=='land':
		for i in 3600:
			if f.in_hand() or f.phase!='land': break
			if not f.in_reach: Land.step_to_edge(f,g.p,DT)
			var act:StringName=Land._step(f,true)
			f.held=act==&"wind"
			f.pulling=act==&"lift" or f.held
			if act==&"net":f.use_net()
			f.tick(DT,g.p,g.gear.tip.global_position,g.w)
		check(f.in_hand(),"real landed-in-hand state before commit")
		var before_receipt:int=g.line_cut_generation()
		q(true)
		check(not g.line_cut_active() and g.line_cut_progress()==0.0,"secured fish cannot arm Q")
		await until_elapsed(.86)
		q(false)
		check(g.line_cut_generation()==before_receipt,"secured fish hold cannot cut")
		# At a slow headless frame rate .86 real seconds can contain less
		# than the existing hand-lift animation's simulation duration.
		for i in 240:
			if captures==1:break
			await tick()
	print("LINE_CUT_CONTINUED_SMALL captures=",captures," screen=",g.screen," phase=",f.phase," pending=",g.pending.get('id',-1))
	check(captures==1 and g.screen in ['lift','result'] and g.pending.get('id',-1)==f.index,"only the continued fish landed")
	var receipt:int=g.line_cut_generation()
	q(true);q(false)
	check(g.line_cut_generation()==receipt and captures==1,"committed catch cannot be undone with Q")

## Matched actual Lake continuation with the same weak tackle. The catalog
## bottom temperament changes which physical limit is reached first. Keep
## the original seed7 break and a separate actual full-spool case, rather
## than accepting either result from either seed.
func native_continue(cm:float,seed_value:int,expected:String,drag_step:=2)->PackedFloat64Array:
	var f=g.f
	var captures_before:=captures
	set_fixture_drag(f,drag_step)
	check(cast('bottom') and strike('pirarucu',cm,seed_value) and f.native_fight(),"15kg continued native seed "+str(seed_value))
	if not f.native_fight(): return PackedFloat64Array()
	var t=f.tug
	var maximum:=0.0
	for step in 7200:
		var last:String=f.phase
		f.held=true;f.pulling=step%240<30
		f.tick(DT,g.p,g.gear.tip.global_position,g.w)
		maximum=maxf(maximum,t.line)
		if f.phase!='fight':
			g.tackle_news=StringName()
			g._tackle_sounds(last) # same terminal classifier as Lake._physics_process
			check(g.tackle_news==&"snap","natural "+expected+" makes one existing SNAP")
			g.tackle_news=StringName()
			g._tackle_sounds("idle")
			check(g.tackle_news==StringName(),"next idle step does not repeat SNAP")
			break
		g._tackle_sounds(last)
	var continued:PackedFloat64Array=f.equipment.rows[slot()].duplicate()
	var result:String=t.result
	print("LINE_CUT_CONTINUE seed=",seed_value," result=",result," time=",t.time," max_line=",maximum," line=",t.line," remaining=",t.remaining_m," bound=",t.spool_bound," wear=",continued)
	check(f.phase=='idle' and result==expected and f.state.get('result')==expected and captures==captures_before,"weak 15kg exact terminal, never caught seed "+str(seed_value))
	if expected=='leader_break':
		check(maximum<100.0 and t.line<100.0 and t.remaining_m>0.0 and not t.spool_bound,"seed7 actual leader break before full spool")
	else:
		check(maximum==100.0 and t.line==100.0 and t.remaining_m==0.0 and t.spool_bound,"seed123 reaches actual 100m spool_out")
	check(t.broken_part=='leader' and t.wear[2]==1.0 and continued[2]==1.0 and f.wear_slot==-1,"real leader failure finalized once seed "+str(seed_value))
	var restored=load("res://scripts/fishing/TackleWear.gd").new()
	restored.load_for(g.save_path)
	var save_error:=0.0
	for part in continued.size():
		save_error=maxf(save_error,absf(restored.rows[slot()][part]-continued[part]))
	check(save_error<1e-12 and restored.rows[slot()][2]==1.0,"natural failure actual wear saved seed "+str(seed_value))
	print("LINE_CUT_NATURAL_WEAR seed=",seed_value," saved_error=",save_error)
	return continued

func native_spool_compare()->void:
	var f=g.f
	var row:Dictionary=f.catalog[f.catalog.find_custom(func(r):return r.species_id=='pirarucu')]
	var cm:float=pow(15000.0/float(row.grams_per_cm3),1.0/3.0)
	# ABI3 low drag preserves energy: seed7 at 2 clicks now pays out all 100m.
	# 6 clicks still gives an actual pre-capacity leader break on that seed.
	var break_drag:=6 if f.RustTug.rated_available() else 2
	var continued:=native_continue(cm,7,'leader_break',break_drag)
	repair()
	set_fixture_drag(f,break_drag)
	check(cast('bottom') and strike('pirarucu',cm,7) and f.native_fight(),"15kg cut matched native trial")
	var before:=ledger()
	var accrued:PackedFloat64Array=f.tug.wear.duplicate()
	var began:=Time.get_ticks_usec()
	start()
	await finish_cut("15kg early cut",began,before,accrued)
	print("LINE_CUT_WEAR_COMPARE continued=",continued," cut=",f.equipment.rows[slot()])
	repair()
	native_continue(cm,123,'spool_out')
	repair()

func run():
	var a:=OS.get_cmdline_user_args()
	var old:=a.has('--expect-incompatible-dll') or a.has('--expect-old-dll')
	var abi2:=a.has('--expect-abi2')
	var missing:=a.has('--expect-no-native')
	var native:=a.has('--rust-fight') and not old and not missing
	var folder:=DirAccess.create_temp("line-cut-XXXXXX")
	g=load("res://Lake.tscn").instantiate()
	g.save_path=folder.get_current_dir().path_join("save.json")
	g.aquarium_save_path=folder.get_current_dir().path_join("decor.json")
	g._shop_profile_dir=folder.get_current_dir()
	root.add_child(g)
	await process_frame
	g.menu('play');g.pointer.mode='drag'
	g.p.position=Vector3(0,g.p.position.y,24.5)
	for i in 20:await physics_frame
	g.set_physics_process(false)
	var f=g.f
	f.landed.connect(func(_i,_cm):captures+=1)
	g._landed_once=true # established profile fixture, not a fabricated catch
	if a.has('--only-spool-sound'):
		check(native,"native extension required for actual spool outcome")
		if native: await native_spool_compare()
		print("LINE_CUT_SPOOL_SOUND checks=",checks," failures=",failures)
		g.queue_free()
		await process_frame
		await process_frame
		quit(0 if failures==0 else 1)
		return
	if a.has('--only-secured'):
		await secured_finish()
		print("LINE_CUT_SECURED checks=",checks," failures=",failures," native=",native)
		g.queue_free()
		await process_frame
		await process_frame
		quit(0 if failures==0 else 1)
		return
	# Seed only a disposable wallet, then use the actual purchase and cast
	# accounting. The accepted counted bait is spent once at splash.
	var has_counted:bool=f.purse!=null and f.counts_bait() and f.baits.has("paste")
	var bait_before:=0
	if has_counted:
		f.purse.points=100
		check(f.purse.buy_bag("paste")=="" or f.purse.left("paste")>0,"fixture paid bait acquired through purse")
		f.bait=f.baits.find("paste")
		bait_before=f.purse.left("paste")
	check(cast('float') and strike('crucian_carp',35.0),"actual held float strike")
	check(has_counted and bait_before>0 and f.purse.left("paste")==bait_before-1 and f._spent=="paste","one legitimately consumed paid bait at cast")
	check(f.native_fight()==native,"selected expected solver")
	if abi2: check(f.native_fight() and f.RustTug.native_version()==2 and not f.RustTug.rated_available(),"actual ABI2 legacy native")
	if old or missing:
		check(ClassDB.class_exists(&"RustFishingFight")==old and not f.RustTug.available(),"actual old/missing extension capability control")

	# Short Q must not reset the crank, mouse gesture, or the fish at all.
	f.held=true;f.pulling=true
	var prior_gen:int=g.line_cut_generation()
	start()
	f.pulling=true
	check(g.line_cut_active() and f.held and f.pulling,"first down arms at progress zero without reset")
	await until_elapsed(.53)
	check(f.phase=='fight' and g.line_cut_generation()==prior_gen and g.line_cut_progress()<1.0,"old .5-second threshold not a cut")
	q(false)
	check(f.phase=='fight' and f.held and f.pulling and g.line_cut_progress()==0.0,"short release no reset")
	await interrupt('menu')
	await interrupt('focus')
	# Fresh release/repress works; an echo cannot reset the elapsed clock.
	var before:=ledger()
	var accrued:PackedFloat64Array=f.tug.wear.duplicate() if f.native_fight() else f.equipment.rows[slot()].duplicate()
	var began:=Time.get_ticks_usec()
	start()
	await until_elapsed(.25)
	var progress:float=g.line_cut_progress()
	q(true,true)
	check(g.line_cut_progress()>=progress,"echo cannot rearm/reset elapsed")
	await finish_cut("float",began,before,accrued)
	check(f.purse.left("paste")==bait_before-1,"cut did not refund or spend the same paid bait twice")
	repair()
	f.bait=f.baits.find("worm")
	if old or missing:
		print("LINE_CUT_FALLBACK checks=",checks," failures=",failures," cuts=",cuts," old=",old," missing=",missing)
		g.queue_free()
		await process_frame
		await process_frame
		quit(0 if failures==0 else 1)
		return

	# A canceled fight, even if a fresh strike follows while Q is still
	# physically held, cannot borrow the old contact.
	check(cast('float') and strike('crucian_carp',35.0),"second real cast")
	start()
	await until_elapsed(.18)
	f.cancel()
	check(cast('float') and strike('crucian_carp',35.0),"real cancel and recast under old Q")
	await until_elapsed(.85)
	check(f.phase=='fight' and not g.line_cut_active() and g.line_cut_progress()==0.0,"new fish cannot inherit hold")
	q(false)
	f.cancel()

	# Actual lure cast/strike, not a converted Rust scope.
	check(cast('lure') and f.spin!=null and strike('largemouth_bass',35.0),"actual lure cast/right strike")
	check(not f.native_fight(),"lure retains existing solver")
	before=ledger();accrued=f.equipment.rows[slot()].duplicate();began=Time.get_ticks_usec()
	start()
	await finish_cut("lure",began,before,accrued)
	repair()

	# Existing waiting Q is immediate retrieval, without leader wear.
	check(cast('float'),"actual waiting cast")
	q(true);q(false)
	check(f.phase=='retrieve' and f.equipment.rows[slot()][2]==0.0 and not g.line_cut_active(),"waiting Q unchanged")
	f.cancel()

	# One rod laid down, another held: cutting the latter cannot touch the
	# parked rod, its bait, or its equipment. Real Camp entry points.
	check(cast('float'),"parkable cast")
	g.camp.press(0)
	g.camp.press(1)
	check(g.camp.hand==1 and g.camp.laid(0),"real parked other rod")
	var other:PackedFloat64Array=f.equipment.rows[0].duplicate()
	var parked=g.camp.casts[0]
	check(cast('float') and strike('crucian_carp',35.0),"other held rod strikes")
	before=ledger();accrued=f.tug.wear.duplicate() if f.native_fight() else f.equipment.rows[slot()].duplicate();began=Time.get_ticks_usec()
	start()
	await finish_cut("other held",began,before,accrued)
	check(g.camp.casts[0]==parked and g.camp.laid(0) and f.equipment.rows[0]==other,"parked rod/gear untouched")
	repair()
	g.camp.gather()
	if g.camp.hand!=0:g.camp.press(0)

	# Matched physical giant: ordinary spool terminal vs emergency cut.
	if native: await native_spool_compare()

	# Native and Classic each reach real bank using existing game ticks.
	# One fish deliberately cut at the bank, another actually landed.
	if f.rust_enabled and f.RustTug.rated_available(): set_fixture_drag(f,6)
	check(cast('float') and strike('crucian_carp',35.0),"real bank candidate")
	var bank_q:=false
	for i in 4800:
		if not bank_q and f.phase=='fight':
			var metres:float=f.tug.line if f.native_fight() else float(f.state.distance)*f._per_unit()
			if metres<=f._bank_m+3.0:
				before=ledger();accrued=f.tug.wear.duplicate() if f.native_fight() else f.equipment.rows[slot()].duplicate();began=Time.get_ticks_usec()
				start()
				bank_q=true
		f.held=true;f.pulling=false
		f.tick(DT,g.p,g.gear.tip.global_position,g.w)
		if f.phase!='fight': break
	check(f.phase=='land' and not f.in_hand(),"actual bank, fish not yet secured")
	if f.phase=='land':
		check(bank_q and g.line_cut_active(),"same fish fight-to-land preserves held Q")
		if not bank_q:
			before=ledger();accrued=f.tug.wear.duplicate() if f.native_fight() else f.equipment.rows[slot()].duplicate();began=Time.get_ticks_usec()
			start(false)
		f.held=false
		await finish_cut("bank",began,before,accrued)
		repair()

	# Real Fuji map/branched rig; seed the bite until the existing string
	# system actually hooks several fish. Only one held leader is cut.
	check(g.travel("fuji_lake"),"actual Fuji travel")
	await process_frame
	var multi:=false
	for roll in [7,42,123,19,99,22,25,50]:
		if cast("wakasagi") and strike("bingeo",9.0,roll) and not f.strung.is_empty():
			multi=true
			break
		f.cancel()
	check(multi and f._cast_rig=="wakasagi" and not f.native_fight(),"actual multi-smelt string stays Classic")
	if multi:
		print("LINE_CUT_MULTI attached=",1+f.strung.size())
		before=ledger();accrued=f.equipment.rows[slot()].duplicate();began=Time.get_ticks_usec()
		start(false)
		await finish_cut("multi-smelt string",began,before,accrued)
		check(f.strung.is_empty(),"all attached fish gone through one leader, no catch")
		repair()
	else:f.cancel()
	check(g.travel("sanbit_reservoir"),"actual return to reservoir")
	g.p.position=Vector3(0,g.p.position.y,24.5)
	await process_frame
	await secured_finish()
	print("LINE_CUT checks=",checks," failures=",failures," cuts=",cuts," native=",native)
	g.queue_free()
	await process_frame
	await process_frame
	quit(0 if failures==0 else 1)
