extends SceneTree
## Headless asset import/placement/batching trial, independent of the huge map.
## Tests actual imported GLBs and material names; does not claim Forward+ look,
## performance, complete map interactions, or Windows validation.
const Village := preload("res://maps/photoreal/harbour/HarbourVillage.gd")

class Hill:
	extends Node3D
	var solid_calls: Array[Dictionary] = []
	func height(_x: float,z: float) -> float:
		return 1.2+maxf(0.0,z-54.0)*.43
	func solid(p: Vector3,s: Vector3) -> void:
		solid_calls.append({"position":p,"size":s})

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, why: String) -> void:
	if not ok:
		failures.append(why)
		push_error(why)


func _run() -> void:
	var world := Hill.new()
	root.add_child(world)
	var kit := Village.new()
	if not kit.prepare():
		push_error("VILLAGE_TRIAL: asset preflight failed")
		world.queue_free()
		quit(1)
		return
	# Replicate the baseline deterministic layout. No RNG is passed into the
	# helper: lot rectangles and sequence of surviving front-row buildings remain
	# exactly the original x/z layout, with different y only for upper houses.
	var rng := RandomNumberGenerator.new()
	rng.seed = 9014
	var serial := 0
	var near_expected := 0
	var far_expected := 0
	var lot_rects: Array[Rect2] = []
	var row0 := 0
	var lane_total := 0
	var baseline_palettes: Dictionary = {}
	var front_palettes: Dictionary = {}
	var cooperative_done := false
	for row in 5:
		var x := -7.0+row*3.0
		var last_end := INF
		while x < 44.0:
			var w := rng.randf_range(6.0,10.5)
			var d := rng.randf_range(6.0,7.6)
			var at := Vector3(x+w*.5,0,49.0+row*9.4+rng.randf_range(-.8,.8))
			if at.x+w*.5>46.0:
				break
			at.y = world.height(at.x,at.z-d*.5)
			if row>2 and rng.randf()<.34+.14*(row-3):
				x+=w*.8
				continue
			lot_rects.append(Rect2(at.x-w*.5-1.4,at.z-d*.5-2.2,w+2.8,d+3.4))
			var gable := rng.randf()<.42
			var storeys := 1 if gable else rng.randi_range(2,3)
			if row>1:
				storeys=mini(storeys,2 if row==2 else 1+serial%2)
			var turn := PI+rng.randfn(0.0,.03)
			# The original row 0 first non-gable building uses Fishery/cooperative.
			if row==0 and not gable and not cooperative_done:
				cooperative_done=true
			else:
				baseline_palettes[serial%5]=true
				if row==0:
					front_palettes[serial%5]=true
			if row==0:
				row0+=1
				_check(not kit.add_house(Transform3D(Basis(Vector3.UP,turn),at),Vector2(w,d),row,serial,gable,storeys),"front row must not be replaced")
				_check(not kit.add_yard(world,at,w,d,row,serial),"front row must not make new terraces")
			else:
				var house_at := kit.pad_position(world,at,w,d)
				_check(house_at.y >= at.y and is_equal_approx(house_at.x,at.x) and is_equal_approx(house_at.z,at.z),"pad may raise height only")
				_check(kit.add_yard(world,house_at,w,d,row,serial),"yard placement failed")
				if at.x-w*.5-last_end>1.0 and at.x-w*.5-last_end<9.0:
					if kit.add_steps(world,(at.x-w*.5+last_end)*.5,at.z-d*.5-2.4,minf(at.x-w*.5-last_end-.35,1.7),row,serial):
						lane_total+=1
				_check(kit.add_house(Transform3D(Basis(Vector3.UP,turn),house_at),Vector2(w,d),row,serial,gable,storeys),"house placement failed")
				_check(kit.house_height(row,serial,gable,storeys)>2.4,"invalid height")
				if row==1:
					near_expected+=1
				else:
					far_expected+=1
			last_end=at.x+w*.5
			x+=w+rng.randf_range(1.2,3.4)
			serial+=1
	var stats := kit.finish(world)
	_check(stats.get("houses",-1)==near_expected+far_expected,"house count mismatch")
	_check(stats.get("near",-1)==near_expected and stats.get("far",-1)==far_expected,"LOD count mismatch")
	_check(stats.get("surfaces",99)<=8 and stats.get("surfaces",0)>0,"batch surface budget exceeded")
	_check(world.solid_calls.size()==near_expected+far_expected,"one coarse yard collision per upper house")
	_check(lot_rects.size()==near_expected+far_expected+row0,"lot count mismatch")
	var actual_surfaces := 0
	var actual_triangles := 0
	for child in world.get_children():
		if child is MultiMeshInstance3D:
			var chunk := child as MultiMeshInstance3D
			_check(chunk.material_override!=null,"missing material override")
			_check(chunk.multimesh!=null and chunk.multimesh.instance_count>0,"empty masonry chunk")
			_check(chunk.visibility_range_end>chunk.visibility_range_begin,"empty visibility range")
			if chunk.multimesh==null:continue
			var cmesh := chunk.multimesh.mesh as ArrayMesh
			_check(cmesh!=null and cmesh.get_surface_count()==1,"one surface per masonry chunk")
			if cmesh==null:continue
			var ca := cmesh.surface_get_arrays(0)
			var cvs: PackedVector3Array = ca[Mesh.ARRAY_VERTEX]
			var cns: PackedVector3Array = ca[Mesh.ARRAY_NORMAL]
			var cix: PackedInt32Array = ca[Mesh.ARRAY_INDEX]
			_check(cvs.size()==cns.size() and cix.size()%3==0,"invalid indexed masonry chunk")
			_check(ca[Mesh.ARRAY_TEX_UV].size()==cvs.size() and ca[Mesh.ARRAY_COLOR].size()==cvs.size(),"lost masonry attributes")
			actual_triangles += floori(float(cix.size())/3.0)*chunk.multimesh.instance_count
			continue
		var instance := child as MeshInstance3D
		_check(instance!=null,"unexpected drawn node")
		if instance==null:
			continue
		_check(instance.material_override!=null,"missing material override")
		_check(instance.mesh.get_surface_count()==1,"one surface per batch")
		actual_surfaces+=instance.mesh.get_surface_count()
		var arrays := instance.mesh.surface_get_arrays(0)
		var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var ix: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		_check(vs.size()==ns.size() and ix.size()%3==0,"invalid indexed batch")
		_check(arrays[Mesh.ARRAY_TEX_UV].size()==vs.size() and arrays[Mesh.ARRAY_COLOR].size()==vs.size(),"lost vertex attributes")
		var valid := true
		for v in vs:
			if not v.is_finite():
				valid=false
				break
		for n in ns:
			if not n.is_finite() or absf(n.length()-1.0)>.025:
				valid=false
				break
		for i in ix:
			if i<0 or i>=vs.size():
				valid=false
				break
		_check(valid,"nonfinite geometry, invalid normal, or out-of-range index")
		actual_triangles+=floori(float(ix.size())/3.0)
	_check(actual_surfaces==stats.get("surfaces",-1) and actual_triangles==stats.get("triangles",-1),"batch totals mismatch")
	_check(kit.finish(world).is_empty(),"finish must not add another copy")
	print("HARBOUR_VILLAGE_TRIAL row0=%d lanes=%d lots=%d original_palette_groups=%d remaining_front_palette_groups=%d cooperative=%s stats=%s failures=%d" % [row0,lane_total,lot_rects.size(),baseline_palettes.size(),front_palettes.size(),str(cooperative_done),str(stats),failures.size()])
	world.queue_free()
	quit(0 if failures.is_empty() else 1)
