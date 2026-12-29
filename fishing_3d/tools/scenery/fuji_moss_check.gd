extends SceneTree
## Where Fuji lake's moss pads are really drawn, against the ground under each.
## The creeping shader takes its height from a GroundPatch, which this place has
## none of, unless the pad's material says `bare`. Needs Forward+:
##   godot --path . --rendering-method forward_plus --script res://tools/scenery/fuji_moss_check.gd

const MapCatalog := preload('res://maps/MapCatalog.gd')
const Cover := preload('res://maps/photoreal/ScanCover.gd')


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world: Node3D = MapCatalog.create('fuji_lake')
	world.make()
	var laid: Dictionary = world.get_meta('moss', {})
	if laid.is_empty():
		printerr('MOSS none laid (needs Forward+)')
		quit(1)
		return
	# Which heap a drawn pad is from, by where it stands on the ground plan.
	var heap := {}
	for where: String in laid:
		for t: Transform3D in laid[where]: heap[_key(t.origin)] = where
	var near := {}
	for form: Array in Cover.forms(world, 'weed_moss'): near[form[0]] = true
	var rows := {}
	for child in world.get_children():
		var node := child as MultiMeshInstance3D
		if node == null or not near.has(node.multimesh.mesh): continue
		var box: AABB = node.multimesh.mesh.get_aabb()
		var skin := node.material_override as ShaderMaterial
		if skin == null: skin = node.multimesh.mesh.surface_get_material(0) as ShaderMaterial
		var value: Variant = skin.get_shader_parameter('bare')
		var bare := value != null and float(value) > .5
		for i in node.multimesh.instance_count:
			var t := node.multimesh.get_instance_transform(i)
			t.origin += node.position
			var where: String = heap.get(_key(t.origin), 'other')
			if not rows.has(where): rows[where] = [0, 0, 0, 0]
			var row: Array = rows[where]
			row[0] += 1
			# Unfed, the ground the shader asks reads 0: the water's level.
			var base := t.origin.y if bare else 0.0
			var top := base - .006 + box.end.y * t.basis.y.length()
			var under: float = world.drawn_height(t.origin.x, t.origin.z)
			if under > top: row[1] += 1
			elif under < base - .08: row[2] += 1
			else: row[3] += 1
	var total := [0, 0, 0, 0]
	for where: String in rows:
		var row: Array = rows[where]
		for n in 4: total[n] += row[n]
		print('MOSS %-12s drawn %4d, under the ground %4d, in the air or over water %4d, on the ground %4d' % [where, row[0], row[1], row[2], row[3]])
	print('MOSS %-12s drawn %4d, under the ground %4d, in the air or over water %4d, on the ground %4d' % ['all', total[0], total[1], total[2], total[3]])
	world.free()
	quit(0)


func _key(at: Vector3) -> Vector2i:
	return Vector2i(roundi(at.x * 100.0), roundi(at.z * 100.0))
