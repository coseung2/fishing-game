extends SceneTree
## Run after LFS/import on desktop Godot 4.6.1:
## godot --headless --audio-driver Dummy --script res://tools/scenery/casimbu/GroundTrial.gd
const Ground := preload('res://maps/photoreal/CasimbuGround.gd')
const Place := preload('res://maps/CasimbuRiffle.gd')
func _initialize() -> void:
	call_deferred('_run')
func _run() -> void:
	var world = Place.new()
	world.scanned = false
	world.terrain()
	var old: MeshInstance3D = world._land
	var old_arrays := old.mesh.surface_get_arrays(0)
	var samples := PackedFloat32Array()
	for z in range(-42,42,4):
		for x in range(-38,38,3):
			samples.append(world.drawn_height(x+.137,z+.261))
	world.scanned = true
	var soil = Ground.lay(world)
	if soil == null:
		printerr('Casimbu ground: missing scans/import')
		world.free()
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
	if result.count < 100 or result.count > 1050: failures += 1
	print('CASIMBU_GROUND samples=',idx,' unchanged_grid=', failures==0,' loose_stones=',result.count,' failures=',failures)
	world.free()
	quit(0 if failures==0 else 1)
