extends RefCounted
## Plants made only for the picture in the water stand on a layer of their
## own. Their shader folds them away before the player's eye, but each of them
## was still sent there and reckoned vertex by vertex in every frame.

const LAYER := 15 # 2 to 8, 11 to 14 and 19 are taken by the maps, tools and aquarium.
const BIT := 1 << (LAYER - 1)
const SHARED := 1 # Seen by the eye and the mirror alike: where they were.


## The number of nodes moved. The mirror's view is left alone where there are none.
static func part(place: Node, mirror: Camera3D, eye: Camera3D) -> int:
	var known := {}
	var moved := 0
	for node: GeometryInstance3D in place.find_children("*", "GeometryInstance3D", true, false):
		if node.layers != SHARED or not _only(node, known): continue
		node.layers = BIT
		moved += 1
	if moved > 0:
		mirror.cull_mask |= BIT
		eye.cull_mask &= ~BIT
	return moved


static func _only(node: GeometryInstance3D, known: Dictionary) -> bool:
	if node.material_override != null: return _marked(node.material_override, known)
	var mesh: Mesh = null
	if node is MultiMeshInstance3D: mesh = node.multimesh.mesh if node.multimesh != null else null
	elif node is MeshInstance3D: mesh = node.mesh
	if mesh == null or mesh.get_surface_count() == 0: return false
	for i in mesh.get_surface_count():
		var worn: Material = node.get_active_material(i) if node is MeshInstance3D else mesh.surface_get_material(i)
		if not _marked(worn, known): return false
	return true


static func _marked(material: Material, known: Dictionary) -> bool:
	if not known.has(material):
		var said: Variant = material.get_shader_parameter("mirror_only") if material is ShaderMaterial else null
		known[material] = said != null and bool(said) # Null where the shader has none or it was never set.
	return known[material]
