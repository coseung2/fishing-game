extends SceneTree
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
const Marks=preload('res://maps/photoreal/harbour/HarbourQuayMarks.gd')
const MapID := 'estuary_breakwater'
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

func _quay_marks()->void:
	var baked:=Marks._cached(Marks.BAKE_ANCHOR)
	var has_file:=FileAccess.file_exists(Baked.path_of(Marks.BAKE_ID))
	var strict:bool='require_quay_cache' in OS.get_cmdline_user_args()
	# A source-only checkout still draws every original mark; a file that is
	# present but corrupt, or missing in strict mode, must fail this evidence.
	check(not baked.is_empty() if has_file or strict else baked.is_empty(),'default mask matches file state')
	if baked.is_empty():
		baked=Marks._ready_image(Marks.BAKE_ANCHOR)
	var live:=Marks.raster(Marks.BAKE_ANCHOR)
	live.image.generate_mipmaps()
	var img:Image=baked.image
	check(img.get_size()==Marks.PIXELS and img.get_format()==Image.FORMAT_RGB8 and img.has_mipmaps(),'original texture format and mips')
	check(img.get_data()==live.image.get_data(),'all mip and base pixels byte-identical')
	check(baked.records==live.records and baked.oil_anchor==live.oil_anchor,'every work mark and anchor preserved')
	check(Marks._cached(Vector2.ZERO).is_empty(),'non-default apron cannot use fixed mask')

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
	_quay_marks()
	_cache()
	_groups()
	_cast_report()
	_hull()
	_seats()
	if 'travel' in OS.get_cmdline_user_args():await _travel()
	print('HARBOUR_ARRIVAL_BAKE_TRIAL: %d checks, %d failures'%[checks,failures])
	quit(1 if failures else 0)
