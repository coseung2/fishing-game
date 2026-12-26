extends RefCounted
## Upper Solbaram settlement. The six rear houses, coastal pines, oak/hornbeam
## stands and most woodland understory already exist; never create them twice.
## This dresses only the forest edge and understory along the rear slope.
const M = preload("res://assets/AquariumMeshes.gd")
const COVER = preload("res://maps/photoreal/ScanCover.gd")
const WATER = preload("res://maps/WaterBlocks.gd")
const X0 := -32.
const X1 := 44.
const HALF := 1.48
const PATCH := 44.0
static func lane_z(x: float) -> float:
	return 105.5 + 1.75*sin(x*.074+.4) + .82*sin(x*.139-1.2)
static func _lot_margin(w,p:Vector2)->float:
	var nearest:=INF
	for lot:Rect2 in w._lots:
		if lot.get_center().y<65.:continue
		var d:=p-p.clamp(lot.position,lot.end)
		nearest=minf(nearest,d.length())
	return nearest
static func _plant(w,slots:Dictionary,spacing:Dictionary,kind:String,t:Transform3D)->bool:
	var forms:Array=COVER.forms(w,kind)
	if forms.is_empty():return false
	var p:=t.origin
	var salt:=M.salt(p.x*.364+p.z*.782)
	var form:=clampi(int(salt*forms.size()),0,forms.size()-1)
	var shape:AABB=forms[form][0].get_aabb()
	var h:=lerpf(1.04,2.82,M.salt(p.x+.19*p.z)) if kind=="shrub" else lerpf(.23,.53,M.salt(p.z+.29*p.x))
	var size:=h/maxf(shape.size.y,.01)
	var wide:=size*lerpf(.91,1.19,M.salt(.17*p.x-p.z))
	# Wind-bent groups keep their natural spread; two scan centres cannot share
	# the same crown footprint. World positions determine this before rendering.
	var rad:=clampf(maxf(shape.size.x,shape.size.z)*wide*.40,.64,1.35) if kind=="shrub" else .36
	var cell:=Vector2i(floori(p.x/3.),floori(p.z/3.))
	for dx in range(-1,2):
		for dz in range(-1,2):
			for previous:Vector3 in spacing.get(cell+Vector2i(dx,dz),[]):
				var gap:=Vector2(previous.x-p.x,previous.z-p.z)
				if gap.length_squared()<pow((rad+previous.y)*.78,2):return false
	if not spacing.has(cell):spacing[cell]=[]
	spacing[cell].append(Vector3(p.x,rad,p.z))
	var face:=Basis(Vector3.UP,TAU*M.salt(p.x-p.z*.37))
	var scaled:=face.scaled(Vector3(wide,size,wide))
	var at:=Vector3(p.x,float(w.drawn_height(p.x,p.z))-.018-shape.position.y*size,p.z)
	var xf:=Transform3D(scaled,at)
	# Long, thin meadow/yard margins divided into broad, contiguous spatial cells.
	var key:=Vector3i(floori(p.x/PATCH),form,floori(p.z/PATCH))
	if not slots[kind].has(key):slots[kind][key]=[]
	slots[kind][key].append(xf)
	return true
static func _cover(w,kind:String,cells:Dictionary)->void:
	var forms:Array=COVER.forms(w,kind)
	# Only this May coast instance gets the cool, salt-washed foliage finish.
	var mat:ShaderMaterial=COVER.skin(w,kind).duplicate()
	mat.set_shader_parameter("tint_a",Color("d2d6a6") if kind=="shrub" else Color("d9d4a0"))
	mat.set_shader_parameter("tint_b",Color("a2b47e") if kind=="shrub" else Color("a1a876"))
	mat.set_shader_parameter("season",.27)
	w.windy(mat)
	for key:Vector3i in cells:
		var poses:Array=cells[key]
		var centre:=Vector3((key.x+.5)*PATCH,poses[0].origin.y,(key.z+.5)*PATCH)
		var rel:Array=poses.map(func(t:Transform3D)->Transform3D:return Transform3D(t.basis,t.origin-centre))
		for level in 2:
			var mesh:ArrayMesh=forms[key.y][level]
			var mm:=MultiMesh.new()
			mm.transform_format=MultiMesh.TRANSFORM_3D;mm.mesh=mesh;mm.instance_count=rel.size()
			var box:AABB=rel[0]*mesh.get_aabb()
			for i in rel.size():
				mm.set_instance_transform(i,rel[i])
				box=box.merge(rel[i]*mesh.get_aabb())
			mm.custom_aabb=box
			var n:=MultiMeshInstance3D.new()
			n.multimesh=mm;n.position=centre;n.material_override=mat
			n.name="Hinterland_%s_%s_%s_%s_%s"%[kind,key.x,key.y,key.z,level]
			n.layers=5
			n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var near:=26. if kind=="shrub" else 15.
			n.visibility_range_begin=near if level else 0.
			n.visibility_range_end=(143. if kind=="shrub" else 65.) if level else near
			# Overhead expensive cast is unnecessary for these already shaded edge plants.
			WATER.laid(n,rel);w.add_child(n)
static func install(w,poses:Dictionary)->void:
	if not w.scanned or not COVER.ready():return
	var slots:={"shrub":{},"grass":{}}
	var ct:={"shrub":0,"grass":0}
	var crowded:=0
	var spacing:={}
	for id:String in poses:
		var keep:Array=[]
		for t:Transform3D in poses[id]:
			var p:=Vector2(t.origin.x,t.origin.z)
			var h:=t.basis.get_scale().y
			var dz:=absf(p.y-lane_z(p.x))
			var dry:=p.x>-37. and p.x<46. and p.y>65. and p.y<124.
			if dry and h<3.7 and not w._built_on(p.x,p.y):
				var margin:=_lot_margin(w,p)
				var edge:=margin<9.5 or (p.x>X0-7. and p.x<X1+3. and dz<9.2)
				if edge:
					# Larger true shrub crowns behind the light-seeking grass rim.
					var kind:="grass" if (margin<4.6 or dz<4.9) else "shrub"
					if _plant(w,slots,spacing,kind,t):ct[kind]+=1
					else:crowded+=1
					continue
			keep.append(t)
		poses[id]=keep
	_cover(w,"shrub",slots.shrub)
	_cover(w,"grass",slots.grass)
	var rear:=0
	for lot:Rect2 in w._lots:
		if lot.get_center().y>73.:rear+=1
	w.set_meta("hinterland_report",{"houses_reused":rear,"shrubs":ct.shrub,"grass":ct.grass,"overlapping_crowns_removed":crowded})


## Low forest-floor grass and needle litter over the walkable/hillside wood.
static func forest_floor(w)->void:
	if not w.scanned or not COVER.ready(): return
	var slots:={"grass":{}}
	var spacing:={}
	var x:float=-116.0
	while x<=142.0:
		var z:float=52.0
		while z<=138.0:
			var jx:float=x+1.1*(M.salt(x*.71+z*.33)-.5)
			var jz:float=z+1.1*(M.salt(x*.29-z*.53)-.5)
			if not w._built_on(jx,jz) and absf(jx-54.0)>=7.5 and jz-w.zs(jx)>=17.0 and w._trail_distance(jx,jz)>=1.1 and not w.on_breakwater(jx,jz):
				var t:=Transform3D(Basis(Vector3.UP,TAU*M.salt(jx*.41-jz*.19)),Vector3(jx,w.drawn_height(jx,jz),jz))
				_plant(w,slots,spacing,"grass",t)
			z+=1.55
		x+=1.55
	_cover(w,"grass",slots.grass)
