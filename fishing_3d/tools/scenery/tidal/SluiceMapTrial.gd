extends SceneTree
## Run on the unmodified pinned checkout and candidate; supply -- --signature=/abs/output.json
## Use the actual catalog -> MapBase.make() -> TidalFlat.build() -> TidalWorks._sluice().
## A headless CPU comparison with the scanned construction path selected, NOT an RTX capture.
func _initialize() -> void:
	run.call_deferred()

func start_hash() -> HashingContext:
	var h:=HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	return h

func run() -> void:
	var map=preload('res://maps/MapCatalog.gd').create('tidal_flat')
	map.scanned=true
	map.enable_private_construction_rng()
	map.make()
	var sluice=map.find_child('TidalSluice',true,false)
	if sluice==null:
		printerr('No production sluice'); quit(1); return
	var col:=start_hash(); var geom:=start_hash(); var terrain:=start_hash(); var shots:=start_hash()
	var bodies:=0; var grid:=0; var batches:=0; var singles:=0; var poses:=0
	var stack: Array=[map]
	while not stack.is_empty():
		var n:Node=stack.pop_back()
		if n==sluice: continue
		for j in range(n.get_child_count()-1,-1,-1): stack.append(n.get_child(j))
		if n is CollisionShape3D and n.shape:
			var sh:Shape3D=n.shape
			var dims=[]
			for prop in ['size','radius','height','points','data','faces','length','map_width','map_depth']:
				if prop in sh: dims.append([prop,sh.get(prop)])
			col.update(var_to_bytes([sh.get_class(),map.within(n,map),dims,n.disabled,n.get_parent().collision_layer,n.get_parent().collision_mask]))
			bodies+=1
		elif n is MeshInstance3D and n.mesh:
			geom.update(var_to_bytes([map.within(n,map),n.mesh.get_aabb()]))
			singles+=1
		elif n is MultiMeshInstance3D and n.multimesh and n.multimesh.mesh:
			var mm:MultiMesh=n.multimesh
			geom.update(var_to_bytes([map.within(n,map),mm.mesh.get_aabb(),mm.instance_count]))
			# Headless dummy may return default transforms. This fingerprints submitted counts and readback only; never treat it as proof of per-instance pose values on GPU.
			for i in mm.instance_count:
				geom.update(var_to_bytes(mm.get_instance_transform(i))); poses+=1
			batches+=1
	for z in range(-149,39,2):
		for x in range(-65,66,2):
			var p:=Vector3(x,0,z)
			terrain.update(var_to_bytes([p,map.height(x,z),map.shore(x,z),map.drawn_height(x,z)]))
			shots.update(var_to_bytes([p,map.cast_blocked(p),map.height(x,z)<=-.12 and not map.cast_blocked(p)])); grid+=1
	var sig:Dictionary={'bodies':bodies,'grid':grid,'meshes_outside_gate':singles,'batches_outside_gate':batches,'instance_poses':poses,
		'collision_sha':col.finish().hex_encode(),'pose_bounds_sha':geom.finish().hex_encode(),'height_sha':terrain.finish().hex_encode(),'cast_sha':shots.finish().hex_encode(),
		'spawn':var_to_str(map.spawn()),'reset':var_to_str(map.reset_point()),'wade':map.wade,'walk_radius':map.walk_radius,
		'construction_rng':str(map._construction_rng.state),'motion_rng':str(map.motion_rng.state)}
	var path:=''
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with('--signature='): path=arg.trim_prefix('--signature=')
	if path!='':
		var f:=FileAccess.open(path,FileAccess.WRITE)
		if not f: printerr('Cannot write result to ',path);quit(1);return
		f.store_string(JSON.stringify(sig,'\t')+'\n');f.close()
	print('TIDAL_SLUICE_MAP ',JSON.stringify(sig))
	map.free(); quit(0 if bodies>0 and grid>6000 and singles>0 else 1)

