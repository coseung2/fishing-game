extends RefCounted
## Exact baked stone buffer, original scan geometry and colour. Only early
## existing LOD exchange for genuinely tiny stones in distant views.
const CUTS:=[Vector3(5.,10.,5.),Vector3(6.,14.,9.),Vector3(7.,17.,15.)]
static var _tris:Dictionary={}
static func _size(b:PackedFloat32Array,i:int)->float:
	return Vector3(b[i],b[i+4],b[i+8]).length()
static func _tf(b:PackedFloat32Array,i:int)->Transform3D:
	return Transform3D(Basis(Vector3(b[i],b[i+4],b[i+8]),Vector3(b[i+1],b[i+5],b[i+9]),Vector3(b[i+2],b[i+6],b[i+10])),Vector3(b[i+3],b[i+7],b[i+11]))
static func triangles(mesh:Mesh)->int:
	if _tris.has(mesh):return int(_tris[mesh])
	var count:=0
	for j in mesh.get_surface_count():
		var a:=mesh.surface_get_arrays(j)
		count+=int((a[Mesh.ARRAY_INDEX].size() if a[Mesh.ARRAY_INDEX] is PackedInt32Array and not a[Mesh.ARRAY_INDEX].is_empty() else a[Mesh.ARRAY_VERTEX].size())/3)
	_tris[mesh]=count
	return count
static func stones(world,soil,rows:Array)->Dictionary:
	_tris.clear()
	var kinds:Array=soil._cobbles();var counts:=[0,0,0];var original:=0
	var original_rows:=rows.size();var batches:=0
	for q in rows.size():
		var row:Array=rows[q];var variant:int=row[0];var middle:Vector3=row[1]
		var data:PackedFloat32Array=row[3]
		assert(data.size()==int(row[2])*16)
		original+=int(row[2])
		var groups:=[PackedFloat32Array(),PackedFloat32Array(),PackedFloat32Array()]
		for off in range(0,data.size(),16):
			var s:=_size(data,off);var k:=0 if s<=.025 else (1 if s<=.06 else 2)
			var bucket:PackedFloat32Array=groups[k]
			bucket.append_array(data.slice(off,off+16))
			groups[k]=bucket
		for k in 2:
			if groups[k].size()>0 and groups[k].size()<32*16:
				var next:PackedFloat32Array=groups[k+1]
				next.append_array(groups[k]);groups[k+1]=next;groups[k]=PackedFloat32Array()
		for k in 3:
			var buffer:PackedFloat32Array=groups[k]
			if buffer.is_empty():continue
			batches+=1;var count:=int(buffer.size()/16);counts[k]+=count
			var cut:Vector3=CUTS[k];var chain:Array=kinds[variant]
			var envelope:AABB=chain[0].get_aabb().merge(chain[1].get_aabb()).merge(chain[2].get_aabb())
			var bounds:=AABB()
			for off in range(0,buffer.size(),16):
				var box:=_tf(buffer,off)*envelope;bounds=box if off==0 else bounds.merge(box)
			bounds=bounds.grow(.25)
			var guard:=0.0
			for off in range(0,buffer.size(),16):
				guard=maxf(guard,_tf(buffer,off).origin.distance_to(bounds.get_center()))
			# Guarantee actual tiny stones within 2.5m of the eye use
			# their original high-detail geometry, even at tile edges.
			cut.x=maxf(cut.x,guard+2.5)
			cut.y=maxf(cut.y,cut.x+.01)
			for level in 4:
				var mesh:Mesh=chain[mini(level,2)] if level<3 else chain[1]
				var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_colors=true;mm.mesh=mesh;mm.instance_count=count;mm.buffer=buffer
				mm.custom_aabb=bounds
				var node:=MultiMeshInstance3D.new();node.name='MistCobble_%d_%d_%d_%d'%[q,variant,k,level]
				node.multimesh=mm;node.position=middle;node.layers=4
				node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if level==3 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				node.visibility_range_begin=0. if level in [0,3] else (cut.x if level==1 else cut.y)
				node.visibility_range_end=cut.x if level==0 else (cut.y if level==1 else (46. if level==2 else cut.z))
				node.set_meta('mist_stone_budget',{'source_row':q,'variant':variant,'class':k,'level':level,'buffer':buffer,'count':count,'triangles':triangles(mesh),'center':middle+bounds.get_center(),'shadow':level==3})
				if level==0: preload("res://maps/WaterBlocks.gd").laid(node, buffer)
				world.add_child(node)
	var result:={'source_count':original,'classes':counts,'source_rows':original_rows,'batches':batches}
	assert(counts[0]+counts[1]+counts[2]==original)
	world.set_meta('mist_stone_budget',result)
	print('MIST_STONE_BUDGET ',result)
	_tris.clear()
	return result
