extends SceneTree
## Run after LFS/import on desktop Godot 4.6.1:
## godot --headless --audio-driver Dummy --script res://tools/scenery/casimbu/GroundTrial.gd
const Ground := preload('res://maps/photoreal/CasimbuGround.gd')
const Place := preload('res://maps/CasimbuRiffle.gd')
func _initialize() -> void:
	call_deferred('_run')
func _region_trial() -> Dictionary:
	var failures:=0
	var samples:=0
	var min_sand:=1.0
	var max_sand:=0.0
	var min_gravel:=1.0
	var max_gravel:=0.0
	var min_leaf:=1.0
	var max_leaf:=0.0
	var west_breakup:=0.0
	for z in range(-45,61,2):
		var center:=Ground._cx(z)
		var width:=15.0+2.5*sin(z*.05+.3)
		for direction: float in [-1.0,1.0]:
			for d: float in [-7.0,-3.0,-1.0,0.0,1.0,4.0,7.0,12.0,18.0]:
				var x:=center+direction*(width+d)
				var w:=Ground.regions(x,z)
				samples+=1
				if absf(w.x+w.y+w.z+w.w-1.0)>1e-5 or minf(minf(w.x,w.y),minf(w.z,w.w)) < -1e-6: failures+=1
				if d<=-1.0 and w.x>1e-5: failures+=1
				if (direction>0.0 and d>=7.0) or d>=18.0:
					if w.x<.999 or w.z>1e-5: failures+=1
					var leaf:=Ground.litter_share(x,z)
					min_leaf=minf(min_leaf,leaf)
					max_leaf=maxf(max_leaf,leaf)
				if d<=-3.0 and z >= -12 and z<=23:
					min_sand=minf(min_sand,w.y)
					max_sand=maxf(max_sand,w.y)
					min_gravel=minf(min_gravel,w.z)
					max_gravel=maxf(max_gravel,w.z)
		if z>=27 and z<=39:
			var a:=Ground.beach_preference(center-width-5.0,z)
			var b:=Ground.beach_preference(center-width-13.0,z)
			west_breakup=maxf(west_breakup,absf(a-b))
	if min_sand>.32 or max_sand<.78 or min_gravel>.14 or max_gravel<.44: failures+=1
	if min_leaf>.16 or max_leaf<.44 or west_breakup<.08: failures+=1
	return {'failures':failures,'samples':samples,'sand_range':Vector2(min_sand,max_sand),'gravel_range':Vector2(min_gravel,max_gravel),'litter_range':Vector2(min_leaf,max_leaf),'west_breakup':west_breakup}

func _dispose(world) -> void:
	# terrain-only construction intentionally never parents the weather
	# helper nodes; free these test-only orphans before the main world.
	for node in [world.sun,world.reflection,world.mirror]:
		if is_instance_valid(node) and node.get_parent()==null: node.free()
	world.free()

func _run() -> void:
	var world = Place.new()
	world.scanned = false
	world.terrain()
	var old: MeshInstance3D = world._land
	var old_arrays := old.mesh.surface_get_arrays(0)
	var old_shapes := []
	for child in old.find_children('*','CollisionShape3D',true,false):
		old_shapes.append([child,child.shape,child.shape.get_faces()])
	world.enable_private_construction_rng()
	world._seed_construction(52817)
	var construction_state: int=world._construction_rng.state
	var motion_state: int=world.motion_rng.state
	var casts: Array=[]
	for z in range(-30,36,3):
		for x in range(-18,19,3): casts.append([Vector3(x,0,z),world.cast_blocked(Vector3(x,0,z))])
	var samples := PackedFloat32Array()
	for z in range(-42,42,4):
		for x in range(-38,38,3):
			samples.append(world.drawn_height(x+.137,z+.261))
	world.scanned = true
	var soil = Ground.lay(world)
	if soil == null:
		printerr('Casimbu ground: missing scans/import')
		_dispose(world)
		quit(1)
		return
	var idx := 0
	var failures := 0
	for z in range(-42,42,4):
		for x in range(-38,38,3):
			if absf(world.drawn_height(x+.137,z+.261)-samples[idx]) > .000005: failures += 1
			idx += 1
	if world._land != old or old.mesh.surface_get_arrays(0) != old_arrays: failures += 1
	var result = Ground.scatter(world,soil)
	if result.shore_count < 100 or result.shore_count > 1050 or result.bed_count < 25 or result.bed_count>560: failures += 1
	var shapes:=old.find_children('*','CollisionShape3D',true,false)
	if shapes.size()!=old_shapes.size(): failures+=1
	for row in old_shapes:
		if row[0].shape!=row[1] or row[0].shape.get_faces()!=row[2]: failures+=1
	for cast in casts:
		if world.cast_blocked(cast[0])!=cast[1]: failures+=1
	if world._construction_rng.state!=construction_state or world.motion_rng.state!=motion_state: failures+=1
	var mat: ShaderMaterial=old.material_override
	for family in ['main','alt','beach','soil','rock']:
		for suffix in ['_albedo','_normal','_arm']:
			if mat.get_shader_parameter(family+suffix)==null: failures+=1
	var zones:=_region_trial()
	failures+=zones.failures
	print('CASIMBU_GROUND samples=',idx,' collisions=',shapes.size(),' casts=',casts.size(),' unchanged_grid=',failures==0,' shore_stones=',result.shore_count,' submerged_cobbles=',result.bed_count,' regions=',zones,' failures=',failures)
	_dispose(world)
	quit(0 if failures==0 else 1)
