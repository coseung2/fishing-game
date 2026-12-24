extends SceneTree
const R:=preload('res://maps/photoreal/CasimbuOuterRidges.gd')
func _initialize():run.call_deferred()
func run():
	var world=load('res://maps/CasimbuRiffle.gd').new()
	world.noise.seed=4471
	world.noise.frequency=.05
	world._ground_step=1.
	world._ground_half=110.
	var rng:=RandomNumberGenerator.new()
	rng.seed=52817
	var old_poses:=[]
	var baseline:=[]
	for i in 5600:
		var x:=rng.randf_range(-120.,120.)
		var z:=rng.randf_range(-120.,120.)
		if world.shore(x,z)<5.5+world._beach(x,z)*10:continue
		if Vector2(x-17.6,z+.4).length()<8.:continue
		var h:float=world.height(x,z)
		old_poses.append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(10.,18.)),Vector3(x,h-.4,z)))
		baseline.append([h,world.drawn_height(x,z)])
	var outer:=R.new()
	outer.build_field(world)
	var failures:=0
	var tests:=0
	var coverage:=0
	for c in outer.covered:coverage+=int(c)
	var minr:=INF
	var winding:=0
	var max_triangle_error:=0.
	var bad_triangle:=0
	var bad_root:=0
	var top_min:=INF
	var top_max:=-INF
	var meshes:=0
	for tz in R.TILES:
		for tx in R.TILES:
			var node:=outer._tile(tx,tz,StandardMaterial3D.new())
			if node==null:continue
			meshes+=1
			var arr:=node.mesh.surface_get_arrays(0)
			var v:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
			var idx:PackedInt32Array=arr[Mesh.ARRAY_INDEX]
			for j in range(0,idx.size(),3):
				var a:=v[idx[j]]
				var b:=v[idx[j+1]]
				var c:=v[idx[j+2]]
				if (c-a).cross(b-a).y<=0.:winding+=1
				for p in [a,b,c]:
					minr=minf(minr,Vector2(p.x,p.z).length())
					if Vector2(p.x,p.z).length()>100 and Vector2(p.x,p.z).length()<170 and world.shore(p.x,p.z)>12:
						top_min=minf(top_min,p.y)
						top_max=maxf(top_max,p.y)
				var at:Vector3=a*.24+b*.31+c*.45
				var e:=absf(outer.terrain_y(at.x,at.z)-at.y)
				max_triangle_error=maxf(max_triangle_error,e)
				if e>.001:failures+=1;bad_triangle+=1
				tests+=1
			node.free()
	if coverage*2!=outer.terrain_triangles or winding!=0 or minr<86.-.001:failures+=1
	var seated:=outer.seat(world,old_poses)
	var outside:=0
	var max_root_error:=0.
	var moved:=0
	for i in seated.size():
		var old:Transform3D=old_poses[i]
		var p:Transform3D=seated[i]
		if old.basis!=p.basis or old.origin.x!=p.origin.x or old.origin.z!=p.origin.z:failures+=1;bad_root+=1
		if [world.height(p.origin.x,p.origin.z),world.drawn_height(p.origin.x,p.origin.z)]!=baseline[i]:failures+=1;bad_root+=1
		max_root_error=maxf(max_root_error,absf(p.origin.y+.4-outer.support_y(world,p.origin.x,p.origin.z)))
		if absf(old.origin.y-p.origin.y)>.05:moved+=1
		if maxf(absf(p.origin.x),absf(p.origin.z))>R.ORIGINAL_HALF:
			outside+=1
			if not outer.has_surface(p.origin.x,p.origin.z):failures+=1
	var extra:=outer.outer_forest(world)
	if extra!=outer.outer_forest(world):failures+=1;printerr('non-deterministic extra')
	for p:Transform3D in extra:
		if not outer.has_surface(p.origin.x,p.origin.z) or maxf(absf(p.origin.x),absf(p.origin.z))<=122. or absf(p.origin.y+.4-outer.terrain_y(p.origin.x,p.origin.z))>.0002:failures+=1
	if max_root_error>.0002 or top_max-top_min<6 or outer.terrain_triangles>80000:failures+=1;printerr('bounds')
	var original_right:={}
	var extra_right:={}
	var max_added_tris:=0
	var trees=load('res://maps/photoreal/CasimbuTrees.gd')
	var views:Dictionary=JSON.parse_string(FileAccess.get_file_as_string('res://tools/scenery/look/views/casimbu_riffle.json'))
	for id in views:
		var v:Array=views[id]
		var eye:=Vector3(v[0][0],v[0][1],v[0][2])
		var b:=Basis.from_euler(Vector3(deg_to_rad(v[1][0]),deg_to_rad(v[1][1]),0.0))
		var count:=0
		var count_old:=0
		var tris:=0
		for group in 2:
			var poses: Array=seated if group==0 else extra
			for p:Transform3D in poses:
				var target:=p.origin+Vector3.UP*p.basis.y.length()*.8
				var q:=b.inverse()*(target-eye)
				if group==1:
					# Conservative tile distance: allow 17m nearer LOD.
					var dist:=maxf(0.,p.origin.distance_to(eye)-17.)
					var lod:=0 if dist<27. else (1 if dist<55. else (2 if dist<92. else 3))
					var variant:=posmod(roundi(p.origin.x*23.+p.origin.z*39.),4)
					tris+=floori(trees._wood(variant,false,lod).surface_get_array_index_len(0)/3.)
				if q.z>=-.1:continue
				var sx:=960.+960.*q.x/(-q.z*tan(deg_to_rad(35.))*1920./1080.)
				var sy:=540.-540.*q.y/(-q.z*tan(deg_to_rad(35.)))
				if sx>=1120 and sx<=1919 and sy>=0 and sy<=480:
					if group==1:count+=1
					else:count_old+=1
		extra_right[id]=count
		original_right[id]=count_old
		max_added_tris=maxi(max_added_tris,tris)
	print('OUTER_VIEW upper_right original=',original_right,' added=',extra_right,' max_full_wood_tris=',max_added_tris)
	if extra.size()<100 or extra.size()>350 or max_added_tris>300000:failures+=1;printerr('extra budget')
	print('CASIMBU_OUTER meshes=',meshes,' triangles=',outer.terrain_triangles,' actual_triangles_checked=',tests,' winding_bad=',winding,' min_radius=',minr,' relief=',top_min,'..',top_max,' sampled_roots=',seated.size(),' original_outside=',outside,' corrected=',moved,' optional_extra=',extra.size(),' max_root_error=',max_root_error,' max_triangle_error=',max_triangle_error,' bad_triangle=',bad_triangle,' bad_root=',bad_root,' failures=',failures)
	world.free()
	quit(1 if failures else 0)
