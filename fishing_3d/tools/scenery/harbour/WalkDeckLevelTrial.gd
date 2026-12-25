extends SceneTree
const H=preload('res://maps/photoreal/Harbour.gd')
const M=preload('res://assets/AquariumMeshes.gd')
var checks:=0
var fail:=0
func _initialize():run.call_deferred()
func ck(ok:bool,msg:String):
	checks+=1
	if not ok:
		fail+=1
		if fail<30:printerr(msg)
func dh(v:Variant)->String:
	var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256);h.update(var_to_bytes(v));return h.finish().hex_encode()
func run():
	var args:=OS.get_cmdline_user_args();var base:bool=args[0]=='base'
	var w=load('res://maps/MapCatalog.gd').create('estuary_breakwater')
	w.add_child(w.sun);w.add_child(w.reflection);w.reflection.add_child(w.mirror)
	w.scanned=true;w._learn_look();w._made=true;w.enable_private_construction_rng();w._seed_construction(31337)
	w.set_wind(Vector2(-.6,.8),.75)
	preload('res://assets/Props.gd').bind_place(w)
	w.terrain();root.add_child(w);await physics_frame;await physics_frame
	w.process_mode=Node.PROCESS_MODE_DISABLED
	w.breakwater()
	preload('res://assets/Props.gd').release()
	var coll:Array=[]
	for n in w.find_children('*','CollisionShape3D',true,false):
		coll.append([n.global_transform,n.shape.get_class(),n.shape.size if n.shape is BoxShape3D else null])
	var grid:Array=[]
	for x in range(-3,5):
		for z in range(-59,36):grid.append([w.drawn_height(x,z),w.cast_blocked(Vector3(x,0,z))])
	var snap:Dictionary={'colliders':coll.size(),'physics':dh(coll),'grid':dh(grid),'rng':str(w._construction_rng.state),'motion':str(w.motion_rng.state),'terrain':dh(w._land.mesh.surface_get_arrays(0))}
	print('WALK_DECK_SNAPSHOT ',snap)
	var report:Dictionary={'blocks':[],'fillers':[]};var t:=M.surface()
	if base:
		H.cast(t,Vector3(.42,1.70,0),4.62,.312,-58.,34.60,3.75,12,.018,true,report)
	else:
		H.cast(t,Vector3(.42,1.70,0),4.62,.312,-58.,34.60,3.75,12,.018,true,report,2.0)
	var dims:Array=[]
	for b in report.blocks:dims.append([b.start,b.nominal,b.size,b.pose.origin.x,b.pose.origin.z])
	snap['block_dims']=dh(dims);snap['block_rng']=str(report.rng_state)
	var mesh:=M.finish(t)
	var lo:=INF;var hi:=-INF
	for b in report.blocks:
		var tf:Transform3D=b.pose;var sz:Vector3=b.size
		for s:float in [-1.,1.]:
			var y:float=(tf*Vector3(s*sz.x*.5,sz.y*.5,0.)).y
			lo=minf(lo,y);hi=maxf(hi,y)
			if not base:ck(absf(y-2.)<.000002,'block walk top not flat 2m')
	print('WALK_DECK_TOP ',lo,'..',hi,' blocks=',report.blocks.size(),' block_rng=',report.rng_state)
	if base:
		var out:=FileAccess.open(args[1],FileAccess.WRITE);out.store_string(JSON.stringify(snap));out.close()
	else:
		var old:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(args[1]))
		for key:String in snap:ck(old[key]==snap[key],'baseline invariant '+key)
		var live:MeshInstance3D=w.get_node('SolbaramWalkDeck')
		ck(live.mesh.get_faces()==mesh.get_faces(),'actual map deck geometry differs')
		var bounds:=mesh.get_aabb();ck(absf(bounds.end.y-2.)<.000002,'actual mesh max not collider plane')
		var faces:=mesh.get_faces()
		var sample_count:=0
		for b in report.blocks:
			var tf:Transform3D=b.pose;var size:Vector3=b.size
			for x:float in [-size.x*.40,0.,size.x*.40]:
				for z:float in [-size.z*.33,0.,size.z*.33]:
					var p:=tf*Vector3(x,0.,z);var high:=-INF
					for i in range(0,faces.size(),3):
						var q=Geometry3D.ray_intersects_triangle(Vector3(p.x,3.,p.z),Vector3.DOWN,faces[i],faces[i+1],faces[i+2])
						if q!=null:high=maxf(high,q.y)
					ck(absf(high-2.)<.000002,'actual downward deck hit not 2m')
					sample_count+=1
		for filler in report.fillers:ck(filler.ok and filler.center.y+filler.size.y*.5<2.,'joint backing must be recessed below walk top')
		print('WALK_DECK checks=',checks,' fail=',fail,' actual downward rays=',sample_count,' mesh_tris=',faces.size()/3)
	w.queue_free();await process_frame;quit(1 if fail else 0)
