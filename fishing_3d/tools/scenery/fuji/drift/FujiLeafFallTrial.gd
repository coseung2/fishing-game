extends SceneTree
## Run on the actual game checkout. ++ --baseline emits the pre-fix procedural
## signature only; ++ --scan forces scanned geometry even in the dummy renderer.
const Fuji:=preload("res://maps/FujiLake.gd")
const Fall:=preload("res://assets/photoreal/fuji/drift/FujiLeafFall.gd")
const Blade:=preload("res://assets/photoreal/fuji/drift/MomijiBlade.gd")
var good:=0
var bad:=0

func _initialize()->void: call_deferred("go")
func expect(ok:bool,label:String)->void:
	if ok: good+=1
	else:
		bad+=1;printerr("FUJI_LEAF_FAIL: ",label)

func geometry(seven:bool)->int:
	var mesh:=Blade.make(seven)
	var data:=mesh.surface_get_arrays(0)
	var v:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
	var n:PackedVector3Array=data[Mesh.ARRAY_NORMAL]
	var uv:PackedVector2Array=data[Mesh.ARRAY_TEX_UV]
	var ix:PackedInt32Array=data[Mesh.ARRAY_INDEX]
	var edges:={}
	var flip:=0;var zero:=0;var bad_uv:=0
	for tex in uv:
		if tex.x<0.0 or tex.x>0.5: bad_uv+=1
	for i in range(0,ix.size(),3):
		var a:=ix[i];var b:=ix[i+1];var c:=ix[i+2]
		var cross:Vector3=(v[b]-v[a]).cross(v[c]-v[a])
		if cross.length_squared()<1.e-23: zero+=1
		if cross.dot(n[a]+n[b]+n[c])>0.00000000004: flip+=1
		for e in [[a,b],[b,c],[c,a]]:
			var pa:=Vector3i((v[e[0]]*1000000.).round());var pb:=Vector3i((v[e[1]]*1000000.).round())
			var key:=str(pa)+":"+str(pb) if str(pa)<str(pb) else str(pb)+":"+str(pa)
			edges[key]=int(edges.get(key,0))+1
	var leaks:=0
	for value in edges.values():
		if value!=2: leaks+=1
	var rim:=Blade.outline(seven); var convex:=Geometry2D.convex_hull(rim)
	var area:=0.;var hull_area:=0.
	for i in rim.size(): area+=rim[i].cross(rim[(i+1)%rim.size()])
	for i in convex.size(): hull_area+=convex[i].cross(convex[(i+1)%convex.size()])
	var solidity:=absf(area/hull_area)
	var lobes:=0
	for i in rim.size():
		var r:=rim[i].length()
		if r>.62 and r>rim[(i+rim.size()-1)%rim.size()].length()+.018 and r>rim[(i+1)%rim.size()].length()+.018:
			# Small marginal teeth are shorter than both neighbouring major tips.
			var largest:=true
			for k in [-5,-4,-3,-2,2,3,4,5]:
				if r<=rim[posmod(i+k,rim.size())].length(): largest=false
			if largest: lobes+=1
	var box:=mesh.get_aabb()
	expect(zero==0 and flip==0 and leaks==0,"geometry %s: degenerate %d inward %d open %d"%[seven,zero,flip,leaks])
	expect(solidity>.30 and solidity<.78,"concave palmate contour, not elliptic: %.3f"%solidity)
	expect(lobes==(7 if seven else 5),"prominent lobes: %d"%lobes)
	expect(box.size.x>.06 and box.size.x<.11 and box.size.z>.084 and box.size.z<.11,"actual leaf and petiole dimensions %s"%box.size)
	expect(box.size.y>.003 and box.size.y<.013 and bad_uv==0,"folded lamina and maple side of tissue atlas")
	print("FUJI_LEAF_BLADE ",("7" if seven else "5")," lobes=",lobes," tris=",ix.size()/3," shape=",box.size," solidity=",solidity," invalid=",zero,"/",flip,"/",leaks)
	return ix.size()/3

func real_sockets(map)->void:
	# Read an independent copy of the actual shipping L0's foliage, not its
	# bounds, the bark or a synthetic crown cloud. Micrometre key in height units.
	var src=load("res://assets/photoreal/fuji/trees/momiji.glb").instantiate()
	var mesh=(src.find_child("l0",true,false) as MeshInstance3D).mesh
	var actual:={}
	var h:float=mesh.get_aabb().end.y
	for j in mesh.get_surface_count():
		if mesh.surface_get_material(j).resource_name.to_lower().begins_with("bark"): continue
		var positions:PackedVector3Array=mesh.surface_get_arrays(j)[Mesh.ARRAY_VERTEX]
		for v in positions: actual[Vector3i((v/h*100000.).round())]=true
	var reservoir:=Fall.crown_samples(map)
	var hits:=0
	for p in reservoir:
		if actual.has(Vector3i((p*100000.).round())): hits+=1
	expect(hits==reservoir.size() and hits>150,"anchors truly occur on the parent's L0 leaf surface")
	var xf:=Basis(Vector3.UP,.72)*Basis.from_scale(Vector3.ONE*7.3)
	var picks:=[]
	for j in Fall.CAP:
		var modeled:=Fall.attachment(reservoir,xf,Vector3(.19,-.21,.43),j)
		picks.append(Vector3i(((xf.inverse()*modeled)*100000.).round()))
	var unique:={}
	for pk in picks: unique[pk]=actual.has(pk)
	expect(unique.size()==Fall.CAP and not unique.values().has(false),"six distinct real outer shoots after specimen yaw/height")
	print("FUJI_LEAF_SOCKETS ",hits,"/",reservoir.size()," actual baked L0 points; six real crown sectors")
	src.free()

func signature(map)->String:
	var poses:=[]
	for f in map._floating: poses.append([str(f.pos),f.seed])
	var birds:=[]
	for flock in map._flocks:
		for b in flock.birds: birds.append([b.seed,b.phase,b.pace])
	var rises=[]
	for j in range(0,map.rise_spots.size(),maxi(1,map.rise_spots.size()/8)): rises.append(str(map.rise_spots[j]))
	return JSON.stringify([map.motion_rng.state,map.rise_every,map.rise_spots.size(),rises,poses,birds]).sha256_text()

func go()->void:
	var args:=OS.get_cmdline_user_args()
	var map=Fuji.new();map.place_id="fuji_lake";map.scanned=args.has("--scan");map.make()
	print("FUJI_LEAF_WORLD ",("scan" if map.scanned else "regular")," signature=",signature(map)," motion_state=",map.motion_rng.state)
	if args.has("--baseline"):
		map.free();quit();return
	geometry(false);geometry(true);real_sockets(map)
	var gold:=0;var red:=0;var nodes:=[]
	for ch in map.get_children():
		if ch is Fall: nodes.append(ch)
	expect(nodes.size()==5,"five real specimen groups, not all 2,600 possible forest trees")
	if nodes.size()!=5: map.free();quit(1);return
	var stream_before:int=map.motion_rng.state
	var dates:=PackedFloat32Array([0.,.3,1.,3.,12.,37.,62.,117.,3600.])
	for patch in nodes:
		expect(patch.multimesh.mesh is ArrayMesh and patch.multimesh.instance_count==Fall.CAP,"one bounded closed mesh buffer")
		expect(patch.material_override.shader==Fall.MaterialSource and patch.material_override.get_shader_parameter("base_map")==Fall.DIFF and patch.material_override.get_shader_parameter("relief_map")==Fall.RELIEF,"same pigmented leaf tissue as the parent")
		if patch.position.x<0: red+=1
		else: gold+=1
		var s:Dictionary=patch.releases[0]
		var start:float=float(s.period)*4.-float(s.phase)
		var ta:float=start+float(s.fall)*.14;var tb:float=start+float(s.fall)*.67
		var a:Transform3D=Fall.pose_for(map,patch.position,s,ta,0.)
		var b:Transform3D=Fall.pose_for(map,patch.position,s,tb,0.)
		var wetb:Transform3D=Fall.pose_for(map,patch.position,s,tb,1.)
		expect(a.origin.y-b.origin.y>1.2 and a.basis.y.normalized().dot(b.basis.y.normalized())<.985,"falls through real height and changes normal in flight")
		expect(wetb.origin.y<b.origin.y-.03,"wet blades nose down earlier")
		var cc:Vector3=patch.position+b.origin
		var l:Transform3D=Fall.pose_for(map,patch.position,s,tb,0.,cc+Vector3.LEFT*3)
		var r:Transform3D=Fall.pose_for(map,patch.position,s,tb,0.,cc+Vector3.FORWARD*3)
		expect(l.is_equal_approx(r) and Fall.pose_for(map,patch.position,s,tb,0.,cc+.2*Vector3.LEFT)==null,"view does not steer the leaf; near-lens exclusion")
		var settled:Transform3D=Fall.pose_for(map,patch.position,s,start+float(s.fall)+.2,0.)
		var land:Vector3=patch.position+settled.origin
		expect(absf(land.y-maxf(.012,map.drawn_height(land.x,land.z))-.0035)<.0005 and settled.basis.y.normalized().dot(Vector3.UP)>.999,"rests at that spot's actual floor")
		expect(Fall.pose_for(map,patch.position,s,start+float(s.fall)+1.,0.)==null,"quiet interval between individual leaves")
		for t in dates: patch.draw_at(t,0.,cc+Vector3.UP*2.)
	expect(red==3 and gold==2,"across the authored red west and amber east tree lines")
	var views:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://tools/scenery/look/views/fuji_lake.json"))
	var vtan:=tan(deg_to_rad(70.)*.5)
	for id in ["bridge_approach","maple_root"]:
		var view:Array=views[id]
		var eye:=Vector3(view[0][0],view[0][1],view[0][2]);var rot:=Vector3(view[1][0],view[1][1],view[1][2])*PI/180.
		var inv:=Transform3D(Basis.from_euler(rot),eye).affine_inverse();var in_frame:=0;var frame_with_leaves:=0
		var high:=0;var total:=0;var best_area:=0.
		for tick in 240:
			var count:=0;var frustum:=0
			for patch in nodes:
				count+=patch.draw_at(tick*.25,0.,eye)
				for s:Dictionary in patch.releases:
					var xf=Fall.pose_for(map,patch.position,s,tick*.25,0.,eye)
					if xf==null: continue
					var camera_point:Vector3=inv*(patch.position+xf.origin)
					var depth:float=-camera_point.z
					if depth<.05: continue
					if absf(camera_point.x/depth)<vtan*1920./1080. and absf(camera_point.y/depth)<vtan:
						frustum+=1;best_area=maxf(best_area,1080.*.095*xf.basis.z.length()/(2.*vtan*depth))
			high=maxi(count,high);total+=count;in_frame+=frustum
			if frustum>0: frame_with_leaves+=1
		expect(high>0 and high<22 and total>240,"sparse but active around each reported view")
		expect(frame_with_leaves>0 and best_area<100.,"the reported lens still receives physical leaves, not a removed effect or oversized badge")
		# This is a frustum count, NOT a visibility verdict through occluding crowns.
		print("FUJI_LEAF_EYE ",id," alive avg/max within 36m=",float(total)/240.,"/",high," projected samples=",in_frame," frames=",frame_with_leaves,"/240; max 95mm span approx ",best_area,"px")
	var s0:Dictionary=nodes[0].releases[0]
	var wind:=Vector2(.4,.9).normalized()
	var with_wind:=Fall.air_motion(s0,.80,4.1,wind,.70,0.)
	var no_wind:=Fall.air_motion(s0,.80,4.1,wind,0.,0.)
	var reversed:=Fall.air_motion(s0,.80,4.1,-wind,.70,0.)
	expect((with_wind-no_wind).dot(wind)>.6 and reversed.dot(wind)<-.3,"gust bends downwind rather than camera-right")
	expect(map.motion_rng.state==stream_before and not map.audible and not nodes[0].find_children("*","AudioStreamPlayer3D").size(),"animation consumes no map RNG, does not start audio")
	var old=Fuji.new(); var fresh=Fuji.new(); old.motion_rng.seed=81813;fresh.motion_rng.seed=81813
	old.drift("leaves",Vector3(2,1.3,12),Vector3(3,.6,3),26)
	Fall.plant(fresh,Transform3D(Basis.from_scale(Vector3.ONE*7.),Vector3(2,1,12)))
	expect(old.motion_rng.state==fresh.motion_rng.state and old.motion_rng.randf()==fresh.motion_rng.randf(),"26 × XYZ draws AND next random value equal common pre-fix drift")
	for unused in [old,fresh]:
		# Their build() wasn't called: MapBase camera/light/viewport have no parent yet.
		for orphan in [unused.reflection,unused.mirror,unused.sun]: orphan.free()
		unused.free()
	map.free()
	print("FUJI_LEAF_TRIAL ",good," passed, ",bad," failed");quit(0 if bad==0 else 1)
