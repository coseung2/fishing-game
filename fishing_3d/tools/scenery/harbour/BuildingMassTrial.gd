extends SceneTree
var checks:=0
var fail:=0
func _initialize(): run.call_deferred()
func ck(p:bool,msg:String):
	checks+=1
	if not p:
		fail+=1
		if fail<20:printerr(msg)
func hash_value(v:Variant)->String:
	var h:=HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(var_to_bytes(v))
	return h.finish().hex_encode()
func run():
	var args:=OS.get_cmdline_user_args()
	var w=load('res://maps/MapCatalog.gd').create('estuary_breakwater')
	w.add_child(w.sun);w.add_child(w.reflection);w.reflection.add_child(w.mirror)
	w.scanned=true;w._learn_look();w._made=true;w.enable_private_construction_rng();w._seed_construction(31337)
	root.add_child(w)
	w.process_mode=Node.PROCESS_MODE_DISABLED
	w._hall()
	w._village_scan()
	var snap:Array=[]
	for n in w.find_children('*','CollisionShape3D',true,false):
		snap.append([n.global_transform,n.shape.size if n.shape is BoxShape3D else n.shape.get_class()])
	var result:Dictionary={'colliders':snap.size(),'physics':hash_value(snap),'rng':str(w._construction_rng.state),'motion':str(w.motion_rng.state)}
	print('ARCH_SNAPSHOT ',result)
	if args[0]=='baseline':
		var f:=FileAccess.open(args[1],FileAccess.WRITE)
		f.store_string(JSON.stringify(result));f.close()
	else:
		var old:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(args[1]))
		for k in result:ck(old[k]==result[k],'physical invariant '+k)
		var counts:Dictionary={}
		for n in w.get_children():
			if not n is MeshInstance3D or not str(n.name).begins_with('HarbourFacade_arch_'): continue
			var prefix:String=str(n.name).get_slice('_',2)
			var faces:PackedVector3Array=n.mesh.get_faces()
			ck(faces.size()>0 and faces.size()%3==0,'triangle arrays')
			counts[prefix]=counts.get(prefix,0)+faces.size()/3
			for i in range(0,faces.size(),3):
				var a:=faces[i];var b:=faces[i+1];var c:=faces[i+2]
				ck(a.is_finite() and b.is_finite() and c.is_finite() and (b-a).cross(c-a).length_squared()>1e-15,'valid triangle')
		for k:String in ['band','glass','curtain','lit','stain','tank']:ck(counts.has(k),'geometry group '+k)
		print('ARCH_GEOMETRY ',counts,' checks=',checks,' fail=',fail)
	w.queue_free()
	await process_frame
	quit(1 if fail else 0)
