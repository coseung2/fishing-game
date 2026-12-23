extends RefCounted
## Original Caddo poses in; bounded, branch-anchored clumps out. No physics
## changes, global RNG use, named-place reroll, camera query or viewport access.
const DIR:='res://assets/photoreal/cypress/trees/'
const SHADER:=preload('res://assets/photoreal/cypress/trees/BayouTree.gdshader')
const WET_SITES:=[Vector2(-30.57,25.02),Vector2(36.89,22.34),Vector2(-13,-19),Vector2(13,-16),Vector2(-22,-38),Vector2(4,-39)]
const BANK_SITES:=[Vector2(-25,40),Vector2(8,41),Vector2(23,43)]
const EYE:=4
const BOTH:=1
const OFF:=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
const SHADE:=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY

static func _material(world,id:String,kind:int,high:float,r:Vector4,mirror:bool)->ShaderMaterial:
	var mat:=ShaderMaterial.new()
	mat.shader=SHADER
	mat.set_shader_parameter('tissue',kind)
	mat.set_shader_parameter('water_stem',id!='water_oak')
	mat.set_shader_parameter('mirror_only',mirror)
	mat.set_shader_parameter('model_height',high)
	mat.set_shader_parameter('ranges',r)
	var prefix:=DIR+'bark' if id!='water_oak' else 'res://assets/photoreal/jolcham_oak_bark_01'
	if kind==0:
		mat.set_shader_parameter('base_map',load(prefix+'_diff.webp'))
		mat.set_shader_parameter('relief_map',load(prefix+'_nor.webp'))
		mat.set_shader_parameter('orm_map',load(prefix+'_arm.webp'))
	else:
		mat.set_shader_parameter('base_map',load(DIR+'tissue_diff.webp'))
		mat.set_shader_parameter('relief_map',load(DIR+'tissue_nra.webp'))
	return world.windy(mat)

static func _finish(world,src:ArrayMesh,id:String,high:float,r:Vector4,mirror:bool)->ArrayMesh:
	var m:=src.duplicate(false) as ArrayMesh
	for s in m.get_surface_count():
		var orig:=m.surface_get_material(s)
		var key:=orig.resource_name.to_lower() if orig else ''
		var kind:=0 if key.begins_with('bark') else 2 if key.begins_with('beard') else 1
		m.surface_set_material(s,_material(world,id,kind,high,r,mirror))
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

static func _batch(world,label:String,mmesh:ArrayMesh,trees:Array,r:Vector4,tile:float,layer:int,shade:int)->void:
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
			mm.set_instance_custom_data(k,Color(tone,stain,0,1))
		var n:=MultiMeshInstance3D.new()
		n.name='CypressTree_%s_%d_%d'%[label,cell.x,cell.y]
		n.position=centre;n.layers=layer;n.multimesh=mm;n.custom_aabb=mm.custom_aabb;n.cast_shadow=shade
		n.set_meta(&'cypress_pass',label)
		if r.x>=0.:n.visibility_range_begin=maxf(0.,r.x-r.y-pad-.18)
		if r.z>=0.:n.visibility_range_end=r.z+r.w+pad+.18
		world.add_child(n)

static func _specimens(poses:Array,sites:Array)->Dictionary:
	var sel:={}
	for at:Vector2 in sites:
		var best:=-1;var nearest:=INF
		for k in poses.size():
			if sel.has(k):continue
			var pt:Vector3=poses[k].origin;var ds:=at.distance_squared_to(Vector2(pt.x,pt.z))
			if ds<nearest:best=k;nearest=ds
		if best>=0:sel[best]=true
	return sel

static func _emit(world,id:String,bulk:Array,heroes:Array)->void:
	if bulk.is_empty() && heroes.is_empty():return
	var asset:=load(DIR+id+'.glb') as PackedScene
	assert(asset!=null, 'Missing Caddo model: '+id)
	if not asset:return
	var scene:=asset.instantiate()
	var raw:Array[ArrayMesh]=[]
	for i in 4:
		var out:=scene.find_child('l%d'%i,true,false) as MeshInstance3D
		assert(out!=null && out.mesh is ArrayMesh,'Missing Caddo LOD: '+id+str(i))
		if out==null or not out.mesh is ArrayMesh:scene.free();return
		raw.append(out.mesh)
	var high:=raw[0].get_aabb().end.y
	if not heroes.is_empty():
		var levels:Array[Vector4]=[Vector4(-1,1,27,3.5),Vector4(27,3.5,92,8),Vector4(92,8,142,12),Vector4(142,12,-1,1)]
		for lv in 4:
			var mesh:=_finish(world,raw[lv],id,high,levels[lv],false)
			_batch(world,id+'_hero_l'+str(lv),mesh,heroes,levels[lv],0.,EYE,OFF)
		# Only the handful of curated trees need private mirror proxies; never
		# render expensive first-person foliage in the second wet camera.
		var mirror_range:=Vector4(-1,1,205,10)
		_batch(world,id+'_hero_mirror',_finish(world,raw[3],id,high,mirror_range,true),heroes,mirror_range,0.,BOTH,OFF)
		var shadow_range:=Vector4(-1,1,72,3)
		_batch(world,id+'_hero_shade',_finish(world,raw[2],id,high,Vector4(-1,1,-1,1),false),heroes,shadow_range,0.,EYE,SHADE)
	if not bulk.is_empty():
		var band:=35. if id=='water_oak' else 46.
		var levels:Array[Vector4]=[Vector4(-1,1,band,5),Vector4(band,5,-1,1)]
		# Wild clumps are always the real L2/L3 physical boughs. No mirror-only
		# meshes, no L0 in a batch containing several distant map trees.
		for j in 2:
			var lv:=j+2
			_batch(world,id+'_grove_l'+str(lv),_finish(world,raw[lv],id,high,levels[j],false),bulk,levels[j],11. if j==0 else 20.,BOTH,OFF)
		var sr:=Vector4(-1,1,72,3)
		_batch(world,id+'_grove_shade',_finish(world,raw[3],id,high,Vector4(-1,1,-1,1),false),bulk,sr,20.,EYE,SHADE)
	scene.free()

static func wet(world,poses:Array,knees:Array)->void:
	var heroes:=[[],[]];var rest:=[[],[]];var chosen:=_specimens(poses,WET_SITES)
	for i in poses.size():
		var pose:Transform3D=poses[i]
		# Former normalized crown stood on a below-ground -.4 m pivot; real stem
		# starts within .03 m of the same lake bed. XZ, azimuth and relative size stay.
		var tr:=Transform3D(pose.basis*(1./13.),pose.origin+Vector3.UP*.37)
		var species:=posmod(floori(pose.origin.x*3.31)+floori(pose.origin.z*5.27),2)
		if chosen.has(i):heroes[species].append(tr)
		else:rest[species].append(tr)
	for s in 2:_emit(world,['bald_fluted','bald_fork'][s],rest[s],heroes[s])
	if knees.is_empty():return
	var pack:=load(DIR+'knee.glb') as PackedScene
	assert(pack!=null,'Missing Caddo knee')
	if not pack:return
	var scene:=pack.instantiate()
	for i in 2:
		var lv:=1 if i==0 else 3;var r:=Vector4(-1,1,24,4) if i==0 else Vector4(24,4,92,6)
		var m: ArrayMesh=(scene.find_child('l%d'%lv,true,false) as MeshInstance3D).mesh
		_batch(world,'knee_l'+str(lv),_finish(world,m,'knee',.8,r,false),knees,r,13.,BOTH,OFF)
	var r:=Vector4(-1,1,45,2)
	var m:ArrayMesh=(scene.find_child('l3',true,false) as MeshInstance3D).mesh
	_batch(world,'knee_shade',_finish(world,m,'knee',.8,Vector4(-1,1,-1,1),false),knees,r,13.,EYE,SHADE)
	scene.free()

static func inland(world,poses:Array)->void:
	var heroes:=[];var rest:=[];var chosen:=_specimens(poses,BANK_SITES)
	for i in poses.size():
		var pose:Transform3D=poses[i]
		var tr:=Transform3D(pose.basis*(1./15.8),pose.origin+Vector3.UP*.26)
		if chosen.has(i):heroes.append(tr)
		else:rest.append(tr)
	_emit(world,'water_oak',rest,heroes)
