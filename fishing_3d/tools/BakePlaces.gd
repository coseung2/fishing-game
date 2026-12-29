extends SceneTree
## Works out what maps/Baked.gd keeps for each place and writes maps/baked/.
## Run it with Forward+ after changing a place's ground, hills or stones:
##   godot --path . --rendering-method forward_plus --script res://tools/BakePlaces.gd [++ <place id> ...]
## Every place is then built again from its file, and has to come out the same.

const Baked := preload('res://maps/Baked.gd')
const Fidelity := preload('res://maps/Fidelity.gd')
const MapCatalog := preload('res://maps/MapCatalog.gd')


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not Fidelity.photoreal():
		printerr('BAKE needs Forward+')
		quit(1)
		return
	var wanted := OS.get_cmdline_user_args()
	var failed := 0
	for place: Dictionary in MapCatalog.PLACES:
		if not wanted.is_empty() and place.id not in wanted: continue
		Baked.recording = true
		var live: Node3D = MapCatalog.create(place.id)
		var t0 := Time.get_ticks_msec()
		live.make()
		var t1 := Time.get_ticks_msec()
		Baked.recording = false
		var size := Baked.write(place.id, place.script, live.bake.parts)
		if size <= 0 or Baked.stored_key(place.id) != Baked.key_of(place.id, place.script):
			failed += 1
			printerr('BAKE could not write binary/key for ' + place.id)
			live.free()
			continue
		var before := _print_of(live)
		var parts: Array = live.bake.parts.keys()
		live.free()
		var again: Node3D = MapCatalog.create(place.id)
		var t2 := Time.get_ticks_msec()
		again.make()
		var t3 := Time.get_ticks_msec()
		var same: bool = before == _print_of(again) and again.bake.parts.size() == parts.size()
		again.free()
		if not same: failed += 1
		print('BAKE %-22s %s  live %4d ms  baked %4d ms  %4d KB  %s' % [place.id, 'same' if same else 'DIFFERENT', t1 - t0, t3 - t2, size / 1024, parts])
		await process_frame
	print('BAKE done, %d different' % failed)
	quit(1 if failed else 0)


## Everything drawn and everything solid, boiled down to one text.
func _print_of(world: Node) -> String:
	var all := HashingContext.new()
	all.start(HashingContext.HASH_SHA256)
	for node: Node in world.find_children('*', 'Node3D', true, false):
		all.update(var_to_bytes([node.get_class(), (node as Node3D).transform]))
		if node is MultiMeshInstance3D and node.multimesh != null: all.update(var_to_bytes(node.multimesh.buffer))
		elif node is MeshInstance3D and node.mesh is ArrayMesh:
			for i in node.mesh.get_surface_count(): all.update(var_to_bytes(node.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]))
	return all.finish().hex_encode()
