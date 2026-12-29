extends RefCounted
## Original Caddo poses in; bounded, branch-anchored clumps out. No physics
## changes, global RNG use, named-place reroll, camera query or viewport access.
## Trunks and limbs are solid; leaves and moss are photographed sprays hung on
## the same limbs (tools/scenery/cypress/trees/leaves.py, grow.py).
const MOSS_CURTAIN:=preload('res://maps/photoreal/CypressMossCurtain.gd')
const ROOTS:=preload('res://maps/photoreal/CypressRootShapes.gd')
const DIR:='res://assets/photoreal/cypress/trees/'
const BASAL_FORMS:=3
# Align patch edges with the existing 20 m mirror/caster tiles, so an
# unbroken grove does not force those passes to split into extra cells.
const BASAL_PATCH_M:=20.0
# What sorts the oaks among their forms by planted size: the thickest take the
# form with the narrowest foot. The roots themselves reach further, 1.5 to 2.5 m.
const OAK_REACH:=[Vector2(1.06525,1.08810),Vector2(.97869,.99594),Vector2(.87457,.89568)]
const SHADER:=preload('res://assets/photoreal/cypress/trees/BayouTree.gdshader')
const LEAF:=preload('res://maps/photoreal/CypressSprayLeaf.gdshader')
const CASTER:=preload('res://maps/photoreal/SprayShade.gdshader')
const EYE:=4
const BOTH:=1
const OFF:=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
const SHADE:=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
## Where each of the four meshes begins and ends: metres from the eye, with the
## half width of the dissolve.
const LEVELS:Array[Vector4]=[Vector4(-1,1,22,1.4),Vector4(22,1.4,54,3),Vector4(54,3,100,6),Vector4(100,6,-1,1)]
const LEAVES:={
	'cypress':{'tint':['e2efe0','cfe2c0'],'gain':.86,'through':.62,'waxy':0.0,'moss':Vector2(.5,1.0)},
	'oak':{'tint':['ffffff','dfe8cf'],'gain':1.0,'through':.75,'waxy':.5,'moss':Vector2(-.6,.9)},
}
static var _book:Dictionary={}

static func _leaf(world,id:String,moss:bool,level:int,high:float,r:Vector4,mirror:bool,tone:=1.0)->ShaderMaterial:
	if _book.is_empty(): _book=JSON.parse_string(FileAccess.get_file_as_string(DIR+'sprays.json'))
	var plant:='oak' if id=='water_oak' else 'cypress'
	var page:='near' if level<2 or moss else 'far'
	var stem:=DIR+('moss_curtain' if moss else plant+'_'+page)
	var spec:Dictionary=LEAVES[plant]
	var mat:=ShaderMaterial.new()
	mat.shader=LEAF
	mat.set_shader_parameter('tissue',2 if moss else 1)
	mat.set_shader_parameter('base_map',load(stem+'_color.webp'))
	mat.set_shader_parameter('relief_map',load(stem+'_nt.webp'))
	mat.set_shader_parameter('keep',PackedFloat32Array(_book['moss_curtain' if moss else plant][page].keep))
	mat.set_shader_parameter('model_height',high)
	mat.set_shader_parameter('mirror_only',mirror)
	mat.set_shader_parameter('ranges',r)
	if moss: mat.set_shader_parameter('share',Vector2(.45,1.0))
	else:
		mat.set_shader_parameter('tint_a',Color(spec.tint[0]))
		mat.set_shader_parameter('tint_b',Color(spec.tint[1]))
		mat.set_shader_parameter('gain',spec.gain*tone)
		mat.set_shader_parameter('through',spec.through)
		mat.set_shader_parameter('waxy',spec.waxy)
	return world.windy(mat)

static func _bark(world,id:String,high:float,r:Vector4,mirror:bool,tone:=1.0,modeled:=false)->ShaderMaterial:
	var mat:=ShaderMaterial.new()
	mat.shader=SHADER
	mat.set_shader_parameter('water_stem',id!='water_oak')
	mat.set_shader_parameter('modeled_bole',modeled)
	mat.set_shader_parameter('foot_wrap',1.25 if modeled and id=='water_oak' else 0.0)
	mat.set_shader_parameter('mirror_only',mirror)
	mat.set_shader_parameter('model_height',high)
	mat.set_shader_parameter('ranges',r)
	mat.set_shader_parameter('tone',tone)
	var prefix:=DIR+'bark' if id!='water_oak' else 'res://assets/photoreal/jolcham_oak_bark_01'
	mat.set_shader_parameter('base_map',load(prefix+'_diff.webp'))
	mat.set_shader_parameter('relief_map',load(prefix+'_nor.webp'))
	mat.set_shader_parameter('orm_map',load(prefix+'_arm.webp'))
	return world.windy(mat)

## A modeled inland oak's old third (beard) surface is discarded by
## _finish. Fetch only the two retained surfaces, as packed renderer data,
## without unpacking/repacking attributes. L2 is also used by the mirror.
## ArrayMesh's storage setter uses the same packet representation as
## duplicate(false); translate the public RenderingServer packet's LOD list.
static func _oak_packets(src:ArrayMesh)->Array:
	if src.get_surface_count()!=3 or src.get_blend_shape_count()!=0 or src.get_script()!=null:return []
	if not _book.has('moss_curtain') or not _book.moss_curtain.hosts.has('water_oak'):return []
	var packets:=[]
	for i in 2:
		var p:Dictionary=RenderingServer.mesh_get_surface(src.get_rid(),i)
		if not p.has('vertex_data') or not p.has('format') or p.format!=src.surface_get_format(i):return []
		if p.has('blend_shape_data') or (int(p.format)&Mesh.ARRAY_FLAG_USE_2D_VERTICES)!=0:return []
		if p.has('lods'):
			var lods:=[]
			for row:Dictionary in p.lods:lods.append_array([row.edge_length,row.index_data])
			p.lods=lods
		p.erase('material')
		var material:=src.surface_get_material(i)
		if material!=null:p.material=material
		var label:=src.surface_get_name(i)
		if not label.is_empty():p.name=label
		packets.append(p)
	return packets

static func _oak_mesh(src:ArrayMesh,packets:Array)->ArrayMesh:
	var mesh:=ArrayMesh.new()
	mesh.resource_name=src.resource_name
	mesh.resource_local_to_scene=src.resource_local_to_scene
	mesh.lightmap_size_hint=src.lightmap_size_hint
	mesh.blend_shape_mode=src.blend_shape_mode
	for key:StringName in src.get_meta_list():mesh.set_meta(key,src.get_meta(key))
	mesh.set('_surfaces',packets)
	mesh.custom_aabb=src.custom_aabb
	mesh.shadow_mesh=src.shadow_mesh
	return mesh

static func _finish(world,src:ArrayMesh,id:String,level:int,high:float,r:Vector4,mirror:bool,tone:=1.0,modeled:=false,palette:Dictionary={},oak_packets:Array=[],own:=false)->ArrayMesh:
	var packed:=not oak_packets.is_empty()
	# A copy reads the mesh back from the renderer, 5 ms each: one that is
	# nobody else's (`own`) is dressed as it is.
	var m:=_oak_mesh(src,oak_packets) if packed else src if own else src.duplicate(false) as ArrayMesh
	var beard:Material
	for s in src.get_surface_count():
		var orig:=src.surface_get_material(s) if packed else m.surface_get_material(s)
		var key:=orig.resource_name.to_lower() if orig else 'bark'
		# All three forms share the same leaf/wood finish for a given pass.
		# Scope this pool to one stand so wind updates don't triple in number.
		var slot:=[key,level,mirror,high]
		if not palette.has(slot):
			palette[slot]=_bark(world,id,high,r,mirror,tone,modeled) if key.begins_with('bark') else _leaf(world,id,key.begins_with('beard'),level,high,r,mirror,tone)
		if packed and s==2:beard=palette[slot]
		else:m.surface_set_material(s,palette[slot])
	# Original bark and leaf surfaces are untouched. Replace only beard cards
	# from the separate, compact moss anchor bake; the old GLB stays intact.
	if packed or (m.get_surface_count()==3 and _book.has('moss_curtain') and _book.moss_curtain.hosts.has(id)):
		var material:=beard if packed else m.surface_get_material(2)
		if not packed:m.surface_remove(2)
		var hosts:Dictionary=_book.moss_curtain.hosts[id]
		# All trunk variants (and the mirror pass) of one host use identical
		# moss vertices at the same LOD, but retain their own material.
		var key: String = 'cypress_moss_%s_l%d' % [id,level]
		var surfaces: Dictionary = world.get_meta(&'_cypress_moss_surfaces',{})
		if not surfaces.has(key):
			var make := MOSS_CURTAIN.surface.bind(hosts.groups,_book.moss_curtain.near.cells,level)
			surfaces[key] = world.keep(key,make) if world.has_method('keep') else make.call()
			world.set_meta(&'_cypress_moss_surfaces',surfaces)
		MOSS_CURTAIN.attach(m,surfaces[key],material)
	return m

static func _cells(poses:Array,tile:float)->Dictionary:
	var result:={}
	for i in poses.size():
		var pose:Transform3D=poses[i]
		var p:=pose.origin
		var cell:=Vector2i(i,0) if tile<=0. else Vector2i(floori(p.x/tile),floori(p.z/tile))
		if not result.has(cell):result[cell]=[]
		result[cell].append(pose)
	return result

static func _batch(world,label:String,mmesh:ArrayMesh,trees:Array,r:Vector4,tile:float,layer:int,shade:int,inland:=false)->void:
	var bound:=mmesh.get_aabb()
	var bins:=_cells(trees,tile)
	for cell:Vector2i in bins:
		var pos:Array=bins[cell];var box:=AABB()
		for j in pos.size():
			var xf:Transform3D=pos[j]
			var b:=xf*bound
			box=b if j==0 else box.merge(b)
		box=box.grow(.23)
		var centre:=box.get_center();var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_custom_data=true;mm.mesh=mmesh
		mm.instance_count=pos.size();mm.custom_aabb=AABB(box.position-centre,box.size);var pad:=0.
		for k in pos.size():
			var tr:Transform3D=pos[k];var pt:=tr.origin
			pad=maxf(pad,pt.distance_to(centre))
			mm.set_instance_transform(k,Transform3D(tr.basis,pt-centre))
			var tone:=fposmod(sin(pt.x*6.13+pt.z*13.27)*5135.9,1.)
			var stain:=fposmod(sin(pt.z*5.49+pt.x*.81)*4815.2,1.)
			var flat:=1.0 if fposmod(sin(pt.x*4.31+pt.z*7.73)*43758.5,1.0)<.10 else 0.0
			var dead:=0.0
			mm.set_instance_custom_data(k,Color(tone,stain,flat,dead))
		var n:=MultiMeshInstance3D.new()
		n.name='CypressTree_%s_%d_%d'%[label,cell.x,cell.y]
		n.position=centre;n.layers=layer;n.multimesh=mm;n.custom_aabb=mm.custom_aabb;n.cast_shadow=shade
		n.set_meta(&'cypress_pass',label)
		if inland:n.set_meta(&'cypress_inland',true)
		if r.x>=0.:n.visibility_range_begin=maxf(0.,r.x-r.y-pad-.18)
		if r.z>=0.:n.visibility_range_end=r.z+r.w+pad+.18
		world.add_child(n)

## The near and middle meshes are for the eye alone. The far ones are light
## enough to serve the lake's mirror too, which takes the third mesh for the
## trees close by. One shadow pass,
## from a mesh of its own.
static func _modeled(id:String,form:int)->String:
	return DIR+id+'_root'+str(form)+'.glb'

## The asset family is atomic per species. An installation with just the oak
## pack (or no packs) keeps the old, correctly deformed Taxodium trees.
static func _has_forms(id:String)->bool:
	for v in BASAL_FORMS:
		if not ResourceLoader.exists(_modeled(id,v),'PackedScene'):return false
	return true

static func _patch(tr:Transform3D)->Vector2i:
	return Vector2i(floori(tr.origin.x/BASAL_PATCH_M),floori(tr.origin.z/BASAL_PATCH_M))

static func _allowed(tr:Transform3D,id:String)->int:
	# A bit per shape, determined from the existing physical planting scale.
	var sx:=tr.basis.x.length();var sz:=tr.basis.z.length()
	var scale_xz:=maxf(sx,sz)
	if id=='water_oak':
		var mask:=0
		for i in BASAL_FORMS:
			var reach:Vector2=OAK_REACH[i]
			if minf(sx,sz)*reach.x>=1.0 and scale_xz*reach.y<=1.6:mask|=1<<i
		if mask!=0:return mask
		return 1 if scale_xz<1.0 else 4
	return 4 if scale_xz>1.77 else (6 if scale_xz>1.42 else 7)

static func _patch_options(set_bits:int,offset:int)->int:
	# At most seven different constraint masks can occur in a bin. Pick the
	# fewest forms covering its trees; hash only breaks ties between valid
	# local plans. No extra transforms, LOD changes or camera-dependent rules.
	for width in [1,2]:
		for j in BASAL_FORMS:
			var one:=1<<((offset+j)%BASAL_FORMS)
			var candidate:=one if int(width)==1 else (7^one)
			var covers:=true
			for need in range(1,8):
				if (set_bits&(1<<need))!=0 and (need&candidate)==0:covers=false;break
			if covers:return candidate
	return 7

static func _form_at(tr:Transform3D,id:String,available:int)->int:
	var offset:=posmod(hash(_patch(tr)),BASAL_FORMS)
	var mask:=_allowed(tr,id)&available
	for j in BASAL_FORMS:
		var i:=(offset+j)%BASAL_FORMS
		if (mask&(1<<i))!=0:return i
	return 2 # Unreachable: the bin plan covers each member's physical mask.

## How many feet a species has: the cypress on land has more, among them one
## with all its roots to a side, twin boles and a hollow old one.
static var _counts:={}
static func form_count(id:String)->int:
	if id=='water_oak':return BASAL_FORMS
	if not _counts.has(id):
		var n:=BASAL_FORMS
		while ResourceLoader.exists(_modeled(id,n),'PackedScene'):n+=1
		_counts[id]=n
	return _counts[id]

## How often each foot comes on land. Those that run out into the soil lead;
## the bells, thick to the waist and then drawn in, are the odd ones.
const LAND:={'bald_fluted':[5,1,6,3,5,2,6,0,5,4,6],'bald_fork':[5,1,3,5,2,0,5,4]}
## From this one on a foot is widest at the soil, not a metre over it.
const SPREADING:=5

## The stand with each spreading foot lifted out of the ground the bells are
## set down into. Which foot a tree has goes by where it stands, not how high.
static func seated(world,id:String,trees:Array,sunk:float)->Array:
	var picked:=forms(id,trees);var out:=[]
	for i in trees.size():
		var tr:Transform3D=trees[i]
		if picked[i]>=SPREADING:
			# Down to where the lowest of its roots still goes into the slope.
			var at:float=world.drawn_height(tr.origin.x,tr.origin.z);var low:=at
			for k in 8:low=minf(low,world.drawn_height(tr.origin.x+cos(k*TAU/8.)*1.7,tr.origin.z+sin(k*TAU/8.)*1.7))
			tr.origin.y+=maxf((sunk-.30)*tr.basis.y.length()-(at-low),0.0)
		out.append(tr)
	return out

## Which of its feet each of these trees stands on. A patch holds two of
## them at most, so that no one foot fills the whole bank.
static func forms(id:String,trees:Array)->PackedInt32Array:
	var bins:={};var out:=PackedInt32Array()
	var many:=form_count(id)
	if many>BASAL_FORMS:
		for tr:Transform3D in trees:
			var h:=absi(hash(_patch(tr)))
			var own:=absi(hash(Vector2i(roundi(tr.origin.x*10.),roundi(tr.origin.z*10.))))
			var from:Array=LAND[id]
			out.append(mini(from[posmod(h+(1+(h>>5)%(from.size()-1))*((own>>3)&1),from.size())],many-1))
		return out
	for tr:Transform3D in trees:
		var cell:=_patch(tr)
		bins[cell]=int(bins.get(cell,0))|(1<<_allowed(tr,id))
	for cell:Vector2i in bins:
		bins[cell]=_patch_options(bins[cell],posmod(hash(cell),BASAL_FORMS))
	for tr:Transform3D in trees:out.append(_form_at(tr,id,bins[_patch(tr)]))
	return out

const GIRTH_BINS:=36
const GIRTH_STEP:=.2
## The bark's reach from the axis in the model's own metres, by height above its
## pivot and by angle, so that a root can be set against the real foot.
static var _girths:={}
static func girth(id:String,form:int)->Array:
	var key:='%s/%d'%[id,form]
	if _girths.has(key):return _girths[key]
	var scene:=(load(_modeled(id,form)) as PackedScene).instantiate()
	var at:PackedVector3Array=(scene.find_child('l0',true,false) as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	scene.free()
	var rows:=[]
	for k in 20:
		var row:=PackedFloat32Array();row.resize(GIRTH_BINS);rows.append(row)
	for p in at:
		var k:=floori(p.y/GIRTH_STEP)
		if k<0 or k>=20:continue
		var a:=posmod(floori(atan2(p.z,p.x)/TAU*GIRTH_BINS),GIRTH_BINS)
		rows[k][a]=maxf(rows[k][a],Vector2(p.x,p.z).length())
	# Rings of the mesh stand further apart than the rows: an angle no vertex
	# fell on takes the reach just below it, then just above.
	for k in range(1,rows.size()):
		for a in GIRTH_BINS:
			if rows[k][a]==0.0:rows[k][a]=rows[k-1][a]
	for k in range(rows.size()-2,-1,-1):
		for a in GIRTH_BINS:
			if rows[k][a]==0.0:rows[k][a]=rows[k+1][a]
	_girths[key]=rows
	return rows

static func _emit(world,id:String,trees:Array,inland:=false,tone:=1.0)->void:
	if trees.is_empty():return
	# The bell-footed cypress is shaped for a tree standing on soil. Out in the
	# lake the water cuts it at the widest and it reads as a pumpkin: those keep
	# the old bole.
	if not _has_forms(id) or not (inland or id=='water_oak'):
		_emit_form(world,id,trees,inland,tone,-1,{})
		return
	var groups:=[]
	for v in form_count(id):groups.append([])
	var picked:=forms(id,trees)
	for i in trees.size():groups[picked[i]].append(trees[i])
	var palette:={}
	for v in groups.size():
		if not groups[v].is_empty():_emit_form(world,id,groups[v],inland,tone,v,palette)

static func _geometry(src:ArrayMesh,id:String,form:int)->ArrayMesh:
	# A modeled bole has already been shaped within its diameter limit. The
	# old 1.10m runtime squeeze must never touch it or its shadow silhouette.
	return src if form>=0 else ROOTS.tree(src,id)

## How much of a crown's own shadow is left out. The mesh that casts it is one
## closed leaf shape after another and shut out nine tenths of the sun, crown
## over crown: no fleck of it reached the ground of the wood. A cypress is
## feathery: it is let through in patches, whole twigs of them.
const OPEN:=.68
static func _open(mesh:ArrayMesh)->ArrayMesh:
	var arrays:=mesh.surface_get_arrays(0)
	var at:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX];var index:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
	var patches:=FastNoiseLite.new()
	patches.seed=5;patches.frequency=.42;patches.fractal_octaves=2
	var crown:=mesh.get_aabb().end.y*.3
	var values:=PackedFloat32Array();var leaves:=PackedFloat32Array()
	for t in range(0,index.size(),3):
		var c:=(at[index[t]]+at[index[t+1]]+at[index[t+2]])/3.0
		# The bole stays whole.
		var v:=INF
		if c.y>crown and Vector2(c.x,c.z).length()>.55:
			v=patches.get_noise_3dv(c);leaves.append(v)
		values.append(v)
	if leaves.is_empty():return mesh.duplicate(false) as ArrayMesh
	leaves.sort()
	var least:=leaves[int(leaves.size()*OPEN)]
	var kept:=PackedInt32Array()
	for t in values.size():
		if values[t]>=least:kept.append_array([index[t*3],index[t*3+1],index[t*3+2]])
	var out:=[];out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX]=at;out[Mesh.ARRAY_INDEX]=kept
	var open:=ArrayMesh.new()
	open.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,out)
	return open

static func _emit_form(world,id:String,trees:Array,inland:bool,tone:float,form:int,palette:Dictionary)->void:
	if trees.is_empty():return
	var key:=id if form<0 else id+'_root'+str(form)
	# Meshes of this stand's own, not the cache's: they are dressed in place, and
	# `far` loads some of the same files.
	var asset:=_fetch(DIR+key+'.glb')
	assert(asset!=null, 'Missing Caddo model: '+id)
	if not asset:return
	var scene:=asset.instantiate()
	var raw:Array[ArrayMesh]=[]
	for i in 4:
		var out:=scene.find_child('l%d'%i,true,false) as MeshInstance3D
		assert(out!=null && out.mesh is ArrayMesh,'Missing Caddo LOD: '+id+str(i))
		if out==null or not out.mesh is ArrayMesh:scene.free();return
		raw.append(_geometry(out.mesh,id,form))
	var high:=raw[0].get_aabb().end.y
	var modeled_oak:=inland and id=='water_oak' and form>=0
	var own:=form>=0
	var near:=Vector4(-1,1,LEVELS[2].x,LEVELS[2].y)
	# The mirror's copy of l2 is taken before l2 itself is dressed.
	var mirror_packets:=_oak_packets(raw[2]) if modeled_oak else []
	var mirrored:=_finish(world,raw[2],id,2,high,near,true,tone,form>=0,palette,mirror_packets)
	for lv in 4:
		var packets:=mirror_packets if lv==2 else _oak_packets(raw[lv]) if modeled_oak else []
		_batch(world,key+'_l'+str(lv),_finish(world,raw[lv],id,lv,high,LEVELS[lv],false,tone,form>=0,palette,packets,own),trees,LEVELS[lv],[9.,11.,16.,24.][lv],EYE if lv<2 else BOTH,OFF,inland)
	_batch(world,key+'_mirror',mirrored,trees,near,20.,BOTH,OFF,inland)
	var caster:=_open(_geometry((scene.find_child('shade',true,false) as MeshInstance3D).mesh,id,form))
	var shade_slot:=['shade',high]
	if not palette.has(shade_slot):
		var dark:=ShaderMaterial.new()
		dark.shader=CASTER
		dark.set_shader_parameter('model_height',high)
		palette[shade_slot]=world.windy(dark)
	caster.surface_set_material(0,palette[shade_slot])
	_batch(world,key+'_shade',caster,trees,Vector4(-1,1,72,3),20.,EYE,SHADE,inland)
	scene.free()

static func wet(world,poses:Array,knees:Array)->void:
	var trees:=[[],[]]
	for pose:Transform3D in poses:
		# Former normalized crown stood on a below-ground -.4 m pivot; real stem
		# starts within .03 m of the same lake bed. XZ, azimuth and relative size stay.
		# Each tree leans its own 0-6 degrees around the root, carrying limbs,
		# leaves and moss together as one solid.
		var h1:=fposmod(sin(pose.origin.x*3.17+pose.origin.z*5.43)*43758.5,1.0)
		var h2:=fposmod(sin(pose.origin.x*7.13+pose.origin.z*2.71)*9183.1,1.0)
		var lean:=Basis(Vector3(cos(h2*TAU),0.,sin(h2*TAU)),deg_to_rad(8.0)*h1)
		var h3:=fposmod(sin(pose.origin.x*2.03+pose.origin.z*9.11)*3719.3,1.0)
		var thick:=.5+1.1*h3
		var tr:=Transform3D(lean*pose.basis*Basis.from_scale(Vector3(thick,1.0,thick))*(1./13.),pose.origin+Vector3.UP*.37)
		trees[posmod(floori(pose.origin.x*3.31)+floori(pose.origin.z*5.27),2)].append(tr)
	for s in 2:_emit(world,['bald_fluted','bald_fork'][s],trees[s])
	if world!=null and str(world.get('place_id'))=='cypress_bayou': knees=[]
	if knees.is_empty():return
	# Keep exact original knee anchors/scales. Six round-lobed sealed meshes
	# replace the single taper, with the same shade/mirror/material contracts.
	var variants:Array=[]
	for i in ROOTS.VARIANTS:variants.append([])
	for pose:Transform3D in knees:variants[ROOTS.variant(pose)].append(pose)
	for kind in ROOTS.VARIANTS:
		if variants[kind].is_empty():continue
		for i in 2:
			var lv:=1 if i==0 else 3;var r:=Vector4(-1,1,24,4) if i==0 else Vector4(24,4,92,6)
			var m:=ROOTS.knee(kind,i==0)
			_batch(world,'knee_v%d_l%d'%[kind,lv],_finish(world,m,'knee',lv,.8,r,false),variants[kind],r,13.,BOTH,OFF)
		var r:=Vector4(-1,1,45,2)
		var m:=ROOTS.knee(kind,false)
		_batch(world,'knee_v%d_shade'%kind,_finish(world,m,'knee',3,.8,Vector4(-1,1,-1,1),false),variants[kind],r,13.,EYE,SHADE)

static func inland(world,poses:Array,tone:=.86)->void:
	var trees:=[]
	for pose:Transform3D in poses:
		trees.append(Transform3D(pose.basis*(1./15.8),pose.origin+Vector3.UP*.26))
	_emit(world,'water_oak',trees,true,tone)
	_firm(world,'water_oak',trees)

## Nobody walks through a tree. As thick as its bark is at the waist, so that
## one can still step in among the buttresses.
static func _firm(world,id:String,trees:Array)->void:
	# The tools that only draw a stand give it no ground to walk on.
	if not _has_forms(id) or not 'walk_radius' in world:return
	var girths:=[]
	for v in form_count(id):girths.append(girth(id,v))
	var picked:=forms(id,trees)
	var body:=StaticBody3D.new();body.name='Boles_'+id
	for i in trees.size():
		var tr:Transform3D=trees[i];var at:=Vector2(tr.origin.x,tr.origin.z)
		if at.length()>float(world.walk_radius)+3.0:continue
		var soil:float=world.drawn_height(at.x,at.y)
		var rows:Array=girths[picked[i]]
		var k:=clampi(floori((soil+1.1-tr.origin.y)/tr.basis.y.length()/GIRTH_STEP),0,rows.size()-1)
		var sum:=0.0;var n:=0
		while k>=0 and n<8:
			sum=0.0;n=0
			for r:float in rows[k]:
				if r>0.0:sum+=r;n+=1
			k-=1
		if n==0:continue
		var shape:=CylinderShape3D.new()
		shape.radius=sum/n*tr.basis.x.length();shape.height=5.0
		var node:=CollisionShape3D.new();node.shape=shape
		node.position=Vector3(at.x,soil+1.7,at.y)
		body.add_child(node)
	world.add_child(body)

## Dry-shore cypress: the same boles, crowns and moss as the wet stand, only
## less green than the lake's lit crowns, for the dark forest wall behind.
static func inland_grove(world,id:String,poses:Array,tone:=.80)->void:
	_emit(world,id,poses,true,tone)
	_firm(world,id,poses)

## One far mesh for a wood nobody walks in (CypressRidges): drawn at any
## distance, without its moss. [mesh, height]
static func far(world,id:String,near:bool,tone:=1.0)->Array:
	# This distant woodland shares one atlas mesh per species/level. Keep
	# that draw budget; no per-tree variant split beyond the playable shore.
	# The ridges stand in water too, where the bell foot is out of place.
	var form:=0 if id=='water_oak' and _has_forms(id) else -1
	var asset:=load(_modeled(id,0) if form==0 else DIR+id+'.glb') as PackedScene
	if not asset:return []
	var scene:=asset.instantiate()
	var high:float=(scene.find_child('l0',true,false) as MeshInstance3D).mesh.get_aabb().end.y
	var level:=2 if near else 3
	var full:=_finish(world,_geometry((scene.find_child('l%d'%level,true,false) as MeshInstance3D).mesh,id,form),id,level,high,Vector4(-1,1,-1,1),false,tone,form>=0)
	scene.free()
	full.surface_remove(2)
	return [full,high]

## The models of the stands, read by other threads while the ground is laid:
## one after another they hold the place up for half a second. Every one asked
## for here is taken by `_emit_form`.
static var _asked:={}
static func ask_ahead()->void:
	var keys:=['bald_fluted','bald_fork']
	for id:String in ['bald_fluted','bald_fork','water_oak']:
		if _has_forms(id):
			for v in form_count(id):keys.append(id+'_root'+str(v))
	for key:String in keys:
		var path:String=DIR+key+'.glb'
		if _asked.has(path) or not ResourceLoader.exists(path):continue
		if ResourceLoader.load_threaded_request(path,'PackedScene',false,ResourceLoader.CACHE_MODE_IGNORE)==OK:_asked[path]=true

static func _fetch(path:String)->PackedScene:
	if _asked.erase(path):return ResourceLoader.load_threaded_get(path) as PackedScene
	return ResourceLoader.load(path,'PackedScene',ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
