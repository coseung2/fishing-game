extends SceneTree
## Actual new shell meshes, original terrain triangle physics, fixed camera
## footprint and cast/slope safety. This is not a GPU image or RTX verdict.
const Granite=preload("res://maps/photoreal/mist/MistGraniteLandform.gd")
var checks:=0
var failures:=0
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		failures+=1
		if failures<18:printerr(msg)
func key(p:Vector3)->Vector3i:return Vector3i((p*100000.).round())
func _initialize()->void:call_deferred("run")
func _closure(mesh:Mesh,id:int)->Array:
	var ar:=mesh.surface_get_arrays(0)
	var pts:PackedVector3Array=ar[Mesh.ARRAY_VERTEX]
	var norms:PackedVector3Array=ar[Mesh.ARRAY_NORMAL]
	var idx:PackedInt32Array=ar[Mesh.ARRAY_INDEX]
	var edges:={}
	var vol:=0.0
	var tri:=[]
	var origin:=pts[0]
	var bad_normals:=0
	for i in range(0,idx.size(),3):
		var a:=pts[idx[i]];var b:=pts[idx[i+1]];var c:=pts[idx[i+2]]
		var cross:Vector3=(c-a).cross(b-a)
		check(cross.length_squared()>1e-15,"degenerate granite "+str(id))
		if cross.dot(norms[idx[i]]+norms[idx[i+1]]+norms[idx[i+2]])<=0.:bad_normals+=1
		vol+=(a-origin).dot((c-origin).cross(b-origin))/6.0
		for pair in [[key(a),key(b)],[key(b),key(c)],[key(c),key(a)]]:
			var x:String=str(pair[0]);var y:String=str(pair[1])
			var forward:=x<y
			var k:=x+"|"+y if forward else y+"|"+x
			edges[k]=edges.get(k,Vector2i.ZERO)+Vector2i(1,1 if forward else -1)
		tri.append([a,b,c])
	for e in edges.values():check(e==Vector2i(2,0),"open/reversed granite edge "+str(id))
	check(vol>0.,"nonpositive rock volume")
	check(bad_normals==0,"normal direction faults "+str(bad_normals)+" in "+str(id))
	return [tri,vol]

func _bins(faces:Array)->Dictionary:
	var cells:={}
	for face:Array in faces:
		var a:Vector3=face[0];var b:Vector3=face[1];var c:Vector3=face[2]
		for x in range(floori(minf(a.x,minf(b.x,c.x))/.25),floori(maxf(a.x,maxf(b.x,c.x))/.25)+1):
			for z in range(floori(minf(a.z,minf(b.z,c.z))/.25),floori(maxf(a.z,maxf(b.z,c.z))/.25)+1):
				var k:=Vector2i(x,z)
				if not cells.has(k):cells[k]=[]
				cells[k].append(face)
	return cells

func _top(cells:Dictionary,x:float,z:float)->float:
	var y:float=-INF
	for face:Array in cells.get(Vector2i(floori(x/.25),floori(z/.25)),[]):
		var hit=Geometry3D.ray_intersects_triangle(Vector3(x,45.,z),Vector3.DOWN,face[0],face[1],face[2])
		if hit!=null:y=maxf(y,hit.y)
	return y

func _visible(world,camera:Dictionary,parts:Array)->Dictionary:
	var pos:Vector3=camera.pos
	pos.y=float(world.drawn_height(pos.x,pos.z))+1.62
	var basis:=Basis.from_euler(Vector3(deg_to_rad(camera.pitch),deg_to_rad(camera.yaw),0.))
	var inverse:=basis.inverse()
	var bound:=tan(deg_to_rad(68.)*.5)
	var mass_count:=0
	var points:=0
	var lo:=Vector2(INF,INF)
	var hi:=Vector2(-INF,-INF)
	var region_counts:=[0,0,0]
	for part:Dictionary in parts:
		var seen:=0
		var v:Array=part.top_vertices
		for i in range(0,v.size(),maxi(1,v.size()/120)):
			var p:Vector3=v[i]
			if p.y<float(world.drawn_height(p.x,p.z))+.004:continue
			var rel:=inverse*(p-pos)
			if rel.z>=-.05:continue
			var ndc:=Vector2(rel.x/(-rel.z*bound*16./9.),rel.y/(-rel.z*bound))
			if absf(ndc.x)>1. or absf(ndc.y)>1.:continue
			# No claims about tree/prop occlusion; only terrain sightlines.
			var clear:=true
			for j in range(1,20):
				var q:=pos.lerp(p,float(j)/20.)
				if q.y<float(world.drawn_height(q.x,q.z))+.025:clear=false;break
			if clear:
				seen+=1
				points+=1
				lo=lo.min(ndc)
				hi=hi.max(ndc)
		if seen>0:
			mass_count+=1
			var k:=0 if not part.flank else (1 if part.side<0. else 2)
			region_counts[k]+=1
	return {"camera":camera.name,"masses":mass_count,"point_samples":points,"projected_box":Rect2(lo,hi-lo),"pool_west_east":region_counts}

func run()->void:
	var world=load("res://maps/MapCatalog.gd").create("mist_valley")
	world.add_child(world.sun);world.add_child(world.reflection);world.reflection.add_child(world.mirror)
	world.scanned=false
	world.terrain()
	world._made=true
	root.add_child(world)
	await physics_frame
	await physics_frame
	world.scanned=true
	# The actual Forward+ dress binds GroundPatch.level(), a direct
	# interpolation of the old mesh. Populate precisely that cache from
	# actual original vertices rather than the headless slow height fallback.
	var soil=preload("res://maps/photoreal/GroundPatch.gd").new()
	soil._half=100.;soil._step=1.;soil._row=201
	var actual_vertices:PackedVector3Array=world._land.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	soil._heights.resize(actual_vertices.size())
	for i in actual_vertices.size():soil._heights[i]=actual_vertices[i].y
	world._soil=soil
	var space=world.get_world_3d().direct_space_state
	var rng:int=world._construction_rng.state
	var land_bytes:=var_to_bytes(world._land.mesh.surface_get_arrays(0))
	var bodies:int=world.find_children("*","CollisionObject3D",true,false).size()
	var start:=Time.get_ticks_msec()
	print("source old terrain vertices=",actual_vertices.size())
	var parts:=Granite.plan(world)
	print("generated parts ",parts.size())
	var elapsed:=Time.get_ticks_msec()-start
	var count:=0
	var tri_count:=0
	var cape:=0
	var walkable:=0
	var walk_max:=0.0
	var wet_max:float=-INF
	var min_width:=INF
	var max_width:=0.0
	var min_volume:=INF
	var min_burial:=INF
	var min_dip:=INF
	var max_dip:=0.0
	var min_thick:=INF
	var max_thick:=0.0
	var exposed_steep:=0
	var supports:=0
	var actual_thick_min:=INF
	var actual_thick_max:=0.0
	var actual_pool_dips:Array=[]
	var actual_flank_dips:Array=[]
	var old_rays:={}
	var fingerprint:=HashingContext.new()
	fingerprint.start(HashingContext.HASH_SHA256)
	for id in parts.size():
		var part:Dictionary=parts[id]
		var mesh:Mesh=part.mesh
		var shell:=_closure(mesh,id)
		var arrays:=mesh.surface_get_arrays(0)
		fingerprint.update(var_to_bytes([arrays[Mesh.ARRAY_VERTEX],arrays[Mesh.ARRAY_INDEX]]))
		var faces:Array=shell[0]
		tri_count+=faces.size()
		min_volume=minf(min_volume,shell[1])
		var bounds:=mesh.get_aabb()
		var width:=maxf(bounds.size.x,bounds.size.z)
		if width>9.3:print("oversize mass ",id," center=",part.center," width=",width)
		min_width=minf(min_width,width)
		max_width=maxf(max_width,width)
		min_dip=minf(min_dip,part.dip);max_dip=maxf(max_dip,part.dip)
		min_thick=minf(min_thick,part.thickness);max_thick=maxf(max_thick,part.thickness)
		for i in part.bottom.size():
			var p:Vector3=part.bottom[i]
			var burial:=float(world.drawn_height(p.x,p.z))-p.y
			min_burial=minf(min_burial,burial)
			check(burial>=.14,"floating basal granite")
			var thickness:float=part.top_vertices[i].y-p.y
			actual_thick_min=minf(actual_thick_min,thickness)
			actual_thick_max=maxf(actual_thick_max,thickness)
		# Actual inclined profile, separately from the authored dip. The
		# dry walk support constraint may require following the old slope.
		var samples:Array[Vector3]=[]
		var mean:=Vector3.ZERO
		var vv:Array=part.top_vertices
		for i in range(0,vv.size(),maxi(1,vv.size()/300)):
			var p:Vector3=vv[i]
			var q:=Vector3(float(world.shore(p.x,p.z)),p.z,p.y)
			samples.append(q);mean+=q
		mean/=samples.size()
		var dd:=0.;var zz:=0.;var dz:=0.;var dy:=0.;var zy:=0.
		for p in samples:
			var q:=p-mean
			dd+=q.x*q.x;zz+=q.y*q.y;dz+=q.x*q.y;dy+=q.x*q.z;zy+=q.y*q.z
		var det:=dd*zz-dz*dz
		if det>1e-9:
			var actual_dip:=rad_to_deg(atan((dy*zz-zy*dz)/det))
			if part.flank:actual_flank_dips.append(actual_dip)
			else:actual_pool_dips.append(actual_dip)
		var bins:=_bins(faces)
		# 25cm actual raster and 35cm capsule perimeter margin. This is
		# conservative even if the opposite bank isn't reachable from spawn.
		for ix in range(floori((bounds.position.x-.35)/.25),ceili((bounds.end.x+.35)/.25)+1):
			for iz in range(floori((bounds.position.z-.35)/.25),ceili((bounds.end.z+.35)/.25)+1):
				var x:=float(ix)*.25+.125
				var z:=float(iz)*.25+.125
				var y:=_top(bins,x,z)
				if not is_finite(y):continue
				count+=1
				var ray:=PhysicsRayQueryParameters3D.create(Vector3(x,45,z),Vector3(x,-20,z))
				var hit:Dictionary=space.intersect_ray(ray)
				check(not hit.is_empty(),"missing original ground support")
				if hit.is_empty():continue
				var old:Vector3=hit.position
				var normal:Vector3=hit.normal
				old_rays[Vector2(x,z)]=[old,normal,world.cast_blocked(Vector3(x,0,z)),world.drawn_height(x,z)]
				var added:=y-old.y
				if old.y>=0. and normal.y>=Granite.FLOOR_NORMAL:
					walkable+=1
					walk_max=maxf(walk_max,added)
					check(added<=.0505,"visual rock exceeds walkable floor by "+str(added)+" at "+str(Vector2(x,z)))
				elif old.y>=0. and added>.16:exposed_steep+=1
				if old.y<=-.12 and not world.cast_blocked(Vector3(x,0,z)):
					cape+=1
					wet_max=maxf(wet_max,y)
					check(y<=-.04,"new visible rock blocks originally castable water")
				if part.flank and z<-26.0 and absf(x-world.cx(-35.0))<Granite.CENTRAL_CLEAR:
					check(y<=old.y+.006,"intrusion into waterfall stream")
	var digest:=fingerprint.finish().hex_encode()
	print("MIST_GRANITE deterministic_mesh_sha=",digest)
	print("MIST_GRANITE masses=",parts.size()," tris=",tri_count," min_volume=",min_volume," size=",min_width,"..",max_width," nominal_dip=",min_dip,"..",max_dip," thickness=",min_thick,"..",max_thick," min_burial=",min_burial," raster=",count," walkable=",walkable," max_walk_excess=",walk_max," castable_water=",cape," max_water_top=",wet_max," exposed_steep=",exposed_steep," generate_ms=",elapsed)
	print("MIST_GRANITE_PROFILE thickness_actual=",actual_thick_min,"..",actual_thick_max," pool_actual_waterward_dips=",actual_pool_dips," flank_actual_waterward_dips=",actual_flank_dips)
	check(parts.size()>=22 and tri_count*3<=600000,"main+mirror+one shadow submission budget")
	check(min_width>=2.8 and max_width<=9.3,"fracture size outside intended range")
	# Existing BakePlaces format: serialize the exact packed array
	# payload, then use MapBase.keep/Baked to read and reconstruct it
	# without the expensive terrain/geometry generation path.
	var payload:=Granite.pack(parts)
	var plain:=var_to_bytes(payload)
	var compressed:=plain.compress(FileAccess.COMPRESSION_ZSTD)
	var cache_start:=Time.get_ticks_msec()
	var recovered=bytes_to_var(compressed.decompress(plain.size(),FileAccess.COMPRESSION_ZSTD))
	var Baked=preload("res://maps/Baked.gd")
	var bake=Baked.new()
	bake.parts={Granite.CACHE_PART+"_0":recovered}
	world.bake=bake
	var cached:=Granite.baked_parts(world)
	var roundtrip:=HashingContext.new()
	roundtrip.start(HashingContext.HASH_SHA256)
	for part:Dictionary in cached:
		var arr:Array=part.mesh.surface_get_arrays(0)
		roundtrip.update(var_to_bytes([arr[Mesh.ARRAY_VERTEX],arr[Mesh.ARRAY_INDEX]]))
	var same_digest:=roundtrip.finish().hex_encode()
	var cache_ms:=Time.get_ticks_msec()-cache_start
	check(same_digest==digest and cached.size()==parts.size(),"baked mesh data differs from live source")
	print("MIST_GRANITE_CACHE compressed_bytes=",compressed.size()," parse_reconstruct_ms=",cache_ms," digest=",same_digest," unchanged=",same_digest==digest)
	world.bake=null
	var holder:=Granite.attach(world,cached,StandardMaterial3D.new())
	check(holder!=null and holder.get_child_count()==parts.size(),"actual landform nodes missing")
	await physics_frame
	await physics_frame
	var changed:=0
	for p:Vector2 in old_rays:
		var ray:=PhysicsRayQueryParameters3D.create(Vector3(p.x,45,p.y),Vector3(p.x,-20,p.y))
		var hit:Dictionary=space.intersect_ray(ray)
		var same:bool=not hit.is_empty() and [hit.position,hit.normal,world.cast_blocked(Vector3(p.x,0,p.y)),world.drawn_height(p.x,p.y)]==old_rays[p]
		if not same:changed+=1
		check(same,"old actual physics/cast/support changed")
	print("MIST_GRANITE_PHYSICS before_after_rays=",old_rays.size()," changed=",changed)
	check(rng==world._construction_rng.state and bodies==world.find_children("*","CollisionObject3D",true,false).size() and land_bytes==var_to_bytes(world._land.mesh.surface_get_arrays(0)),"old ground/collider/RNG changed")
	var shader:Shader=preload("res://maps/photoreal/mist/MistGraniteStone.gdshader")
	check(shader!=null and shader.code.contains("granite_dry") and not shader.code.contains("EMISSION"),"missing private scan material")
	print("MIST_GRANITE_SHADER loaded=",shader!=null," uniforms=",shader.get_shader_uniform_list().size()," (dummy renderer not Forward+ compile)")
	for camera:Dictionary in [{"name":"pool","pos":Vector3(14.2,1.6,-6.2),"pitch":-14.,"yaw":82.},{"name":"spawn","pos":Vector3(14.2,1.6,-6.2),"pitch":-7.,"yaw":47.},{"name":"falls_near","pos":Vector3(8.5,1.6,-22.5),"pitch":4.,"yaw":24.},{"name":"custom_spawn_left_yaw100","pos":Vector3(14.2,1.6,-6.2),"pitch":-9.,"yaw":100.}]:
		var report:=_visible(world,camera,parts)
		print("MIST_GRANITE_VIEW ",report)
		check(report.masses>0,"no new exposed landform in fixed camera "+camera.name)
	print("MistGraniteTrial checks=",checks," errors=",failures)
	world._soil=null
	soil.free()
	world.queue_free()
	await process_frame
	quit(1 if failures else 0)
