extends RefCounted
## Fuji-only replacement render meshes. A per-place instance shares the mesh and
## materials across five toro / four skiffs; never installs or touches collisions,
## RNG, water motion, audio metadata, sun, or the place's other nodes.
const HERE := 'res://assets/photoreal/fuji/props/'
const PH := 'res://assets/photoreal/'
const FINISH := preload('res://assets/photoreal/fuji/props/FujiJoinery.gdshader')
const KINDS := [&'lantern', &'torii', &'shrine', &'bridge', &'pier', &'rowboat']
# Existing CC0 scan, dry pigment, coverage, UV repeat • horizontal/axial,
# normal depth, roughness floor, metallic contribution, wick emission.
const SURFACES := {
	'cedar': ['rough_wood','bd916a',.24,Vector2(.85,.77),.68,.43,0.,0.],
	'vermilion': ['rough_wood','b53e25',.95,Vector2(.95,.73),.40,.26,0.,0.],
	'soot': ['rough_wood','383630',.94,Vector2(.93,.80),.46,.39,0.,0.],
	'granite': ['mossy_rock','8d8e83',.20,Vector2(1.14,1.14),.74,.54,0.,0.],
	'copper': ['green_metal_rust','648277',.38,Vector2(1.35,1.35),.58,.28,.57,0.],
	'iron': ['green_metal_rust','393e3e',.90,Vector2(1.57,1.57),.45,.39,.62,0.],
	'wick': ['rough_wood','ffc675',.97,Vector2(2.6,2.6),.15,.62,0.,1.35]
}
var _meshes: Dictionary = {}
var _slots: Dictionary = {}

func _finish(id: String) -> ShaderMaterial:
	if _slots.has(id):
		return _slots[id]
	var rule: Array = SURFACES[id]
	var stem: String = PH + str(rule[0])
	var m := ShaderMaterial.new()
	m.resource_name = 'Fuji_' + id
	m.shader = FINISH
	m.set_shader_parameter('grain',load(stem + '_diff.webp'))
	m.set_shader_parameter('relief',load(stem + '_nor.webp'))
	m.set_shader_parameter('arm',load(stem + '_arm.webp'))
	m.set_shader_parameter('pigment',Color.from_string(rule[1],Color.WHITE))
	m.set_shader_parameter('coverage',rule[2])
	m.set_shader_parameter('repeats_per_metre',rule[3])
	m.set_shader_parameter('normal_depth',rule[4])
	m.set_shader_parameter('rough_floor',rule[5])
	m.set_shader_parameter('metal',rule[6])
	m.set_shader_parameter('ember',rule[7])
	_slots[id] = m
	return m

func place(parent: Node3D, kind: StringName, at := Vector3.ZERO, yaw := 0.0) -> MeshInstance3D:
	# Pick the baked, resource-loader owned ArrayMesh; don't rebuild geometry while entering a venue.
	assert(kind in KINDS, 'Unknown Fuji waterfront mesh: ' + str(kind))
	if not _meshes.has(kind):
		_meshes[kind] = load(HERE + str(kind) + '.obj') as ArrayMesh
	var geom: ArrayMesh = _meshes[kind]
	assert(geom != null and geom.get_surface_count() > 0, 'Fuji import missing: ' + str(kind))
	var node := MeshInstance3D.new()
	node.name = 'Fuji_' + str(kind)
	node.mesh = geom
	node.position = at
	node.rotation.y = yaw
	for i in geom.get_surface_count():
		var slot := geom.surface_get_name(i).trim_prefix('fuji_')
		if not SURFACES.has(slot):
			var mat := geom.surface_get_material(i)
			if mat != null:
				slot = mat.resource_name.trim_prefix('fuji_')
		assert(SURFACES.has(slot), 'Unknown imported material slot: ' + slot)
		node.set_surface_override_material(i, _finish(slot))
	parent.add_child(node, true)
	return node
