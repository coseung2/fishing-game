extends SceneTree
## Actual entry scene, title Return, steering arrows, W, V, LMB and Q.
## This probe never assigns player/camera transforms, velocity, or fishing phases.
var game
var bad := 0
var ticks := 0
var walked := 0.0
var largest_step := 0.0
var min_y := INF
var max_radius := 0.0
var visited := {}
var trace: FileAccess

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, label: String) -> bool:
	print("PASS " if ok else "FAIL ", label)
	if not ok: bad += 1
	return ok

func key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func tap(code: Key) -> void:
	key(code, true)
	key(code, false)

func mouse(down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.position = Vector2(300, 240)
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func pos() -> Vector2:
	return Vector2(game.p.position.x, game.p.position.z)

func frame() -> void:
	var before := pos()
	await physics_frame
	var q := pos()
	ticks += 1
	walked += before.distance_to(q)
	largest_step = maxf(largest_step, before.distance_to(q))
	max_radius = maxf(max_radius, q.length())
	min_y = minf(min_y, game.p.position.y)
	var loc: Dictionary = game.w.geo_coordinate(game.p.position)
	if not loc.is_empty(): visited[game.w.geo_index.tile_of(loc)] = true
	if ticks % 30 == 0:
		trace.store_line("%d,%.5f,%.5f,%.5f,%s,%s" % [ticks, q.x, game.p.position.y, q.y, game.p.is_on_floor(),game.f.phase])

func face(yaw: float) -> void:
	for i in 140:
		var delta := angle_difference(float(game.p.rotation.y), yaw)
		if absf(delta) < .026: return
		var k := KEY_LEFT if delta > 0 else KEY_RIGHT
		key(k, true)
		await frame()
		key(k, false)

func walk_to(goal: Vector2) -> bool:
	for i in 8000:
		var d := goal - pos()
		if d.length() < .55:
			key(KEY_W, false)
			for j in 6: await frame()
			print("WAYPOINT ", goal, " reached ", game.p.position, " shore=",game.w.shore(pos().x,pos().y))
			return true
		if i % 12 == 0:
			key(KEY_W, false)
			await face(atan2(-d.x,-d.y))
			key(KEY_W, true)
		await frame()
	key(KEY_W,false)
	return expect(false,"unable to reach "+str(goal)+" from "+str(game.p.position))

func cast_here(label: String, legal: bool) -> bool:
	await face(PI)
	if not game.f.bail_open: tap(KEY_V)
	var feet: Vector3 = game.p.position
	mouse(true)
	for i in 65: await frame()
	mouse(false)
	var phase: String = game.f.phase
	if not legal:
		return expect(phase=="idle",label+" inland LMB rejected; no flight")
	var target: Vector3 = game.f.target
	var c: Dictionary = game.w.geo_coordinate(target)
	print("CAST ",label," feet=",JSON.stringify(game.w.geo_coordinate(feet))," target=",JSON.stringify(c)," synthetic_depth_m=",-game.w.height(target.x,target.z))
	if not expect(phase == "flight" and c.get("water_body_id","") == game.w.SEA_ID and game.w.height(target.x,target.z) <= -.12 and game.w.shore(feet.x,feet.z) <= 6.0 and game.p.is_on_floor(),label+" real land→water flight"): return false
	for i in 180:
		await frame()
		if game.f.phase=="wait": break
	if not expect(game.f.phase=="wait", label+" float splashdown"): return false
	tap(KEY_Q)
	for i in 900:
		await frame()
		if game.f.phase=="idle": break
	return expect(game.f.phase=="idle",label+" Q retrieve completed")

func geom() -> void:
	var m = game.w
	var index = m.geo_index
	var geometry: Array = m._ground_shape(90,10.0,.40)
	var seen := {}
	var cells := {}
	var seams := 0
	var correct := true
	var ray_total := 0
	var ray_hit := 0
	var ray_err := 0.0
	var all_layers_ok := 0
	var tackle_first := 0
	var hasher := HashingContext.new()
	hasher.start(HashingContext.HASH_SHA256)
	for surf in m._land.mesh.get_surface_count():
		var body: StaticBody3D = m._land.get_child(surf)
		var tile: Vector2i=body.get_meta("tile")
		var b: Dictionary=index.vertex_bounds(tile)
		var width: int=b.max_e-b.min_e+1
		var rows: int=b.max_n-b.min_n+1
		var a: Array=m._land.mesh.surface_get_arrays(surf)
		var verts: PackedVector3Array=a[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array=a[Mesh.ARRAY_INDEX]
		var faces: PackedVector3Array=body.get_child(0).shape.get_faces()
		hasher.update(verts.to_byte_array())
		hasher.update(idx.to_byte_array())
		hasher.update(faces.to_byte_array())
		correct = correct and idx.size()==(rows-1)*(width-1)*6 and faces.size()==idx.size()
		for row in rows:
			for col in width:
				var v:=row*width+col
				var ref: Dictionary=index.sample_ref(tile,col,row)
				var orig: int=ref.source_index
				var p:=verts[v]
				correct=correct and p==geometry[Mesh.ARRAY_VERTEX][orig] and p.y==m.geo.h[orig] and a[Mesh.ARRAY_NORMAL][v].distance_to(geometry[Mesh.ARRAY_NORMAL][orig])<.0002 and a[Mesh.ARRAY_COLOR][v]==geometry[Mesh.ARRAY_COLOR][orig]
				if seen.has(orig):
					seams+=1
					correct=correct and seen[orig]==p
				seen[orig]=p
				if row+1<rows and col+1<width:
					correct=correct and not cells.has(orig)
					cells[orig]=true
					var fi: int=((index.source_max_n-ref.n)*90+ref.e-index.source_min_e)*6
					for corner in 6:
						var local_face := (row*(width-1)+col)*6+corner
						var v0: Vector3=geometry[Mesh.ARRAY_VERTEX][geometry[Mesh.ARRAY_INDEX][fi+corner]]
						correct=correct and faces[local_face]==v0 and verts[idx[local_face]]==v0
		# Cast on both sides and exactly at interior N/E seam midpoints.
		for side in 2:
			var bound: int=b.max_e if side==0 else b.max_n
			if bound>=45: continue
			var segments: int=(rows if side==0 else width)-1
			for seg in segments:
				for offset in [-.02,0.0,.02]:
					var x: float=bound*10+offset if side==0 else (b.min_e+seg+.5)*10
					var z: float=-(b.min_n+seg+.5)*10 if side==0 else -bound*10+offset
					var q:=PhysicsRayQueryParameters3D.create(Vector3(x,400,z),Vector3(x,-25,z))
					q.exclude=[game.p.get_rid()]
					var world: PhysicsDirectSpaceState3D=game.p.get_world_3d().direct_space_state
					# First verify the full scene. The existing line/lure-only WaterBlocks
					# sometimes occupy exactly the same wet triangles as the ground.
					var first: Dictionary=world.intersect_ray(q)
					if not first.is_empty():
						var is_tackle: bool=first.collider.get_parent()==m.blocks and first.collider.collision_layer==m.WaterBlocks.LAYER
						if is_tackle: tackle_first+=1
						if (is_tackle or first.collider.get_parent()==m._land) and absf(first.position.y-m.height(x,z))<.002: all_layers_ok+=1
					# Independently query WALKING terrain, not the line-only layer.
					# Mask selection on this measurement does not change either body or game input.
					q.collision_mask=body.collision_layer
					var hit: Dictionary=world.intersect_ray(q)
					ray_total+=1
					if not hit.is_empty() and hit.collider.get_parent()==m._land:
						ray_hit+=1
						ray_err=maxf(ray_err,absf(hit.position.y-m.height(x,z)))
	expect(all_layers_ok==ray_total,"all-layer scene rays %d/%d, existing line/lure-only WaterBlocks first %d; both match actual surface"%[all_layers_ok,ray_total,tackle_first])
	print("GEOMETRY_SHA256 ",hasher.finish().hex_encode())
	expect(correct and seen.size()==8281 and cells.size()==8100 and seams>0 and m._land.get_child_count()==64 and m._land.mesh.get_surface_count()==64,"64 real tile surfaces and bodies, %d original samples, %d cells, %d repeated seam vertices; visual normals/colors, winding and all collision faces equal source"%[seen.size(),cells.size(),seams])
	expect(ray_total==3780 and ray_hit==ray_total and ray_err<.002,"interior seam/on-either-side physics rays %d/%d, max %.8fm"%[ray_hit,ray_total,ray_err])
	var a: Dictionary=m.geo_coordinate(game.p.position)
	var u: Dictionary=index.to_utm(a)
	var back: Dictionary=index.from_utm(u.easting_m,u.northing_m,a.water_body_id)
	expect(index.to_local(back,game.p.position.y).distance_to(game.p.position)<.001 and a.water_body_id=="","registered point UTM/local roundtrip, dry land has no water ID")
	var bad_water:=a.duplicate()
	bad_water.water_body_id=m.SEA_ID
	expect(m.read_geo_coordinate(bad_water).is_empty() and m.read_geo_coordinate(a).tile==index.tile_of(a),"dry spot rejects forged water ID; readback has no movement side effect")
	var wrong:=a.duplicate()
	wrong.geo_version=2
	expect(not index.valid_coordinate(wrong) and m.geo_coordinate(Vector3(451,0,0)).is_empty(),"foreign version / outside extent rejected")

func run() -> void:
	if DisplayServer.get_name()!="headless":
		quit(2)
		return
	game=load("res://maps/dala_sunset/DalaLake.tscn").instantiate()
	root.add_child(game)
	await physics_frame
	await process_frame
	expect(game.screen=="intro","real scene starts at title")
	tap(KEY_ENTER)
	for i in 25: await physics_frame
	trace=FileAccess.open("user://dala_sunset/route.csv",FileAccess.WRITE)
	trace.store_line("physics_tick,east_m,y_m,south_m,on_floor,angling_phase")
	expect(game.screen=="play" and game.map_id=="dala_sunset" and not game.MapCatalog.ids().has(game.map_id),"Return enters private Dala, no public catalog registration")
	expect(pos().distance_to(Vector2(267.045057,23.675401))<.001 and absf(game.p.eye.fov-68)<.01 and absf(angle_difference(game.p.rotation.y,-deg_to_rad(240)))<.001,"approved origin and heading/FOV")
	geom()
	var ok:=await cast_here("reference",false)
	if ok: ok=await walk_to(Vector2(267.045,33.9))
	var start:=pos()
	if ok: ok=await cast_here("A",true)
	if ok: ok=await walk_to(Vector2(261.0,20.0))
	if ok: ok=await walk_to(Vector2(0.0,20.0))
	if ok: ok=await walk_to(Vector2(0.0,47.0))
	var finish:=pos()
	if ok: ok=await cast_here("B",true)
	expect(ok and start.distance_to(finish)>=200.0 and largest_step<.15 and min_y>=-.04 and max_radius<=449.0,"contiguous real Walker route, separation %.3fm, walked %.3fm, max horizontal tick %.5fm, min y %.4fm, max radius %.3fm, tiles %s"%[start.distance_to(finish),walked,largest_step,min_y,max_radius,visited.keys()])
	expect(game.save_path.begins_with("user://dala_sunset/") and not FileAccess.file_exists("user://reservoir_demo_v1.json"),"default production save absent")
	trace.close()
	game.free()
	await process_frame
	print("DALA_TILE_ROUTE failures=",bad)
	quit(1 if bad else 0)
