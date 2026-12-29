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
const TILE := 24.0
## Understory heights (m) and view distances per scan kind. Ferns and meadow
## cover more ground than the small grass tuft at a similar triangle cost.
const KIND_H := {
	"shrub": Vector2(.78, 1.85),
	"grass": Vector2(.25, .57),
	"meadow": Vector2(.34, .74),
	"fern": Vector2(.50, 1.05),
	"herb": Vector2(.48, 1.08),
	"dock": Vector2(.52, 1.12),
}
const KIND_NEAR := {"shrub": 16., "grass": 5., "meadow": 5., "fern": 5., "herb": 5., "dock": 5.}
const KIND_FAR := {"shrub": 143., "grass": 66., "meadow": 68., "fern": 66., "herb": 66., "dock": 66.}
const KIND_TINT := {
	"shrub": [Color("b6c19a"), Color("82966e"), .27],
	"grass": [Color("b0b78c"), Color("84966a"), .28],
	"meadow": [Color("b7b88c"), Color("8e9872"), .35],
	# Bracken-like olive with a dry straw cast; a little green is back so it sits
	# between the r55 green and the yellow-olive r56 tone.
	"fern": [Color("a0a274"), Color("6b7a54"), .46],
	"fern_dry": [Color("a89e72"), Color("7a7658"), .66],
	"herb": [Color("b4bc90"), Color("7d9068"), .30],
	"dock": [Color("b0ba8a"), Color("788b64"), .32],
}
static func lane_z(x: float) -> float:
	return 105.5 + 1.75*sin(x*.074+.4) + .82*sin(x*.139-1.2)
static func _lot_margin(w,p:Vector2)->float:
	var nearest:=INF
	for lot:Rect2 in w._lots:
		if lot.get_center().y<65.:continue
		var d:=p-p.clamp(lot.position,lot.end)
		nearest=minf(nearest,d.length())
	return nearest
static func _plant(w,slots:Dictionary,spacing:Dictionary,kind:String,t:Transform3D,patch:float=PATCH,boost:float=1.0,form_stamps:Variant=null)->bool:
	var forms:Array=COVER.forms(w,kind)
	if form_stamps!=null and not form_stamps.has(kind):form_stamps[kind]=_form_stamp(forms)
	if forms.is_empty():return false
	var p:=t.origin
	var salt:=M.salt(p.x*.364+p.z*.782)
	var form:=clampi(int(salt*forms.size()),0,forms.size()-1)
	var shape:AABB=forms[form][0].get_aabb()
	var hr:Vector2=KIND_H.get(kind,Vector2(.23,.53))
	var h:float
	var wide:float
	if kind=="fern":
		# Max 0.75 m and a wide 0.45-1.0 size spread, so fronds do not fill the
		# view as one repeated plate.
		h=.75*lerpf(.45,1.0,M.salt(p.x+.17*p.z))
	else:
		h=lerpf(hr.x,hr.y,M.salt(p.x+.19*p.z)) if kind=="shrub" else lerpf(hr.x,hr.y,M.salt(p.z+.29*p.x))
	var size:=h*boost/maxf(shape.size.y,.01)
	if kind=="fern": wide=size*lerpf(.78,1.30,M.salt(.17*p.x-p.z))
	else: wide=size*lerpf(.91,1.19,M.salt(.17*p.x-p.z))
	# Wind-bent groups keep their natural spread; two scan centres cannot share
	# the same crown footprint. World positions determine this before rendering.
	var rad:=clampf(maxf(shape.size.x,shape.size.z)*wide*.40,.64,1.35) if kind=="shrub" else .18
	if kind in ["herb","dock"]:
		rad=clampf(maxf(shape.size.x,shape.size.z)*wide*.34,.40,.68)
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
	var key:=Vector3i(floori(p.x/patch),form,floori(p.z/patch))
	if not slots[kind].has(key):slots[kind][key]=[]
	slots[kind][key].append(xf)
	return true
static func _cover(w,kind:String,cells:Dictionary,r55:=false,patch:float=PATCH)->void:
	if cells.is_empty(): return
	var forms:Array=COVER.forms(w,kind)
	if forms.is_empty(): return
	# Only this May coast instance gets the cool, salt-washed foliage finish.
	var mat:ShaderMaterial=COVER.skin(w,kind).duplicate()
	var tint:Array=KIND_TINT.get(kind,KIND_TINT["grass"])
	mat.set_shader_parameter("tint_a",tint[0])
	mat.set_shader_parameter("tint_b",tint[1])
	mat.set_shader_parameter("season",float(tint[2]))
	_leaf_fill(mat)
	w.windy(mat)
	var near:float=float(KIND_NEAR.get(kind,8.0))
	var far:float=float(KIND_FAR.get(kind,66.0))
	for key:Vector3i in cells:
		var poses:Array=cells[key]
		var centre:=Vector3((key.x+.5)*patch,poses[0].origin.y,(key.z+.5)*patch)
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
			if r55: n.set_meta("r55",true)
			n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			n.visibility_range_begin=near if level else 0.
			n.visibility_range_end=far if level else near
			# Overhead expensive cast is unnecessary for these already shaded edge plants.
			WATER.laid(n,rel);w.add_child(n)
## Far hillside leaves at night: beyond 40 m from the eye, dim and colourless
## so the slope reads as a dark mass below the sky. Near forest keeps its
## night_lift untouched.
static func night_far(mat:ShaderMaterial)->void:
	mat.set_shader_parameter("night_far",1.0)
	mat.set_shader_parameter("night_far_start",40.0)
	mat.set_shader_parameter("night_far_end",44.0)
	mat.set_shader_parameter("night_far_lift",0.24)
	mat.set_shader_parameter("night_far_dim",0.14)
	mat.set_shader_parameter("night_far_sat",0.0)
## Forest floor cover uses only the scan's light LOD per MultiMesh cell: no
## whole-cell high-LOD switch when the eye passes a cell centre, and well under
## the old near/far node count.
## Share the tree leaves' understory light layer: the scan's own backlight and
## a night fill like _woods' leaf material, so shaded ferns keep their form
## instead of cutting out as black silhouettes.
static func _leaf_fill(mat:ShaderMaterial)->void:
	mat.set_shader_parameter("night_lift",0.78)
	mat.set_shader_parameter("backlight_gain",1.30)
	night_far(mat)
static func _cover_far(w,kind:String,cells:Dictionary,patch:float,look:String="")->void:
	if cells.is_empty(): return
	var forms:Array=COVER.forms(w,kind)
	if forms.is_empty(): return
	var mat:ShaderMaterial=COVER.skin(w,kind).duplicate()
	var tint:Array=KIND_TINT.get(look if look!="" else kind,KIND_TINT["grass"])
	mat.set_shader_parameter("tint_a",tint[0])
	mat.set_shader_parameter("tint_b",tint[1])
	mat.set_shader_parameter("season",float(tint[2]))
	_leaf_fill(mat)
	w.windy(mat)
	var far:float=float(KIND_FAR.get(kind,66.0))
	var label:=look if look!="" else kind
	for key:Vector3i in cells:
		var poses:Array=cells[key]
		var centre:=Vector3((key.x+.5)*patch,poses[0].origin.y,(key.z+.5)*patch)
		var rel:Array=poses.map(func(t:Transform3D)->Transform3D:return Transform3D(t.basis,t.origin-centre))
		var mesh:ArrayMesh=forms[key.y][1]
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D;mm.mesh=mesh;mm.instance_count=rel.size()
		var box:AABB=rel[0]*mesh.get_aabb()
		for i in rel.size():
			mm.set_instance_transform(i,rel[i])
			box=box.merge(rel[i]*mesh.get_aabb())
		mm.custom_aabb=box
		var n:=MultiMeshInstance3D.new()
		n.name="Forest_%s_%s_%s_%s"%[label,key.x,key.y,key.z]
		n.multimesh=mm;n.position=centre;n.material_override=mat
		n.layers=5
		n.set_meta("r55",true)
		n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.visibility_range_end=far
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


static func _slope(w,x:float,z:float)->float:
	var hx:float=(float(w.height(x+.7,z))-float(w.height(x-.7,z)))/1.4
	var hz:float=(float(w.height(x,z+.7))-float(w.height(x,z-.7)))/1.4
	return sqrt(hx*hx+hz*hz)

## Canopy cover at one point from the tall trees' trunks and crowns.
static func _canopy(tgrid:Dictionary,x:float,z:float)->float:
	var cell:=Vector2i(floori(x/7.0),floori(z/7.0))
	var cover:=0.0
	for dx in range(-1,2):
		for dz in range(-1,2):
			var arr:Array=tgrid.get(cell+Vector2i(dx,dz),[])
			for tr:Array in arr:
				var d:=Vector2(float(tr[0])-x,float(tr[1])-z).length()
				var r:float=float(tr[2])
				if d<r: cover+=1.0-d/r
	return clampf(cover,0.0,1.6)

## Far bush clumps: the shrub scan's own light LOD (900 triangles) in MultiMesh
## cells, used only beyond 12 m so the slopes gain real leafy volume cheaply.
static func _cover_clumps(w,clumps:Dictionary,forms:Array)->int:
	if clumps.is_empty() or forms.is_empty(): return 0
	var mat:ShaderMaterial=COVER.skin(w,"shrub").duplicate()
	mat.set_shader_parameter("tint_a",Color("aab592"))
	mat.set_shader_parameter("tint_b",Color("7b9068"))
	mat.set_shader_parameter("season",.28)
	_leaf_fill(mat)
	w.windy(mat)
	var count:=0
	for key:Vector3i in clumps:
		var poses:Array=clumps[key]
		var centre:=Vector3((key.x+.5)*TILE,poses[0].origin.y,(key.y+.5)*TILE)
		var rel:Array=poses.map(func(t:Transform3D)->Transform3D:return Transform3D(t.basis,t.origin-centre))
		var mesh:ArrayMesh=forms[key.z][1]
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=mesh
		mm.instance_count=rel.size()
		var box:AABB=rel[0]*mesh.get_aabb()
		for i in rel.size():
			mm.set_instance_transform(i,rel[i])
			box=box.merge(rel[i]*mesh.get_aabb())
		mm.custom_aabb=box
		var n:=MultiMeshInstance3D.new()
		n.name="ForestClump_%d_%d_%d"%[key.x,key.y,key.z]
		n.set_meta("r55",true)
		n.multimesh=mm;n.position=centre;n.material_override=mat
		n.layers=5
		n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Far-only silhouettes: small cells keep a cell centre far from any
		# instance, and the 32 m begin hides the whole cell before the eye can
		# stand under its light LOD shrub mesh.
		n.visibility_range_begin=32.0
		n.visibility_range_end=300.0
		WATER.laid(n,rel)
		w.add_child(n)
		count+=rel.size()
	return count

static func _cover_rocks(w,rocks:Array)->int:
	if rocks.is_empty(): return 0
	var RK=load("res://maps/RockKit.gd")
	var mat:Material=w.paint("6d6b64",.90,.04)
	for v in 5:
		var poses:Array=[]
		for i in rocks.size():
			if i%5==v: poses.append(rocks[i])
		if poses.is_empty(): continue
		var n:MultiMeshInstance3D=w.batch(RK.rock(941+v,.34,.18,2,true),poses,mat)
		n.set_meta("r55",true)
		n.visibility_range_end=110.0
	return rocks.size()

## Footprints of built things (stairs, ramps, paving, walls, house boxes):
## every solid box except the slim tree trunks. A point inside one of these
## expanded rectangles must stay clear of understory and rock.
static func _keepout_rects(w)->Array[Rect2]:
	var out:Array[Rect2]=[]
	for child in w.get_children():
		if child is StaticBody3D:
			var cs:=child.get_child(0) as CollisionShape3D
			if cs!=null and cs.shape is BoxShape3D:
				var sz:=(cs.shape as BoxShape3D).size
				if absf(sz.x-.62)<.02 and absf(sz.z-.62)<.02: continue
				var c:Vector3=child.position
				out.append(Rect2(c.x-sz.x*.5,c.z-sz.z*.5,sz.x,sz.z).grow(.32))
	return out
static func _blocked(rects:Array[Rect2],x:float,z:float)->bool:
	for r in rects:
		if r.has_point(Vector2(x,z)): return true
	return false

## Low forest-floor cover, shrubs and exposed rocks over the walkable/hillside
## wood, chosen by terrain slope, canopy cover above, and distance from water.
## Beyond arm's reach the far slopes gain cheap leafy bush clumps so bare soil
## between trunks disappears at a distance.
static func forest_floor(w, poses:Dictionary = {}) -> void:
	if not w.scanned or not COVER.ready(): return
	var keepout:=_keepout_rects(w)
	var stamp:=_floor_stamp(w,poses,keepout)
	var made:=[false]
	var clump_forms:=[null]
	var part:Variant=w.keep("harbour_forest_floor",func()->Dictionary:
		made[0]=true
		return _floor_placement(w,poses,keepout,stamp,clump_forms))
	# On a cache hit, load the current forms in their original first-use
	# order. forms() also registers their wind materials in this world.
	# The placement depends only on their ordered near/far AABBs; meshes and
	# materials themselves are always built/reused from the current assets.
	if not made[0] and not _floor_valid(w,part,stamp,clump_forms):
		part=_floor_placement(w,poses,keepout,stamp,clump_forms)
	var slots:Dictionary=part.slots
	var dry_slots:Dictionary=part.dry
	var clumps:Dictionary=part.clumps
	var rocks:Array=part.rocks
	var counts:Dictionary=part.counts
	var fp:=88.0
	var cforms:Array=clump_forms[0]
	_cover_far(w,"shrub",slots["shrub"],fp)
	_cover_far(w,"fern",slots["fern"],fp)
	if not dry_slots.is_empty(): _cover_far(w,"fern",dry_slots,fp,"fern_dry")
	for kind in KIND_H:
		if kind!="shrub" and kind!="fern": _cover_far(w,kind,slots[kind],fp)
	var clump_n:=_cover_clumps(w,clumps,cforms)
	var rock_n:=_cover_rocks(w,rocks)
	w.set_meta("forest_floor_report",{"ground":counts,"shrubs":int(counts["shrub"]),"clumps":clump_n,"rocks":rock_n,"trees":int(part.trees),"trail_width":2.0})


## Hash the actual inputs not expressed in the map's source key: tree/lot
## order, keep-out rectangles and the drawn terrain heights. No Resources.
static func _floor_stamp(w,poses:Dictionary,keepout:Array[Rect2])->String:
	var soil:Array=[]
	if w._soil!=null:soil=[w._soil._row,w._soil._step,w._soil._half,w._soil._heights]
	var h:=HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(var_to_bytes([poses,keepout,w._lots,w._ground_step,w._ground_half,soil]))
	return h.finish().hex_encode()

static func _form_stamp(forms:Array)->Array:
	var out:=[]
	for pair:Array in forms:out.append([pair[0].get_aabb(),pair[1].get_aabb()])
	return out

static func _floor_valid(w,part:Variant,stamp:String,clump_forms:Variant=null)->bool:
	if not part is Dictionary or part.get("stamp")!=stamp:return false
	for name in ["forms","slots","dry","clumps","counts"]:
		if not part.get(name) is Dictionary:return false
	if not part.get("rocks") is Array or not part.get("trees") is int or part.trees<0:return false
	var stamps:Dictionary=part.forms
	if not stamps.has("shrub"):return false
	for kind in stamps:
		if kind not in ["fern","meadow","grass","shrub"] or not stamps[kind] is Array:return false
		var piece:Dictionary=COVER.PIECES[kind]
		if not ResourceLoader.exists(piece.get("dir",COVER.DIR)+str(piece.get("glb",kind))+".glb"):return false
		var forms:Array=COVER.forms(w,kind)
		if _form_stamp(forms)!=stamps[kind]:return false
		if kind=="shrub" and clump_forms!=null:clump_forms[0]=forms
	var slots:Dictionary=part.slots
	var counts:Dictionary=part.counts
	if slots.size()!=KIND_H.size() or counts.size()!=KIND_H.size():return false
	var dry:=_valid_cells(part.dry,stamps.get("fern",[]).size(),false)
	if dry<0:return false
	for kind in KIND_H:
		if not slots.get(kind) is Dictionary or not counts.get(kind) is int:return false
		var n:=_valid_cells(slots[kind],stamps.get(kind,[]).size(),false)
		if n<0 or n+(dry if kind=="fern" else 0)!=counts[kind]:return false
	if _valid_cells(part.clumps,stamps["shrub"].size(),true)<0:return false
	for t in part.rocks:
		if not t is Transform3D or not t.is_finite():return false
	return true

static func _valid_cells(cells:Dictionary,forms:int,clump:bool)->int:
	var n:=0
	for key in cells:
		if not key is Vector3i:return -1
		var slot:int=key.z if clump else key.y
		if slot<0 or slot>=forms or not cells[key] is Array or cells[key].is_empty():return -1
		for t in cells[key]:
			if not t is Transform3D or not t.is_finite():return -1
		n+=cells[key].size()
	return n

static func _floor_placement(w,poses:Dictionary,keepout:Array[Rect2],stamp:String,clump_forms:Array)->Dictionary:
	var form_stamps:={}
	var slots:={}
	for kind in KIND_H:
		slots[kind]={}
	var dry_slots:={}
	var dry_wrap:={"fern":dry_slots}
	var spacing:={}
	var trees:Array=[]
	for id in poses:
		for t:Transform3D in poses[id]:
			var tall:float=t.basis.y.length()
			if tall>=3.5:
				trees.append([t.origin.x,t.origin.z,clampf(tall*.34,1.8,4.8)])
	var tgrid:={}
	for tr in trees:
		var key:=Vector2i(floori(float(tr[0])/7.0),floori(float(tr[1])/7.0))
		if not tgrid.has(key): tgrid[key]=[]
		tgrid[key].append(tr)
	var rng:=RandomNumberGenerator.new()
	rng.seed=9137
	var counts:={}
	for kind in KIND_H: counts[kind]=0
	# Ground cover: fern and meadow carry the shade and open slopes, grass fills
	# the dry coastal fringe and bright gaps. The footpath keeps a 1.6 m lane.
	var fp:=88.0
	var step:=1.02
	var z:=50.0
	while z<=148.0:
		var x:float=-148.0
		while x<=148.0:
			var jx:=x+rng.randf_range(-.36,.36)
			var jz:=z+rng.randf_range(-.36,.36)
			x+=step
			if w._built_on(jx,jz) or w.on_breakwater(jx,jz) or absf(jx-54.0)<8.0: continue
			if _blocked(keepout,jx,jz): continue
			if w._trail_distance(jx,jz)<0.80: continue
			var bank:float=float(w.shore(jx,jz))
			var canopy:=_canopy(tgrid,jx,jz)
			var slope:=_slope(w,jx,jz)
			var kind:=""
			if bank<12.0:
				# Shaded back-dune under the coastal pines keeps ferns and meadow
				# up to the sand's edge; open beach stays bare.
				if bank<7.5 or canopy<.35: continue
				if rng.randf()>.58: continue
				kind="fern" if rng.randf()<.62 else "meadow"
			else:
				var roll:=rng.randf()
				var patch:float=clampf(w.noise.get_noise_2d(jx*.37+53.0,jz*.37-17.0),-.6,.6)
				if patch < -.42 and rng.randf()<.55: continue
				if bank<16.0:
					if roll>.86: continue
					kind="meadow" if rng.randf()<.68 else "grass"
				elif canopy>.55:
					if roll>.985: continue
					var r:=rng.randf()
					var fw:=clampf(.48 + .30 * patch, .20, .78)
					kind="fern" if r<fw else ("meadow" if r<.96 else "grass")
				elif slope>.44:
					if roll>.98: continue
					var r:=rng.randf()
					var fw:=clampf(.46 + .30 * patch, .20, .76)
					kind="fern" if r<fw else ("meadow" if r<.96 else "grass")
				else:
					if roll>.98: continue
					var r:=rng.randf()
					var fw:=clampf(.36 + .25 * patch, .14, .64)
					kind="fern" if r<fw else ("meadow" if r<.90 else "grass")
			# A giant frond at the path's edge reads as a cut-out leaf; keep the
			# broad ferns and meadow just back from the lane while grass stays.
			if kind in ["fern","meadow"] and w._trail_distance(jx,jz)<1.55: continue
			var boost:=1.50 if kind=="meadow" else (1.0 if kind=="fern" else 1.34)
			var use_slots:Dictionary=slots
			if kind=="fern" and M.salt(jx*1.73+jz*.91)<.24:
				use_slots=dry_wrap
			if _plant(w,use_slots,spacing,kind,Transform3D(Basis(Vector3.UP,TAU*M.salt(jx-jz*.37)),Vector3(jx,float(w.drawn_height(jx,jz)),jz)),fp,boost,form_stamps):
				counts[kind]=int(counts[kind])+1
		z+=step
	# True shrubs in the gaps and on the slopes, where their crowns stay clear
	# of the footpath and the sea/stream margin.
	var sstep:=2.0
	var sspacing:={}
	var sz:=52.0
	while sz<=146.0:
		var sx:float=-146.0
		while sx<=148.0:
			var jx:=sx+rng.randf_range(-.7,.7)
			var jz:=sz+rng.randf_range(-.7,.7)
			sx+=sstep
			if w._built_on(jx,jz) or w.on_breakwater(jx,jz) or absf(jx-54.0)<10.0: continue
			if _blocked(keepout,jx,jz): continue
			if w._trail_distance(jx,jz)<2.2: continue
			if float(w.shore(jx,jz))<13.0: continue
			var canopy:=_canopy(tgrid,jx,jz)
			var slope:=_slope(w,jx,jz)
			var p:=.24+.12*(1.0-clampf(canopy,0.0,1.0))+.15*clampf((slope-.22)/.40,0.0,1.0)
			if rng.randf()>p: continue
			if _plant(w,slots,sspacing,"shrub",Transform3D(Basis(Vector3.UP,TAU*M.salt(jx*.41-jz*.19)),Vector3(jx,float(w.drawn_height(jx,jz)),jz)),fp,1.0,form_stamps):
				counts["shrub"]=int(counts["shrub"])+1
		sz+=sstep
	# Exposed rock outcrops on steeper open ground, not in the path or garden.
	var rocks:Array=[]
	var rstep:=4.2
	var rz:=52.0
	while rz<=144.0:
		var rx:float=-144.0
		while rx<=142.0:
			var jx:=rx+rng.randf_range(-1.4,1.4)
			var jz:=rz+rng.randf_range(-1.4,1.4)
			rx+=rstep
			if w._built_on(jx,jz) or w.on_breakwater(jx,jz) or absf(jx-54.0)<9.0: continue
			if _blocked(keepout,jx,jz): continue
			if w._trail_distance(jx,jz)<2.4: continue
			if float(w.shore(jx,jz))<14.0: continue
			if _canopy(tgrid,jx,jz)>.42 or _slope(w,jx,jz)<.40: continue
			if rng.randf()>.22: continue
			var s:=rng.randf_range(.38,1.05)
			rocks.append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).rotated(Vector3.RIGHT,rng.randf_range(-.25,.25)).scaled(Vector3(s*rng.randf_range(1.0,1.5),s*.78,s*rng.randf_range(.9,1.3))),Vector3(jx,float(w.drawn_height(jx,jz))+s*.30,jz)))
		rz+=rstep
	# Far shrub clumps: the shrub scan's light LOD placed on the slope beyond
	# 12 m so the hillside gains real leafy cover between the trees.
	var clumps:={}
	var cforms:Array=COVER.forms(w,"shrub")
	clump_forms[0]=cforms
	if not form_stamps.has("shrub"):form_stamps["shrub"]=_form_stamp(cforms)
	var cstep:=2.7
	var cz:=50.0
	while cz<=148.0 and not cforms.is_empty():
		var cx:float=-148.0
		while cx<=148.0:
			var jx:=cx+rng.randf_range(-.9,.9)
			var jz:=cz+rng.randf_range(-.9,.9)
			cx+=cstep
			if w._built_on(jx,jz) or w.on_breakwater(jx,jz) or absf(jx-54.0)<8.0: continue
			if _blocked(keepout,jx,jz): continue
			if w._trail_distance(jx,jz)<1.8: continue
			var bank:float=float(w.shore(jx,jz))
			if bank<11.5: continue
			var canopy:=_canopy(tgrid,jx,jz)
			var slope:=_slope(w,jx,jz)
			var cp:=.80+.20*clampf((slope-.20)/.38,0.0,1.0)-.10*clampf(canopy,0.0,1.0)
			if rng.randf()>cp: continue
			var fi:=0
			var mesh:ArrayMesh=cforms[0][1]
			var shape:AABB=mesh.get_aabb()
			var far:=smoothstep(26.0,58.0,bank)
			var h:=lerpf(rng.randf_range(1.10,2.05),rng.randf_range(2.8,5.6),far)*(0.90+.24*clampf((slope-.20)/.4,0.0,1.0))
			var size:=h/maxf(shape.size.y,.01)
			var wide:=size*rng.randf_range(lerpf(1.05,1.25,far),lerpf(1.25,1.5,far))
			var at:=Vector3(jx,float(w.drawn_height(jx,jz))-.02-shape.position.y*size,jz)
			var t:=Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(wide,size,wide)),at)
			var key:=Vector3i(floori(jx/TILE),floori(jz/TILE),fi)
			if not clumps.has(key): clumps[key]=[]
			clumps[key].append(t)
		cz+=cstep
	return {"stamp":stamp,"forms":form_stamps,"slots":slots,"dry":dry_slots,"clumps":clumps,"rocks":rocks,"counts":counts,"trees":trees.size()}
