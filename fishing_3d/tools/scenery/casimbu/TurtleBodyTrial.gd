extends SceneTree
const Turtle=preload("res://maps/photoreal/CasimbuTurtleBody.gd")
var checks:=0
var failures:=0
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("TURTLE_FAIL ",msg)
func _initialize()->void:
	var meshes:=Turtle.geometry()
	var required:=["carapace","plastron","head_neck","fore_left","fore_right","hind_left","hind_right","tail"]
	for name in required:ck(meshes.has(name),"actual component "+name)
	var summary:={}
	for name in meshes:
		var m:ArrayMesh=meshes[name]
		var a:=m.surface_get_arrays(0)
		var p:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
		var normals:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
		var idx:PackedInt32Array=a[Mesh.ARRAY_INDEX]
		var volume:=0.0;var deg:=0;var opposite:=0;var edges:Dictionary={}
		for i in range(0,idx.size(),3):
			var v0:=p[idx[i]];var v1:=p[idx[i+1]];var v2:=p[idx[i+2]]
			var geo:Vector3=(v2-v0).cross(v1-v0)
			volume-=v0.dot(v1.cross(v2))/6.
			if geo.length_squared()<1.e-15:deg+=1
			if geo.dot(normals[idx[i]]+normals[idx[i+1]]+normals[idx[i+2]])<-.00000001:opposite+=1
			for e in [[v0,v1],[v1,v2],[v2,v0]]:
				var x:=str(Vector3i((Vector3(e[0])*1.e7).round()));var y:=str(Vector3i((Vector3(e[1])*1.e7).round()))
				var k:=x+"|"+y if x<y else y+"|"+x
				edges[k]=edges.get(k,0)+1
		var bad_edges:=0
		for e in edges:
			if edges[e]!=2:bad_edges+=1
		ck(volume>0.,name+" positive signed volume")
		ck(deg==0,name+" nondegenerate")
		ck(bad_edges==0,name+" closed manifold")
		ck(opposite==0,name+" winding/normal")
		summary[name]={"triangles":idx.size()/3,"volume":volume,"bad_edges":bad_edges,"degenerate":deg,"opposing":opposite,"size":str(m.get_aabb().size)}
	var overall:AABB=meshes["carapace"].get_aabb()
	for part in meshes.values(): overall=overall.merge(part.get_aabb())
	ck(overall.size.z>=.35 and overall.size.z<=.45,"overall turtle length 35–45cm")
	ck(overall.size.x<=.35,"tucked limb span <=35cm")
	print("TURTLE_PROFILE extent=",overall.size)
	# Actual head scale shells must both enter the skin and remain visible,
	# not float beyond it. Probe the outward head boundary at each mark vertex.
	var head:Array=meshes["head_neck"].surface_get_arrays(0)
	var hp:PackedVector3Array=head[Mesh.ARRAY_VERTEX]
	var hi:PackedInt32Array=head[Mesh.ARRAY_INDEX]
	for side:float in [-1.,1.]:
		var mark:ArrayMesh=meshes["head_mark_left" if side<0. else "head_mark_right"]
		var mp:PackedVector3Array=mark.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var embedded:=0;var exposed:=0;var missed:=0;var high_gap:=0.
		for v in mp:
			var bound:float=-INF
			for i in range(0,hi.size(),3):
				var hit=Geometry3D.ray_intersects_triangle(Vector3(side,v.y,v.z),Vector3(-side,0,0),hp[hi[i]],hp[hi[i+1]],hp[hi[i+2]])
				if hit!=null:bound=maxf(bound,hit.x*side)
			if not is_finite(bound):missed+=1;continue
			var gap:=v.x*side-bound
			if gap<=0.:embedded+=1
			else:exposed+=1;high_gap=maxf(high_gap,gap)
		ck(embedded>0 and exposed>0 and missed==0 and high_gap<.008,"head scale attached and visible")
		print("TURTLE_MARK side=",side," embedded=",embedded," exposed=",exposed," max_gap=",high_gap)
	var shell:ArrayMesh=meshes["carapace"]
	var b:=shell.get_aabb()
	ck(b.size.z>=.30 and b.size.z<=.40,"actual shell length")
	ck(absf(b.size.y/b.size.z-.35)<.005,"actual shell height/length")
	var pl:ArrayMesh=meshes["plastron"]
	ck(absf(pl.get_aabb().position.y)<.001,"actual plastron belly bottom")
	print("TURTLE_BODY_TRIAL checks=",checks," failures=",failures," shell=",b.size," ratio=",b.size.y/b.size.z)
	print("TURTLE_BODY_JSON ",JSON.stringify({"checks":checks,"failures":failures,"shell_length_m":b.size.z,"shell_height_m":b.size.y,"ratio":b.size.y/b.size.z,"meshes":summary}))
	quit(1 if failures else 0)
