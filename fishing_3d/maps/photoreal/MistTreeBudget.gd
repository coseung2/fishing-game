extends RefCounted
## Mist Valley only, after the existing dresser has placed its trees.
## No new meshes, shaders, RNG, roots, collisions or per-frame uploads.
## Repartition only original packed transforms, and use original scan tiers.
const Trees := preload('res://maps/photoreal/ScanTrees.gd')
const STRIDE := 12
const TILE := 10.0
const DENSE := 10
const NEAR_ROOT := 12.0
const FAR_EYE := 145.0
const FAR_MIRROR := 95.0
const FAR_SHADE := 54.0

static func transform_at(buffer: PackedFloat32Array, n: int) -> Transform3D:
	var i := n*STRIDE
	return Transform3D(Basis(Vector3(buffer[i],buffer[i+4],buffer[i+8]),
		Vector3(buffer[i+1],buffer[i+5],buffer[i+9]),Vector3(buffer[i+2],buffer[i+6],buffer[i+10])),
		Vector3(buffer[i+3],buffer[i+7],buffer[i+11]))

static func valid(buffer: PackedFloat32Array, count: int) -> bool:
	if count<=0 or buffer.size()!=count*STRIDE: return false
	for x in buffer:
		if not is_finite(x): return false
	# Dummy rendering servers cannot read their MultiMesh buffer. Never
	# corrupt roots by mistaking their all-zero fallback for a real buffer.
	for i in count:
		if absf(transform_at(buffer,i).basis.determinant())<1e-12: return false
	return true

static func partition(buffer: PackedFloat32Array) -> Dictionary:
	var count := floori(float(buffer.size())/STRIDE)
	if count<DENSE: return {Vector2i.ZERO:buffer}
	var groups := {}
	for i in count:
		var o := transform_at(buffer,i).origin
		var k := Vector2i(floori((o.x+10.0)/TILE),floori((o.z+10.0)/TILE))
		var sub: PackedFloat32Array = groups.get(k,PackedFloat32Array())
		sub.append_array(buffer.slice(i*STRIDE,(i+1)*STRIDE))
		groups[k]=sub
	return groups

static func envelope(meshes: Array, buffer: PackedFloat32Array) -> AABB:
	var box: AABB = meshes[0].get_aabb()
	for mesh: Mesh in meshes: box=box.merge(mesh.get_aabb())
	var result:=AABB()
	for i in floori(float(buffer.size())/STRIDE):
		var b:=transform_at(buffer,i)*box
		result=b if i==0 else result.merge(b)
	return result

static func near_end(box: AABB, buffer: PackedFloat32Array) -> float:
	var radius:=0.0
	for i in floori(float(buffer.size())/STRIDE):
		radius=maxf(radius,transform_at(buffer,i).origin.distance_to(box.get_center()))
	# Never lower the original 27m L0 limit. Guarantee the high-detail mesh
	# when the angler approaches within 12m of any actual root in the group.
	return maxf(Trees.NEAR,NEAR_ROOT+radius+.25)

static func _new(world, old: MultiMeshInstance3D, mesh: Mesh, buffer: PackedFloat32Array, box: AABB,
		reach: Vector2, suffix: String, skin: Material=null) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.instance_count=floori(float(buffer.size())/STRIDE)
	mm.mesh=mesh
	mm.buffer=buffer
	mm.custom_aabb=box
	var node:=MultiMeshInstance3D.new()
	node.name=str(old.name)+suffix
	node.transform=old.transform
	node.layers=old.layers
	node.cast_shadow=old.cast_shadow
	node.material_override=skin if skin!=null else old.material_override
	node.extra_cull_margin=old.extra_cull_margin
	node.visibility_range_begin=reach.x
	node.visibility_range_end=reach.y
	node.multimesh=mm
	# Small audit facts only, no second copy of the transform buffer.
	node.set_meta('mist_tree_budget',{'source':str(old.name),'count':mm.instance_count,'level':suffix,'range':reach})
	world.add_child(node)
	return node

static func _remove(world, node: MultiMeshInstance3D) -> void:
	world.remove_child(node)
	node.free()

# Called by install() with the rendering server's actual buffer. The pure
# argument is also the reproducible test path on headless dummy renderers.
static func rebuild_eye(world, nodes: Array, set_: Array, buffer: PackedFloat32Array) -> int:
	var from:=Trees.eye_from(set_)
	if nodes.size()!=from.size() or not valid(buffer,nodes[0].multimesh.instance_count): return 0
	for n: MultiMeshInstance3D in nodes:
		if n.multimesh.instance_count!=nodes[0].multimesh.instance_count: return 0
	var made:=0
	# The eye's tiers, and past them the hills' own.
	set_=Trees.eye_tiers(set_)+[set_[3]]
	var groups:=partition(buffer)
	for key: Vector2i in groups:
		var sub: PackedFloat32Array=groups[key]
		var box:=envelope(set_,sub)
		var end:=minf(from[2]-.25,near_end(box,sub))
		# A common, full conservative AABB center for all tiers ensures
		# no center-dependent visibility-range gap or overlap between tiers.
		var cuts: Array=[0.0,end]+from.slice(2)+[FAR_EYE,0.0]
		var suffix: String='_s%d_%d' % [key.x,key.y]
		for level in set_.size():
			var old: MultiMeshInstance3D=nodes[mini(level,nodes.size()-1)]
			var label:=suffix+('_far3' if level==nodes.size() else '')
			_new(world,old,set_[level],sub,box,Vector2(cuts[level],cuts[level+1]),label)
			made+=1
	for n: MultiMeshInstance3D in nodes:_remove(world,n)
	return made

static func rebuild_proxy(world, old: MultiMeshInstance3D, set_: Array, buffer: PackedFloat32Array,
		cut: float, final_end: float, far_skin: Material) -> bool:
	if not valid(buffer,old.multimesh.instance_count): return false
	var box:=envelope([set_[2],set_[3]],buffer)
	_new(world,old,set_[2],buffer,box,Vector2(0,cut),'_near2')
	_new(world,old,set_[3],buffer,box,Vector2(cut,final_end),'_far3',far_skin)
	_remove(world,old)
	return true

static func _species(parts: PackedStringArray) -> String:
	return parts[1]+'_'+parts[2] if parts.size()>=3 else ''

## The poses the planter still holds, laid out as the renderer stores them.
## Asking the renderer for them waits.
static func _held(node: MultiMeshInstance3D) -> PackedFloat32Array:
	if node.has_meta(&'laid_rows'): return node.get_meta(&'laid_rows')
	var out := PackedFloat32Array()
	for t: Transform3D in node.get_meta(&'laid', []):
		var b := t.basis
		out.append_array([b.x.x, b.y.x, b.z.x, t.origin.x, b.x.y, b.y.y, b.z.y, t.origin.y, b.x.z, b.y.z, b.z.z, t.origin.z])
	return out

static func _source(node: MultiMeshInstance3D, packed_source: Callable) -> PackedFloat32Array:
	# Test/diagnostic callers may supply the exact original CPU transform
	# stream (dummy renderers intentionally have no GPU buffer readback).
	if not packed_source.is_valid():
		var held := _held(node)
		return held if not held.is_empty() else node.multimesh.buffer
	var supplied = packed_source.call(node)
	return supplied if supplied is PackedFloat32Array else PackedFloat32Array()

static func _valid_node(node: MultiMeshInstance3D, buffer: PackedFloat32Array) -> bool:
	return node!=null and node.multimesh!=null and node.multimesh.transform_format==MultiMesh.TRANSFORM_3D \
		and not node.multimesh.use_colors and not node.multimesh.use_custom_data \
		and valid(buffer,node.multimesh.instance_count)

static func _abort(world, summary: Dictionary, count: int, reason: String) -> Dictionary:
	summary.fallback=count
	summary['reason']=reason
	world.set_meta('mist_tree_budget_report',summary)
	return summary

static func install(world, packed_source:=Callable()) -> Dictionary:
	var summary: Dictionary={'eye_tiles':0,'eye_nodes':0,'shade_tiles':0,'mirror_tiles':0,'far_tiles':0,'fallback':0}
	var eye: Dictionary={}
	var shade: Array[MultiMeshInstance3D]=[]
	var mirror: Array[MultiMeshInstance3D]=[]
	var far: Array[MultiMeshInstance3D]=[]
	for node in world.get_children():
		if not node is MultiMeshInstance3D or node.multimesh==null or node.has_meta('mist_tree_budget'): continue
		var name_:String=str(node.name)
		var part:=name_.split('_')
		if name_.begins_with('ScanTree_') and part.size()==6:
			var id:=_species(part)
			var key:=id+'_'+part[4]+'_'+part[5]
			if not eye.has(key): eye[key]=[id,{}]
			eye[key][1][int(part[3])]=node
		elif name_.begins_with('ScanTreeShade_'):shade.append(node)
		elif name_.begins_with('ScanTreeMirror_'):mirror.append(node)
		elif name_.begins_with('ScanTreeFar_'):far.append(node)
	# All-or-nothing preflight happens before any existing draw is removed.
	# Verify exact stream equality across eye tiers and shade/mirror siblings,
	# and verify actual far buffers. An unavailable renderer is a no-op.
	var total:=eye.size()+shade.size()+mirror.size()+far.size()
	var streams: Dictionary={}
	for key in eye:
		var tiers:Dictionary=eye[key][1]
		var nodes:Array=range(tiers.size()).map(func(i:int)->Variant:return tiers.get(i))
		eye[key][1]=nodes
		if nodes.size()<3 or null in nodes:
			return _abort(world,summary,total,'incomplete_eye_tiers')
		var b:=_source(nodes[0],packed_source)
		if not _valid_node(nodes[0],b):return _abort(world,summary,total,'invalid_eye_buffer')
		for n:MultiMeshInstance3D in nodes:
			var other:=_source(n,packed_source) if n!=nodes[0] else b
			if not _valid_node(n,other) or other!=b or n.transform!=nodes[0].transform:
				return _abort(world,summary,total,'eye_pose_mismatch')
			streams[n.get_instance_id()]=b
	for group:Array in [shade,mirror]:
		for n:MultiMeshInstance3D in group:
			var part:=str(n.name).split('_')
			if part.size()!=5:return _abort(world,summary,total,'proxy_name')
			var key:=_species(part)+'_'+part[3]+'_'+part[4]
			if not eye.has(key):return _abort(world,summary,total,'missing_proxy_sibling')
			var base:MultiMeshInstance3D=eye[key][1][0]
			var b:=_source(n,packed_source)
			if not _valid_node(n,b) or b!=streams[base.get_instance_id()] or n.transform!=base.transform:
				return _abort(world,summary,total,'proxy_pose_mismatch')
			streams[n.get_instance_id()]=b
	for n:MultiMeshInstance3D in far:
		if Vector2(n.position.x,n.position.z).length()>=Trees.HILL:continue
		var b:=_source(n,packed_source)
		if not _valid_node(n,b):return _abort(world,summary,total,'invalid_far_buffer')
		streams[n.get_instance_id()]=b
	var dress: Dictionary=world.look.get('dress',{})
	var turning: Dictionary=dress.get('wood',{}).get('turning',{})
	var far_turning: Dictionary=dress.get('far_turning',{'broad_a':.7,'broad_b':.6})
	# Confirm all original tier mesh resources before changing any node.
	var sets: Dictionary={}
	var far_sets:Dictionary={}
	for key in eye:
		var id:String=eye[key][0]
		if not Trees.KINDS.has(id):return _abort(world,summary,total,'unknown_species')
		if not sets.has(id):sets[id]=Trees.meshes(world,id,turning.get(id,0.0))
		if eye[key][1].size()!=Trees.eye_tiers(sets[id]).size():return _abort(world,summary,total,'eye_mesh_mismatch')
		for level in eye[key][1].size():
			if eye[key][1][level].multimesh.mesh!=Trees.eye_tiers(sets[id])[level]:
				return _abort(world,summary,total,'eye_mesh_mismatch')
	for group:Array in [shade,mirror]:
		for n:MultiMeshInstance3D in group:
			var id:=_species(str(n.name).split('_'))
			if not sets.has(id) or n.multimesh.mesh!=sets[id][2]:
				return _abort(world,summary,total,'proxy_mesh_mismatch')
	for n:MultiMeshInstance3D in far:
		if Vector2(n.position.x,n.position.z).length()>=Trees.HILL:continue
		var id:=_species(str(n.name).split('_'))
		if not Trees.KINDS.has(id):return _abort(world,summary,total,'unknown_far_species')
		if not far_sets.has(id):far_sets[id]=Trees.meshes(world,id,far_turning.get(id,0.0))
		if n.multimesh.mesh!=far_sets[id][2]:return _abort(world,summary,total,'far_mesh_mismatch')
	for key in eye:
		var id: String=eye[key][0]
		var nodes: Array=eye[key][1]
		var buffer: PackedFloat32Array=streams[nodes[0].get_instance_id()]
		if not valid(buffer,nodes[0].multimesh.instance_count):summary.fallback+=1;continue
		if not sets.has(id):sets[id]=Trees.meshes(world,id,turning.get(id,0.0))
		var made:=rebuild_eye(world,nodes,sets[id],buffer)
		if made>0:summary.eye_tiles+=1;summary.eye_nodes+=made
		else:summary.fallback+=1
	for group: Array in [shade,mirror]:
		for node: MultiMeshInstance3D in group:
			var id:=_species(str(node.name).split('_'))
			if not Trees.KINDS.has(id):summary.fallback+=1;continue
			var buffer:PackedFloat32Array=streams[node.get_instance_id()]
			if not valid(buffer,node.multimesh.instance_count):summary.fallback+=1;continue
			if not sets.has(id):sets[id]=Trees.meshes(world,id,turning.get(id,0.0))
			var set_:Array=sets[id]
			var is_shade:=str(node.name).begins_with('ScanTreeShade_')
			var skin:=Trees._shading(world,set_[3]) if is_shade else Trees._mirrored(world,set_[3])
			if rebuild_proxy(world,node,set_,buffer,FAR_SHADE if is_shade else FAR_MIRROR,Trees.SHADE if is_shade else 0.0,skin):
				if is_shade:summary.shade_tiles+=1
				else:summary.mirror_tiles+=1
			else:summary.fallback+=1
	# Outer hills already use tier 3 outside the authored radial cutoff.
	# Only old tier-2 tiles get the same camera-distance tier-3 transition.
	for node:MultiMeshInstance3D in far:
		var id:=_species(str(node.name).split('_'))
		if not Trees.KINDS.has(id):summary.fallback+=1;continue
		if Vector2(node.position.x,node.position.z).length()>=Trees.HILL:continue
		var buffer:PackedFloat32Array=streams[node.get_instance_id()]
		if not valid(buffer,node.multimesh.instance_count):summary.fallback+=1;continue
		if not far_sets.has(id):far_sets[id]=Trees.meshes(world,id,far_turning.get(id,0.0))
		var set_:Array=far_sets[id]
		if node.multimesh.mesh!=set_[2]:summary.fallback+=1;continue
		if rebuild_proxy(world,node,set_,buffer,FAR_EYE,0.0,Trees._mirrored(world,set_[3]) if node.material_override!=null else null):summary.far_tiles+=1
		else:summary.fallback+=1
	world.set_meta('mist_tree_budget_report',summary)
	return summary
