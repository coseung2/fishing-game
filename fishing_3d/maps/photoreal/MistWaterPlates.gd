extends RefCounted
const N:=24
# Capture original source placements before the render server consumes them.
# The shared ScanDress/ScanCover implementations still create all original
# colliders, terrain feet and LODs; no other map uses this subclass.
class Dress extends "res://maps/photoreal/ScanDress.gd":
	var plate_sources:Dictionary={}
	const MistCoverBudget=preload("res://maps/photoreal/mist/MistCoverBudget.gd")
	const MistStoneBudget=preload("res://maps/photoreal/mist/MistStoneBudget.gd")
	const MistTreeBudget=preload("res://maps/photoreal/MistTreeBudget.gd")
	func wood(groups:Array)->void:
		super.wood(groups)
		MistTreeBudget.install(place)
	func _scatter_stones(stand:FastNoiseLite)->void:
		# Exact original cache contract and RNG state. Only renderer batching differs.
		var laid:Dictionary=place.keep('stones',func()->Dictionary:
			var spots:Array=soil.bed_stones(_stone_spots(stand),_rng)
			return {'rows':spots,'rng':_rng.state})
		_rng.state=laid.rng
		MistStoneBudget.stones(place,soil,laid.rows)
	func _spread(id:String,poses:Array,near:float,far:float,shade:=false,hard:=0.0)->void:
		if hard==0.0:poses=preload('res://maps/photoreal/mist/MistPlantSeat.gd').seat(place,id,poses)
		if MistCoverBudget.handles(id,hard):
			MistCoverBudget.spread(place,id,poses,near,far,shade)
			return
		if hard==.45 and id in ["moss_a","moss_b","grey_a","grey_b"]:
			var kinds:=Cover.forms(place,id)
			if not kinds.is_empty():
				for i in poses.size():
					var t:Transform3D=poses[i]
					var c:=Vector3i(floori(t.origin.x/Cover.TILE),i%kinds.size(),floori(t.origin.z/Cover.TILE))
					var key:="ScanCover_%s_%d_%d_%d"%[id,c.x,c.y,c.z]
					if not plate_sources.has(key):plate_sources[key]=[]
					plate_sources[key].append(t)
		super._spread(id,poses,near,far,shade,hard)
static func snapshot(world:Node3D)->Dictionary:
	var held:={}
	for child in world.get_children(): held[child.get_instance_id()]=true
	return held
static func _tri(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3)->void:
	st.add_vertex(a);st.add_vertex(b);st.add_vertex(c)
# Full closed shell, local yaw-only frame. Bottom is below the fitted ground plane.
static func mesh_for(size:Vector3,origin_y:float,slope:Vector2,salt:float)->ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings:=[]
	var levels:=[.05,.23,.48,.77,.94]
	var radius:=[.66,1.,.94,.84,.62]
	for layer in levels.size():
		var ring:Array[Vector3]=[]
		for j in N:
			var a:=TAU*j/N
			var r:float=radius[layer]*(.95+.031*sin(a*3.+salt)+.022*sin(a*7.+salt*.61-layer*.42))
			var fracture:=.065*pow(maxf(0.,sin(a*5.+salt+layer*.28)),7.)
			r-=fracture*sin(float(layer)*PI/4.)
			var x:=cos(a)*r*size.x*.5
			var z:=sin(a)*r*size.z*.5
			var y:float=origin_y+size.y*(levels[layer]-.25)+slope.dot(Vector2(x,z))+.018*size.y*sin(a*11.+salt+layer)*sin(PI*levels[layer])
			ring.append(Vector3(x,y,z))
		rings.append(ring)
	st.set_smooth_group(0)
	for layer in rings.size()-1:
		for j in N:
			var k:=(j+1)%N
			_tri(st,rings[layer+1][j],rings[layer][j],rings[layer][k])
			_tri(st,rings[layer+1][j],rings[layer][k],rings[layer+1][k])
	for j in N:
		var k:=(j+1)%N
		_tri(st,Vector3(0,origin_y-size.y*.25,0),rings[0][k],rings[0][j])
		_tri(st,Vector3(0,origin_y+size.y*.75,0),rings[-1][j],rings[-1][k])
	st.generate_normals()
	return st.commit()
static func _rays(mesh:ArrayMesh,xf:Transform3D,body:StaticBody3D,size:Vector3,world)->bool:
	if body==null:return true
	var p:PackedVector3Array=mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var inv:=xf.affine_inverse()
	for i in 5:
		for j in 5:
			var at:Vector3=body.transform*Vector3(lerpf(-size.x*.5,size.x*.5,float(i)/4),size.y*.5,lerpf(-size.z*.5,size.z*.5,float(j)/4))
			if at.y<=world.drawn_height(at.x,at.z)+.02:continue
			var ray:Vector3=inv*Vector3(at.x,100.,at.z)
			var top:float=-INF
			for k in range(0,p.size(),3):
				var hit=Geometry3D.ray_intersects_triangle(ray,Vector3.DOWN,p[k],p[k+1],p[k+2])
				if hit!=null:top=maxf(top,(xf*hit).y)
			if top<at.y-.015:return false
	return true
static func _body_for(bodies:Array,pose:Transform3D,aabb:AABB)->Dictionary:
	var d:=aabb.size*pose.basis.get_scale()
	if d.y<.45:return {'body':null,'size':Vector3.ZERO,'valid':true}
	var xf:=Transform3D(pose.basis.orthonormalized(),pose*aabb.get_center())
	var size:=d*Vector3(.74,.9,.74)
	for child:StaticBody3D in bodies:
		var shape:CollisionShape3D=child.get_child(0) as CollisionShape3D
		if shape!=null and shape.shape is BoxShape3D and child.transform.is_equal_approx(xf) and shape.shape.size.is_equal_approx(size):return {'body':child,'size':size,'valid':true}
	return {'valid':false}
# Source-pose testable independently of the rendering server's MultiMesh
# readback (the headless dummy renderer returns identity transforms).
static func candidate(world,bodies:Array,pose:Transform3D,aabb:AABB,accepted:Array)->Dictionary:
	var src:=aabb.size*pose.basis.get_scale()
	var p:=pose.origin
	var d:float=world.shore(p.x,p.z)
	# Include the existing mid-stream shallow rocks (not just the bank's
	# 3.5m belt). Deep pool and upstream falls keep their original meshes.
	if maxf(src.x,src.z)<.85 or d>2.0 or p.z< -25.0 or world.drawn_height(p.x,p.z)< -1.30:return {"status":"not_candidate"}
	var collision:=_body_for(bodies,pose,aabb)
	if not collision.valid:return {"status":"failed_collider"}
	var yaw:float=atan2(pose.basis.z.x,pose.basis.z.z)
	var xf:=Transform3D(Basis(Vector3.UP,yaw),p)
	var len:=clampf(maxf(src.x,src.z)*1.4,2.25,4.9)
	for attempt in 6:
		var wide:=len*.74
		var tall:=wide*.36
		var size:=Vector3(len,tall,wide)
		var clear:=true
		for j in N:
			var a:=TAU*j/N
			var q:=xf*Vector3(cos(a)*len*.5,0.,sin(a)*wide*.5)
			# The wider visual footprint cannot create unsupported stepping
			# rocks on a dry/wadable surface. Existing legal paths stay clear.
			if not world.kit_clear(q.x,q.z,.6) or world.kit_path(q.x,q.z) or world.drawn_height(q.x,q.z)>=-world.wade:clear=false;break
		for old in accepted:
			if Vector2(old.x-p.x,old.z-p.z).length()<(old.size.x+len)*.35:clear=false;break
		if not clear:return {"status":"failed_path"}
		var ground_y:float=world.drawn_height(p.x,p.z)
		# Fit a center-anchored plane to the actual contact ring. Estimating
		# slope at only +/-0.5m exaggerates local gravel relief and rejects
		# otherwise well-seated broad plates.
		var xx:=0.0
		var zz:=0.0
		var xh:=0.0
		var zh:=0.0
		for j in N:
			var a:=TAU*j/N
			var local:=Vector2(cos(a)*len*.38,sin(a)*wide*.38)
			var q:=xf*Vector3(local.x,0,local.y)
			var h:float=world.drawn_height(q.x,q.z)-ground_y
			xx+=local.x*local.x
			zz+=local.y*local.y
			xh+=local.x*h
			zh+=local.y*h
		var slope:=Vector2(xh/xx,zh/zz)
		var contact:=slope.length()<=.32
		for j in N:
			var a:=TAU*j/N
			var local:=Vector2(cos(a)*len*.38,sin(a)*wide*.38)
			var q:=xf*Vector3(local.x,0,local.y)
			var err:=absf(world.drawn_height(q.x,q.z)-ground_y-slope.dot(local))
			if err>tall*.05:contact=false;break
		if not contact:return {"status":"failed_contact"}
		var mesh:=mesh_for(size,ground_y-p.y,slope,p.x*.41+p.z*1.71)
		if _rays(mesh,xf,collision.body,collision.size,world):
			return {"status":"replaced","mesh":mesh,"transform":xf,"row":{"x":p.x,"z":p.z,"size":size,"ground":ground_y,"slope":slope,"collider":collision.body!=null}}
		if len>=4.9-.001:break
		len=minf(len+.5,4.9)
	return {"status":"kept"}

static func replace(world,before:Dictionary,material:Material,source:Dictionary)->Dictionary:
	var report:={'candidates':0,'kept':0,'replaced':0,'failed_collider':0,'failed_contact':0,'failed_path':0,'rows':[]}
	if material==null:return report
	var groups:={}
	var bodies:Array=[]
	for child in world.get_children():
		if before.has(child.get_instance_id()):continue
		if child is StaticBody3D:bodies.append(child);continue
		if not child is MultiMeshInstance3D:continue
		var name_:String=child.name
		if not (name_.begins_with('ScanCover_moss_a_') or name_.begins_with('ScanCover_moss_b_') or name_.begins_with('ScanCover_grey_a_') or name_.begins_with('ScanCover_grey_b_')):continue
		var end:=name_.rfind('_')
		if end<0:continue
		var level:=int(name_.substr(end+1))
		if level<0 or level>2:continue
		var key:=name_.substr(0,end)
		if not groups.has(key):groups[key]={}
		groups[key][level]=child
	var accepted:Array=[]
	for key in groups:
		var g:Dictionary=groups[key]
		if not (g.has(0) and g.has(1) and g.has(2)):continue
		var near:MultiMeshInstance3D=g[0]
		var middle:MultiMeshInstance3D=g[1]
		if near.visibility_range_end<29. or near.multimesh.instance_count!=middle.multimesh.instance_count or g[2].multimesh.instance_count!=near.multimesh.instance_count:continue
		var poses:Array=source.get(key,[])
		if poses.size()!=near.multimesh.instance_count:continue
		var remove:={}
		for i in poses.size():
			var pose:Transform3D=poses[i]
			var aabb:=middle.multimesh.mesh.get_aabb()
			var result:=candidate(world,bodies,pose,aabb,accepted)
			var status:String=result.status
			if status=="not_candidate":continue
			report.candidates+=1
			if status!="replaced":
				if status!="kept":report[status]+=1
				if status!="failed_collider":report.kept+=1
				continue
			var node:=MeshInstance3D.new()
			node.name='MistWaterPlate_%d'%report.replaced
			node.mesh=result.mesh;node.material_override=material;node.transform=result.transform;node.visibility_range_end=170.
			node.gi_mode=GeometryInstance3D.GI_MODE_STATIC
			world.add_child(node)
			report.rows.append(result.row);accepted.append(result.row);report.replaced+=1;remove[i]=true
		if remove.is_empty():continue
		for level in 3:
			var node:MultiMeshInstance3D=g[level]
			var old:=node.multimesh
			var new:=MultiMesh.new()
			new.transform_format=old.transform_format
			new.mesh=old.mesh
			new.instance_count=old.instance_count-remove.size()
			var i2:=0
			for i in old.instance_count:
				if remove.has(i):continue
				new.set_instance_transform(i2,node.transform.affine_inverse()*poses[i]);i2+=1
			node.multimesh=new
	world.set_meta('mist_water_plate_report',report)
	return report
