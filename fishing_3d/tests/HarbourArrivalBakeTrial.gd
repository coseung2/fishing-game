extends "res://tools/CheckedTree.gd"
## CI: (?m)^HARBOUR_ARRIVAL_BAKE_TRIAL: [1-9]\d* checks, 0 failures$
## Read plain-data parts in a fresh keeper. Optional ++ travel also enters
## through Lake.travel twice (use an isolated user profile, as for any trial).
const Baked = preload('res://maps/Baked.gd')
const Bake = preload('res://maps/photoreal/harbour/HarbourBake.gd')
const Dock = preload('res://maps/photoreal/harbour/HarbourDockGear.gd')
const Mesher = preload('res://assets/AquariumMeshes.gd')
const Harbour=preload("res://maps/photoreal/Harbour.gd")
const Hull=preload("res://maps/photoreal/harbour/HarbourFishingHull.gd")
const HarbourMap = preload('res://maps/EstuaryBreakwater.gd')
const MapID := 'estuary_breakwater'
const ShopPlan:=preload('res://assets/photoreal/harbour_shop_facade_887/ShopFit887.gd')
const Memo:=preload('res://maps/photoreal/harbour/HarbourImportMemo.gd')
const MemoTrial:=preload('res://tests/HarbourImportMemoTrial.gd')
class Keeper extends Node3D:
	var place_id:=MapID
	var bake:=Baked.new()
	func keep(kind:String,form:Callable)->Variant:return bake.keep(kind,form)

var checks := 0
var failures := 0
var generated := 0

func _initialize() -> void: run.call_deferred()

func check(ok:bool,why:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr('HARBOUR_ARRIVAL_FAIL ',why)

func _box()->SurfaceTool:
	generated+=1
	var tool:=Mesher.surface()
	Mesher.box(tool,Vector3(.3,.4,.5),Vector3.ONE,.02)
	return tool

func _same(a:ArrayMesh,b:ArrayMesh)->bool:
	return a.get_aabb()==b.get_aabb() and var_to_bytes(a.surface_get_arrays(0))==var_to_bytes(b.surface_get_arrays(0))

func _cache()->void:
	var world:=Keeper.new()
	var original:=Mesher.finish(_box())
	world.bake=Baked.new()
	Baked.recording=true
	var recorded:=Bake.surface(world,'trial',['shape',4],_box)
	Baked.recording=false
	var parts:Dictionary=bytes_to_var(var_to_bytes(world.bake.parts))
	check(_same(original,recorded) and generated==2,'uncompressed source arrays -> record')
	world.bake=Baked.new(); world.bake.parts=parts
	check(_same(original,Bake.surface(world,'trial',['shape',4],_box)) and generated==2,'fresh keeper reads, builder not called')
	world.bake=Baked.new(); world.bake.parts=parts
	check(_same(original,Bake.surface(world,'trial',['changed',9],_box)) and generated==3,'changed model falls back')
	world.bake=Baked.new(); world.bake.parts=parts.duplicate(true)
	world.bake.parts.trial_0.arrays=[]
	check(_same(original,Bake.surface(world,'trial',['shape',4],_box)) and generated==4,'corrupt array falls back')
	world.bake=Baked.new(); world.bake.parts=parts.duplicate(true)
	world.bake.parts.trial_0.arrays[Mesh.ARRAY_INDEX][0]=-1
	check(_same(original,Bake.surface(world,'trial',['shape',4],_box)) and generated==5,'invalid triangle index falls back')
	world.bake=Baked.new(); world.bake.parts=parts; world.place_id='other'
	check(_same(original,Bake.surface(world,'trial',['shape',4],_box)) and generated==6,'other maps never use this cache')
	check(HarbourMap._turns_fit({'pine_a':PackedByteArray([3])},{'pine_a':[Transform3D.IDENTITY]}),'valid turn code')
	check(not HarbourMap._turns_fit({'pine_a':PackedByteArray([8])},{'pine_a':[Transform3D.IDENTITY]}),'out of range turn')
	check(not HarbourMap._turns_fit({'pine_a':PackedByteArray()},{'pine_a':[Transform3D.IDENTITY]}),'truncated turn list')
	world.free()

func _make_group()->Dictionary:
	return {'first':_box(),'second':_box()}

func _groups()->void:
	var place:=Keeper.new()
	var first:=generated
	var original:=Bake.group(null,'group',['inputs'],_make_group,['first','second'])
	Baked.recording=true
	var recorded:=Bake.group(place,'group',['inputs'],_make_group,['first','second'])
	Baked.recording=false
	check(generated==first+4 and _same(original.first,recorded.first) and _same(original.second,recorded.second),'two original procedural surfaces match recorder')
	var parts:Dictionary=bytes_to_var(var_to_bytes(place.bake.parts))
	place.bake=Baked.new();place.bake.parts=parts
	var hit:=Bake.group(place,'group',['inputs'],_make_group,['first','second'])
	check(generated==first+4 and _same(original.first,hit.first) and _same(original.second,hit.second),'fresh group read invokes no builder')
	place.bake=Baked.new();place.bake.parts=parts.duplicate(true)
	place.bake.parts.group_0.rows.second[Mesh.ARRAY_INDEX][0]=-1
	var fallback:=Bake.group(place,'group',['inputs'],_make_group,['first','second'])
	check(generated==first+6 and _same(original.first,fallback.first) and _same(original.second,fallback.second),'one invalid surface atomically regenerates group')
	place.bake=Baked.new();place.bake.parts=parts
	fallback=Bake.group(place,'group',['other'],_make_group,['first','second'])
	check(generated==first+8 and _same(original.first,fallback.first) and _same(original.second,fallback.second),'changed inputs regenerate group')
	place.bake=Baked.new();place.bake.parts=parts;place.place_id='other'
	fallback=Bake.group(place,'group',['inputs'],_make_group,['first','second'])
	check(generated==first+10 and place.bake._counts.is_empty(),'other map uses procedural group without keeper')
	place.free()

# The official release uses a single checked preflight and complete local
# mesh plan for all three placed shops. Verify the actual shipping records
# against fresh importer output; no source-only CI bypass.
func _shop_plan_matches(a:Dictionary,b:Dictionary)->bool:
	if a.keys()!=b.keys():return false
	for id:int in a:
		if a[id].bounds!=b[id].bounds or a[id].rows.keys()!=b[id].rows.keys():return false
		for tier:String in a[id].rows:
			if a[id].rows[tier].keys()!=b[id].rows[tier].keys():return false
			for tag:String in a[id].rows[tier]:
				if not MemoTrial.same_entry({"slices":[{"arrays":a[id].rows[tier][tag]}]},{"slices":[{"arrays":b[id].rows[tier][tag]}]}):return false
	return true

func _shop_plan_place(parts:Dictionary,positions:Dictionary,entries:Dictionary)->Array:
	var world:=Keeper.new()
	world.bake.parts=parts
	var shop:=ShopPlan.new()
	if not shop.prepare(world):world.free();return []
	shop.positions=positions.duplicate(true)
	shop.entries=entries.duplicate(true)
	var stats:=shop.finish(world)
	var state:=[stats,shop._source_reads,shop._mesh_reads,shop._plan_hit,world.find_children("*","MeshInstance3D",true,false).size()]
	world.free()
	return state

func _shop_plan()->void:
	var parts:=Baked.read(MapID)
	var preflight:Variant=parts.get("harbour_shop_preflight_0")
	var record:Variant=parts.get("harbour_shop_plan_0")
	check(preflight is Dictionary and record is Dictionary,"official shipping shop plan parts present")
	if not preflight is Dictionary or not record is Dictionary:return
	var world:=Keeper.new()
	var fresh:=ShopPlan.new()
	var paths:=fresh._paths()
	check(paths.size()==27 and fresh._preflight_valid(world,preflight,paths) and fresh._proofs(world,paths)==preflight.get("proofs"),"all 27 shipping source proofs match actual source/imports")
	world.free()
	var input:Variant=record.get("input")
	check(input is Array and input.size()==3 and input[0] is Dictionary and input[1] is Dictionary and input[0].size()==3 and input[1].size()==3,"all three actual lot and local-entry poses stored")
	if not input is Array or input.size()!=3 or not input[0] is Dictionary or not input[1] is Dictionary:return
	var sane:bool=record.get("size") is int and record["size"]>0 and record["size"]<=32*1024*1024 and record.get("blob") is PackedByteArray
	var integrity:bool=sane and record.get("digest")==Memo.fingerprint({"input":input,"size":record["size"],"blob":record.blob})
	check(integrity,"packed plan integrity")
	if not integrity:return
	var plain:PackedByteArray=record.blob.decompress(record["size"],FileAccess.COMPRESSION_ZSTD)
	var packed:Variant=bytes_to_var(plain)
	var ready:=fresh.prepare()
	check(ready,"fresh original 27-source shop validation")
	if not ready:return
	fresh.positions=input[0].duplicate(true);fresh.entries=input[1].duplicate(true)
	var live:=fresh._build_plan()
	check(packed is Dictionary and fresh._plan_valid(packed) and _shop_plan_matches(live,packed),"every actual shop tier/finish/bounds matches fresh (normal/tangent ULP only)")
	var shipping:=_shop_plan_place(parts,input[0],input[1])
	check(shipping.size()==5 and shipping[0].active and shipping[0].shops==3 and shipping[1]==0 and shipping[2]==0 and shipping[3] and shipping[4]==9,"shipping plan: 3 shops/9 LOD nodes, 0 GLB reads, 0 mesh array reads")
	if shipping.size()!=5:return
	var broken:=parts.duplicate(true)
	var proof:Dictionary=broken.harbour_shop_preflight_0
	proof.proofs[paths[0]].source="0".repeat(64)
	proof.digest=Memo.fingerprint(proof.proofs)
	var redo:=_shop_plan_place(broken,input[0],input[1])
	check(redo.size()==5 and redo[0]==shipping[0] and redo[1]==27 and redo[2]>0 and not redo[3] and redo[4]==9,"stale source proof restores full original validation/build")
	broken=parts.duplicate(true)
	var blob:PackedByteArray=broken.harbour_shop_plan_0.blob
	blob[0]=blob[0]^1;broken.harbour_shop_plan_0.blob=blob
	redo=_shop_plan_place(broken,input[0],input[1])
	check(redo.size()==5 and redo[0]==shipping[0] and redo[1]==27 and redo[2]>0 and not redo[3] and redo[4]==9,"damaged plan restores whole original build")
	broken=parts.duplicate(true);broken.erase("harbour_shop_plan_0")
	redo=_shop_plan_place(broken,input[0],input[1])
	check(redo.size()==5 and redo[0]==shipping[0] and redo[1]==27 and redo[2]>0 and not redo[3] and redo[4]==9,"missing plan restores whole original build")
	var changed:Dictionary=input[1].duplicate(true)
	var first:int=changed.keys()[0]
	var entry:Transform3D=changed[first];entry.origin.x+=.025;changed[first]=entry
	redo=_shop_plan_place(parts,input[0],changed)
	check(redo.size()==5 and redo[0].active and redo[1]==27 and redo[2]>0 and not redo[3] and redo[4]==9,"changed actual entry invalidates entire plan")
	print("HARBOUR_SHOP_PLAN_SHIPPING proof=",paths.size()," source=",shipping[1]," arrays=",shipping[2]," hit=",shipping[3]," nodes=",shipping[4])

func _cast_report()->void:
	var all:Dictionary={'blocks':[],'fillers':[]}
	var only:Dictionary={'blocks':[]}
	var tool:=Mesher.surface()
	Harbour.cast(tool,Vector3(-2.25,1.12,0),.92,1.52,-58.,34.6,7.5,13,.06,true,all)
	Harbour.cast(null,Vector3(-2.25,1.12,0),.92,1.52,-58.,34.6,7.5,13,.06,true,only)
	check(all.blocks==only.blocks and all.rng_state==only.rng_state,'report-only exact original block poses and RNG')
	check(not all.fillers.is_empty() and not only.has('fillers'),'ordinary cast still emits original joint information')
	check(not tool.commit_to_arrays()[Mesh.ARRAY_VERTEX].is_empty(),'ordinary cast still emits geometry')

func _hull()->void:
	var place:=Keeper.new()
	for style in 3:
		var long:=9.1+style*.3;var beam:=long*.30
		var original:=Hull.shell(long,beam,style)
		Baked.recording=true
		place.bake=Baked.new()
		var recorded:=Hull.shell(long,beam,style,place)
		Baked.recording=false
		var parts:Dictionary=bytes_to_var(var_to_bytes(place.bake.parts))
		place.bake=Baked.new();place.bake.parts=parts
		var hit:=Hull.shell(long,beam,style,place)
		for tag:String in ['outer','inner','deck','cap']:
			check(_same(original[tag],recorded[tag]) and _same(original[tag],hit[tag]),'hull style %d %s exact arrays'%[style,tag])
		check(original.sections==recorded.sections and original.profile==hit.profile,'hull source section metadata preserved')
	place.free()

func _seats()->void:
	var size:=Vector3(1.5,.4,1.)
	var noise:=Dock.net_noise(7613)
	var samples:=Dock.float_samples(size,noise)
	check(samples.size()==17*64,'entire old seating grid')
	for target:Vector2 in [Vector2.ZERO,Vector2(.15,-.27),Vector2(-.73,.52),Vector2(2.,-1.)]:
		var near:=INF;var best:=Vector3.ZERO
		for u in 17:
			for a in 64:
				var p:=Dock.net_point(size,noise,TAU*a/64.,u/16.)
				var d:=Vector2(p.x,p.z).distance_squared_to(target)
				if d<near:near=d;best=p
		check(best==Dock.seat_from_samples(samples,target),'same float contact '+str(target))

func _travel()->void:
	var lake=load('res://Lake.tscn').instantiate()
	lake.save_path='user://harbour-arrival-trial/journal.json'
	root.add_child(lake)
	await process_frame
	lake.menu('play')
	for dest:String in [MapID,'sanbit_reservoir',MapID]:
		var start:=Time.get_ticks_usec()
		var moved:bool=lake.travel(dest)
		await physics_frame
		check(moved and lake.map_id==dest and lake.w.place_id==dest,'Lake.travel '+dest)
		check(lake.p.global_position.is_finite() and lake.w.sun!=null and lake.gear.world==lake.w,'actual arrival bindings '+dest)
		print('HARBOUR_ARRIVAL_TRAVEL ',dest,' scanned=',lake.w.scanned,' usec_to_physics=',Time.get_ticks_usec()-start)
	lake.queue_free()
	await process_frame

func run()->void:
	_cache()
	_groups()
	_shop_plan()
	_cast_report()
	_hull()
	_seats()
	if 'travel' in OS.get_cmdline_user_args():await _travel()
	print('HARBOUR_ARRIVAL_BAKE_TRIAL: %d checks, %d failures'%[checks,failures])
	quit(1 if failures else 0)
