extends "res://tools/CheckedTree.gd"
## CI: (?m)^CYPRESS_BAKED_ARRIVAL: [1-9]\d* checks, 0 failures$
## The same scanned layout used by YoyoTrial, not a Forward+ time/screen test.
## Record and deserialize to memory: never modify a shipped bake or regular save.
const Catalog := preload('res://maps/MapCatalog.gd')
const Baked := preload('res://maps/Baked.gd')
const Yoyo := preload('res://maps/YoyoBayou.gd')
const Lake := preload('res://Lake.tscn')
const ID := 'cypress_bayou'
var checks := 0
var failures := 0

func check(ok:bool, note:String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr('CYPRESS_BAKED_FAIL ',note)

func _initialize() -> void:
	run.call_deferred()

func scanned_map():
	var world = Catalog.create(ID)
	world.scanned = true
	return world

## Inject the decoded parts at exactly the boundary between MapBase.make and
## build; Lake's real arrival, yoyo.setup and six bough views still run unmocked.
func replay(parts:Dictionary):
	var world = scanned_map()
	world._learn_look()
	world.bake = Baked.new()
	world.bake.parts = parts
	world._made = true
	world.build()
	return world

func geometry(world) -> PackedByteArray:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	var surfaces := {}
	for n in world.find_children('*','Node3D',true,false):
		h.update(var_to_bytes([n.get_class(),n.transform]))
		if n is CollisionShape3D and n.shape is CylinderShape3D:
			h.update(var_to_bytes([n.shape.radius,n.shape.height]))
		if n is MultiMeshInstance3D and n.multimesh != null:
			h.update(var_to_bytes([n.multimesh.instance_count,n.multimesh.custom_aabb,n.get_meta(&'laid',[])]))
			# Hash each distinct real moss surface once, across host forms/LODs.
			var mesh := n.multimesh.mesh as ArrayMesh
			if n.has_meta(&'cypress_pass') and mesh != null and mesh.get_surface_count() == 3 and not surfaces.has(mesh.get_instance_id()):
				surfaces[mesh.get_instance_id()] = true
				h.update(var_to_bytes(mesh.surface_get_arrays(2)))
	return h.finish()

func enter(g, world) -> bool:
	g._ahead = world
	g._ahead_id = ID
	g._ahead_work = null
	return g.travel(ID)

func run() -> void:
	var live = scanned_map()
	Baked.recording = true
	live.make()
	Baked.recording = false
	var seeded:int = live._construction_rng.state
	var layout := geometry(live)
	var raw := var_to_bytes(live.bake.parts)
	var decoded:Dictionary = bytes_to_var(raw)
	var selected:Array = live.baked_yoyo.get('sites',[]).duplicate(true)
	check(selected.size() == 6,'six authored yoyo sites')
	check(decoded.has('ground_0') and decoded.has('cypress_forest_floor_0') and decoded.has('cypress_yoyo_0'),'named value parts')
	var moss := 0
	for key:String in decoded:
		if key.begins_with('cypress_moss_'):
			moss += 1
			check(key.ends_with('_0') and (decoded[key][Mesh.ARRAY_VERTEX] as PackedVector3Array).size() > 0,'one surface per host/LOD')
	check(moss == 12,'three hosts x four LODs')

	var dir := 'user://cypress_baked_trial_%d_%d' % [OS.get_process_id(),Time.get_ticks_usec()]
	if DirAccess.dir_exists_absolute(dir):
		printerr("trial profile already exists"); quit(1); return
	DirAccess.make_dir_recursive_absolute(dir)
	var game = Lake.instantiate()
	game.save_path = dir.path_join('journal.json')
	game.aquarium_save_path = dir.path_join('tank.json')
	game._shop_profile_dir = dir
	root.add_child(game)
	await process_frame
	game.menu('play')
	# No yoyo part (old/stale/nonexistent bake). The live setup selects sites
	# and then sets the tag/root_yaw from its actual bough meshes.
	live.baked_yoyo = {}
	Yoyo._sites_cache.clear()
	check(enter(game,live), 'original live arrival')
	var installed: Array = game.yoyo.sites.duplicate(true)
	check(installed.size() == 6 and not Yoyo._sites_cache.is_empty(), 'natural finder fallback')
	for i in mini(selected.size(),installed.size()):
		check(installed[i].key == selected[i].key and installed[i].stand == selected[i].stand,'same live site/standing place')
	check(game.travel('sanbit_reservoir'),'leave live map')
	await process_frame
	for visit in 2:
		var world = replay(decoded)
		check(geometry(world) == layout and world._construction_rng.state == seeded,'geometry/mesh/collisions and RNG identical')
		var stored_input = decoded.cypress_yoyo_0.inputs.duplicate()
		if visit == 1:
			# A moved cylinder changes the actual inputs. Outside the playable
			# circle the six legal choices stay the same, so the fresh finder
			# must still install them instead of trusting the stale empty list.
			world.baked_yoyo = {'inputs':stored_input, 'sites':[]}
			var body := StaticBody3D.new()
			body.position = Vector3(150,1,153)
			var obstacle := CollisionShape3D.new()
			obstacle.position = Vector3(2,0,-1)
			obstacle.shape = CylinderShape3D.new()
			body.add_child(obstacle)
			world.add_child(body)
			Yoyo._props_map = 0
			check(Yoyo._props(world).has(Vector3(152,152,(obstacle.shape as CylinderShape3D).radius)),'detached nested collider position')
		Yoyo._sites_cache.clear()
		check(enter(game,world),'Lake.travel entered bayou')
		check(game.yoyo != null and game.yoyo.sites == installed and game.yoyo._views.size() == selected.size(),'actual installed sites/views')
		check(Yoyo._sites_cache.is_empty() == (visit == 0),'fast hit vs actual fresh finder')
		check(decoded.cypress_yoyo_0.inputs == stored_input and var_to_bytes(decoded) == raw,'stored parts unmodified across arrivals')
		check(game.travel('sanbit_reservoir'),'leave/re-enter via Lake.travel')
		await process_frame
	game.queue_free()
	await process_frame
	await process_frame
	clear_trial(dir)
	print('CYPRESS_BAKED_ARRIVAL: %d checks, %d failures' % [checks,failures])
	quit(1 if failures else 0)

func clear_trial(dir:String) -> void:
	for name in DirAccess.get_files_at(dir): DirAccess.remove_absolute(dir.path_join(name))
	for name in DirAccess.get_directories_at(dir): clear_trial(dir.path_join(name))
	DirAccess.remove_absolute(dir)
