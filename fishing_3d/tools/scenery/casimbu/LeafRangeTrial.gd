extends SceneTree
const R=preload('res://maps/photoreal/CasimbuLeafRanges.gd')
const L=preload('res://maps/photoreal/CasimbuLeaves.gd')
func _initialize():
	var rng=RandomNumberGenerator.new()
	rng.seed=117
	var checks=0
	var fails=0
	var mesh=BoxMesh.new()
	mesh.size=Vector3(5,11,4)
	var reaches=[Vector4(-1,1,26,2),Vector4(26,2,54,3),Vector4(54,3,96,6),Vector4(96,6,-1,1),Vector4(-1,1,54,3),Vector4(54,3,72,3)]
	for group in 24:
		var poses=[]
		for i in 8+group:
			var t=Transform3D(Basis(Vector3.UP,rng.randf()*TAU),Vector3(rng.randf_range(-11.99,11.99),rng.randf_range(-6,6),rng.randf_range(-11.99,11.99)))
			poses.append(t)
		var parts=R.partition(poses)
		var union=[]
		for key in parts: union.append_array(parts[key])
		checks+=1
		if union.size()!=poses.size() or parts.size()>4:fails+=1
		for pose in poses:
			checks+=1
			if union.count(pose)!=1:fails+=1
		for subgroup in parts.values()+[poses]:
			var bounds=R.bounds_for(mesh,subgroup)
			for reach:Vector4 in reaches:
				var limits=R.limits(bounds,subgroup,reach)
				for i in 64:
					var e=Vector3(rng.randf_range(-110,110),rng.randf_range(-25,35),rng.randf_range(-110,110))
					for cam:Vector3 in [e,e*Vector3(1,-1,1)]:
						var dc=bounds.get_center().distance_to(cam)
						for pose:Transform3D in subgroup:
							var dr=pose.origin.distance_to(cam)
							var active=(reach.x<0 or dr>=reach.x-reach.y) and (reach.z<0 or dr<=reach.z+reach.w)
							checks+=1
							if active and (dc<limits.x or (limits.y>0 and dc>limits.y)): fails+=1
	print('STATIC RANGE checks ',checks,' FAILS ',fails)
	quit(1 if fails else 0)
