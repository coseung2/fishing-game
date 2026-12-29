extends "res://tools/CheckedTree.gd"
## Actual Lake and Camp entry points with a disposable profile. The bite and
## species are deterministic fixture inputs; cast, native fight, bank and
## emitted landing use the game code.
const Land=preload("res://tests/Land.gd")
var g
var checks:=0
var failures:=0
var signals:=0
const CUT_GUIDE:=[["Q 길게"],"줄 끊기"]

func _initialize(): run.call_deferred()

func check(ok:bool,what:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("NATIVE_LAKE_FAIL ",what)

func cut_guide()->bool:
	return g.chrome.guide.now_lines().has(CUT_GUIDE)

func drawn_cut_guide()->bool:
	var guide=g.chrome.guide
	guide.follow(true)
	for row in guide._lines.get_children():
		for item in row.get_children():
			if item is Label and item.text=="줄 끊기":
				var cap:=row.get_child(0) as PanelContainer
				if cap!=null and cap.get_child(0) is Label and cap.get_child(0).text=="Q 길게": return true
	return false

func ticks(n:int)->void:
	for i in n:
		await physics_frame

func cast(rig:String)->bool:
	var f=g.f
	f.cancel()
	f.set_rig(rig)
	seed(1221)
	if not f.bail_open: f.toggle_bail()
	f.click(true,g.p,g.w)
	f.tick(.72,g.p)
	f.click(false,g.p,g.w)
	if f.phase!='flight': return false
	for i in 180:
		f.tick(1.0/60.0,g.p,g.gear.tip.global_position,g.w)
		if f.phase=='wait': return true
	return false

func bite(id:String,cm:float)->bool:
	var f=g.f
	Land.bite_soon(f)
	for i in 600:
		f.tick(1.0/60.0,g.p,g.gear.tip.global_position,g.w)
		if f.phase=='bite': break
	if f.phase!='bite': return false
	f.index=f.catalog.find_custom(func(row):return row.species_id==id)
	f.tug_seed=123
	f.tug_length_cm=cm
	Land.strike_ready(f)
	if f.bail_open: f.toggle_bail()
	f.click(true,g.p,g.w)
	return f.phase=='fight'

func wind_to_bank()->bool:
	var f=g.f
	for i in 4800:
		f.tick(1.0/60.0,g.p,g.gear.tip.global_position,g.w)
		if f.phase!='fight': break
	return f.phase=='land'

func run():
	var folder:=DirAccess.create_temp("native-lake-XXXXXX")
	g=load("res://Lake.tscn").instantiate()
	g.save_path=folder.get_current_dir().path_join("save.json")
	g.aquarium_save_path=folder.get_current_dir().path_join("decor.json")
	g._shop_profile_dir=folder.get_current_dir()
	root.add_child(g)
	await process_frame
	g.menu('play')
	g.pointer.mode='drag'
	# Same legal dry pier start used by CampTrial, actual world/support.
	g.p.position=Vector3(0,g.p.position.y,24.5)
	await ticks(20)
	g.set_physics_process(false)
	var f=g.f
	f.landed.connect(func(_i,_cm):signals+=1)
	check(g.needs_lesson() and f.rust_enabled,"new blank profile / native enabled")
	check(cast('float'),"first legal held float cast")
	check(not cut_guide(),"waiting real held float has ordinary Q only")
	check(bite('shiri',18.0) and f.tug==null,"new species first bite remains generous Classic")
	check(cut_guide() and drawn_cut_guide(),"actual Classic held fight draws only contextual Q long cut")
	f.cancel()
	check(cast('float'),"legacy legal held float cast")
	check(bite('crucian_carp',35.0) and f.native_fight(),"legacy first fish still native")
	check(cut_guide() and drawn_cut_guide(),"actual native tug guide draws Q long cut")
	if f.native_fight():
		var first=f.tug
		check(wind_to_bank(),"legacy native winds to actual bank")
		check(cut_guide(),"actual bank not secured still shows Q long cut")
		if f.phase=='land':
			check(Land.finish(f,g.p,g.w),"actual bank controller completes fish")
		check(signals==1 and g.screen=='lift' and g.pending.get('id',-1)==f.index and not g.needs_lesson(),"real landing signal / pending / tutorial complete")
		check(not cut_guide(),"committed catch hides Q long cut")
		check(first.wear.size()==7 and f.wear_slot==-1,"wear finalized exactly once")
		var stored=load("res://scripts/fishing/TackleWear.gd").new()
		stored.load_for(g.save_path)
		var error:=0.0
		for part in stored.PARTS.size():
			error=maxf(error,absf(stored.rows[0][part]-f.equipment.rows[0][part]))
		print("NATIVE_LAKE_WEAR error=",error," restored=",stored.rows[0])
		check(error<1e-12 and stored.rows[0][1]>0.0,"real wear file roundtrip")
		if g.screen=='lift': g.menu('play')
	else:
		check(false,"legacy core missing")
	check(cast('bottom'),"experienced legal held bottom cast")
	check(bite('shiri',18.0) and f.native_fight() and f.tug.capacity_m==100.0,"new species now native with accepted reel capacity")
	if f.native_fight():
		var t=f.tug
		f.tick(1.0/60.0,g.p,g.gear.tip.global_position,g.w)
		check(t==f.tug and t.time>0.0 and t.line<=t.capacity_m,"actual native tick and single authority")
		f.cancel()
		check(f.wear_slot==-1 and signals==1,"cancel finalizes no additional catch")
	check(cast('float'),"held float before actual Camp park")
	g.camp.press(0)
	check(g.camp.hand==-1 and g.camp.laid(0) and not f._native_hand_cast,"real Camp lay excludes hand native")
	check(not cut_guide(),"actual parked/no hand guide suppresses cut")
	g.camp.press(0)
	check(g.camp.hand==0 and f.phase=='wait' and not f._native_hand_cast,"real Camp take does not restore eligibility")
	check(not cut_guide(),"retrieved waiting rod still has ordinary Q only")
	check(bite('shiri',18.0) and f.tug==null,"parked/retrieved fish retains Classic")
	check(cut_guide(),"retrieved but now held fish can arm Q cut in Classic")
	f.cancel()
	check(cast('float') and f._native_hand_cast,"fresh recast restores eligibility")
	check(bite('shiri',18.0) and f.native_fight(),"new held cast eligible again")
	f.cancel()
	check(signals==1,"one actual landing only")
	g.queue_free()
	await process_frame
	await process_frame
	print("NATIVE_LAKE checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
