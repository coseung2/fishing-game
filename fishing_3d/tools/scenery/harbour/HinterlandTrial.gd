extends SceneTree
## Compare the actual scanned map on two revisions. Triangle/draw estimates are
## cull/LOD submissions for the changed layer, not GPU or PresentMon timings.
const CATALOG = preload("res://maps/MapCatalog.gd")
const VIEWS := "res://tools/scenery/look/views/estuary_breakwater.json"
var cache := {}
var fails := 0
var checks := 0
func _initialize(): run.call_deferred()
func ck(value: bool, label: String) -> void:
	checks += 1
	if not value:
		fails += 1
		if fails < 30: printerr("HINTERLAND_FAIL ", label)
func digest(v: Variant) -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(var_to_bytes(v))
	return h.finish().hex_encode()
func mesh_info(mesh: Mesh) -> Vector2i:
	if cache.has(mesh): return cache[mesh]
	var info := Vector2i()
	for s in mesh.get_surface_count():
		var count: int
		if mesh is ArrayMesh:
			if mesh.surface_get_primitive_type(s)!=Mesh.PRIMITIVE_TRIANGLES: continue
			count=mesh.surface_get_array_index_len(s)
			if count==0: count=mesh.surface_get_array_len(s)
		else:
			var a:=mesh.surface_get_arrays(s)
			if a.size()!=Mesh.ARRAY_MAX: continue
			count=a[Mesh.ARRAY_INDEX].size() if a[Mesh.ARRAY_INDEX]!=null else a[Mesh.ARRAY_VERTEX].size()
		info+=Vector2i(count/3,1)
	cache[mesh]=info
	return info
func surfaces(n: GeometryInstance3D) -> Vector2i:
	if n is MeshInstance3D and n.mesh: return mesh_info(n.mesh)
	if n is MultiMeshInstance3D and n.multimesh and n.multimesh.mesh:
		var info:=mesh_info(n.multimesh.mesh)
		var ct:int=n.multimesh.instance_count
		if n.multimesh.visible_instance_count>=0: ct=mini(ct,n.multimesh.visible_instance_count)
		info.x*=ct
		return info
	return Vector2i()
func world_bounds(n: GeometryInstance3D) -> AABB:
	if n is MultiMeshInstance3D and n.has_meta(&"laid"):
		var poses:Variant=n.get_meta(&"laid")
		if poses is Array and not poses.is_empty() and poses[0] is Transform3D:
			var box:AABB=n.multimesh.mesh.get_aabb()
			var bounds:AABB=poses[0]*box
			for k in range(1,poses.size()): bounds=bounds.merge(poses[k]*box)
			return n.global_transform*bounds
	return n.global_transform*n.get_aabb()
func in_view(bounds:AABB, inverse:Transform3D)->bool:
	var all:=0
	var ty:=tan(deg_to_rad(35.0))
	for i in 8:
		var p:=inverse*bounds.get_endpoint(i)
		var d:=-p.z
		if d>=.05: all|=1
		if d<=420.: all|=2
		if p.x>=-d*ty*16./9.: all|=4
		if p.x<=d*ty*16./9.: all|=8
		if p.y>=-d*ty: all|=16
		if p.y<=d*ty: all|=32
	return all==63
func submit(nodes:Array, tf:Transform3D, mask:int)->Vector2i:
	var result:=Vector2i.ZERO
	var inv:=tf.affine_inverse()
	for rec:Array in nodes:
		var n:GeometryInstance3D=rec[0]
		if n.layers&mask==0 or n.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY: continue
		var b:AABB=rec[1]
		var d:=tf.origin.distance_to(b.get_center())
		if n.visibility_range_begin>0. and d<n.visibility_range_begin: continue
		if n.visibility_range_end>0. and d>=n.visibility_range_end: continue
		if in_view(b,inv): result+=rec[2]
	return result
func safety(w)->Dictionary:
	var phys:=[]
	for n:CollisionShape3D in w.find_children("*","CollisionShape3D",true,false):
		var s:Shape3D=n.shape
		var props:=[]
		for q in s.get_property_list():
			var key:String=q.name
			if not (int(q.usage)&PROPERTY_USAGE_STORAGE) or key in ["script","resource_name","resource_path","resource_local_to_scene","resource_scene_unique_id"]: continue
			props.append([key,s.get(key)])
		phys.append([n.global_transform,s.get_class(),digest(props),n.disabled])
	var contract:=PackedFloat32Array()
	for z in range(-100,101,2):
		for x in range(-100,101,2):
			contract.append_array(PackedFloat32Array([w.height(x,z),w.drawn_height(x,z),w.shore(x,z),float(w.cast_blocked(Vector3(x,0,z)))]))
	var rays:=[]
	var space:PhysicsDirectSpaceState3D=w.get_world_3d().direct_space_state
	for z in range(-98,100,6):
		for x in range(-98,100,6):
			var hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x,115,z),Vector3(x,-25,z)))
			rays.append([hit.position,hit.normal] if not hit.is_empty() else [])
	return {"colliders":phys.size(),"phys":digest(phys),"cells":contract.size()/4,"fishing_ground":digest(contract),"ray_count":rays.size(),"physical_rays":digest(rays),"spawn_wade":digest([w.spawn(),w.reset_point(),w.wade,w.walk_radius,w.species_weights()]),"private_rng":str(w._construction_rng.state),"motion_rng":str(w.motion_rng.state),"lots":digest(w._lots)}
func feature_geometry(w)->void:
	var counts:={"shrub":0,"grass":0}
	for n:MultiMeshInstance3D in w.find_children("Hinterland_*","MultiMeshInstance3D",true,false):
		if n.visibility_range_begin!=0.:continue
		var name_:String=n.name;var kind:=name_.get_slice("_",1)
		if not counts.has(kind):continue
		var mesh:Mesh=n.multimesh.mesh;var b:=mesh.get_aabb()
		ck(mesh_info(mesh).x>1000 and b.size.x>.1 and b.size.y>.05 and b.size.z>.1,"full three-dimensional near GLB "+name_)
		var skin:=n.material_override as ShaderMaterial
		ck(skin!=null and skin.get_shader_parameter("colour")!=null and skin.get_shader_parameter("relief")!=null,"existing CC0 leaf colour/normal bound")
		for local:Transform3D in n.get_meta(&"laid"):
			var t:Transform3D=n.global_transform*local
			var h:float=b.size.y*t.basis.get_scale().y
			var delta:float=t.origin.y+b.position.y*t.basis.get_scale().y-w.drawn_height(t.origin.x,t.origin.z)
			ck(absf(delta+.018)<.001 and not w._built_on(t.origin.x,t.origin.z),"scan foot embedded on actual terrain outside yard")
			ck((h>=1.039 and h<=2.821) if kind=="shrub" else (h>=.229 and h<=.531),"target height")
			counts[kind]+=1
	for c in counts:ck(counts[c]==w.get_meta("hinterland_report")[c+"s" if c=="shrub" else c],"mapped plants "+c)
	for id:String in ["ContourLane","RetainingWall","Coping","DistributionPoles","Crossarms","Insulators","Conductors"]:
		var node:=w.get_node("Hinterland_"+id) as MeshInstance3D
		ck(node!=null and surfaces(node).x>0,"real geometry "+id)
		var a:=node.mesh.get_faces()
		for k in range(0,a.size(),3):
			ck(a[k].is_finite() and (a[k+1]-a[k]).cross(a[k+2]-a[k]).length_squared()>1.e-15,"nondegenerate utility surface")
	# The combined road shell is closed and has opposite winding at all joins.
	var edges:={}
	for id:String in ["ContourLane","RetainingWall"]:
		var node:=w.get_node("Hinterland_"+id) as MeshInstance3D
		var a:=node.mesh.get_faces()
		for k in range(0,a.size(),3):
			for j in 3:
				var a1:=Vector3i((a[k+j]*10000.).round())
				var a2:=Vector3i((a[k+(j+1)%3]*10000.).round())
				var s1:=str(a1);var s2:=str(a2)
				var key:=s1+"|"+s2 if s1<s2 else s2+"|"+s1
				var e:Vector2i=edges.get(key,Vector2i.ZERO)
				edges[key]=e+Vector2i(1,1 if s1<s2 else -1)
	for edge in edges.values():ck(edge==Vector2i(2,0),"manifold road edge")
func run():
	var args:=OS.get_cmdline_user_args()
	if args.size()<2: printerr("++ baseline|candidate snapshot.json");quit(2);return
	var w=CATALOG.create("estuary_breakwater")
	w.scanned=true
	w.process_mode=Node.PROCESS_MODE_DISABLED
	root.add_child(w)
	await physics_frame
	await physics_frame
	var inv:=safety(w)
	var rows:=[0,0,0,0,0]
	for lot:Rect2 in w._lots:
		var row:=clampi(roundi((lot.get_center().y-48.5)/9.4),0,4)
		rows[row]+=1
	ck(rows==[4,5,5,4,2],"unchanged 20 houses; rear six")
	var map_stored:=Vector2i.ZERO
	var changed:=[]
	for n:GeometryInstance3D in w.find_children("*","GeometryInstance3D",true,false):
		if not n.is_visible_in_tree():continue
		var info:=surfaces(n)
		map_stored+=info
		if String(n.name).begins_with("ScanTree") or String(n.name).begins_with("Hinterland_"):
			changed.append([n,world_bounds(n),info])
	var views:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(VIEWS))
	var out:={}
	for id:String in views:
		var v:Array=views[id]
		var at:=Vector3(v[0][0],v[0][1],v[0][2])
		var angles:=Vector3(v[1][0],v[1][1],v[1][2])*PI/180.
		var eye:=Transform3D(Basis.from_euler(angles),at)
		var mirrored:=Transform3D(Basis.looking_at((-eye.basis.z).bounce(Vector3.UP),Vector3.UP),at*Vector3(1,-1,1))
		var main:=submit(changed,eye,(1<<20)-1)
		var refl:=submit(changed,mirrored,1)
		out[id]=[main.x,main.y,refl.x,refl.y]
	var report:={"invariants":inv,"house_rows":rows,"scene_stored":[map_stored.x,map_stored.y],"changed_layer_views":out,"feature":w.get_meta("hinterland_report",{})}
	if args[0]=="baseline":
		var f:=FileAccess.open(args[1],FileAccess.WRITE);f.store_string(JSON.stringify(report,"\t")+"\n");f.close()
	else:
		var old:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(args[1]))
		for key in inv:ck(str(old.invariants[key])==str(inv[key]) if inv[key] is String else int(old.invariants[key])==int(inv[key]),"unchanged "+key)
		ck(old.scene_stored[0]>=map_stored.x,"whole-map stored instance tris did not grow")
		feature_geometry(w)
		var evidence:Dictionary=report.feature
		ck(int(evidence.get("houses_reused",0))==6 and int(evidence.get("poles",0))==4,"six original rear houses and connected utility line")
		ck(int(evidence.get("shrubs",0))>0 and int(evidence.get("grass",0))>0,"site-specific understory")
		ck(float(evidence.get("lane_nearest",0.))>w.walk_radius,"road structures outside walk radius")
		for id in out:ck(out[id][0]+out[id][2]<=old.changed_layer_views[id][0]+old.changed_layer_views[id][2],"combined submission triangle budget "+str(id))
		if args.size()>2:
			var f:=FileAccess.open(args[2],FileAccess.WRITE);f.store_string(JSON.stringify(report,"\t")+"\n");f.close()
	print("HINTERLAND_AUDIT ",JSON.stringify(report)," checks=",checks," failed=",fails)
	w.free()
	quit(1 if fails else 0)
