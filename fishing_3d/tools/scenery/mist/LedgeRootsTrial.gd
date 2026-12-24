extends 'res://tools/scenery/mist/GraniteLandformTrial.gd'
const Detail=preload('res://maps/photoreal/mist/MistLedgeRoots.gd')
func run()->void:
	print("DETAIL_STAGE start")
	var world=load('res://maps/MapCatalog.gd').create('mist_valley')
	world.add_child(world.sun);world.add_child(world.reflection);world.reflection.add_child(world.mirror)
	print("DETAIL_STAGE terrain")
	world.scanned=false;world.terrain();world._made=true;root.add_child(world)
	print("DETAIL_STAGE physics wait")
	await physics_frame;await physics_frame
	world.scanned=true
	var soil=preload('res://maps/photoreal/GroundPatch.gd').new()
	soil._half=100.;soil._step=1.;soil._row=201
	var actual:PackedVector3Array=world._land.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	soil._heights.resize(actual.size())
	for i in actual.size():soil._heights[i]=actual[i].y
	world._soil=soil
	print("DETAIL_STAGE dress")
	world.dress=preload('res://maps/photoreal/MistWaterPlates.gd').Dress.new(world)
	print("DETAIL_STAGE trees")
	world._tree_spots()
	await physics_frame;await physics_frame
	print("DETAIL_STAGE old granite")
	var original:Array=Granite.plan(world)
	var granite_holder:=Granite.attach(world,original,StandardMaterial3D.new())
	var old_sha:=HashingContext.new();old_sha.start(HashingContext.HASH_SHA256)
	for child in granite_holder.get_children():old_sha.update(var_to_bytes(child.mesh.surface_get_arrays(0)))
	var before_granite:=old_sha.finish().hex_encode()
	var rng:int=world._construction_rng.state
	var ground:=var_to_bytes(world._land.mesh.surface_get_arrays(0))
	var bodies:int=world.find_children('*','CollisionObject3D',true,false).size()
	var space=world.get_world_3d().direct_space_state
	var start:=Time.get_ticks_msec()
	print("DETAIL_STAGE new payload")
	var payload:Dictionary=Detail._payload(world)
	var cold:=Time.get_ticks_msec()-start
	var sha:=HashingContext.new();sha.start(HashingContext.HASH_SHA256);sha.update(var_to_bytes(payload));var digest:=sha.finish().hex_encode()
	var old_rays:={}
	var regions:={'ledges':[0,0,0],'roots':[0,0,0]}
	var view_parts:Array=[]
	var tris:=0
	var steep:=0
	var max_walk:float=-INF
	var trunks:Array[AABB]=[]
	for child in world.get_children():
		if child is StaticBody3D and child.get_child_count()==1:
			var c=child.get_child(0)
			if c is CollisionShape3D and c.shape is BoxShape3D and c.shape.size.is_equal_approx(Vector3(.34,5,.34)):
				trunks.append(AABB(child.position+c.position-c.shape.size*.5,c.shape.size))
	var root_centers:=0
	var fork_centers:=0
	var previous_root:PackedVector3Array=[]
	for role:String in ['ledges','roots']:
		var role_before:=failures
		for ar:Array in payload[role]:
			var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,ar)
			var vertices:PackedVector3Array=ar[Mesh.ARRAY_VERTEX]
			if role=='roots':
				var ix:PackedInt32Array=ar[Mesh.ARRAY_INDEX]
				var sides:int=ix.size()/66
				var cap_center:Vector3=vertices[ix[ix.size()-6*sides]]
				var anchored:=false
				if sides==10:
					for trunk in trunks:
						if trunk.grow(.035).has_point(cap_center):anchored=true;break
					root_centers+=int(anchored)
				elif sides==8:
					for pp in previous_root:
						if pp.distance_to(cap_center)<.16:anchored=true;break
					fork_centers+=int(anchored)
				check(anchored,'root cap center misses trunk or preceding root '+str(cap_center))
				if sides==10:previous_root=vertices
			var center:=mesh.get_aabb().get_center()
			var region:int=Detail._area(world,center)
			check(region>=0,'detail out of authored area')
			if region>=0:regions[role][region]+=1
			var faces:Array=_closure(mesh,tris)[0]
			tris+=faces.size()
			var bounds:=mesh.get_aabb();var bins:=_bins(faces)
			var visible:=0;var buried:=0
			for p in vertices:
				var h:float=world.drawn_height(p.x,p.z)
				if p.y>h+.02:visible+=1
				if p.y<h-.015:buried+=1
			check(visible>0 and buried>0,'detail unexposed or floating')
			for ix in range(floori(bounds.position.x/.125),ceili(bounds.end.x/.125)+1):
				for iz in range(floori(bounds.position.z/.125),ceili(bounds.end.z/.125)+1):
					var x:=ix*.125+.0625;var z:=iz*.125+.0625;var y:=_top(bins,x,z)
					if not is_finite(y):continue
					var ray:=PhysicsRayQueryParameters3D.create(Vector3(x,45,z),Vector3(x,-20,z))
					var hit:Dictionary=space.intersect_ray(ray)
					check(not hit.is_empty(),'missing physical support')
					if hit.is_empty():continue
					var p:Vector3=hit.position;var normal:Vector3=hit.normal
					old_rays[Vector2(x,z)]=[p,normal,world.cast_blocked(Vector3(x,0,z)),world.drawn_height(x,z)]
					var h:float=world.drawn_height(x,z)
					var cap:float=Granite._cap(world,Vector3(x,y,z))
					check(y<=cap+.021,'detail over terrain safety cap')
					if normal.y>=Granite.FLOOR_NORMAL and absf(h-p.y)<.08:
						max_walk=maxf(max_walk,y-p.y);check(y-p.y<=.051,'unexpected walk obstacle')
					if y-h>.16 and normal.y<Granite.FLOOR_NORMAL:steep+=1
					check(h>=0.,'detail crosses water')
			view_parts.append({'top_vertices':Array(vertices),'flank':region!=0,'side':1. if region==2 else -1.})
		print('DETAIL_ROLE ',role,' errors=',failures-role_before)
	check(tris*3<=500000,'detail triangle budget incl passes')
	for k in ['ledges','roots']:
		for n in regions[k]:check(n>0,'region lacks actual '+k)
	check(steep>0,'no relief on actual steep slope')
	var plain:=var_to_bytes(payload);var compressed:=plain.compress(FileAccess.COMPRESSION_ZSTD)
	var Baked=preload('res://maps/Baked.gd');var bake=Baked.new()
	bake.parts={Detail.CACHE_PART+'_0':bytes_to_var(compressed.decompress(plain.size(),FileAccess.COMPRESSION_ZSTD))};world.bake=bake
	var resume:=Time.get_ticks_msec();var holder:=Detail.build(world);var restore_ms:=Time.get_ticks_msec()-resume
	check(holder!=null,'production detail attachment failed')
	if holder!=null:check(holder.get_child_count()==payload.ledges.size()+payload.roots.size(),'wrong actual detail count')
	world.bake=null
	await physics_frame;await physics_frame
	for q:Vector2 in old_rays:
		var ray:=PhysicsRayQueryParameters3D.create(Vector3(q.x,45,q.y),Vector3(q.x,-20,q.y));var hit:Dictionary=space.intersect_ray(ray)
		check(not hit.is_empty() and [hit.position,hit.normal,world.cast_blocked(Vector3(q.x,0,q.y)),world.drawn_height(q.x,q.y)]==old_rays[q],'existing physical/cast changed')
	var new_sha:=HashingContext.new();new_sha.start(HashingContext.HASH_SHA256)
	for child in granite_holder.get_children():new_sha.update(var_to_bytes(child.mesh.surface_get_arrays(0)))
	check(new_sha.finish().hex_encode()==before_granite,'existing granite changed')
	check(rng==world._construction_rng.state and bodies==world.find_children('*','CollisionObject3D',true,false).size() and ground==var_to_bytes(world._land.mesh.surface_get_arrays(0)),'existing collider/RNG/terrain changed')
	for cam:Dictionary in [{'name':'pool','pos':Vector3(14.2,1.6,-6.2),'pitch':-14.,'yaw':82.},{'name':'falls_near','pos':Vector3(8.5,1.6,-22.5),'pitch':4.,'yaw':24.}]:
		var report:=_visible(world,cam,view_parts);print('DETAIL_VIEW ',report);check(report.masses>0,'no geometry in '+cam.name)
	print('DETAIL_ANCHORS primary=',root_centers,' fork_near_parent_mesh=',fork_centers)
	print('MIST_DETAIL regions=',regions,' tris=',tris,' three_pass=',tris*3,' steep=',steep,' walk_max=',max_walk,' old_rays=',old_rays.size(),' cold_ms=',cold,' cache_ms=',restore_ms,' bytes=',compressed.size(),' digest=',digest,' checks=',checks,' errors=',failures)
	world.dress=null;world._soil=null;soil.free();world.queue_free();await process_frame;quit(1 if failures else 0)
