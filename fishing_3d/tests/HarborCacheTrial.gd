extends "res://tools/CheckedTree.gd"
## CI: (?m)^HARBOR_CACHE_TRIAL: [1-9]\d* checks, 0 failures$
## The two new parts are plain Variant data. Exercise the same glyph builder,
## imported scan AABBs, fallback and cache shape guards without Forward+.
const Letters := preload('res://maps/photoreal/harbour/HarbourChannelLetters.gd')
const Floor := preload('res://maps/photoreal/harbour/HarbourHinterland.gd')
const Cover := preload('res://maps/photoreal/ScanCover.gd')
var checks := 0
var failures := 0

class Place extends Node3D:
	var part: Variant = null
	var recorded: Variant = null
	var misses := 0
	var gust := .75
	var wind_dir := Vector2(-.6,.8)
	var weeds_part := 0.0
	var _windy: Array[ShaderMaterial] = []
	var _soil = null
	var _lots: Array[Rect2] = []
	var _ground_step := 1.0
	var _ground_half := 160.0
	func keep(_name: String, make: Callable) -> Variant:
		if part != null: return part
		misses += 1
		recorded = make.call()
		return recorded
	func windy(mat: ShaderMaterial) -> ShaderMaterial:
		mat.set_shader_parameter('gust',gust)
		mat.set_shader_parameter('wind_dir',wind_dir)
		_windy.append(mat)
		return mat

func _initialize() -> void: run.call_deferred()

func check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr('HARBOR_CACHE_FAIL ',note)

func same(a: ArrayMesh,b: ArrayMesh) -> bool:
	return a!=null and b!=null and a.get_aabb()==b.get_aabb() and var_to_bytes(a.surface_get_arrays(0))==var_to_bytes(b.surface_get_arrays(0))

func signs(place: Place) -> void:
	for text: String in ['솔바람항 위판장','솔바람 어민회']:
		place.part=null
		var live:=Letters.kept(place,text,1)
		var original:=Letters.build(text,1)
		check(same(live,original),'live builder exact '+text)
		var payload: Dictionary=bytes_to_var(var_to_bytes(place.recorded))
		place.part=payload
		var hit:=Letters.kept(place,text,1)
		check(same(hit,original),'serialized mesh arrays exact '+text)
		# A valid changed coordinate proves this branch really uses its arrays,
		# rather than silently rebuilding the known mask to pass equivalence.
		var changed: Dictionary=payload.duplicate(true)
		changed.arrays[Mesh.ARRAY_VERTEX][0] += Vector3(.01,0,0)
		place.part=changed
		var altered:=Letters.kept(place,text,1)
		check(altered.surface_get_arrays(0)[Mesh.ARRAY_VERTEX][0]==changed.arrays[Mesh.ARRAY_VERTEX][0] and not same(altered,original),'stored arrays used '+text)
		for bad in [{"text":"different","dilate":1,"arrays":payload.arrays},{"text":text,"dilate":0,"arrays":payload.arrays},{"text":text,"dilate":1,"arrays":[]},17]:
			place.part=bad
			check(same(Letters.kept(place,text,1),original),'bad part falls back '+text)
	check(Letters.kept(place,'not a sign',1)==null,'unknown text still returns null')

func placement(place: Place) -> void:
	var keepout: Array[Rect2]=[Rect2(0,0,3,2)]
	var poses: Dictionary={'pine_a':[Transform3D.IDENTITY]}
	var stamp:=Floor._floor_stamp(place,poses,keepout)
	check(stamp==Floor._floor_stamp(place,poses,keepout),'input deterministic')
	check(stamp!=Floor._floor_stamp(place,{'pine_a':[Transform3D(Basis(),Vector3.ONE)]},keepout),'changed tree invalidates')
	var moved: Array[Rect2]=[Rect2(0,0,4,2)]
	check(stamp!=Floor._floor_stamp(place,poses,moved),'changed keepout invalidates')
	place._lots.append(Rect2(4,5,2,2))
	check(stamp!=Floor._floor_stamp(place,poses,keepout),'changed lot invalidates')
	place._lots.clear()
	var cells: Dictionary={Vector3i(0,0,0):[Transform3D.IDENTITY]}
	var slots: Dictionary={};var counts: Dictionary={}
	for kind: String in Floor.KIND_H:slots[kind]={};counts[kind]=0
	slots.fern=cells;counts.fern=1
	var part: Dictionary={'stamp':stamp,'slots':slots,'counts':counts,'dry':{},'clumps':{},'rocks':[],'trees':1,'forms':{}}
	for kind in ['fern','shrub']:part.forms[kind]=Floor._form_stamp(Cover.forms(place,kind))
	check(Floor._floor_valid(place,part,stamp),'valid asset AABBs and slot count')
	check(not Floor._floor_valid(place,part,stamp+'x'),'stale input key')
	var invalid: Dictionary=part.duplicate(true);invalid.forms.fern[0][0]=AABB(Vector3.ONE,Vector3.ONE)
	check(not Floor._floor_valid(place,invalid,stamp),'changed scan AABB invalidates')
	invalid=part.duplicate(true);invalid.counts.fern+=1
	check(not Floor._floor_valid(place,invalid,stamp),'truncated slot count invalidates')
	invalid=part.duplicate(true);invalid.slots.fern={Vector3i(0,999,0):[Transform3D.IDENTITY]}
	check(not Floor._floor_valid(place,invalid,stamp),'invalid mesh ordinal invalidates')
	invalid=part.duplicate(true);invalid.slots.fern={Vector3i(0,0,0):[0]}
	check(not Floor._floor_valid(place,invalid,stamp),'non-transform invalidates')
	check(Floor._valid_cells({Vector3i(0,99,0):[Transform3D.IDENTITY]},1,true)==1,'clump uses z form ordinal')
	check(Floor._valid_cells({Vector3i(0,0,99):[Transform3D.IDENTITY]},1,true)==-1,'bad clump ordinal invalidates')

func run()->void:
	var place:=Place.new()
	root.add_child(place)
	signs(place)
	placement(place)
	place.free()
	print('HARBOR_CACHE_TRIAL: %d checks, %d failures'%[checks,failures])
	quit(0 if failures==0 else 1)
