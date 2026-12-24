extends SceneTree
## Actual original section loft + strake, all six numbered vessel styles.
## Each sample is from a viewing ray to the complete Label3D glyph envelope.
const Hull=preload("res://maps/photoreal/harbour/HarbourFishingHull.gd")
const T=preload("res://maps/photoreal/Timber.gd")
const M=preload("res://assets/AquariumMeshes.gd")
var failures:=0
func _initialize():run.call_deferred()
func mesh_node(owner:Node3D,mesh:Mesh,id:String)->void:
	var m:=MeshInstance3D.new();m.name=id;m.mesh=mesh;owner.add_child(m)
func probe(label:Label3D,faces:PackedVector3Array)->Dictionary:
	var aabb:=label.get_aabb()
	var tf:=label.transform
	var inverse:=tf.affine_inverse()
	var local:=PackedVector3Array()
	# Broad phase against all swept sightlines; no coordinate/camera filter in production.
	for i in range(0,faces.size(),3):
		var a:=inverse*faces[i];var b:=inverse*faces[i+1];var c:=inverse*faces[i+2]
		var box:=AABB(a,Vector3.ZERO).expand(b).expand(c)
		if box.intersects(AABB(aabb.position-Vector3(.45,.45,.15),aabb.size+Vector3(.9,.9,.6))):
			local.append_array(PackedVector3Array([a,b,c]))
	var intersections:=0;var count:=0;var closest:=INF;var furthest:=0.
	for sight:Vector3 in [Vector3(0,0,1),Vector3(.55,0,1),Vector3(-.55,0,1),Vector3(0,.40,1),Vector3(0,-.40,1)]:
		sight=sight.normalized()
		for iy in 9:
			for ix in 33:
				var p:=Vector3(aabb.position.x+aabb.size.x*(ix+.5)/33.,aabb.position.y+aabb.size.y*(iy+.5)/9.,0)
				var start:=p+sight*.45;var end:=p-sight*.15
				var best:=INF
				for i in range(0,local.size(),3):
					var hit=Geometry3D.segment_intersects_triangle(start,end,local[i],local[i+1],local[i+2])
					if hit!=null:best=minf(best,(start-hit).dot(sight))
				count+=1
				if best<.45-.001:intersections+=1
				if is_finite(best):
					closest=minf(closest,best-.45)
					furthest=maxf(furthest,best-.45)
	return {"count":count,"blocked":intersections,"min_clear":closest,"max_clear":furthest}
func run():
	var old:bool=OS.get_cmdline_user_args().has("baseline")
	var total:=0;var blocked:=0;var min_clear:=INF
	for seed:int in [70,71,72,73,74,75]:
		var boat:=Node3D.new();root.add_child(boat)
		var rng:=RandomNumberGenerator.new();rng.seed=seed
		var length:=rng.randf_range(8.6,10.2);var beam:=length*.30;var style:=Hull.style(seed)
		var model:=Hull.shell(length,beam,style)
		var faces:=PackedVector3Array()
		for key:String in ["outer","inner","deck","cap"]:
			mesh_node(boat,model[key],key);faces.append_array(model[key].get_faces())
		# Same physical strake construction as Harbour.boat().
		var strake:=M.surface();var outer_rows:=Hull.rows(length,beam,style,40)
		for s:float in [-1.,1.]:
			var path:=PackedVector3Array()
			for j in range(1,41):
				var row:Array=outer_rows[j];var p:Vector3=row[0] if s<0. else row[-1]
				p.y-=.06;path.append(p)
			T.pole(strake,path,.060,.060,1,8,.0)
		var rubbing:=M.finish(strake);mesh_node(boat,rubbing,"PhysicalStrake")
		faces.append_array(rubbing.get_faces())
		Hull.registration(boat,length,beam,style,seed)
		await process_frame
		for label:Label3D in boat.find_children("*","Label3D",true,false):
			var result:=probe(label,faces)
			print("REGISTRATION ",seed," ",label.name," ",result)
			total+=result.count;blocked+=result.blocked;min_clear=minf(min_clear,result.min_clear)
			if not old and (result.blocked!=0 or result.min_clear<.001 or result.max_clear>.045):failures+=1
			if old and result.blocked==0:failures+=1
			if label.no_depth_test or label.double_sided or label.get_aabb().size.x<=0.:failures+=1
		boat.queue_free();await process_frame
	print("REGISTRATION_TRIAL samples=",total," blocked=",blocked," min_clear=",min_clear," failures=",failures)
	quit(1 if failures else 0)
