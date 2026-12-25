extends SceneTree
## Solbaram exact-source rail fixture. No map/physics/rendering setup needed:
## the original rail construction and seam measurement use identical Timber
## inputs. Headless tests geometric contact and shader Resource only; RTX
## appearance and frame times remain separate gates.
const Weld:=preload("res://maps/photoreal/harbour/HarbourRailWeld.gd")
const Mesher:=preload("res://assets/AquariumMeshes.gd")
const RailShader:=preload("res://maps/photoreal/harbour/HarbourRailWear.gdshader")
var checks:=0
var failures:=0
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		failures+=1
		if failures<30:printerr("RAIL_WEAR_FAIL ",msg)
func _initialize()->void:
	run.call_deferred()
func _tri_distance(p:Vector3,a:Vector3,b:Vector3,c:Vector3)->float:
	var u:=b-a;var v:=c-a;var n:=u.cross(v)
	var n2:=n.length_squared()
	if n2>1.e-16:
		var proj:=p-n*n.dot(p-a)/n2
		var w:=proj-a
		var den:=u.dot(u)*v.dot(v)-u.dot(v)*u.dot(v)
		if absf(den)>1.e-16:
			var s:=(v.dot(v)*w.dot(u)-u.dot(v)*w.dot(v))/den
			var t:=(u.dot(u)*w.dot(v)-u.dot(v)*w.dot(u))/den
			if s>=0. and t>=0. and s+t<=1.:return p.distance_to(proj)
	return minf(p.distance_to(Geometry3D.get_closest_point_to_segment(p,a,b)),minf(p.distance_to(Geometry3D.get_closest_point_to_segment(p,b,c)),p.distance_to(Geometry3D.get_closest_point_to_segment(p,c,a))))
func _dist(p:Vector3,tri:PackedVector3Array)->float:
	var best:=INF
	for i in range(0,tri.size(),3):
		best=minf(best,_tri_distance(p,tri[i],tri[i+1],tri[i+2]))
	return best
func run()->void:
	var mat:=ShaderMaterial.new();mat.shader=RailShader
	var uniforms:={}
	for u in RailShader.get_shader_uniform_list():uniforms[str(u.name)]=true
	for key in ["rust_scan","normal_scan","arm_scan","pigment","deck_y","first_post_z"]:
		ck(uniforms.has(key),"existing shader parameter "+key)
		mat.get_shader_parameter(key)
	ck(uniforms.size()==6,"same six-parameter contract")
	var t0:=Time.get_ticks_msec()
	var d:Dictionary=Weld.geometry(2.,32.,-52.,true)
	var build_ms:=Time.get_ticks_msec()-t0
	ck(d.posts==34,"34 original posts")
	ck(d.joins.size()==102,"3 original contacts per post")
	ck(d.paths.size()==151,"deterministic curve count")
	for joint in d.joins:
		ck(joint.segments>0 and joint.length>0.,"actual intersection "+str(joint.z)+" "+str(joint.height))
	var mesh:ArrayMesh=d.mesh
	var ar:=mesh.surface_get_arrays(0)
	var ps:PackedVector3Array=ar[Mesh.ARRAY_VERTEX]
	var ns:PackedVector3Array=ar[Mesh.ARRAY_NORMAL]
	var ix:PackedInt32Array=ar[Mesh.ARRAY_INDEX]
	ck(ix.size()/3==d.triangles and d.triangles==52528,"exact triangle budget")
	var edges:={}
	var deg:=0;var rev:=0
	for i in range(0,ix.size(),3):
		var p:=ps[ix[i]];var q:=ps[ix[i+1]];var r:=ps[ix[i+2]]
		var geo:Vector3=(r-p).cross(q-p)
		if geo.length_squared()<1.e-19:deg+=1
		if geo.dot(ns[ix[i]]+ns[ix[i+1]]+ns[ix[i+2]])<-.000000001:rev+=1
		for pair in [[p,q],[q,r],[r,p]]:
			var x:=str(Vector3i((pair[0]*1.e7).round()));var y:=str(Vector3i((pair[1]*1.e7).round()))
			var key:=x+"|"+y if x<y else y+"|"+x
			edges[key]=edges.get(key,Vector2i.ZERO)+Vector2i(1,1 if x<y else -1)
	ck(deg==0,"nondegenerate mesh")
	ck(rev==0,"normal winding")
	var bad:=0
	for e in edges.values():
		if e!=Vector2i(2,0):bad+=1
		ck(e==Vector2i(2,0),"closed opposite-directed edge")
	# Every individual bead volume is measured in coordinates local to
	# the bead. A global origin at the opposite harbour end would lose
	# precision for a millimetre-sized closed solid in float32.
	var min_v:=INF;var total_v:=0.
	var max_post:=0.;var max_other:=0.;var max_mid:=0.;var samples:=0
	for item in d.paths:
		var st:=Mesher.surface()
		Weld._bead(st,item.path,item.closed)
		var m:=Mesher.finish(st)
		var a:=m.surface_get_arrays(0)
		var origin:Vector3=item.path[0]
		var p:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
		var indices:PackedInt32Array=a[Mesh.ARRAY_INDEX]
		var volume:=0.
		for i in range(0,indices.size(),3):
			volume-=(p[indices[i]]-origin).dot((p[indices[i+1]]-origin).cross(p[indices[i+2]]-origin))/6.
		ck(volume>0.,"individual positive volume "+str(item.z)+"/"+str(item.station))
		min_v=minf(min_v,volume);total_v+=volume
		var line:PackedVector3Array=Weld._resample(item.path,item.closed)
		for j in line.size():
			var post:=_dist(line[j],item.source_a);var other:=_dist(line[j],item.source_b)
			max_post=maxf(max_post,post);max_other=maxf(max_other,other)
			ck(post<.00015 and other<.00015,"measured intersection contact")
			samples+=1
			if j+1<line.size() or item.closed:
				var mid:=line[j].lerp(line[(j+1)%line.size()],.5)
				var gap:=maxf(_dist(mid,item.source_a),_dist(mid,item.source_b))
				max_mid=maxf(max_mid,gap)
				ck(gap<.0019,"bead chord remains within both metal surfaces")
	ck(samples==3283,"all fixture sample points")
	print("RAIL_WEAR_TRIAL ",JSON.stringify({"checks":checks,"failures":failures,"posts":d.posts,"joins":d.joins.size(),"paths":d.paths.size(),"triangles":ix.size()/3,"degenerate":deg,"reverse":rev,"bad_edges":bad,"samples":samples,"min_local_volume":min_v,"total_local_volume":total_v,"max_post_m":max_post,"max_other_m":max_other,"max_mid_m":max_mid,"build_ms":build_ms,"shader_uniforms":uniforms.size()}))
	quit(1 if failures else 0)
