extends RefCounted
## Mist-only scan submission budget. Original seated transforms, near/mid
## meshes and materials stay exact. Inland low cover is eye-only.
const Cover=preload('res://maps/photoreal/ScanCover.gd')
const CELL:=16.0
const FAR_SPLIT:=34.0
static var _far:Dictionary={}
static var _far_data:Dictionary={}
static var _tris:Dictionary={}

static func handles(id:String,hard:float)->bool:
	return hard==0.0 and id in ['grass','meadow','fern','shrub','herb']
static func _indices(a:Array)->PackedInt32Array:
	var q:PackedInt32Array=a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()
	if q.is_empty():
		q.resize(a[Mesh.ARRAY_VERTEX].size())
		for i in q.size():q[i]=i
	return q
## Lengths the mesh keeps on this side; its arrays would be read back.
static func _corners(mesh:Mesh,i:int)->int:
	if not mesh is ArrayMesh:return _indices(mesh.surface_get_arrays(i)).size()
	var n:int=mesh.surface_get_array_index_len(i)
	return n if n>0 else mesh.surface_get_array_len(i)
static func triangles(mesh:Mesh)->int:
	if _tris.has(mesh):return int(_tris[mesh])
	var count:=0
	for i in mesh.get_surface_count():count+=int(_corners(mesh,i)/3)
	_tris[mesh]=count
	return count
static func _stats(a:Array,q:PackedInt32Array)->Dictionary:
	var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var lo:=Vector3.INF;var hi:=-Vector3.INF;var area:=Vector3.ZERO
	for i in range(0,q.size(),3):
		var p:=v[q[i]];var b:=v[q[i+1]];var c:=v[q[i+2]]
		lo=lo.min(p).min(b).min(c);hi=hi.max(p).max(b).max(c);area+=(b-p).cross(c-p).abs()*.5
	return {'span':hi-lo,'area':area}
static func _low_arrays(base:ArrayMesh)->Dictionary:
	var im:=ImporterMesh.new();var held:=[]
	for s in base.get_surface_count():
		var old:Array=base.surface_get_arrays(s);held.append(old)
		var a:Array=old.duplicate();a[Mesh.ARRAY_INDEX]=_indices(a)
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES,a,[],{},base.surface_get_material(s),'',0)
	im.generate_lods(60.,25.,[])
	var surfaces:=[];var reports:=[]
	for s in im.get_surface_count():
		if im.get_surface_lod_count(s)==0:return {}
		var old:Array=held[s];var high:=_indices(old)
		var a:Array=im.get_surface_arrays(s);var low:PackedInt32Array=im.get_surface_lod_indices(s,0)
		if low.is_empty() or low.size()>=high.size()*.75:return {}
		var pre:=_stats(old,high);var post:=_stats(a,low)
		for axis in 3:
			if post.span[axis]<pre.span[axis]*.90 or post.area[axis]<pre.area[axis]*.70:return {}
		a[Mesh.ARRAY_INDEX]=low;surfaces.append(a)
		reports.append({'source':high.size()/3,'far':low.size()/3,'span':post.span/pre.span.max(Vector3.ONE*.000001),'area':post.area/pre.area.max(Vector3.ONE*.000001)})
	return {'surfaces':surfaces,'ratios':reports}
static func _low(base:ArrayMesh,kept:Dictionary)->Dictionary:
	if kept.is_empty():return {}
	var mesh:=ArrayMesh.new()
	for s in kept.surfaces.size():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,kept.surfaces[s])
		mesh.surface_set_material(s,base.surface_get_material(s))
	return {'mesh':mesh,'ratios':kept.ratios}
static func _far_arrays(id:String,kinds:Array)->Array:
	if not _far_data.has(id):_far_data[id]=kinds.map(func(form:Array)->Dictionary:return _low_arrays(form[1]))
	return _far_data[id]
static func _far_for(world,id:String,kinds:Array)->Array:
	var rows:=[]
	if not id in ['grass','meadow']:
		for form in kinds:rows.append({})
		return rows
	# Making them reads the scan's mesh back: kept in the baked file.
	var kept:Array=world.keep('cover_far_'+id,_far_arrays.bind(id,kinds))
	if not _far.has(id):
		for i in kinds.size():rows.append(_low(kinds[i][1],kept[i]))
		_far[id]=rows
	return _far[id]
static func _reflect(world,tf:Transform3D,mesh:Mesh)->bool:
	var extent:Vector3=mesh.get_aabb().size*tf.basis.get_scale()
	var radius:=maxf(extent.x,extent.z)*1.25
	return float(world.shore(tf.origin.x,tf.origin.z))-radius<=8.5
static func _batch(world,id:String,tag:int,key:Vector4i,poses:Array,mesh:Mesh,bounds:AABB,level:int,begin:float,end:float,reflect:bool,shade:bool)->void:
	var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.mesh=mesh;mm.instance_count=poses.size()
	var at:=Vector3((key.x+.5)*CELL,poses[0].origin.y,(key.z+.5)*CELL)
	for i in poses.size():
		var tf:Transform3D=poses[i];tf.origin-=at;mm.set_instance_transform(i,tf)
	mm.custom_aabb=bounds
	var node:=MultiMeshInstance3D.new()
	node.name='ScanCover_%s_Mist_%d_%d_%d_%d_%d_%d'%[id,tag,key.x,key.y,key.z,key.w,level]
	node.position=at;node.multimesh=mm;node.layers=1 if reflect else 4
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if shade else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_begin=begin;node.visibility_range_end=end
	node.set_meta('mist_cover_budget',{'id':id,'tag':tag,'variant':key.y,'level':level,'poses':poses,'triangles':triangles(mesh),'reflect':reflect,'shadow':shade,'center':at+bounds.get_center()})
	world.add_child(node)
static func spread(world,id:String,poses:Array,near:float,far:float,shade:=false)->Dictionary:
	if poses.is_empty():return {}
	var kinds:=Cover.forms(world,id)
	if kinds.is_empty():return {}
	var lows:=_far_for(world,id,kinds);var cells:={};var reflected:=0
	for i in poses.size():
		var tf:Transform3D=poses[i];var variant:=i%kinds.size()
		var reflect:=_reflect(world,tf,kinds[variant][1])
		if reflect:reflected+=1
		var key:=Vector4i(floori(tf.origin.x/CELL),variant,floori(tf.origin.z/CELL),1 if reflect else 0)
		if not cells.has(key):cells[key]=[]
		cells[key].append(tf)
	var tag:=roundi(near*10.)
	for key:Vector4i in cells:
		var group:Array=cells[key];var pair:Array=kinds[key.y];var low:Dictionary=lows[key.y];var mirror:=key.w!=0
		var has_low:=not low.is_empty() and far>FAR_SPLIT
		# Same explicit conservative bound for every tier; center cannot
		# shift between neighboring visibility intervals.
		var envelope:AABB=pair[0].get_aabb().merge(pair[1].get_aabb())
		if has_low:envelope=envelope.merge(low.mesh.get_aabb())
		var at:=Vector3((key.x+.5)*CELL,group[0].origin.y,(key.z+.5)*CELL)
		var bounds:=AABB()
		for j in group.size():
			var tf:Transform3D=group[j];tf.origin-=at
			var b:=tf*envelope;bounds=b if j==0 else bounds.merge(b)
		bounds=bounds.grow(.45)
		var guard:=0.0
		for tf:Transform3D in group:guard=maxf(guard,(tf.origin-at).distance_to(bounds.get_center()))
		var near_end:=maxf(near,guard+3.0)
		near_end=minf(near_end,(FAR_SPLIT if has_low else far)-.01)
		_batch(world,id,tag,key,group,pair[0],bounds,0,0.,near_end,mirror,false)
		_batch(world,id,tag,key,group,pair[1],bounds,1,near_end,FAR_SPLIT if has_low else far,mirror,false)
		if has_low:_batch(world,id,tag,key,group,low.mesh,bounds,3,FAR_SPLIT,far,mirror,false)
		if shade:
			var limit:=minf(far,34.0 if id=='shrub' else 30.0)
			var near_shadow:=minf(near,limit)
			_batch(world,id,tag,key,group,pair[1],bounds,2,0.,near_shadow if mirror else limit,mirror,true)
			if mirror and limit>near_shadow:_batch(world,id,tag,key,group,pair[1],bounds,4,near_shadow,limit,false,true)
	var info:=[]
	for i in kinds.size():info.append({'variant':i,'near':triangles(kinds[i][0]),'mid':triangles(kinds[i][1]),'far':triangles(lows[i].mesh) if not lows[i].is_empty() else 0,'ratios':lows[i].get('ratios',[])})
	var result:={'id':id,'tag':tag,'poses':poses.size(),'mirror_poses':reflected,'cells':cells.size(),'meshes':info}
	world.set_meta('mist_cover_%s_%d'%[id,tag],result)
	print('MIST_COVER_BUDGET ',result)
	return result
