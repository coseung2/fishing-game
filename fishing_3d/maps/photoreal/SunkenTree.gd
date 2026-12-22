extends RefCounted
## A dead tree fallen into the water, its root on the bank's side and its bare
## boughs standing out over the lake: a mark to cast by, since fish keep to it.
## The wood is a scanned tree's own (ScanTrees), its leaves long gone.

const Trees := preload('res://maps/photoreal/ScanTrees.gd')


## top: where the boughs should break the surface; from: where its foot lies;
## tall: its length in metres.
static func lay(world, id: String, top: Vector2, from: Vector2, tall: float, spin: float) -> MeshInstance3D:
	var scene: Node = load(Trees.DIR + id + '.glb').instantiate()
	var whole: ArrayMesh = (scene.find_child('l0', true, false) as MeshInstance3D).mesh
	var bare := ArrayMesh.new()
	for s in whole.get_surface_count():
		var part := whole.surface_get_material(s).resource_name
		if not part.begins_with('bark'): continue
		bare.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, whole.surface_get_arrays(s))
		var name_: String = Trees.KINDS[id].bark[clampi(int(part.trim_prefix('bark')), 0, Trees.KINDS[id].bark.size() - 1)]
		var m := ShaderMaterial.new()
		m.shader = load('res://maps/photoreal/DeadWood.gdshader')
		m.set_shader_parameter('colour', load(Trees.DIR + name_ + '_color.webp'))
		m.set_shader_parameter('relief', load(Trees.DIR + name_ + '_normal.webp'))
		bare.surface_set_material(bare.get_surface_count() - 1, m)
	var size := tall / whole.get_aabb().end.y
	scene.free()
	var foot := Vector3(from.x, float(world.height(from.x, from.y)) + .05, from.y)
	# The trunk rests on the bed about under the point; the boughs reach up.
	var rest := Vector3(top.x, float(world.height(top.x, top.y)) + tall * .27, top.y)
	var along := (rest - foot).normalized()
	var side := along.cross(Vector3.UP).normalized()
	var node := MeshInstance3D.new()
	node.name = 'SunkenTree_%d_%d' % [int(top.x), int(top.y)]
	node.mesh = bare
	node.transform = Transform3D((Basis(side, along, side.cross(along)) * Basis(Vector3.UP, spin)).scaled_local(Vector3.ONE * size), foot)
	world.add_child(node)
	return node
