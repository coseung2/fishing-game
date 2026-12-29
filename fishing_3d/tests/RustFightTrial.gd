extends "res://tools/CheckedTree.gd"
## Actual native fights after a legal cast/real bite/strike. The bank isn't a
## caught fish: the existing landing controller must finish before receipt.
## Run with ++ --rust-fight after building and importing the native extension.
## Add --ci-smoke to run just the existing successful starter crucian case.
const Land:=preload("res://tests/Land.gd")
const Native:=preload("res://scripts/fishing/RustTug.gd")
const DT:=1./60.
# Species, length, hook, drag click, expected terminal. Same starter/light
# carp comparison and successful suitable tackle as the previous trial.
const CASES:=[["shiri",18.,5,6,"teaching"],
	["crucian_carp",24.,5,6,"landed"],
	["mid_latitude_carp",52.,5,6,"leader_break"],
	["mid_latitude_carp",52.,9,10,"landed"],
	["largemouth_bass",35.,7,11,"landed"],
	["largemouth_bass",35.,7,10,"landed"]]
var failures:=0
var checks:=0

func _initialize(): run.call_deferred()

func check(ok:bool,label:String):
	checks+=1
	if not ok:
		failures+=1
		printerr("RUST_FAIL ",label)

func run():
	if not Native.rated_available() or not OS.get_cmdline_user_args().has("--rust-fight"):
		printerr("Requires rated ABI3 extension and --rust-fight")
		quit(2)
		return
	var folder:=DirAccess.create_temp("rust-fight-XXXXXX")
	var total:=0
	var smoke:=OS.get_cmdline_user_args().has("--ci-smoke")
	var selected: Array=[1] if smoke else range(CASES.size())
	var smoke_completed:=0
	for i in selected:
		var c:Array=CASES[i]
		var sub:=folder.get_current_dir().path_join(str(i))
		DirAccess.make_dir_absolute(sub)
		var lake=load("res://Lake.tscn").instantiate()
		lake.save_path=sub.path_join("save.json")
		lake.aquarium_save_path=sub.path_join("decor.json")
		lake._shop_profile_dir=sub
		root.add_child(lake)
		lake.set_physics_process(false)
		await process_frame
		lake._landed_once=i!=0
		lake.menu("play")
		lake.pointer.mode="drag"
		for frame in 40:
			lake._physics_process(DT)
			await process_frame
		var f=lake.f
		var captured:=[0]
		f.landed.connect(func(_id,_cm): captured[0]+=1)
		# The fixture chooses a legitimate hook and fish from the actual pool.
		f.hook_size=c[2]
		f._reset_rated_drag()
		f._rated_drag=int(c[3])
		seed(1221)
		if not f.bail_open: f.toggle_bail()
		f.click(true,lake.p,lake.w)
		f.tick(.7,lake.p)
		f.click(false,lake.p,lake.w)
		check(f.phase=="flight","accepted real cast "+str(c[0]))
		for tick in 1500:
			if f.phase not in ["flight","wait"]: break
			if f.phase=="wait" and f.bail_open: f.toggle_bail()
			if f.phase=="wait" and f.timer<-.1: Land.bite_soon(f)
			f.tick(DT,lake.p,lake.gear.tip.global_position,lake.w)
		check(f.phase=="bite","actual bite "+str(c[0]))
		var idx:int=f.catalog.find_custom(func(row):return row.species_id==c[0])
		check(idx>=0 and idx in f._species_pool("worm"),"actual bait/species pool "+str(c[0]))
		if f.phase!="bite" or idx<0:
			lake.queue_free();await process_frame;continue
		f.index=idx
		f.tug_seed=123
		f.tug_length_cm=c[1]
		Land.strike_ready(f)
		if f.bail_open: f.toggle_bail()
		f.click(true,lake.p,lake.w)
		if c[4]=="teaching":
			check(f.phase=="fight" and f.tug==null,"new species first lesson Classic")
			f.cancel();lake.queue_free();await process_frame;continue
		check(f.native_fight(),"actual native "+str(c[0]))
		if not f.native_fight():
			lake.queue_free();await process_frame;continue
		var t=f.tug
		if smoke:
			check(t.core!=null and t.core.abi_version()==3 and t.gear_stages==Vector3i.ONE and is_equal_approx(t.capacity_m,100.0),"actual ABI3 starter ratings and capacity")
		var before:int=t.drag_step
		var wheel:=InputEventMouseButton.new()
		wheel.pressed=true
		wheel.button_index=MOUSE_BUTTON_WHEEL_UP
		f._input(wheel)
		var got_curve:=false
		var last_dist:=0.0
		var outward:=0.0
		var calm:=0
		var lowered:=false
		for tick in 14400:
			if f.phase!="fight": break
			var dist:float=Vector3(t.fx-t.stance.x,t.fz+1.4,t.fy-t.stance.y).length()
			if tick>1: outward=.9*outward+.1*(dist-last_dist)/DT
			last_dist=dist
			if t.mode=="rest" and dist<=8.0 and outward<=.05 and t.slip<=.05 and t.ratio<.65: calm+=1
			else: calm=0
			if calm>=12: lowered=true
			if tick==2:
				wheel.button_index=MOUSE_BUTTON_WHEEL_DOWN
				f._input(wheel)
			f.held=true
			f.pulling=not lowered and tick%240<30
			f.tick(DT,lake.p,lake.gear.tip.global_position,lake.w)
			if tick==0: check(t.drag_step==mini(20,before+1) and f._rated_drag==t.drag_step and f.tug_drag==6,"one wheel and no legacy drag leak")
			lake.gear.update_gear(f,DT)
			got_curve=got_curve or (t.curve.size()==17 and t.ratio>.01 and lake.gear.tip.global_position.is_finite())
		check(got_curve,"native geometry curve")
		var result:String=t.result if not t.result.is_empty() else "timeout"
		check(result==c[4],"expected physical terminal "+str(c[0])+" "+result)
		if c[4]=="leader_break":
			check(t.time>6.0 and t.wear[2]>=1.0 and captured[0]==0 and f.phase=="idle","light leader frays after real fight")
		elif f.phase=="land":
			check(Land.finish(f,lake.p,lake.w,DT,60.0,true),"actual bank/net/hand")
			lake.landing._process(2.1)
			check(captured[0]==1 and lake.screen=="result" and int(lake.pending.get("id",-1))==idx,"actual committed result card")
		else:
			check(false,"physical land required")
		var stored=load("res://scripts/fishing/TackleWear.gd").new()
		stored.load_for(lake.save_path)
		var err:=0.0
		for part in stored.PARTS.size():
			err=maxf(err,absf(stored.rows[0][part]-f.equipment.rows[0][part]))
		check(err<1e-12 and stored.rows[0][1]>0.0 and stored.rows[0][2]>0.0,"actual wear roundtrip")
		total+=int(captured[0])
		if smoke:
			check(i==1 and c[0]=="crucian_carp" and result=="landed" and t.time>0.0 and captured[0]==1,"selected starter native case reached actual terminal and receipt")
			smoke_completed+=1
		print("RUST_FIGHT ",c[0]," hook=",c[2]," terminal=",result," secs=",t.time," captures=",captured[0]," wear_error=",err)
		lake.queue_free()
		await process_frame
		await process_frame
	if smoke:
		check(smoke_completed==1 and total==1 and checks>0,"one completed starter smoke case and one real capture")
	else:
		check(total==4,"four real captured fish, one real leader failure, one teaching control")
	print("RUST_TRIAL checks=",checks," failures=",failures)
	if smoke and failures==0:
		print("RUST_CI_SMOKE cases=",smoke_completed," checks=",checks," failures=0 abi=3 captures=",total," species=crucian_carp")
	quit(0 if failures==0 else 1)
