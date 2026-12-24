extends SceneTree
const I=preload("res://maps/photoreal/JejuOffshoreIslands.gd")
class DummyWorld extends Node3D:
	func windy(m:ShaderMaterial)->ShaderMaterial:return m
var fails:=0
var total:=0
func need(ok:bool,why:String)->void:
	total+=1
	if not ok:
		fails+=1
		printerr(why)
func topology(mesh:Mesh,name:String)->Dictionary:
	var volume:=0.0
	var edges:Dictionary={}
	var degenerate:=0
	var backward:=0
	var arrays:=mesh.surface_get_arrays(0)
	var v:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
	var indices:Variant=arrays[Mesh.ARRAY_INDEX]
	var sz:int=indices.size() if indices!=null else v.size()
	for t in range(0,sz,3):
		var ii: Array=[indices[t],indices[t+1],indices[t+2]] if indices!=null else [t,t+1,t+2]
		var a:Vector3=v[ii[0]]
		var b:Vector3=v[ii[1]]
		var c:Vector3=v[ii[2]]
		var n:Vector3=(c-a).cross(b-a)
		if n.length_squared()<1e-10:degenerate+=1
		if n.dot(normals[ii[0]]+normals[ii[1]]+normals[ii[2]])<=0.0:backward+=1
		volume+=a.dot(c.cross(b))/6.0
		for pair in [[a,b],[b,c],[c,a]]:
			var s:Array=[str(pair[0]),str(pair[1])]
			s.sort()
			var key:String=s[0]+"|"+s[1]
			edges[key]=edges.get(key,0)+1
	var open:=0
	for e in edges:
		if edges[e]!=2:open+=1
	need(degenerate==0,name+" degenerate %d"%degenerate)
	need(backward==0,name+" normals/winding %d"%backward)
	need(volume>0,name+" volume")
	need(open==0,name+" non-manifold edges %d"%open)
	return {"triangles":sz/3,"vertex_count":v.size(),"degenerate":degenerate,"backward":backward,"volume":volume,"nonmanifold":open}
func shore_crossings(rows:Array)->Array:
	var result:Array=[]
	for f in I.faces(rows):
		for e in 3:
			var a:Vector3=f[e]
			var b:Vector3=f[(e+1)%3]
			if (a.y>0.0)!=(b.y>0.0):
				result.append(a.lerp(b,-a.y/(b.y-a.y)))
	return result
func _project(p:Vector3,c:Vector3,b:Basis)->Variant:
	var q:=b.inverse()*(p-c)
	if q.z>=-.1:return null
	var k:=540.0/tan(deg_to_rad(35.0))
	return Vector2(960+q.x*k/-q.z,540-q.y*k/-q.z)
func _initialize()->void:
	call_deferred("_go")
func _go()->void:
	var world:=DummyWorld.new()
	root.add_child(world)
	var report:Dictionary={"islands":[],"views":{}}
	var combined:=0
	var actual_map:Node3D=null
	if OS.get_cmdline_user_args().has("actual-stand"):
		actual_map=load("res://maps/MapCatalog.gd").create("jeju_rocks")
		root.add_child(actual_map)
		report["projection_eye"]="actual map drawn_height + 1.62m"
	else:report["projection_eye"]="nominal JSON y; stand eye is approximate"
	var view_data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://tools/scenery/look/views/jeju_rocks.json"))
	for spec in I.ISLANDS:
		var at:Vector3=spec[0]
		var radius:float=spec[1]
		var high:float=spec[2]
		var seed:int=spec[3]
		var base:=I.baseline(radius,high,seed)
		var rows:=I.land_rows(radius,high,seed)
		var duplicate:=I.land_rows(radius,high,seed)
		need(rows==duplicate,"deterministic rows")
		var changed:=0
		var delta:=0.0
		var dry_delta:=0.0
		for j in range(I.RINGS+1):
			for k in I.ROUND:
				var old:Vector3=base[j][k]
				var now:Vector3=rows[j][k]
				var shift:=now.distance_to(old)
				if shift>0.00001:changed+=1
				delta=maxf(delta,shift)
				if I._s(j)>=.965 or old.y<2.8:need(old==now,"unaltered water edge")
				else:dry_delta=maxf(dry_delta,shift)
				need((old.y>0.0)==(now.y>0.0),"no water crossing")
		var original_crossings:=shore_crossings(base)
		var candidate_crossings:=shore_crossings(rows)
		need(original_crossings==candidate_crossings,"exact original sea-level crossing")
		var t0:=Time.get_ticks_msec()
		var group:=I.add(world,at,radius,high,seed)
		var generation_ms:=Time.get_ticks_msec()-t0
		var land:Mesh=group.get_node("FracturedRockCrown").mesh
		var top:=topology(land,"island")
		var stones:Node=group.get_node_or_null("DetachedTalus")
		var talus:Dictionary={}
		if stones!=null:
			talus=topology(stones.mesh,"talus")
			need((stones.mesh as Mesh).get_aabb().position.y>0.0,"talus not underwater")
		var roots:Array=group.get_meta("island_root_points")
		var tree_tri:int=group.get_meta("island_tree_triangles")
		need(roots.size()>=12,"crown has enough physical trees")
		var max_root_error:=0.0
		for entry in roots:
			var p:Vector3=entry[0]
			var q:Variant=I.support(rows,Vector2(p.x,p.z))
			need(q!=null,"root support")
			if q!=null:
				max_root_error=maxf(max_root_error,p.distance_to(q))
				need(p.distance_to(q)<.02,"root on exact triangle")
		need(tree_tri<=I.MAX_TREE_TRIANGLES,"tree budget")
		var tris:int=top.triangles+talus.get("triangles",0)+tree_tri
		combined+=tris
		need(group.get_child_count()<=4,"batch count")
		for child in group.get_children():
			need(child is GeometryInstance3D,"visual only node")
		report.islands.append({"seed":seed,"base":str(at),"radius":radius,"height_param":high,"changed_vertices":changed,"generation_ms":generation_ms,"sea_crossing_count":candidate_crossings.size(),"max_displacement":delta,"land":top,"talus":talus,"stones":group.get_meta("island_talus_stones"),"root_count":roots.size(),"max_root_error":max_root_error,"tree_triangles":tree_tri,"total_triangles":tris,"land_aabb":str(land.get_aabb())})
		for name in view_data:
			var v:Array=view_data[name]
			var cam:=Vector3(v[0][0],v[0][1],v[0][2])
			if actual_map!=null and v.size()>2:cam.y=actual_map.drawn_height(cam.x,cam.z)+1.62
			var b:=Basis.from_euler(Vector3(deg_to_rad(v[1][0]),deg_to_rad(v[1][1]),deg_to_rad(v[1][2])))
			var min2:=Vector2(INF,INF)
			var max2:=Vector2(-INF,-INF)
			var in_front:=0
			var base_min:=Vector2(INF,INF)
			var base_max:=Vector2(-INF,-INF)
			for row in base:
				for p:Vector3 in row:
					var q:Variant=_project(p+at,cam,b)
					if q==null:continue
					base_min=base_min.min(q)
					base_max=base_max.max(q)
			for row in rows:
				for p:Vector3 in row:
					var q:Variant=_project(p+at,cam,b)
					if q==null:continue
					in_front+=1
					min2=min2.min(q)
					max2=max2.max(q)
			var visible:=in_front>0 and max2.x>=0 and min2.x<=1920 and max2.y>=0 and min2.y<=1080
			if not report.views.has(name):report.views[name]=[]
			report.views[name].append({"seed":seed,"potential_visible":visible,"projected_bounds":str(Rect2(min2,max2-min2)) if in_front>0 else "behind camera","base_bounds":str(Rect2(base_min,base_max-base_min)) if is_finite(base_min.x) else "behind camera","eye_y":cam.y})
	need(combined<=110000,"combined triangles")
	report.combined_triangles=combined
	report.checks=total
	report.failures=fails
	print("OFFSHORE_REPORT "+JSON.stringify(report))
	world.queue_free()
	if actual_map!=null:actual_map.queue_free()
	await process_frame
	quit(1 if fails else 0)
