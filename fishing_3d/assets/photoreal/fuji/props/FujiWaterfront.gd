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
	'wick': ['rough_wood','ffc675',.97,Vector2(2.6,2.6),.15,.62,0.,1.35],
	'lantern_moss': ['mossy_rock','4e5836',.62,Vector2(12.,12.),.34,.82,0.,0.]
}
var _meshes: Dictionary = {}
var _slots: Dictionary = {}

func mooring_at(index: int, origin: Vector3) -> Vector3:
	# Optical clearance as seen from the locked jetty_shallows eye, including
	# heave/pitch/roll. Location only; no RNG, collision or cast changes.
	return Vector3(origin.x - 4.20 + (index % 2) * 8.40, 0, origin.z - 4 + index * 3.2)

func _finish(id: String, kind: StringName) -> ShaderMaterial:
	var bridge_lacquer := kind == &"bridge" and id == "vermilion"
	var lantern_stone := kind == &"lantern" and id == "granite"
	var key := "bridge_lacquer" if bridge_lacquer else ("lantern_granite" if lantern_stone else id)
	if _slots.has(key):
		return _slots[key]
	var rule: Array = SURFACES[id]
	var stem: String = PH + str(rule[0])
	var m := ShaderMaterial.new()
	m.resource_name = 'Fuji_' + key
	m.shader = FINISH
	m.set_shader_parameter('finish_mode',0)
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
	if bridge_lacquer:
		# rough_wood grain follows V; the peeling paint scan grain follows U.
		# The shader rotates that second scan so both follow the baked member.
		m.set_shader_parameter('finish_mode', 1)
		m.set_shader_parameter('wear_scan', load(PH + 'wood_peeling_paint_weathered_diff.webp'))
		m.set_shader_parameter('pigment', Color.html('993e2d'))
		m.set_shader_parameter('normal_depth', .68)
		m.set_shader_parameter('repeats_per_metre', Vector2(1.40,.88))
	elif lantern_stone:
		# Reuse the Fuji bank's measured, padded four-tile granite atlas;
		# avoid the mossy_rock striations on the separately cut lantern.
		var atlas := PH + 'fuji/ground/bank_granite_'
		m.set_shader_parameter('finish_mode', 2)
		m.set_shader_parameter('grain',load(atlas + 'color.webp'))
		m.set_shader_parameter('relief',load(atlas + 'normal.webp'))
		m.set_shader_parameter('arm',load(atlas + 'arm.webp'))
		m.set_shader_parameter('repeats_per_metre',Vector2.ONE / .178125)
		m.set_shader_parameter('normal_depth',.67)
	elif id=='lantern_moss':
		m.set_shader_parameter('finish_mode',3)
	_slots[key] = m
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
		node.set_surface_override_material(i, _finish(slot, kind))
	parent.add_child(node, true)
	return node

## Two unmodified Poly Haven bench scans. Only their local finish and the
## existing ground patch's contact marks change; same mesh, pivot, bounds,
## yaw, draw distance and (lack of) collision. No construction RNG is drawn.
const BENCH_SHADER := preload('res://assets/photoreal/fuji/props/FujiBench.gdshader')
const BENCH_ATLAS := 'res://assets/models/painted_wooden_bench_painted_wooden_bench_'
# Centers of the four contact soles measured from the original CC0 mesh,
# in that mesh's local X,Z, before scenery() positions the GLB.
const SOLES := [Vector2(-.558,-.205), Vector2(-.558,.210), Vector2(.571,-.205), Vector2(.571,.210)]
var _bench_finish: ShaderMaterial

func bench(world, at: Vector3) -> Node3D:
	var pivot:Node3D=world.scenery('painted_wooden_bench',at,1.6,PI,90.0)
	if _bench_finish==null:
		_bench_finish=ShaderMaterial.new()
		_bench_finish.resource_name='Fuji_weathered_bench'
		_bench_finish.shader=BENCH_SHADER
		_bench_finish.set_shader_parameter('old_colour',load(BENCH_ATLAS+'diff.jpg'))
		_bench_finish.set_shader_parameter('old_normal',load(BENCH_ATLAS+'nor_gl.jpg'))
		_bench_finish.set_shader_parameter('old_rough',load(BENCH_ATLAS+'rough.jpg'))
		for pair:Array in [['wood_colour','diff'],['wood_normal','nor'],['wood_arm','arm']]:
			_bench_finish.set_shader_parameter(pair[0],load(PH+'weathered_brown_planks_'+pair[1]+'.webp'))
	var patch:=world.get_node_or_null('GroundPatch') as Node3D
	for part: MeshInstance3D in pivot.find_children('*','MeshInstance3D',true,false):
		for s in part.mesh.get_surface_count(): part.set_surface_override_material(s,_bench_finish)
		part.set_instance_shader_parameter('timber_offset',.21 if at.x<0. else .72)
		if patch!=null and patch.has_method('foot'):
			var tf:Transform3D=world.within(part,world)
			for sole:Vector2 in SOLES:
				var foot:=tf*Vector3(sole.x,0.,sole.y)
				# 0–12 mm of local soil/gravel and contact tint, never a slab or
				# another collider. Mark each actual foot, not the full seat.
				patch.call('foot',Vector2(foot.x,foot.z),Vector2(.030,.042),PI,.024,.15,.075,.33)
	return pivot
