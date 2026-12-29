extends RefCounted
## Local-only submission optimisation: keep every original floor plant transform
## and material. Keep original near/middle geometry; mirror low-value
## inland cover and far shadow batches omitted, not the shoreline/forest.
const Cover=preload('res://maps/photoreal/ScanCover.gd')
const CELL:=12.0
const MIRROR_SHORE:=8.5
const SHADOW_NEAR:=14.0
const SHADOW_END:=34.0
# All 11 tested native scan far simplifications failed extent or projected
# area gates. Keep the original middle mesh, do not pay for runtime LOD generation.
static var _tri_counts:Dictionary={}
static func triangles(mesh:Mesh)->int:
	if _tri_counts.has(mesh):return int(_tri_counts[mesh])
	var n:=0
	# The lengths the mesh knows itself: its arrays would have to be read back
	# from the renderer.
	var own:=mesh as ArrayMesh
	for surface in mesh.get_surface_count():
		if own!=null:
			var index_count:=own.surface_get_array_index_len(surface)
			n+=int((index_count if index_count>0 else own.surface_get_array_len(surface))/3)
			continue
		var a:=mesh.surface_get_arrays(surface)
		var index=a[Mesh.ARRAY_INDEX]
		n+=int((index.size() if index is PackedInt32Array and not index.is_empty() else a[Mesh.ARRAY_VERTEX].size())/3)
	_tri_counts[mesh]=n
	return n

static func _batch(world,id:String,key:Vector4i,poses:Array,mesh:Mesh,level:int,begin:float,end:float,reflect:bool,shade:bool)->MultiMeshInstance3D:
	var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.mesh=mesh;mm.instance_count=poses.size()
	var at:=Vector3((key.x+.5)*CELL,poses[0].origin.y,(key.z+.5)*CELL)
	var box:=AABB()
	for i in poses.size():
		var tf:Transform3D=poses[i];tf.origin-=at
		mm.set_instance_transform(i,tf)
		var b:=tf*mesh.get_aabb()
		box=b if i==0 else box.merge(b)
	mm.custom_aabb=box.grow(.20)
	var n:=MultiMeshInstance3D.new()
	n.name='ScanCover_%s_%d_%d_%d_%d_%d'%[id,key.x,key.y,key.z,key.w,level]
	n.multimesh=mm;n.position=at;n.layers=1 if reflect else 4
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if shade else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.visibility_range_begin=begin;n.visibility_range_end=end
	n.set_meta('casimbu_floor_budget',{'id':id,'variant':key.y,'level':level,'poses':poses,'triangles':triangles(mesh),'reflect':reflect,'shadow':shade,'center':at+box.get_center(),'source_cell':CELL})
	world.add_child(n)
	return n

static func spread(world,id:String,poses:Array,near:float,far:float,shade:=false)->Dictionary:
	if poses.is_empty():return {}
	var kinds:=Cover.forms(world,id)
	if kinds.is_empty():return {}
	var cells:={}
	var reflect_count:=0
	for i in poses.size():
		var tf:Transform3D=poses[i];var variant:=i%kinds.size()
		var size:Vector3=kinds[variant][1].get_aabb().size*tf.basis.get_scale()
		# Conservative existing local shore gradient; keep even short tall bank
		# flora if any part might project onto the near-water reflection.
		var reflect:=float(world.shore(tf.origin.x,tf.origin.z))-maxf(size.x,size.z)*1.25<=MIRROR_SHORE
		if reflect:reflect_count+=1
		var key:=Vector4i(floori(tf.origin.x/CELL),variant,floori(tf.origin.z/CELL),1 if reflect else 0)
		if not cells.has(key):cells[key]=[]
		cells[key].append(tf)
	var lod_rows:=[]
	for key:Vector4i in cells:
		var rows:Array=cells[key];var form:Array=kinds[key.y];var mirror:=key.w==1
		_batch(world,id,key,rows,form[0],0,0.,near,mirror,false)
		_batch(world,id,key,rows,form[1],1,near,far,mirror,false)
		if shade:
			# Preserve original close contact shadow; no second inland batch.
			_batch(world,id,key,rows,form[1],2,0.,SHADOW_NEAR if mirror else SHADOW_END,mirror,true)
			if mirror:_batch(world,id,key,rows,form[1],4,SHADOW_NEAR,SHADOW_END,false,true)
	for i in kinds.size():
		var form:Array=kinds[i]
		lod_rows.append({'variant':i,'near':triangles(form[0]),'mid':triangles(form[1]),'far':0,'ratio':[]})
	var report:={'id':id,'poses':poses.size(),'mirrored':reflect_count,'cells':cells.size(),'lod':lod_rows,'near_unchanged':true}
	world.set_meta('casimbu_floor_'+id,report)
	print('CASIMBU_FLOOR_BUDGET ',report)
	return report
