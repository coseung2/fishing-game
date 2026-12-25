extends SceneTree
const D=preload('res://maps/photoreal/harbour/HarbourDockGear.gd')
var n:=0
var fail:=0
func _initialize():run.call_deferred()
func ck(ok:bool,msg:String):
	n+=1
	if not ok:
		fail+=1
		if fail<30:printerr(msg)
func k(v:Vector3)->String:return str(Vector3i((v*100000.).round()))
func mesh_test(m:Mesh,closed:bool)->int:
	var faces:=m.get_faces()
	var edges:Dictionary={}
	var vol:=0.
	for i in range(0,faces.size(),3):
		var a:=faces[i];var b:=faces[i+1];var c:=faces[i+2]
		ck(a.is_finite() and b.is_finite() and c.is_finite() and (c-a).cross(b-a).length_squared()>1e-15,'invalid triangle')
		if closed:
			vol-=a.dot(b.cross(c))/6.
			for e:Array in [[a,b],[b,c],[c,a]]:
				var ka:=k(e[0]);var kb:=k(e[1])
				var key:=ka+'|'+kb if ka<kb else kb+'|'+ka
				edges[key]=edges.get(key,Vector2i())+Vector2i(1,1 if ka<kb else -1)
	if closed:
		ck(vol>0.,'positive volume')
		for e in edges.values():ck(e==Vector2i(2,0),'closed edge')
	return faces.size()/3
func run():
	var obj:=Node3D.new();root.add_child(obj)
	var coil:=D.post_coil(obj,Vector3(17.4,1.28,38.5))
	var path:PackedVector3Array=coil.get_meta('rope_path')
	var min_y:=INF;var max_step:=0.;var separation:=INF
	for i in path.size():
		min_y=minf(min_y,path[i].y)
		if i>0:max_step=maxf(max_step,path[i].distance_to(path[i-1]))
		for j in range(i+5,path.size()):
			separation=minf(separation,path[i].distance_to(path[j]))
		ck(path[i].is_finite(),'rope finite')
	ck(absf(min_y-1.308)<.0001,'rope centre grounding')
	ck(max_step<.060,'rope continuous')
	ck(separation>.012,'rope loops must not cross')
	var coil_count:=mesh_test(coil.mesh,true)
	var box:=coil.mesh.get_aabb()
	ck(absf(box.position.y-1.30)<.003,'rope surface floor contact')
	var net_count:=0
	for seed_value in [613,614,615,616,75,76,77,78,79,84]:
		var size:=Vector3(1.7,.44,1.1) if seed_value>=600 else Vector3(1.25,.34,.9)
		var net:=MeshInstance3D.new();net.mesh=D.net_body(size,D.net_noise(seed_value));net.material_override=D.net_material(Color('597765'))
		obj.add_child(net)
		D.add_twine(net,size,D.net_noise(seed_value),Color('597765'),8,12)
		ck(net.material_override.shader.code.contains('ALPHA_SCISSOR_THRESHOLD'),'actual cutout program')
		ck(net.get_node('NetPackedLayers') is MeshInstance3D,'lower packed layer')
		net_count+=mesh_test(net.mesh,true)
		net_count+=mesh_test(net.get_node('NetPackedLayers').mesh,true)
		for name:String in ['NetTwine','NetHem']:
			var mesh:Mesh=net.get_node(name).mesh
			net_count+=mesh_test(mesh,false)
		var normal:PackedVector3Array=net.mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
		var verts:PackedVector3Array=net.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var seen:Dictionary={}
		for j in normal.size():
			if normal[j].y<.02 or verts[j].y<.015:continue
			var id:=k(verts[j])
			if seen.has(id):ck(normal[j].dot(seen[id])>.999,'smooth shared surface normal')
			seen[id]=normal[j]
		net.queue_free()
	print('NET_COIL checks=',n,' fail=',fail,' coil_tris=',coil_count,' net_tris=',net_count,' path=',path.size(),' max_step=',max_step,' separation=',separation,' min_y=',box.position.y)
	obj.queue_free();await process_frame;quit(1 if fail else 0)
