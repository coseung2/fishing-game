extends SceneTree
## Execute after import in an empty XDG profile: --headless --audio-driver Dummy.
const BASE := "res://maps/dala_sunset/"
const DT := 1.0 / 60.0
var n := 0
var fails := 0
func check(ok:bool, name:String)->void:
	n += 1
	if not ok:
		fails += 1
		printerr("FAIL ",name)
	else: print("PASS ",name)

func _initialize()->void:
	run.call_deferred()
func key(down:bool)->void:
	var e:=InputEventKey.new()
	e.physical_keycode=KEY_W
	e.pressed=down
	Input.parse_input_event(e)
	Input.flush_buffered_events()
func run()->void:
	if DisplayServer.get_name()!="headless":
		printerr("This automated walking test requires an isolated headless profile.")
		quit(2)
		return
	var game=load(BASE+"DalaLake.tscn").instantiate()
	check(game.save_path=="user://dala_sunset/journal.json" and game.aquarium_save_path.begins_with("user://dala_sunset/") and game._shop_profile_dir=="user://dala_sunset/","dedicated save paths before entering tree")
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.set_process_input(false)
	game.landing.set_process(false)
	game.start_from_title(false)
	check(game.screen=="play" and game.w.place_id=="dala_sunset","title-to-play enters the real pilot without switching maps")
	await physics_frame
	await process_frame
	var m=game.w
	var p:CharacterBody3D=game.p
	check(game.map_id=="dala_sunset" and not game.MapCatalog.ids().has(game.map_id),"opt-in map; catalog unchanged")
	check(game.picker.place_name.text=="달아항 · 일몰 시범" and game.picker.survey_thumb!=null and not game.travel("sanbit_reservoir"),"dedicated live place card and no accidental public-map travel")
	check(m.geo.valid() and m.geo.h.size()==8281 and m.geo.s.size()==8281,"generator f32le SHA256 verified at runtime")
	check(m.species_weights()==game.MapCatalog.BREAKWATER,"existing marine gameplay pool, not freshwater fallback")
	check(m.water.global_position.y==0 and m.cast_blocked(Vector3(451,0,1)),"zero datum and outside AOI rejected")
	var s:Vector3=m.spawn().position
	check(Vector2(s.x,s.z).distance_to(Vector2(267.045057,23.675401))<.001,"registered spot unchanged")
	check(absf(s.y+1.59-float(m.geo.horizon.eye_m))<.001 and absf(p.eye.fov-68)<.001,"DSM horizon and real Walker eye agree")
	var sp:float=m.shore(s.x,s.z)
	check(sp>12 and sp<16,"spot inland; no relocated coast or fictional platform")
	var reset:Vector3=m.reset_point().position
	check(m.shore(reset.x,reset.z)>0 and m.shore(reset.x,reset.z)<6 and reset.y>=0,"R returns to actual forward casting bank, not the inland photo point")
	check(absf(angle_difference(p.rotation.y,-deg_to_rad(240)))<.0001 and absf(p.eye.rotation.x+.11)<.0001,"real eye bearing and pitch")
	var vertex_set := {}
	var triangle_indices := 0
	var worst_vertex := 0.0
	for surface in m._land.mesh.get_surface_count():
		var arrays: Array = m._land.mesh.surface_get_arrays(surface)
		triangle_indices += arrays[Mesh.ARRAY_INDEX].size()
		for v: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
			vertex_set[Vector2(v.x,v.z)] = true
			worst_vertex = maxf(worst_vertex,absf(v.y-m.height(v.x,v.z)))
	check(vertex_set.size()==8281 and triangle_indices==48600,"91x91 unique vertices and 16200 terrain triangles")
	check(worst_vertex<.0001,"all mesh vertices agree: "+str(worst_vertex))
	var hits:=0
	var worst:=0.0
	for j in 13:
		for i in 13:
			var x:float=-441.3+i*72.3
			var z:float=-441.7+j*72.7
			var query:=PhysicsRayQueryParameters3D.create(Vector3(x,400,z),Vector3(x,-28,z))
			query.exclude=[p.get_rid()]
			var hit:=p.get_world_3d().direct_space_state.intersect_ray(query)
			if not hit.is_empty() and hit.collider.get_parent()==m._land:
				hits+=1
				worst=maxf(worst,absf(hit.position.y-m.height(x,z)))
	check(hits==169 and worst<.005,"%d triangle-interior collision rays max %.6f m" % [hits,worst])
	for k in 20:
		await physics_frame
		p.step(DT,true)
	check(p.is_on_floor() and absf(p.position.y-s.y)<.13,"actual Walker supported at photo point")
	# The photo registration is 14m inland: keep the standard <=6m cast rule.
	var f=game.f
	if not f.bail_open: f.toggle_bail()
	f.click(true,p,m);f.tick(1.6,p);f.click(false,p,m)
	check(f.phase!="flight" and f.phase!="wait","no cast from survey origin beyond 6m")
	f.cancel()
	p.rotation.y=PI # walk south, toward nearest surveyed shore, not west through hillside
	key(true)
	for k in 240:
		await physics_frame
		p.step(DT,true)
		if m.shore(p.position.x,p.position.z)<4.3: break
	key(false)
	for k in 12:
		await physics_frame
		p.step(DT,true)
	var d:float=m.shore(p.position.x,p.position.z)
	check(p.is_on_floor() and d>0.0 and d<6.0 and p.position.distance_to(s)>7.0,"walked actual dry slope to shore: "+str(p.position)+" signed="+str(d))
	var start:Vector3=p.position
	p.rotation.y=-deg_to_rad(205)
	for charge in [.7,1.6]:
		if not f.bail_open: f.toggle_bail()
		f.click(true,p,m);f.tick(charge,p);f.click(false,p,m)
		check(f.phase=="flight" and m.height(f.target.x,f.target.z)<=-.12 and not m.cast_blocked(f.target),"real %.1fs cast: distance %.2fm synthetic depth %.2fm" % [charge,start.distance_to(f.target),-m.height(f.target.x,f.target.z)])
		f.tick(f.FLIGHT_S+.05,p)
		check(f.phase=="wait","actual float splashdown")
		f.cancel()
	check(not FileAccess.file_exists("user://reservoir_demo_v1.json"),"production save not created in empty test profile")
	game.free()
	await process_frame
	print("DALA: ",n," checks, ",fails," failures")
	quit(1 if fails else 0)
