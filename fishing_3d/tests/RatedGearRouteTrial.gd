extends "res://tools/CheckedTree.gd"
## ++ --rust-fight --ci-smoke selects only the existing successful giant case.
const Land := preload('res://tests/Land.gd')
const GearStages := preload('res://scripts/fishing/GearStages.gd')
const RustTug := preload('res://scripts/fishing/RustTug.gd')
const DT := 1.0/60.0
const Cases := [
	['sanbit_reservoir','crucian_carp',24.0,5,3.8,3.06,1.0,6,0.0,75.0,8.0],
	['sanbit_reservoir','largemouth_bass',35.0,7,5.6,4.5,1.0,11,0.75,155.0,8.0],
	['sanbit_reservoir','mid_latitude_carp',66.5,9,8.1,6.5,2.25/1.495514125,4,0.30,155.0,16.0],
	['sanbit_reservoir','mid_latitude_carp',66.5,9,8.1,6.5,2.25/1.495514125,10,0.75,155.0,16.0],
	['sanbit_reservoir','mid_latitude_carp',66.5,9,8.1,6.5,2.25/1.495514125,14,0.95,155.0,16.0],
	['cypress_bayou','alligator_gar',120.0,12,11.3,9.0,2.25/1.495514125,6,0.30,215.0,16.0],
	['cypress_bayou','alligator_gar',120.0,12,11.3,9.0,2.25/1.495514125,15,0.75,215.0,16.0],
	['cypress_bayou','alligator_gar',120.0,12,11.3,9.0,2.25/1.495514125,19,0.95,215.0,16.0],
	# The giants: held right, screwed down, and left loose until the spool is bare.
	['amazon_blackwater','pirarucu',180.0,16,37.5,30.0,6.0/1.495514125,14,0.7,700.0,60.0],
	['amazon_blackwater','pirarucu',210.0,16,37.5,30.0,6.0/1.495514125,20,0.95,700.0,60.0],
	['amazon_blackwater','pirarucu',210.0,16,37.5,30.0,6.0/1.495514125,4,0.2,700.0,60.0]
]
func _initialize(): run.call_deferred()
func run():
	if not RustTug.rated_available() or '--rust-fight' not in OS.get_cmdline_user_args():
		printerr('RATED_BRIDGE_REFUSED native ABI3 required');quit(2);return
	var folder := 'user://rated-gear-route-'+Crypto.new().generate_random_bytes(12).hex_encode()
	if DirAccess.make_dir_absolute(folder)!=OK: quit(2);return
	var failures:=0
	var smoke:=OS.get_cmdline_user_args().has("--ci-smoke")
	var selected: Array=[8] if smoke else range(Cases.size())
	var smoke_checks:=0
	var smoke_completed:=0
	var smoke_captures:=0
	for i in selected:
		var c:Array=Cases[i]
		var sub:=folder.path_join(str(i))
		DirAccess.make_dir_absolute(sub)
		var lake=load('res://Lake.tscn').instantiate()
		lake.save_path=sub.path_join('journal.json')
		root.add_child(lake)
		lake.set_physics_process(false)
		await process_frame
		if c[0]!='sanbit_reservoir' and not lake.travel(c[0]):
			printerr('BRIDGE_CASE_FAIL travel ', i);failures+=1;lake.queue_free();await process_frame;continue
		lake._landed_once=true # ordinary experienced route, not first-lesson fallback
		lake.menu('play')
		for frame in 40:
			lake._physics_process(DT)
			await process_frame
		var f=lake.f
		var got := [0]
		f.landed.connect(func(_id,_cm): got[0] += 1)
		var gear:Vector3i=GearStages.from_hook(c[3])
		f.purse.earn(1000 if c[3]!=16 else 4000)
		if c[3]!=5: f.purse.buy_hook(c[3])
		for j in 3:
			if gear[j]>1: f.purse.buy_gear(f.purse.GEAR_KINDS[j],gear[j])
		if not f.set_hook(c[3]) or not f.set_gear_stages(gear.x,gear.y,gear.z):
			printerr('BRIDGE_CASE_FAIL equipment ',i);failures+=1;lake.queue_free();await process_frame;continue
		f._reset_rated_drag()
		f._rated_drag=int(c[7])
		seed(1221)
		if not f.bail_open: f.toggle_bail()
		f.click(true,lake.p,lake.w)
		f.tick(.7,lake.p)
		f.click(false,lake.p,lake.w)
		if f.phase!='flight':
			printerr('BRIDGE_CASE_FAIL cast ', i,' ',f.phase);failures+=1;lake.queue_free();await process_frame;continue
		for step in 1500:
			if f.phase not in ['flight','wait']: break
			if f.phase=='wait' and f.bail_open: f.toggle_bail()
			if f.phase=='wait' and f.timer<-.1: Land.bite_soon(f)
			f.tick(DT,lake.p,lake.gear.tip.global_position,lake.w)
		if f.phase!='bite':
			printerr('BRIDGE_CASE_FAIL bite ', i,' ',f.phase);failures+=1;lake.queue_free();await process_frame;continue
		var idx:int=f.catalog.find_custom(func(row):return row.species_id==c[1])
		var pool:Array=f._species_pool('worm')
		if idx<0 or idx not in pool:
			printerr('BRIDGE_CASE_FAIL legal pool ', i);failures+=1;lake.queue_free();await process_frame;continue
		f.index=idx
		f.tug_seed=0
		f.tug_length_cm=c[2]
		Land.strike_ready(f)
		if f.bail_open: f.toggle_bail()
		f.click(true,lake.p,lake.w)
		if not f.native_fight():
			printerr('BRIDGE_CASE_FAIL native ', i,' ',f.phase);failures+=1;lake.queue_free();await process_frame;continue
		var native_tug=f.tug
		var expected_stages:=GearStages.from_hook(int(c[3]))
		if f.tug.gear_stages!=expected_stages or not is_equal_approx(f.tug.main_limit_kgf,float(c[4])) or not is_equal_approx(f.tug.line_limit,float(c[5])):
			printerr('BRIDGE_CASE_FAIL ratings ', i,' ',f.tug.gear_stages,' ',f.tug.main_limit_kgf,' ',f.tug.line_limit)
			failures+=1
		# Deliberately high drag can be selected after strike via the existing wheel.
		var delta:int=int(c[7])-f.tug.drag_step
		for j in absi(delta):
			var event:=InputEventMouseButton.new()
			event.button_index=MOUSE_BUTTON_WHEEL_UP if delta>0 else MOUSE_BUTTON_WHEEL_DOWN
			event.pressed=true
			f._tug_wheel_input(event)
		var cast:float=f._tug_cast_m
		var mass:float=f.tug.weight
		var lowered:=false;var calm:=0;var dist_prev:=0.0;var outward:=0.0;var ticks:=0
		var first_drag:=-1
		for tick in 14400:
			if f.phase!='fight': break
			var t=f.tug
			var dist:float=Vector3(t.fx-t.stance.x,t.fz+1.4,t.fy-t.stance.y).length()
			if tick>1: outward=.9*outward+.1*(dist-dist_prev)/DT
			dist_prev=dist
			if t.mode=='rest' and dist<=8.0 and outward<=.05 and t.slip<=.05 and t.ratio<.65: calm+=1
			else: calm=0
			if calm>=12: lowered=true
			f.held=true
			f.pulling=not lowered and tick%240<30
			f.tick(DT,lake.p,lake.gear.tip.global_position,lake.w)
			if tick==0: first_drag=f.tug.drag_step
			ticks=tick+1
		var result:String=f.tug.result if not f.tug.result.is_empty() else 'timeout'
		var reached:bool=f.phase=='land'
		var netted:=false
		if reached:
			netted=Land.finish(f,lake.p,lake.w,DT,60.0,true)
			lake.landing._process(2.1)
		var complete:bool=got[0]==1 and lake.screen=='result' and int(lake.pending.get('id',-1))==idx
		if first_drag!=int(c[7]): failures+=1
		if reached and not complete: failures+=1
		if i in [0,1,3,4,6,8] and not complete: failures+=1
		if i in [2,5,7,9,10] and complete: failures+=1
		if i==5 and result!='spool_out': failures+=1
		if i in [2,7,9] and result!='leader_break': failures+=1
		if i==10 and result!='spool_out': failures+=1
		if smoke:
			var proof: Dictionary={
				'selected giant':i==8 and lake.map_id=='amazon_blackwater' and str(f.catalog[idx].species_id)=='pirarucu' and is_equal_approx(float(c[2]),180.0),
				'actual ABI3 core':native_tug is RustTug and native_tug.core!=null and native_tug.core.abi_version()==3,
				'giant ratings and capacity':native_tug.gear_stages==Vector3i(5,4,3) and is_equal_approx(native_tug.main_limit_kgf,37.5) and is_equal_approx(native_tug.line_limit,30.0) and is_equal_approx(native_tug.capacity_m,250.0),
				'actual giant fight':mass>40.0 and ticks>0 and native_tug.time>0.0 and first_drag==14,
				'physical terminal':result=='landed' and reached,
				'actual net and receipt':netted and complete and got[0]==1}
			for label in proof:
				smoke_checks+=1
				if not proof[label]:
					failures+=1
					printerr('BRIDGE_SMOKE_FAIL ',label)
			smoke_completed+=1
			smoke_captures+=int(got[0])
		print('GEAR_BRIDGE ',JSON.stringify({'candidate':'hybrid_C_floor30','case':i,'map':c[0],'species':c[1],'cm':c[2],'mass_kg':mass,'hook':c[3],'drag':first_drag,'target':c[8],'cast_m':cast,'core':result,'ticks':ticks,'bank':reached,'net_or_hand':netted,'land_signal':got[0],'screen':lake.screen,'result_card':complete}))
		lake.queue_free()
		await process_frame
		await process_frame
	if smoke:
		smoke_checks+=1
		if smoke_completed!=1 or smoke_captures!=1 or smoke_checks<=1:
			failures+=1
			printerr('BRIDGE_SMOKE_FAIL one completed case and one real capture')
	print('RATED_GEAR_ROUTE failures=',failures)
	if smoke and failures==0:
		print('RATED_CI_SMOKE cases=',smoke_completed,' checks=',smoke_checks,' failures=0 abi=3 captures=',smoke_captures,' species=pirarucu')
	quit(0 if failures==0 else 1)
