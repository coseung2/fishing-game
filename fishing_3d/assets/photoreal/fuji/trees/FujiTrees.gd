extends RefCounted
## Exact Fuji tree positions in, four physically modelled levels out. Does not
## add physics, consume placement RNG, load assets at idle, or modify other maps.
const DIR := 'res://assets/photoreal/fuji/trees/'
const PHOTO := 'res://assets/photoreal/'
const FINISH := preload('res://assets/photoreal/fuji/trees/FujiTree.gdshader')
const FAR := preload('res://assets/photoreal/fuji/trees/FujiFar.gdshader')
const SHAPE := {'momiji':'momiji.glb', 'kuromatsu':'kuromatsu.glb'}
const BARK := {'momiji':'jolcham_oak_bark_01', 'kuromatsu':'knotted_pine_bark'}
const EYE := 4  # rendering layer 3; lake mirror uses layer 1
const EDGES := [14.0,35.0,75.0]
const BLEND := [2.0,4.0,7.0]
# Physical near/mid models remain true curved geometry. The branch atlas
# begins only at 65m, where a 7cm leaf is under one 1080p pixel.
const GROVE_EDGES := [11.0,35.0,70.0]
const GROVE_BLENDS := [1.5,3.0,5.0]
const GROVE_TILES := [3.0,5.0,7.0,12.0]
const WIND_BOUND := 0.18

static func _mat(world, spec: String, wood: bool, high: float, ranges: Vector4, reflection: bool, envelope: bool=false) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	if envelope:
		m.shader=FAR
		m.set_shader_parameter('atlas_map',load(DIR+'grove_'+spec+'_rgba.webp'))
		m.set_shader_parameter('transition_map',load(DIR+'grove_'+spec+'_transition_rgba.webp'))
		m.set_shader_parameter('model_height',high)
		m.set_shader_parameter('ranges',ranges)
		m.set_shader_parameter('mirror_only',reflection)
		world.windy(m)
		return m
	m.shader = FINISH
	m.set_shader_parameter('wood',wood)
	m.set_shader_parameter('conifer',spec=='kuromatsu')
	m.set_shader_parameter('mirror_only',reflection)
	m.set_shader_parameter('model_height',high)
	m.set_shader_parameter('ranges',ranges)
	if wood:
		var path := PHOTO + str(BARK[spec])
		m.set_shader_parameter('base_map',load(path+'_diff.webp'))
		m.set_shader_parameter('relief_map',load(path+'_nor.webp'))
		m.set_shader_parameter('orm_map',load(path+'_arm.webp'))
	else:
		m.set_shader_parameter('base_map',load(DIR+'tissue_diff.webp'))
		m.set_shader_parameter('relief_map',load(DIR+'tissue_nra.webp'))
	world.windy(m)
	return m

static func _finish(world, raw: ArrayMesh, spec: String, high: float, ranges: Vector4, reflection: bool) -> ArrayMesh:
	# Never mutate the imported mesh: there can be both a jumping fish camera
	# mirror and a foreground mesh in use, or two visits to the same venue.
	var mesh := raw.duplicate(false) as ArrayMesh
	for s in mesh.get_surface_count():
		var original := mesh.surface_get_material(s)
		var bark: bool = original != null and original.resource_name.to_lower().begins_with('bark')
		var envelope: bool = original != null and original.resource_name.to_lower().begins_with('foliageimpostor')
		mesh.surface_set_material(s,_mat(world,spec,bark,high,ranges,reflection,envelope))
	return mesh

## An exact per-mesh transformed bound rather than a nominal cell widened by
## the height of an extra tree. The node origin *is* its AABB centre so both
## engine distance culling and the shader's per-root mask are conservative.
static func _node(world, mesh: Mesh, entries: Array, unit: float, label: String, start: float, finish: float, layer: int, shade: int) -> MultiMeshInstance3D:
	var base := mesh.get_aabb()
	var box := AABB()
	for i in entries.size():
		var tr: Transform3D = entries[i][0]
		var this_box := Transform3D(tr.basis*unit,tr.origin)*base
		box=this_box if i==0 else box.merge(this_box)
	box=box.grow(WIND_BOUND)
	var at := box.get_center()
	var mm := MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_custom_data=true
	mm.mesh=mesh
	mm.instance_count=entries.size()
	mm.custom_aabb=AABB(box.position-at,box.size)
	var pad := 0.0
	for i in entries.size():
		var tr: Transform3D = entries[i][0]
		pad=maxf(pad,tr.origin.distance_to(at))
		mm.set_instance_transform(i,Transform3D(tr.basis*unit,tr.origin-at))
		mm.set_instance_custom_data(i,Color(float(entries[i][1]),0,0,1))
	var node := MultiMeshInstance3D.new()
	node.name=label
	node.position=at
	node.multimesh=mm
	node.custom_aabb=mm.custom_aabb
	node.layers=layer
	node.cast_shadow=shade
	# Root-centred range covers all transformed instances still in the band;
	# growing a bound for wind must not create a second coarse forest in range.
	if start>0.0:node.visibility_range_begin=maxf(0.0,start-pad-.16)
	if finish>0.0:node.visibility_range_end=finish+pad+.16
	world.add_child(node)
	return node

static func _entries(poses: Array,tint: float) -> Array:
	var out := []
	for tr: Transform3D in poses:
		var g := tint if tint>=0.0 else fposmod(sin(tr.origin.dot(Vector3(1.37,.04,4.15)))*1723.7,1.0)*.82
		out.append([tr,g])
	return out

static func _tiles(items: Array, tile: float) -> Dictionary:
	var bins := {}
	for e in items:
		var p: Vector3 = e[0].origin
		var key := Vector2i(floori(p.x/tile),floori(p.z/tile))
		if not bins.has(key):bins[key]=[]
		bins[key].append(e)
	return bins

static func _plant_species(world, spec: String, bulk: Array, specimens: Array) -> void:
	if bulk.is_empty() && specimens.is_empty():return
	var packed := load(DIR+str(SHAPE[spec])) as PackedScene
	assert(packed != null, 'Missing Fuji tree: '+spec)
	if packed==null:return
	var scene := packed.instantiate()
	var raw: Array[ArrayMesh] = []
	for i in 4:
		var child := scene.find_child('l%d'%i,true,false) as MeshInstance3D
		assert(child!=null and child.mesh is ArrayMesh,'Missing Fuji tree LOD %d'%i)
		if child==null or not child.mesh is ArrayMesh:
			scene.free()
			return
		raw.append(child.mesh)
	var grove_raw: Array[ArrayMesh] = []
	for i in 4:
		var child := scene.find_child('grove_l%d'%(i+2),true,false) as MeshInstance3D
		assert(child!=null and child.mesh is ArrayMesh,'Missing Fuji grove tree LOD %d'%(i+2))
		if child==null or not child.mesh is ArrayMesh:
			scene.free()
			return
		grove_raw.append(child.mesh)
	var high: float=raw[0].get_aabb().end.y
	var unit:=1.0/high
	var off:=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shade_only:=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	if not specimens.is_empty():
		var r: Array[Vector4]=[Vector4(-1,1,EDGES[0],BLEND[0]),Vector4(EDGES[0],BLEND[0],EDGES[1],BLEND[1]),Vector4(EDGES[1],BLEND[1],EDGES[2],BLEND[2]),Vector4(EDGES[2],BLEND[2],-1,1)]
		for level in 4:
			var eye:=_finish(world,raw[level],spec,high,r[level],false)
			for i in specimens.size():
				# Never batch neighbouring promenade trees into the same high LOD.
				_node(world,eye,[specimens[i]],unit,'FujiTree_Hero_%s_%d_l%d'%[spec,i,level],r[level].x-r[level].y,r[level].z+r[level].w if r[level].z>=0 else -1.0,EYE,off)
		var sh:=_finish(world,raw[2],spec,high,Vector4(-1,1,-1,1),false)
		var mi:=_finish(world,grove_raw[1],spec,high,Vector4(-1,1,70,5),true)
		var mf:=_finish(world,grove_raw[3],spec,high,Vector4(70,5,-1,1),true)
		for i in specimens.size():
			var name_:='FujiTree_Hero_%s_%d_'%[spec,i]
			_node(world,sh,[specimens[i]],unit,name_+'shade',0,78,EYE,shade_only)
			_node(world,mi,[specimens[i]],unit,name_+'mirror_near',0,75,1,off)
			_node(world,mf,[specimens[i]],unit,name_+'mirror_far',65,260,1,off)
	if not bulk.is_empty():
		# Four independent distance ranges; expensive actual individual foliage
		# only on nearby roots. Compact real meshes until 65m and far-only
		# 3D branch-envelope alpha projection beyond that distance.
		for level in 4:
			var start := -1.0 if level==0 else float(GROVE_EDGES[level-1])
			var end := -1.0 if level==3 else float(GROVE_EDGES[level])
			var sb := 1.0 if level==0 else float(GROVE_BLENDS[level-1])
			var eb := 1.0 if level==3 else float(GROVE_BLENDS[level])
			var r:=Vector4(start,sb,end,eb)
			var mesh:=_finish(world,grove_raw[level],spec,high,r,false)
			var cells:=_tiles(bulk,float(GROVE_TILES[level]))
			for cell: Vector2i in cells:
				var label:='FujiTree_Grove_%s_%d_%d_l%d'%[spec,cell.x,cell.y,level+2]
				_node(world,mesh,cells[cell],unit,label,0.0 if start<0.0 else start-sb,end+eb if end>=0.0 else -1.0,1,off)
		# One alpha-tested branch envelope shadow per forest tree; the
		# specimen above retains real 3D branch and leaf shadow geometry.
		var shade_mesh:=_finish(world,grove_raw[3],spec,high,Vector4(-1,1,-1,1),false)
		var scells:=_tiles(bulk,12.0)
		for cell: Vector2i in scells:
			var label:='FujiTree_Grove_%s_%d_%d_shade'%[spec,cell.x,cell.y]
			_node(world,shade_mesh,scells[cell],unit,label,0,72,EYE,shade_only)
	scene.free()

## pines/maples: natural stand positions only. autumn_red/Gold and
## promenade_pines: six original promenade anchors, never repeated in the stand.
static func plant(world,pines: Array,maples: Array,autumn_red: Array,autumn_gold: Array,promenade_pines: Array) -> void:
	_plant_species(world,'kuromatsu',_entries(pines,0.0),_entries(promenade_pines,0.0))
	_plant_species(world,'momiji',_entries(maples,-1.0),_entries(autumn_red,.04)+_entries(autumn_gold,.96))
