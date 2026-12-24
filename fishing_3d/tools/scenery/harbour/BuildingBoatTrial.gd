extends SceneTree
const H=preload('res://maps/photoreal/Harbour.gd')
const Timber=preload('res://maps/photoreal/Timber.gd')
const Mesher=preload('res://assets/AquariumMeshes.gd')
var checks:=0
var failures:=0
func _initialize():run.call_deferred()
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		failures+=1
		if failures<25:printerr(msg)
func pixel(p:Vector3,eye:Vector3,pitch:float,yaw:float)->Vector2:
	var q:=Basis.from_euler(Vector3(deg_to_rad(pitch),deg_to_rad(yaw),0.)).inverse()*(p-eye)
	if q.z>=-.1:return Vector2.INF
	var f:=tan(deg_to_rad(70.)*.5)
	return Vector2(960.+540.*q.x/(-q.z*f),540.-540.*q.y/(-q.z*f))
func _verts(mesh:Mesh)->PackedVector3Array:
	return mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
func _faces(mesh:Mesh)->Array:
	var ar:Array=mesh.surface_get_arrays(0)
	var v:PackedVector3Array=ar[Mesh.ARRAY_VERTEX]
	var ix:PackedInt32Array=ar[Mesh.ARRAY_INDEX] if ar[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()
	var out:Array=[]
	var ct:=ix.size() if not ix.is_empty() else v.size()
	for i in range(0,ct,3):
		out.append([v[ix[i] if not ix.is_empty() else i],v[ix[i+1] if not ix.is_empty() else i+1],v[ix[i+2] if not ix.is_empty() else i+2]])
	return out
func _key(p:Vector3)->String:return str(Vector3i((p*100000.).round()))
func _edge_key(a:Vector3,b:Vector3)->String:
	var x:=_key(a);var y:=_key(b)
	return x+'|'+y if x<y else y+'|'+x
func _edges(meshes:Array)->Dictionary:
	var out:={}
	for mesh:Mesh in meshes:
		for f:Array in _faces(mesh):
			for j in 3:
				var a:Vector3=f[j];var b:Vector3=f[(j+1)%3];var k:=_edge_key(a,b)
				var sign:=1 if _key(a)<_key(b) else -1
				out[k]=out.get(k,Vector2i.ZERO)+Vector2i(1,sign)
	return out
func run()->void:
	var w=load('res://maps/MapCatalog.gd').create('estuary_breakwater')
	w.add_child(w.sun);w.add_child(w.reflection);w.reflection.add_child(w.mirror)
	w.scanned=false;w.terrain();w._made=true;root.add_child(w)
	await physics_frame;await physics_frame
	w.process_mode=Node.PROCESS_MODE_DISABLED
	w.scanned=true;w._learn_look()
	var rng:int=w._construction_rng.state
	var land:=var_to_bytes(w._land.mesh.surface_get_arrays(0))
	var grid:Array=[]
	for x in range(-15,46):
		for z in range(-64,58):grid.append([w.drawn_height(x,z),w.cast_blocked(Vector3(x,0,z))])
	var b0:int=w.find_children('*','CollisionObject3D',true,false).size()
	var m0:int=w.motion_rng.state
	w._hall();w._village_scan()
	# Actual old source count/poses reproduced from untouched village RNG.
	var r:=RandomNumberGenerator.new();r.seed=9014
	var expected:=16 # original ten hall stilts and six utility poles
	var n:=0
	for row in 3:
		var x:float=-7.+row*3.
		while x<44.:
			var wi:=r.randf_range(6.,10.5);var d:=r.randf_range(6.,7.6)
			var at:=Vector3(x+wi*.5,0,49.+row*9.4+r.randf_range(-.8,.8))
			if at.x+wi*.5>46.:break
			var gable:=r.randf()<.42
			var storeys:=1 if gable else r.randi_range(2,3)
			r.randfn(0.,.03);expected+=1;n+=1
			x+=wi+r.randf_range(1.2,3.4)
	var b1:int=w.find_children('*','CollisionObject3D',true,false).size()
	check(b1-b0==expected,'actual hall/village collider count differs')
	check(rng==w._construction_rng.state and m0==w.motion_rng.state,'buildings used world RNG')
	var facade_tris:=0;var root_hits:=0;var berth_hits:=0;var signs:=0
	for node in w.get_children():
		if node is Label3D:
			if node.text!='솔바람항 수산물 위판장':signs+=1
		if not node is MeshInstance3D or not ['HarbourFacade_seal','HarbourFacade_shutter','HarbourFacade_pipe'].any(func(k):return String(node.name).begins_with(k)):continue
		for f:Array in _faces(node.mesh):
			facade_tris+=1
			var a:Vector3=f[0];var b:Vector3=f[1];var c:Vector3=f[2]
			check(a.is_finite() and b.is_finite() and c.is_finite() and (b-a).cross(c-a).length_squared()>1e-13,'new facade triangle degenerate')
			var p:Vector3=node.transform*((a+b+c)/3.)
			if Rect2(415,285,1065,275).has_point(pixel(p,Vector3(.6,3.62,18),-4.,-162.)):root_hits+=1
			if Rect2(0,530,1030,215).has_point(pixel(p,Vector3(14,3,37),-6.,-78.)):berth_hits+=1
	check(facade_tris>0 and signs>0,'missing real facade geometry or generic signs')
	print('BUILDINGS houses=',n,' collider_count=',b1-b0,' facade_detail_tris=',facade_tris,' root_roi_tri_centroids=',root_hits,' berth_roi_tri_centroids=',berth_hits,' generic_signs=',signs)
	var boats:Array=[];var end_edges:=0;var deck_triangles:=0;var cap_triangles:=0
	var trims:=['2f5f9e','b23a2e','2f8a6e','2f5f9e','c78a1b','2f5f9e']
	for i in 6:
		var seed_value:=70+i if i<5 else 79
		var local:=RandomNumberGenerator.new();local.seed=seed_value
		var long:=local.randf_range(8.6,10.2);var beam:=long*.3
		var sheer:=func(t:float)->float:return .72+.62*pow(1.-t,2.4)+.06*t
		var rows:=H._hull(long,beam,sheer,.06,99.)
		var old_skin:=Timber.skin(rows,false,true)
		var boat:=H.boat(w,trims[i],seed_value);boats.append(boat)
		var skin:MeshInstance3D=boat.get_node('HullOuter')
		var cap:MeshInstance3D=boat.get_node('HullBowTransom')
		var deck:MeshInstance3D=boat.get_node('HullSealedDeck')
		check(var_to_bytes(old_skin.surface_get_arrays(0))==var_to_bytes(skin.mesh.surface_get_arrays(0)),'original hull side geometry changed')
		var old_edges:=_edges([skin.mesh]);var closed_edges:=_edges([skin.mesh,cap.mesh])
		for j:int in [0,40]:
			for k in 12:
				var edge:=_edge_key(rows[j][k],rows[j][k+1])
				check(old_edges.get(edge)==Vector2i(1,0) or old_edges.get(edge)==Vector2i(1,1) or old_edges.get(edge)==Vector2i(1,-1),'old end not open')
				check(closed_edges.get(edge)==Vector2i(2,0),'new cap does not close actual hull edge')
				end_edges+=1
		for f:Array in _faces(deck.mesh):
			deck_triangles+=1
			var a:Vector3=f[0];var b:Vector3=f[1];var c:Vector3=f[2]
			check((c-a).cross(b-a).y>0.,'deck reversed or degenerate')
			for p:Vector3 in f:check(absf(p.y-.425)<.0001,'deck plane changed')
		for f:Array in _faces(cap.mesh):
			cap_triangles+=1
			var a:Vector3=f[0];var b:Vector3=f[1];var c:Vector3=f[2]
			check((c-a).cross(b-a).length_squared()>1e-12,'cap degenerate')
		# True assembled fenders/lamps/crates (name suffix stable).
		var counts:={'FishingTyreFender':0,'FishingLampShade':0,'FishingLampLens':0,'FishingOpenCrate':0}
		for node in boat.get_children():
			for label:String in counts:
				if String(node.name).begins_with(label):counts[label]+=1
		check(counts.FishingTyreFender==4 and counts.FishingLampShade==3 and counts.FishingLampLens==3 and counts.FishingOpenCrate>=3,'missing actual fishing details')
		if i<5:
			boat.position=Vector3([9.2,20.6,31.8,10.4,22.0][i],0,34.-(2.05 if i<3 else 5.35));boat.rotation.y=PI*.5+(i%2)*PI;w.float_on_water(boat,1.)
		else:w.sail(boat,[Vector3(24,0,8),Vector3(22,0,-22),Vector3(16,0,-48),Vector3(-8,0,-78),Vector3(-48,0,-82),Vector3(-62,0,-58),Vector3(-34,0,-66),Vector3(8,0,-64),Vector3(26,0,-40),Vector3(30,0,-12)],3.4,.2)
		print('BOAT seed=',seed_value,' length=',long,' cap=',_faces(cap.mesh).size(),' deck=',_faces(deck.mesh).size(),' gear=',counts)
	check(b1==w.find_children('*','CollisionObject3D',true,false).size(),'boats added gameplay colliders')
	w.swell=.13
	var clearance:=INF
	var wet_samples:=0;var samples:=0
	for t in 121:
		w._process(1./6.)
		for boat:Node3D in boats:
			var deck:MeshInstance3D=boat.get_node('HullSealedDeck')
			for p:Vector3 in _verts(deck.mesh):
				var world_p:=boat.transform*p
				var gap:float=world_p.y-w.swell_at(world_p.x,world_p.z)
				clearance=minf(clearance,gap);samples+=1
				if gap<0.:wet_samples+=1
	# This is analytical animated ground clearance, not water shader
	# refraction or a true rendered same-frame screenshot.
	check(wet_samples==0,'sealed deck sinks below the real swell')
	for x in range(-15,46):
		for z in range(-64,58):
			var i:=(x+15)*122+(z+64)
			check(grid[i]==[w.drawn_height(x,z),w.cast_blocked(Vector3(x,0,z))],'height/cast changed')
	check(rng==w._construction_rng.state and land==var_to_bytes(w._land.mesh.surface_get_arrays(0)),'construction RNG/terrain changed')
	print('BOAT dynamic clearance=',clearance,' submerged=',wet_samples,' samples=',samples,' actual end spans sealed=',end_edges,' deck_tris=',deck_triangles,' cap_tris=',cap_triangles)
	print('BuildingBoatTrial checks=',checks,' errors=',failures,' (geometry/analytic swell only; RTX unverified)')
	w.queue_free();await process_frame;quit(1 if failures else 0)
