extends SceneTree
const Work=preload("res://maps/photoreal/harbour/HarbourQuayWork.gd")
const Catalog=preload("res://maps/MapCatalog.gd")
var checks:=0
var failures:=0
func _initialize()->void: run.call_deferred()
func ck(ok:bool,why:String)->void:
	checks+=1
	if not ok:
		failures+=1
		if failures<=25:printerr("QUAY_WORK_FAIL ",why)
func digest(v:Variant)->String:
	var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256);h.update(var_to_bytes(v));return h.finish().hex_encode()
func profile(shape:Shape3D)->Variant:
	if shape is ConcavePolygonShape3D:return digest((shape as ConcavePolygonShape3D).get_faces())
	if shape is ConvexPolygonShape3D:return digest((shape as ConvexPolygonShape3D).points)
	if shape is BoxShape3D:return (shape as BoxShape3D).size
	if shape is SphereShape3D:return (shape as SphereShape3D).radius
	if shape is CylinderShape3D:return [(shape as CylinderShape3D).radius,(shape as CylinderShape3D).height]
	if shape is CapsuleShape3D:return [(shape as CapsuleShape3D).radius,(shape as CapsuleShape3D).height]
	if shape is HeightMapShape3D:return digest((shape as HeightMapShape3D).map_data)
	return shape.get_class()
func walkray(w:Node3D,p:Vector2)->Array:
	var from:=Vector3(p.x,7.,p.y)
	var q:=PhysicsRayQueryParameters3D.create(from,from+Vector3.DOWN*14.)
	var h:=w.get_world_3d().direct_space_state.intersect_ray(q)
	return [] if h.is_empty() else [h.position,h.normal]
func sample(w)->Dictionary:
	var cols:Array=[];var grid:Array=[];var physics:Array=[];var gear:Array=[]
	for a:CollisionShape3D in w.find_children("*","CollisionShape3D",true,false):
		cols.append([a.global_transform,a.disabled,a.shape.get_class(),profile(a.shape)])
	for x in range(-75,80,2):
		for z in range(-84,101,2):
			grid.append([w.drawn_height(x,z),w.shore(x,z),w.cast_blocked(Vector3(x,0,z))])
	for x in range(-4,45):
		for z in range(33,44):
			physics.append(walkray(w,Vector2(x+.1,z+.1)))
	for z in range(-54,36):
		physics.append(walkray(w,Vector2(.6,z+.2)))
	var crate_count:=0;var float_count:=0
	for box:MeshInstance3D in w.find_children("DockNetHeap_*","MeshInstance3D",true,false):
		crate_count+=box.get_meta("source_crates").size()
		float_count+=box.get_meta("float_contacts").size()
		gear.append([box.transform,box.get_meta("source_crates"),box.get_meta("source_net_size"),box.get_meta("source_rng_final"),box.get_meta("float_contacts"),box.get_meta("source_coil")])
	var cart=w.find_child("SolbaramIceCart",true,false)
	ck(gear.size()==4 and float_count==56 and cart!=null,"existing net heaps, floats, handcart")
	var existing:={"spawn":digest(w.spawn()),"cast_grid":digest(grid),"grid_cells":grid.size(),"physics":digest(physics),"rays":physics.size(),"colliders":digest(cols),"collider_count":cols.size(),"construction":str(w._construction_rng.state),"motion":str(w.motion_rng.state),"original_gear":digest(gear),"stock_crates":crate_count,"stock_floats":float_count,"cart_pose":digest(cart.transform),"terrain":digest(w._land.mesh.surface_get_arrays(0))}
	return existing
func measure_mesh(m:Mesh)->Dictionary:
	var triangles:=0;var deg:=0;var thin:=0;var back:=0;var vol:=0.;var wrong_material:=0
	for i in m.get_surface_count():
		var ar:=m.surface_get_arrays(i)
		var p:PackedVector3Array=ar[Mesh.ARRAY_VERTEX]
		var ns:PackedVector3Array=ar[Mesh.ARRAY_NORMAL]
		var ix:PackedInt32Array=ar[Mesh.ARRAY_INDEX]
		var mat:=m.surface_get_material(i)
		if mat is ShaderMaterial:
			if (mat as ShaderMaterial).shader!=Work.SURFACE:wrong_material+=1
		elif mat is StandardMaterial3D:
			if not (mat as StandardMaterial3D).refraction_enabled:wrong_material+=1
		else:wrong_material+=1
		for k in range(0,ix.size(),3):
			var a:=ix[k];var b:=ix[k+1];var c:=ix[k+2];var n:Vector3=(p[c]-p[a]).cross(p[b]-p[a])
			var ns3:=ns[a]+ns[b]+ns[c]
			if n.length_squared()<1.e-19:deg+=1
			elif n.dot(ns3)<-n.length()*.014:back+=1
			if not p[a].is_finite() or not ns[a].is_finite():thin+=1
			vol+=p[a].dot(p[c].cross(p[b]))/6.
			triangles+=1
	return {"tris":triangles,"deg":deg,"nonfinite":thin,"back_normals":back,"positive_volume":vol>0.,"wrong_material":wrong_material}
func inspection(node:Node3D,world:Node3D)->Dictionary:
	var by:Dictionary=Work.layout();var sum:=0;var shells:={};var footprints:Array=[];var min_y:=INF;var origins:=0
	var apron:MeshInstance3D=node.get_parent();var oldgear:Array=[]
	for mesh:MeshInstance3D in world.find_children("DockNetHeap_*","MeshInstance3D",true,false):
		for entry:Dictionary in mesh.get_meta("source_crates"):
			var loc:Vector3=entry.pose.origin
			if int(entry.level)==0:oldgear.append(Rect2(loc.x-.38,loc.z-.27,.76,.54))
		var s:Vector3=mesh.get_meta("source_net_size");var n:Vector3=mesh.position
		oldgear.append(Rect2(n.x-s.x*.57,n.z-s.z*.57,s.x*1.14,s.z*1.14))
	var axle:=world.find_child("SolbaramIceCart",true,false) as Node3D
	oldgear.append(Rect2(axle.position.x-.71,axle.position.z-.87,1.42,1.74))
	for x:float in [9.,13.2,17.4,21.6,25.8]:
		for z:float in [38.5,44.3]:oldgear.append(Rect2(x-.25,z-.25,.5,.5))
	for x:float in [7.8,14.8,24.8,33.8]:oldgear.append(Rect2(x-.47,35.3-.21,.94,.42))
	for part:String in by:
		var instance:=node.get_node_or_null(NodePath(part))
		ck(instance!=null,"imported instance "+part)
		if instance==null:continue
		var poses:Array=by[part]
		var mesh:Mesh;var guarded:=0
		if instance is MultiMeshInstance3D:
			mesh=instance.multimesh.mesh
			ck(instance.multimesh.instance_count==poses.size(),"instanced count "+part)
		else:mesh=instance.mesh;ck(poses.size()==1,"single count "+part)
		var stats:=measure_mesh(mesh);shells[part]=stats
		ck(stats.deg==0 and stats.nonfinite==0 and stats.positive_volume and stats.wrong_material==0 and stats.back_normals==0,"triangle/normal/material "+part+" "+str(stats))
		sum+=int(stats.tris)*poses.size()
		for pose:Transform3D in poses:
			var bb:=pose*mesh.get_aabb()
			var foot:=Rect2(bb.position.x,bb.position.z,bb.size.x,bb.size.z)
			footprints.append(foot)
			min_y=minf(min_y,bb.position.y)
			ck(foot.position.x>=-2. and foot.end.x<=42. and foot.position.y>=34. and foot.end.y<=42.,"within actual paved apron "+part)
			ck(bb.position.y>=1.294,"under floor "+part)
			if absf(pose.origin.y-1.30)<.006:
				origins+=1;ck(absf(bb.position.y-1.30)<.017,"deck contact gap "+part+" "+str(bb.position.y))
			for stock:Rect2 in oldgear:
				if foot.intersects(stock):guarded+=1
		ck(guarded==0,"overlaps stock working gear or columns "+part+" "+str(guarded))
	ck(sum<600000 and sum>20000,"triangle budget")
	var outside:=0;var corridor_points:=0
	# Continuous 64 cm diameter travel envelopes for the public cross-apron aisle
	# and entry approaches. These protect against a visual ghost, not just physics.
	var routes:Array=[[Vector2(2.60,39.19),Vector2(40.00,39.19)],[Vector2(2.60,34.15),Vector2(2.60,41.80)],[Vector2(40.00,34.15),Vector2(40.,41.80)]]
	for route:Array in routes:
		var a:Vector2=route[0];var b:Vector2=route[1];var n:=ceili(a.distance_to(b)/.04)
		for k in n+1:
			var p:=a.lerp(b,float(k)/n)
			for rect:Rect2 in footprints:
				if rect.grow(.32).has_point(p):outside+=1
			corridor_points+=1
	ck(outside==0,"visual encroachment on capsule aisle "+str(outside))
	ck(node.find_children("*","CollisionObject3D",true,false).is_empty(),"no new physics")
	return {"instances":footprints.size(),"mesh_profiles":shells.size(),"base_triangles":sum,"min_y":min_y,"grounded_instances":origins,"protected_route_points":corridor_points,"route_violations":outside,"profiles":shells}
func run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()<2:printerr("args: baseline|candidate JSON");quit(2);return
	var w=Catalog.create("estuary_breakwater")
	w.scanned=true;w._learn_look();w.enable_private_construction_rng();w.motion_rng.seed=830121
	w.process_mode=Node.PROCESS_MODE_DISABLED
	var t:=Time.get_ticks_msec()
	w.make();root.add_child(w)
	await physics_frame;await physics_frame
	var snap:=sample(w)
	var node:=w.find_child("QuayWorkPockets",true,false) as Node3D
	var len_ms:=Time.get_ticks_msec()-t
	print("QUAY_WORK_MAP ",args[0]," ",JSON.stringify(snap)," ms=",len_ms)
	if args[0]=="baseline":
		ck(node==null,"baseline is pristine");var f:=FileAccess.open(args[1],FileAccess.WRITE);f.store_string(JSON.stringify(snap));f.close()
	else:
		var base:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(args[1]))
		for k in snap:ck(base[k]==snap[k],"original changed: "+str(k))
		ck(node!=null,"new model branch ran in actual scanned map")
		if node!=null:
			var result:=inspection(node,w)
			print("QUAY_WORK_DETAIL ",JSON.stringify(result))
	print("QUAY_WORK_RESULT checks=",checks," failures=",failures)
	w.free()
	quit(0 if failures==0 else 1)
