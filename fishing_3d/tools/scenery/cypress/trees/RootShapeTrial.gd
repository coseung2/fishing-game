extends SceneTree
## Actual imported/raw GLB root geometry; does not measure RTX image quality.
const R=preload("res://maps/photoreal/CypressRootShapes.gd")
const DIR="res://assets/photoreal/cypress/trees/"
var total:=0
var fails:=0
func ck(ok:bool,why:String)->void:
	total+=1
	if not ok:fails+=1;printerr(why)
func _initialize()->void:call_deferred("go")
func raw_model(id:String)->Node:
	# Godot GLTFDocument is also usable in an isolated headless project
	# without a full editor import. The exact source bytes must be hydrated.
	var doc:=GLTFDocument.new()
	var state:=GLTFState.new()
	if doc.append_from_file(DIR+id+".glb",state)!=OK:return null
	return doc.generate_scene(state)
func point_key(p:Vector3)->String:
	return "%d,%d,%d"%[roundi(p.x*1000000.0),roundi(p.y*1000000.0),roundi(p.z*1000000.0)]
func topology(a:Array,label:String,closed:=true)->Dictionary:
	var points:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var ns:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
	var idx:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	var volume:=0.0
	var faces:=0
	var degenerate:=0
	var reversed:=0
	var edges:Dictionary={}
	for i in range(0,idx.size(),3):
		var p:=points[idx[i]]
		var q:=points[idx[i+1]]
		var r:=points[idx[i+2]]
		var n:Vector3=(r-p).cross(q-p)
		if n.length_squared()<1e-14:degenerate+=1
		if n.dot(ns[idx[i]]+ns[idx[i+1]]+ns[idx[i+2]])<=0:reversed+=1
		volume+=p.dot(r.cross(q))/6.0
		faces+=1
		if closed:
			for pair in [[p,q],[q,r],[r,p]]:
				var keys:=[point_key(pair[0]),point_key(pair[1])]
				keys.sort()
				var key:String=keys[0]+"|"+keys[1]
				edges[key]=edges.get(key,0)+1
	var open:=0
	for k in edges:
		if edges[k]!=2:open+=1
	ck(degenerate==0,label+" degenerates "+str(degenerate))
	ck(reversed==0,label+" reverse normals "+str(reversed))
	if closed:
		ck(open==0,label+" open/welded "+str(open))
		ck(volume>0,label+" CW volume")
	return {"triangles":faces,"degenerate":degenerate,"reversed":reversed,"nonmanifold":open,"volume":volume}
func go()->void:
	var report:Dictionary={"boles":[],"knees":[]}
	for id in ["bald_fluted","bald_fork","water_oak"]:
		var scene:=raw_model(id)
		ck(scene!=null,"hydrated GLB "+id)
		if scene==null:continue
		for name in ["l0","l1","l2","l3","shade"]:
			var old:ArrayMesh=(scene.find_child(name,true,false) as MeshInstance3D).mesh
			var new:=R.tree(old,id)
			ck(new.get_surface_count()==old.get_surface_count(),"surface count")
			var max_base:=0.0
			var old_base:=0.0
			var count:=0
			for s in old.get_surface_count():
				var before:=old.surface_get_arrays(s)
				var after:=new.surface_get_arrays(s)
				ck(before[Mesh.ARRAY_INDEX]==after[Mesh.ARRAY_INDEX],"indices unchanged "+id+name)
				ck(before[Mesh.ARRAY_TEX_UV]==after[Mesh.ARRAY_TEX_UV],"UV unchanged")
				ck(before[Mesh.ARRAY_COLOR]==after[Mesh.ARRAY_COLOR],"colour unchanged")
				ck(new.surface_get_material(s)==old.surface_get_material(s),"material shared")
				if s>0 or id=="water_oak":
					ck(before[Mesh.ARRAY_VERTEX]==after[Mesh.ARRAY_VERTEX],"foliage/oak positions untouched")
					var a_n:PackedVector3Array=before[Mesh.ARRAY_NORMAL]
					var b_n:PackedVector3Array=after[Mesh.ARRAY_NORMAL]
					for k in a_n.size():ck(a_n[k].distance_to(b_n[k])<.001,"foliage/oak normal quantization")
					continue
				var src:PackedVector3Array=before[Mesh.ARRAY_VERTEX]
				var dst:PackedVector3Array=after[Mesh.ARRAY_VERTEX]
				var normals:PackedVector3Array=after[Mesh.ARRAY_NORMAL]
				for i in src.size():
					var a:=src[i]
					var b:=dst[i]
					ck(a.y==b.y,"all vertical seat levels unchanged")
					if a.y>=R.BOUND:ck(a==b and before[Mesh.ARRAY_NORMAL][i].distance_to(normals[i])<.001,"upper wood untouched")
					else:
						if a!=b:count+=1
						ck(Vector2(b.x,b.z).length()<=1.10001,"root whole footprint bounded (old base radius>1.5m)")
						ck(absf(normals[i].length()-1.0)<.001,"unit normal")
						if a.y<.5:
							max_base=maxf(max_base,Vector2(b.x,b.z).length())
							old_base=maxf(old_base,Vector2(a.x,a.z).length())
				ck(max_base<=1.111,"base diameter <=3m at 1.25 x 1.08")
				if name!="shade":
					var result:=topology(after,id+" "+name)
					result.merge({"id":id,"lod":name,"vertices_changed":count,"max_base_radius":max_base,"old_base_radius":old_base,"max_world_diameter":max_base*2.0*1.25*1.08})
					report.boles.append(result)
		scene.free()
	for i in R.VARIANTS:
		var hi:=R.knee(i,true)
		var lo:=R.knee(i,false)
		var near:=topology(hi.surface_get_arrays(0),"knee near "+str(i))
		var far:=topology(lo.surface_get_arrays(0),"knee far "+str(i))
		var box:=hi.get_aabb()
		ck(near.triangles>far.triangles,"LOD less")
		ck(box.end.y*.5-.10>=.1999 and box.end.y*1.4-.1<=1.001,"0.2–1m above bed across original scale")
		ck(box.position.y<=-.189,"below anchor seat")
		ck(box.size.x<.8 and box.size.z<.8,"compact original footprint")
		ck(hi.surface_get_arrays(0)[Mesh.ARRAY_TANGENT]!=null and lo.surface_get_arrays(0)[Mesh.ARRAY_TANGENT]!=null,"PBR tangent")
		report.knees.append({"variant":i,"near":near,"far":far,"above_bed_min":box.end.y*.5-.1,"above_bed_max":box.end.y*1.4-.1,"aabb":str(box)})
	var pos_:=Transform3D(Basis(Vector3.UP,.4),Vector3(2,-.25,7))
	var picked:=R.variant(pos_)
	ck(picked==R.variant(pos_) and picked>=0 and picked<R.VARIANTS,"stable per-pose variant")
	report.checks=total
	report.failures=fails
	print("ROOT_SHAPE_REPORT "+JSON.stringify(report))
	quit(1 if fails else 0)
