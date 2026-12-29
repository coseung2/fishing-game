extends "res://tools/CheckedTree.gd"
## Actual Angling route and native class bridge; lightweight player/water fixtures
## avoid creating a visual map. Run with --rust-fight, or --expect-old-dll /
## --expect-no-native to prove the pre-strike compatibility branch.
const Angler=preload("res://Angling.gd")
const Native=preload("res://scripts/fishing/RustTug.gd")
const Catalog=preload("res://scripts/shop/ShopCatalog.gd")
const Profile=preload("res://scripts/fishing/RustTemperament.gd")
const Hooks=preload("res://scripts/fishing/Hooks.gd")
const Grades=preload("res://scripts/fishing/GearStages.gd")
var failures:=0
var checks:=0

class Hand:
	extends RefCounted
	var hand:=0
class Host:
	extends Node
	var camp:=Hand.new()
	var teaching:=false
	func needs_lesson()->bool: return teaching
class Player:
	extends Node3D
	var eye:=Node3D.new()
	var wait_for_keys:=true
	func _init():
		eye.position.y=1.4
		add_child(eye)
class Water:
	extends RefCounted
	var place_id:='solgae_bend'
	var rises:=[]
	var cover_distance:=INF
	var wet:=true
	func height(_x:float,_z:float)->float: return -3.0 if wet else 1.0
	func shore(_x:float,_z:float)->float: return -1.0
	func cast_blocked(_at:Vector3)->bool: return false
	func cover_near(_at:Vector3)->float: return cover_distance

func check(ok:bool,label:String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("NATIVE_LINE_FAIL ",label)

func set_fixture_drag(f, step:int) -> void:
	if f.rust_enabled and f.RustTug.rated_available():
		f._reset_rated_drag()
		f._rated_drag=step
	else:
		f.tug_drag=step

func _initialize(): run.call_deferred()
func index_of(f,id:String)->int:
	return f.catalog.find_custom(func(row):return row.get("species_id","")==id)

func accepted_cast(f,p,w,rig_id:String)->void:
	f.cancel()
	f.rig=rig_id
	f.bail_open=true
	f.click(true,p,w)
	f.tick(.3,p)
	f.click(false,p,w)
	check(f.phase=='flight' and f._native_hand_cast and is_equal_approx(f._native_capacity_m(),100.0),"actual accepted cast flag and capacity")
	f._cast_rig=rig_id

func strike(f,p,w,id:String,cm:float)->void:
	f.index=index_of(f,id)
	f.phase='bite'
	f.timer=1.0
	f.tug_seed=123
	f.tug_length_cm=cm
	f.bail_open=false
	f.click(true,p,w)

func bridge_frame(core)->Dictionary:
	return core.advance(Vector2.ZERO,0.0,true,false,0,false,1.0)

func run():
	var args:=OS.get_cmdline_user_args()
	var old:=args.has("--expect-incompatible-dll") or args.has("--expect-old-dll")
	var abi2:=args.has("--expect-abi2")
	var missing:=args.has("--expect-no-native")
	var host:=Host.new()
	var p:=Player.new()
	var w:=Water.new()
	var f=Angler.new()
	host.add_child(p);host.add_child(f);root.add_child(host)
	var tmp:=DirAccess.create_temp("native-line-route-XXXXXX")
	f.equipment.load_for(tmp.get_current_dir().path_join("fixture.json"))
	f.rust_enabled=true
	var class_exists:=ClassDB.class_exists(&"RustFishingFight") and ClassDB.can_instantiate(&"RustFishingFight")
	check(Native.available()==(not (old or missing)),"explicit ABI capability matches fixture")
	if abi2: check(Native.native_version()==2 and not Native.rated_available(),"actual ABI2 remains legacy native")
	if old or missing:
		check(class_exists==old,"wrong/missing class tested separately")
		accepted_cast(f,p,w,'float')
		strike(f,p,w,'shiri',18.0)
		check(f.phase=='fight' and not f.native_fight() and f.tug==null,"old or absent class chooses Classic before any native tick")
		f.cancel()
		host.queue_free()
		await process_frame
		print("NATIVE_LINE_ROUTE checks=",checks," failures=",failures)
		quit(0 if failures==0 else 1)
		return

	# Validate the public runtime-only grade API independently of shop ownership.
	var grades_probe=Angler.new()
	grades_probe.rust_enabled=true
	for entry in [[3,Vector3i.ONE],[5,Vector3i.ONE],[7,Vector3i(2,2,1)],[9,Vector3i(3,2,2)],[12,Vector3i(4,3,2)],[16,Vector3i(5,4,3)]]:
		check(grades_probe.set_hook(entry[0]) and grades_probe.effective_gear_stages()==entry[1],"pre-inventory equipped hook mapping "+str(entry[0]))
	check(grades_probe.set_hook(5) and grades_probe.tug_drag==6,"starter default drag unchanged")
	check(not grades_probe.set_gear_stages(0,1,1) and not grades_probe.set_gear_stages(1,5,1) and not grades_probe.set_gear_stages(1,1,4) and not grades_probe.set_gear_stages(6,1,1),"invalid independent grades rejected")
	check(grades_probe.set_gear_stages(5,4,3) and grades_probe.set_gear_stages(4,1,2) and grades_probe.effective_gear_stages()==Vector3i(4,1,2),"independent grades accepted")
	check(grades_probe.set_hook(7) and grades_probe.effective_gear_stages()==Vector3i(4,1,2),"explicit grades override hook fallback")
	grades_probe.phase='fight'
	check(not grades_probe.set_gear_stages(1,1,1),"fight cannot change grades")
	grades_probe.free()
	if Native.rated_available():
		var ratings_probe:Variant=ClassDB.instantiate(Native.NATIVE_CLASS)
		for l in range(1,Grades.LINE_KGF.size()+1):
			for r in range(1,Grades.ROD_NM.size()+1):
				for e in range(1,Grades.HANDLE_NM.size()+1):
					var stages:=Vector3i(l,r,e)
					var ratings:Dictionary=ratings_probe.gear_ratings(stages)
					check(is_equal_approx(ratings.line_kgf,Grades.line_kgf(stages)) and is_equal_approx(ratings.rod_nm,Grades.ROD_NM[r-1]) and is_equal_approx(ratings.handle_nm,Grades.HANDLE_NM[e-1]) and is_equal_approx(ratings.brake_scale,Grades.brake_scale(stages)) and is_equal_approx(ratings.breakaway,1.18 if e>=2 else 1.0),"native/host rating parity "+str(stages))
		check(ratings_probe.gear_ratings(Vector3i.ZERO).is_empty(),"invalid native ratings rejected")
		check(not ratings_probe.begin_v3('shiri',1,.5,1.,Vector3(3.8,3.06,1.75),Vector3(0,-.8,-14),3.,6,PackedFloat64Array([0,0,0,0,0,0,0]),0.,100.,Profile.neutral(),Vector3i(6,1,1)),"invalid native begin grade rejected")
		check(is_equal_approx(Grades.strain_kgf(10.),7.65),"soft strain above 5kgf")
		check(Grades.drag_kgf(6,Vector3i(1,1,2),100.,15.)>Grades.drag_kgf(6,Vector3i.ONE,100.,15.),"medium brake has more torque")
		var safe:=Grades.safe_step(Vector3i(4,3,2),9.,100.,15.,.85)
		check(Grades.drag_kgf(safe,Vector3i(4,3,2),100.,15.)<=9.*.85 and Grades.drag_kgf(safe+1,Vector3i(4,3,2),100.,15.)>9.*.85,"actual radius safety cap")
	# Actual route selection in two distinct maps and both supported rig families.
	accepted_cast(f,p,w,'bottom')
	strike(f,p,w,'shiri',18.0)
	check(f.native_fight() and f.tug.capacity_m==100.0,"new species bottom native actual strike")
	var owner=f.tug
	f._tug_tick(1.0/60.0,p,w)
	check(f.tug==owner and f.tug.time>0.0 and is_finite(f.tug.line),"single native authority")
	# Simulated missing/error frame midfight is terminal cancellation, not
	# fallback to Classic or a second save/outcome.
	owner.core=null
	f._tug_tick(1.0/60.0,p,w)
	check(f.phase=='idle' and f.tug==owner and f.wear_slot==-1,"no midfight fallback")
	f.cancel()
	w.place_id='jeju_rocks'
	accepted_cast(f,p,w,'float_deep')
	strike(f,p,w,'gamseongdom',20.0)
	check(f.native_fight(),"another spot single float native")
	f.cancel()
	if Native.rated_available():
		# A worn leader starts looser for that fight only.
		set_fixture_drag(f,6)
		var slot:int=f.hand_slot()
		var worn:PackedFloat64Array=f.equipment.rows[slot].duplicate()
		var fresh:=worn.duplicate()
		worn[2]=.4
		f.equipment.rows[slot]=worn
		accepted_cast(f,p,w,'float_deep')
		strike(f,p,w,'shiri',18.0)
		check(f.native_fight() and f.tug.drag_step<6,"a worn leader starts looser: %d" % f.tug.drag_step)
		f._tug_tick(1.0/60.0,p,w)
		check(f._rated_drag==6,"the angler's own clicks are kept: %d" % f._rated_drag)
		f.cancel()
		f.equipment.rows[slot]=fresh
		accepted_cast(f,p,w,'float_deep')
		strike(f,p,w,'shiri',18.0)
		check(f.native_fight() and f.tug.drag_step==6,"a new leader has them back: %d" % f.tug.drag_step)
		f.cancel()

	# A lesson remains Classic for newly eligible species, but preserves the old
	# Sanbit three-species native route and old single deep-float interpretation.
	host.teaching=true
	accepted_cast(f,p,w,'float')
	strike(f,p,w,'shiri',20.0)
	check(f.tug==null and f.phase=='fight',"new route first-fish teaching remains Classic")
	w.place_id='sanbit_reservoir'
	accepted_cast(f,p,w,'float')
	strike(f,p,w,'crucian_carp',30.0)
	check(f.native_fight(),"preexisting Sanbit native lesson unchanged")
	host.teaching=false
	for rig in ['float','float_shallow','float_deep','bottom']:
		accepted_cast(f,p,w,rig)
		f.index=index_of(f,'shiri');f.hooked_cm=18.0
		check(f._native_target(w),"native scope "+rig)
	for rig in ['lure','gyeonji','wakasagi']:
		accepted_cast(f,p,w,rig)
		f.index=index_of(f,'shiri');f.hooked_cm=18.0
		check(not f._native_target(w),"excluded rig "+rig)
	# Rated hook defaults may not affect the old experimental tug solver or
	# the ordinary lure route. Change actual hook/rig, cast and strike each.
	for size in [3,7,12]:
		f.cancel()
		check(f.set_hook(size) and f.set_rig('lure'),"actual hook to lure "+str(size))
		check(f.tug_drag==mini(f.TugFight.DRAG_DEFAULT,Hooks.safe_drag(size)),"legacy drag unchanged before lure "+str(size))
		f.tug_mode=true
		accepted_cast(f,p,w,'lure')
		strike(f,p,w,'largemouth_bass',30.0)
		check(f.tug!=null and not f.native_fight() and f.tug.drag_step==mini(f.TugFight.DRAG_DEFAULT,Hooks.safe_drag(size)),"old tug first frame lure click "+str(size))
		f.cancel()
		f.tug_mode=false
		f.set_hook(5)
	# Taking up a cast calls cancel before restoring OF_THE_ROD; the flag is
	# deliberately outside that snapshot and may not accidentally carry over.
	accepted_cast(f,p,w,'float')
	f.index=index_of(f,'shiri');f.hooked_cm=18.0
	f.cancel()
	f._cast_rig='float';f._tug_cast_m=14.0
	check(not f._native_target(w),"cancel/park-transfer clears accepted-held eligibility")
	accepted_cast(f,p,w,'float')
	host.camp.hand=-1
	check(not f._native_target(w),"no rod in hand")
	host.camp.hand=0
	f.strung.append({'cm':8.0,'seed':1})
	check(not f._native_target(w),"multiple fish excluded")
	f.strung.clear()

	w.place_id='amazon_blackwater'
	accepted_cast(f,p,w,'bottom')
	f.index=index_of(f,'red_piranha');f.hooked_cm=35.0
	check(not f._native_target(w),"toothed blackwater path unchanged")
	f.index=index_of(f,'redtail_catfish');f.hooked_cm=110.0
	w.cover_distance=3.0
	check(not f._native_target(w),"forest window stays Classic")
	w.cover_distance=20.0
	check(f._native_target(w),"non-forest single bottom now native")
	w.place_id='fuji_lake'
	accepted_cast(f,p,w,'wakasagi')
	f.index=index_of(f,'bingeo');f.hooked_cm=9.0
	check(not f._native_target(w),"Fuji branched rig unchanged")
	f.cancel()

	# The authoritative catalog row from a real accepted Angling strike must
	# reach the compatible native begin API, not just exist in the pure mapping helper. Compare the
	# actual initialized core to independent explicit mapped and neutral cores.
	w.place_id='solgae_bend'
	accepted_cast(f,p,w,'float')
	strike(f,p,w,'bluegill',17.0)
	check(f.native_fight(),"actual generic temperament handoff strike")
	if f.native_fight():
		var t=f.tug
		var row:Dictionary=f.catalog[f.index]
		var profile:=Profile.preferences(str(row.species_id),row,t.weight)
		var mapped:Variant=ClassDB.instantiate(Native.NATIVE_CLASS)
		var neutral:Variant=ClassDB.instantiate(Native.NATIVE_CLASS)
		var ratings:=Vector3(t.main_limit_kgf,t.line_limit,t.strain_load())
		var at:=Vector3(-t._origin.x,-t.fz,t._origin.y-t.fy)
		var fray:=Hooks.fray(f.hook_size,t.weight)
		var ready_mapped:bool=mapped.begin_v3(row.species_id,123,t.weight,t.force,ratings,at,t.depth_max,t.drag_step,t.wear,fray,t.capacity_m,profile,t.gear_stages) if Native.rated_available() else mapped.begin_v2(row.species_id,123,t.weight,t.force,ratings,at,t.depth_max,t.drag_step,t.wear,fray,t.capacity_m,profile)
		var ready_neutral:bool=neutral.begin_v3(row.species_id,123,t.weight,t.force,ratings,at,t.depth_max,t.drag_step,t.wear,fray,t.capacity_m,Profile.neutral(),t.gear_stages) if Native.rated_available() else neutral.begin_v2(row.species_id,123,t.weight,t.force,ratings,at,t.depth_max,t.drag_step,t.wear,fray,t.capacity_m,Profile.neutral())
		check(ready_mapped and ready_neutral and profile!=Profile.neutral(),"explicit mapped/neutral controls")
		var equal:=true
		var diverged:=false
		var observed:=0
		if ready_mapped and ready_neutral:
			for tick in 800:
				var actual:=bridge_frame(t.core)
				var ref:=bridge_frame(mapped)
				var other:=bridge_frame(neutral)
				if actual.is_empty() or actual!=ref:
					equal=false
					break
				observed+=1
				diverged=diverged or actual!=other
				if not str(actual.get("result", "")).is_empty(): break
		check(equal and observed>0 and diverged,"actual strike native frames equal mapped and differ from neutral")
		print("NATIVE_TEMPERAMENT_HANDOFF frames=",observed," equal_mapped=",equal," differs_neutral=",diverged)
	f.cancel()

	# Real native core exhaustion through Angling's once-only terminal path.
	# The known catalog giant is forced as a bite fixture in open blackwater.
	w.place_id='amazon_blackwater'
	w.cover_distance=20.0
	set_fixture_drag(f,2)
	accepted_cast(f,p,w,'bottom')
	var giant:Dictionary=f.catalog[index_of(f,'pirarucu')]
	var giant_cm:float=pow(15000.0/float(giant.grams_per_cm3),1.0/3.0)
	strike(f,p,w,'pirarucu',giant_cm)
	check(f.native_fight(),"15kg real catalog giant enters native")
	if f.native_fight():
		var giant_tug=f.tug
		for step in 7200:
			f.held=true
			f.pulling=step%240<30
			f._tug_tick(1.0/60.0,p,w)
			if f.phase!='fight': break
		check(f.phase=='idle' and giant_tug.result=='spool_out' and f.state.get('result')=='spool_out',"actual starter 100m spool exhaustion outcome")
		check(giant_tug.line==100.0 and giant_tug.remaining_m==0.0 and giant_tug.spool_bound,"actual spool bound length")
		var part:int=1 if giant_tug.broken_part=='line' else 2
		check(giant_tug.broken_part in ['line','leader'] and f.state.get('spool_part')==giant_tug.broken_part and giant_tug.wear[part]==1.0 and f.equipment.rows[0][part]==1.0 and f.wear_slot==-1,"actual broken part saved once")
		var after:PackedFloat64Array=f.equipment.rows[0].duplicate()
		f.cancel()
		check(f.equipment.rows[0]==after,"second cancel does not double wear")

	# ABI all 160 catalog rows at minimum, nominal, and trophy sizes, actual
	# catalog mass/force (including true tiny and >500N trophy rows).
	var count:=0
	for i in f.catalog.size():
		var row:Dictionary=f.catalog[i]
		for scale in [0.55,1.0,1.7]:
			var cm:float=float(row.nominal_cm)*float(scale)
			var kg:float=float(row.grams_per_cm3)*cm*cm*cm*.001
			var t:=Native.new()
			t.setup(123,kg,float(row.speed),float(row.difficulty),str(row.pattern),102.0,14.0,3.0,6)
			t.wear=PackedFloat64Array([0,0,0,0,0,0,0])
			var started:bool=t.begin_native(str(row.species_id),123,Vector2.ZERO,0.0,100.0,kg,float(row.speed),row)
			check(started,"bridge begin "+str(row.species_id)+" x"+str(scale))
			if not started: continue
			if str(row.species_id) not in Native.LEGACY_SPECIES:
				check(is_equal_approx(t.weight,kg),"exact catalog mass "+str(row.species_id))
			var frame_ok:=t.advance_native(1.0/60.0,true,false,0,0.0,false,Vector2.ZERO,1.0)
			check(frame_ok and is_finite(t.line) and t.line>0.0 and t.line<=100.0 and t.capacity_m==100.0 and t.wear.size()==7 and t.curve.size()==17,"actual bridge frame "+str(row.species_id))
			count+=1
	check(count==480,"160 rows x three catalog sizes")

	# Old begin ABI and new explicit 100m/neutral ABI agree for the old species.
	var fresh_wear:=PackedFloat64Array([0,0,0,0,0,0,0])
	for id in Native.LEGACY_SPECIES:
		var a:Variant=ClassDB.instantiate(Native.NATIVE_CLASS)
		var b:Variant=ClassDB.instantiate(Native.NATIVE_CLASS)
		var ratings:=Vector3(3.4272,3.06,1.75)
		var at:=Vector3(0,-.8,-14)
		check(a.begin(id,19,.5,1.1,ratings,at,3.0,6,fresh_wear,0.0),"old begin ABI "+id)
		check(b.begin_v2(id,19,.5,1.1,ratings,at,3.0,6,fresh_wear,0.0,100.0,PackedFloat64Array([1,1,1,1,1])),"new begin ABI "+id)
		for tick in 120:
			var left:=bridge_frame(a);var right:=bridge_frame(b)
			check(left==right,"old/new identical frame "+id+" "+str(tick))
			if left.is_empty() or not str(left.get("result","")).is_empty(): break
	# Old callers without an authoritative row and invalid rows remain neutral.
	# For the old three species, even a valid row is deliberately ignored.
	for id in Native.LEGACY_SPECIES + ['bluegill']:
		var row:Dictionary=f.catalog[index_of(f,id)]
		var a:=Native.new(); var b:=Native.new()
		for t in [a,b]:
			t.setup(19,.5,float(row.speed),float(row.difficulty),str(row.pattern),102.0,14.0,3.0,6)
			t.wear=fresh_wear.duplicate()
		var supplied:Dictionary=row if id in Native.LEGACY_SPECIES else {'species_id':'wrong'}
		check(a.begin_native(id,19,Vector2.ZERO,0.0,100.0,.5,float(row.speed),supplied),"legacy/malformed explicit row starts "+id)
		check(b.begin_native(id,19,Vector2.ZERO,0.0,100.0,.5,float(row.speed)),"old optional row caller starts "+id)
		for tick in 120:
			var left:=bridge_frame(a.core); var right:=bridge_frame(b.core)
			check(not left.is_empty() and left==right,"legacy/malformed optional row identical frame "+id+" "+str(tick))
			if left.is_empty() or not str(left.get("result","")).is_empty(): break
	var wrong:Variant=ClassDB.instantiate(Native.NATIVE_CLASS)
	check(not wrong.begin('shiri',1,.5,1.0,Vector3(3.4,3.06,1.7),Vector3(0,-.8,-14),3.0,6,fresh_wear,0.0),"old ABI refuses unsupported species")
	check(not wrong.begin_v2('shiri',1,.5,1.0,Vector3(3.4,3.06,1.7),Vector3(0,-.8,-14),3.0,6,fresh_wear,0.0,1.0,PackedFloat64Array([1,1,1,1,1])),"capacity smaller than initial line rejected")
	check(not wrong.begin_v2('shiri',1,.5,1.0,Vector3(3.4,3.06,1.7),Vector3(0,-.8,-14),3.0,6,fresh_wear,0.0,100.0,PackedFloat64Array([1,1])),"invalid temperament shape rejected")
	host.queue_free()
	await process_frame
	print("NATIVE_LINE_ROUTE checks=",checks," failures=",failures," catalog_frames=",count)
	quit(0 if failures==0 else 1)
