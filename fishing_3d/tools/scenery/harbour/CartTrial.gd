extends SceneTree
const Gear:=preload("res://maps/photoreal/harbour/HarbourDockGear.gd")
const Mesher:=preload("res://assets/AquariumMeshes.gd")
## Shape-only exact cart path. Mock only the unchanged MapBase draw_mesh
## and grease-can lathe dependency, reproduced verbatim in this fixture.
class MockWorld extends Node3D:
	func draw_mesh(parent,geo,pos,mat):
		var o=MeshInstance3D.new()
		o.mesh=geo;o.position=pos;o.material_override=mat
		parent.add_child(o)
		return o
	func lathe(profile:Array,segments:=16,mat=null,cap:=true)->ArrayMesh:
		var st=SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var round_way:=0.0
		for k in profile.size()-1: round_way+=profile[k].x*profile[k+1].y-profile[k+1].x*profile[k].y
		round_way+=profile[-1].x*profile[-1].y-profile[0].x*profile[0].y
		var up:=round_way>=0.0
		for k in profile.size()-1:
			var a:Vector2=profile[k]
			var b:Vector2=profile[k+1]
			for s in segments:
				var t0=TAU*s/segments
				var t1=TAU*(s+1)/segments
				var p00=Vector3(cos(t0)*a.x,a.y,sin(t0)*a.x)
				var p01=Vector3(cos(t1)*a.x,a.y,sin(t1)*a.x)
				var p10=Vector3(cos(t0)*b.x,b.y,sin(t0)*b.x)
				var p11=Vector3(cos(t1)*b.x,b.y,sin(t1)*b.x)
				for v in ([p00,p11,p10,p00,p01,p11] if up else [p00,p10,p11,p00,p11,p01]):
					st.set_uv(Vector2(float(s)/segments,v.y))
					st.add_vertex(v)
		if cap:
			var top:Vector2=profile[-1]
			for s in segments:
				var t0=TAU*s/segments
				var t1=TAU*(s+1)/segments
				var c0:=Vector3(cos(t0)*top.x,top.y,sin(t0)*top.x)
				var c1:=Vector3(cos(t1)*top.x,top.y,sin(t1)*top.x)
				for v in ([Vector3(0,top.y,0),c0,c1] if up else [Vector3(0,top.y,0),c1,c0]):st.add_vertex(v)
		st.generate_normals()
		var mesh=st.commit()
		if mat!=null:mesh.surface_set_material(0,mat)
		return mesh
var checks:=0
var failures:=0
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		failures+=1
		if failures<30:printerr("CART_FAIL ",msg)
func faces(mesh:Mesh)->Array:
	var a:=mesh.surface_get_arrays(0)
	var p:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()
	var out:=[]
	if ix.is_empty():
		for i in range(0,p.size(),3):out.append([p[i],p[i+1],p[i+2]])
	else:
		for i in range(0,ix.size(),3):out.append([p[ix[i]],p[ix[i+1]],p[ix[i+2]]])
	return out
func closure(mesh:Mesh,label:String,reference_count:=0)->Dictionary:
	var a:=mesh.surface_get_arrays(0)
	var p:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var n:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
	var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	var edges:={};var vol:=0.;var deg:=0;var rev:=0
	var origin:=mesh.get_aabb().get_center()
	for i in range(0,ix.size(),3):
		var x:=p[ix[i]];var y:=p[ix[i+1]];var z:=p[ix[i+2]]
		var g:Vector3=(z-x).cross(y-x)
		if g.length_squared()<1.e-17:deg+=1
		if g.dot(n[ix[i]]+n[ix[i+1]]+n[ix[i+2]])<-.000000001:rev+=1
		vol-=(x-origin).dot((y-origin).cross(z-origin))/6.
		for pair in [[x,y],[y,z],[z,x]]:
			var a0:=str(Vector3i((pair[0]*1.e7).round()));var a1:=str(Vector3i((pair[1]*1.e7).round()))
			var key:=a0+"|"+a1 if a0<a1 else a1+"|"+a0
			edges[key]=edges.get(key,Vector2i.ZERO)+Vector2i(1,1 if a0<a1 else -1)
	var bad:=0
	for e in edges.values():
		if e!=Vector2i(2,0):bad+=1
		ck(e==Vector2i(2,0),label+" open/reversed edge")
	ck(vol>0.,label+" positive volume")
	ck(deg==0,label+" degenerate")
	ck(rev==0,label+" reverse "+str(rev))
	if reference_count>0:ck(ix.size()/3==reference_count,label+" count")
	return {"triangles":ix.size()/3,"bad":bad,"degenerate":deg,"reverse":rev,"volume":vol}
func _hit(mesh:Mesh,a:Vector3,b:Vector3)->bool:
	for f in faces(mesh):
		if Geometry3D.segment_intersects_triangle(a,b,f[0],f[1],f[2])!=null:return true
	return false
func _hash(n:Node3D)->String:
	var ctx:=HashingContext.new();ctx.start(HashingContext.HASH_SHA256)
	for child in n.get_children():
		if child is MeshInstance3D:ctx.update(var_to_bytes([child.name,child.transform,child.mesh.surface_get_arrays(0)]))
	return ctx.finish().hex_encode()
func _initialize()->void:
	run.call_deferred()
func run()->void:
	var tyre:=Gear._cart_tyre();var rim:=Gear._cart_rim();var handle:=Gear._cart_handle()
	var stats:={"tyre":closure(tyre,"actual tyre",1200),"rim":closure(rim,"actual dish rim",768),"handle":closure(handle,"actual continuous handle",936)}
	var aabb:=tyre.get_aabb()
	ck(absf(aabb.position.y+.145)<1.e-6 and absf(aabb.end.y-.145)<1.e-6,"true radius and deck contact")
	ck(not _hit(tyre,Vector3(-.06,.01,0.),Vector3(.06,.01,0.)),"actual through-hole")
	ck(_hit(tyre,Vector3(-.06,.12,0.),Vector3(.06,.12,0.)),"actual rubber annulus")
	ck(_hit(tyre,Vector3(-.06,.079,0.),Vector3(.06,.079,0.)) and _hit(rim,Vector3(-.06,.079,0.),Vector3(.06,.079,0.)),"rim seat overlaps rubber bore")
	ck(not _hit(rim,Vector3(-.06,.12,0.),Vector3(.06,.12,0.)),"separate dish and tyre")
	ck(not _hit(rim,Vector3(-.06,.010,0.),Vector3(.06,.010,0.)),"real axle bore")
	var vp:PackedVector3Array=tyre.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var min_radius:=INF
	var tread_grooves:=0
	for p in vp:
		var r:=Vector2(p.y,p.z).length()
		min_radius=minf(min_radius,r)
		if absf(absf(p.x)-.011)<1.e-6 and absf(r-.1405)<1.e-6:tread_grooves+=1
	ck(absf(min_radius-.076)<1.e-6,"actual .076 inner radius")
	ck(tread_grooves>0,"3D staggered shoulder grooves")
	var path:=Gear._cart_handle_path()
	ck(path.size()==39,"continuous curved path")
	ck(path[0].distance_to(Vector3(-.27,.31,.405))<1.e-6 and path[path.size()-1].distance_to(Vector3(.27,.31,.405))<1.e-6,"handle base joints")
	var w:=MockWorld.new()
	var at:=Vector3(19.8,1.30,38.05)
	seed(43931);var expected:=randf();seed(43931)
	var cart:=Gear.cart(w,at)
	ck(randf()==expected,"global RNG unchanged")
	ck(cart.position==at and absf(cart.rotation.y-.12)<1.e-6,"original pose")
	ck(cart.get_meta("grease_anchor")==Vector3(20.34,1.30,38.15),"original grease anchor")
	var grease:MeshInstance3D=w.get_node("SolbaramGreaseCan")
	ck(grease.position==cart.get_meta("grease_anchor"),"actual grease pose")
	var w2:=MockWorld.new();var cart2:=Gear.cart(w2,at)
	ck(_hash(cart)==_hash(cart2),"actual deterministic mesh arrays and transforms")
	ck(var_to_bytes(grease.mesh.surface_get_arrays(0))==var_to_bytes(w2.get_node("SolbaramGreaseCan").mesh.surface_get_arrays(0)),"grease mesh deterministic")
	var wheel_count:=0;var lowest:=INF;var total:=0
	var bounds:=AABB();var first:=true
	var all_mesh_stats:={}
	for child in cart.get_children():
		ck(child is MeshInstance3D,"no new collider or other component")
		if not child is MeshInstance3D:continue
		var is_wheel:=str(child.name).begins_with("CartWheel_")
		if is_wheel:
			wheel_count+=1
			ck(absf(absf(child.position.x)-.39)<1.e-6 and absf(child.position.y-.145)<1.e-6 and absf(absf(child.position.z)-.29)<1.e-6,"unchanged wheel centre")
		var mesh:Mesh=child.mesh
		var wheel_min:=INF
		total+=faces(mesh).size()
		if not str(child.name).begins_with("CartWheel_") and not str(child.name).begins_with("CartRim_") and child.name!="CartContinuousHandle":
			all_mesh_stats[str(child.name)]=closure(mesh,str(child.name))
		for p:Vector3 in mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var v:Vector3=cart.transform*(child.transform*p)
			ck(v.y>=1.2999,"no below-floor geometry")
			if is_wheel:lowest=minf(lowest,v.y);wheel_min=minf(wheel_min,v.y)
			if first:bounds=AABB(v,Vector3.ZERO);first=false
			else:bounds=bounds.expand(v)
		if is_wheel:ck(absf(wheel_min-1.30)<1.e-6,"individual wheel contact")
	ck(wheel_count==4 and absf(lowest-1.30)<1.e-6,"four real wheel-floor contacts")
	ck(bounds.position.x>17.65 and bounds.end.x<21.35 and bounds.position.z>34. and bounds.end.z<42.,"existing apron/columns envelope")
	print("CART_TRIAL ",JSON.stringify({"checks":checks,"failures":failures,"shapes":stats,"other_meshes":all_mesh_stats,"wheels":wheel_count,"lowest":lowest,"triangle_total":total,"bounds":str(bounds),"groove_vertices":tread_grooves,"deterministic_sha":_hash(cart)}))
	w.free();w2.free()
	quit(1 if failures else 0)
