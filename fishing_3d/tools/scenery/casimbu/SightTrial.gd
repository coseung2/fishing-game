extends SceneTree
const Features=preload("res://maps/photoreal/CasimbuSightFeatures.gd")
var failures:=0
var checks:=0
func _initialize(): run.call_deferred()
func check(ok:bool, msg:String):
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",msg)
func run():
	for scanned:bool in [false,true]:
		var map=load("res://maps/MapCatalog.gd").create("casimbu_riffle")
		map.scanned=scanned
		root.add_child(map)
		await physics_frame
		await physics_frame
		var features:Dictionary=Features.describe(map)
		var space=map.get_world_3d().direct_space_state
		for ob:Dictionary in features.observation_stances:
			var ray=PhysicsRayQueryParameters3D.create(ob.feet+Vector3.UP*.2,ob.feet-Vector3.UP*.2)
			var hit:Dictionary=space.intersect_ray(ray)
			check(not hit.is_empty(),"stance support")
			if not hit.is_empty(): check(absf(hit.position.y-ob.feet.y)<.015,"stance height")
		for tr:Dictionary in features.fish_tracks:
			check(ResourceLoader.exists(tr.model_path),"actual asset "+tr.species_id)
			check(tr.catalog_nominal_cm>0,"catalog id")
			var min_d:=INF
			var max_d:=0.0
			var min_clearance:=INF
			var path:PackedVector3Array=tr.loop_points
			for i in path.size():
				for k in range(8):
					var p:=path[i].lerp(path[(i+1)%path.size()],k/8.0)
					var depth:float=-map.height(p.x,p.z)
					min_d=minf(min_d,depth)
					max_d=maxf(max_d,depth)
					min_clearance=minf(min_clearance,depth+p.y)
					check(map.shore(p.x,p.z)<-.5,"wet route")
					check(p.y<=-.20 and depth+p.y>=Features.MIN_BOTTOM_CLEARANCE-.015,"vertical clearance")
					check(not map.cast_blocked(Vector3(p.x,0,p.z)),"cast not blocked")
					check(depth>=float(tr.catalog_depth_min_m) and depth<=float(tr.catalog_depth_max_m),"catalog water column")
			print("track ", tr.species_id, " depth ",min_d,"-",max_d," clearance ",min_clearance)
		root.remove_child(map)
		map.queue_free()
		await process_frame
		await physics_frame
	print("SIGHT CHECKS ",checks," FAIL ",failures)
	quit(1 if failures else 0)
