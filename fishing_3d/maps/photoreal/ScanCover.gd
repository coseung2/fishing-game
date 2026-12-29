extends RefCounted
## Scanned undergrowth, deadwood and boulders for the photoreal tier (Poly
## Haven, made ready by tools/scenery/trees). Every piece is the scan's own
## geometry: grass is blades, ferns are fronds, nothing is a crossed sheet.
## Each piece has a near mesh and a lighter one that takes over with distance.
const WaterBlocks := preload('res://maps/WaterBlocks.gd')

const DIR := 'res://assets/photoreal/understory/'
## scan: its textures. wind: [stiffness, bend]; none for wood and stone.
const PIECES := {
	'grass': {'scan': 'grass_medium_02', 'wind': [1.1, .5], 'tint': ['e6e6b4', 'c0cc88'], 'gain': .92},
	'meadow': {'scan': 'grass_medium_02', 'wind': [1.0, .6], 'tint': ['f0dca8', 'd2cc8c'], 'gain': 1.0},
	'fern': {'scan': 'fern_02', 'wind': [2.2, .4], 'tint': ['ffffff', 'e8cc80'], 'gain': 1.0},
	'shrub': {'scan': 'shrub_02', 'wind': [2.6, .3], 'tint': ['fff0c0', 'e8c070'], 'gain': 1.1, 'season': .6},
	# Cypress lake only: solid leaves (assets/photoreal/cypress/shore_796).
	'willow': {'scan': 'willow', 'dir': 'res://assets/photoreal/cypress/shore_796/willow/', 'kept': 'png', 'wind': [2.6, .3], 'tint': ['ffffff', 'e4dfa8'], 'gain': .8, 'season': 0.0},
	'herb': {'scan': 'shrub_03', 'wind': [2.0, .4], 'tint': ['ffffff', 'e0d090'], 'gain': .9},
	'dock': {'scan': 'weed_plant_02', 'wind': [2.5, .2], 'tint': ['ffffff', 'e0d8a0'], 'gain': 1.0},
	'litter': {'scan': 'fallen', 'hug': true},
	# tools/scenery/weeds; like the litter, GroundPatch.dress() gives them the ground.
	'weed_plantain': {'weed': 0.0},
	'weed_clover': {'weed': 0.0},
	'weed_dandelion': {'weed': 0.0},
	'weed_sorrel': {'weed': 0.0},
	'weed_nettle': {'weed': 0.0},
	'weed_sedge': {'weed': 0.0},
	'weed_stems': {'weed': 0.0},
	'weed_moss': {'weed': 1.0},
	# Rooted in the lake's bed.
	'weed_ribbon': {'weed': 2.0},
	'weed_bushy': {'weed': 2.0},
	'stump_a': {'scan': 'tree_stump_01'},
	'stump_b': {'scan': 'tree_stump_02'},
	'roots': {'scan': 'root_cluster_01'},
	'branch': {'scan': 'dry_branches_medium_01'},
	'moss_a': {'scan': 'rock_moss_set_01', 'glb': 'rock_moss_set_01', 'stone': true, 'tint': 'c8c8c0', 'saturation': .85},
	'moss_b': {'scan': 'rock_moss_set_02', 'glb': 'rock_moss_set_02', 'stone': true, 'tint': 'c8c8c0', 'saturation': .85},
	'grey_a': {'scan': 'namaqualand_boulder_04', 'glb': 'namaqualand_boulder_04', 'stone': true, 'tint': '9a9c98', 'saturation': .3},
	'grey_b': {'scan': 'namaqualand_boulder_06', 'glb': 'namaqualand_boulder_06', 'stone': true, 'tint': '9a9c98', 'saturation': .3},
}
const TILE := 16.0
## From here on a piece that has one wears its far mesh (tools/scenery/trees/
## lod_cover.py): as much cover in the same colour out of a sixth of the triangles.
const FAR_FROM := 32.0

static var _made := {}
## What the place before the last one had its plants wear: id: [place, values].
static var _lent := {}


static func ready() -> bool:
	return ResourceLoader.exists(DIR + 'grass.glb')


static func _texture(p: Dictionary, kind: String) -> Texture2D:
	var path: String = p.get('dir', DIR) + p.scan + '_' + kind + '.' + p.get('kept', 'webp')
	return load(path) if ResourceLoader.exists(path) else null


static func _material(id: String, tall: float) -> Material:
	var p: Dictionary = PIECES[id]
	if p.has('weed'):
		var w := ShaderMaterial.new()
		w.shader = load('res://maps/photoreal/Weed.gdshader')
		w.set_shader_parameter('creeping', 1.0 if p.weed == 1.0 else 0.0)
		w.set_shader_parameter('sunk', 1.0 if p.weed == 2.0 else 0.0)
		return w
	if p.has('hug'):
		# Lies on the ground's relief: GroundPatch.dress() has to give it one.
		var g := ShaderMaterial.new()
		g.shader = load('res://maps/photoreal/GroundLeaf.gdshader')
		g.set_shader_parameter('colour', _texture(p, 'color'))
		g.set_shader_parameter('relief', _texture(p, 'normal'))
		var under := ShaderMaterial.new()
		under.shader = load('res://maps/photoreal/LeafShade.gdshader')
		under.set_shader_parameter('colour', _texture(p, 'color'))
		g.next_pass = under
		return g
	if p.has('wind') or p.has('stone'):
		var m := ShaderMaterial.new()
		m.shader = load('res://maps/photoreal/ScanStone.gdshader' if p.has('stone') else 'res://maps/photoreal/TreeScan.gdshader')
		m.set_shader_parameter('colour', _texture(p, 'color'))
		m.set_shader_parameter('relief', _texture(p, 'normal'))
		if p.has('stone'):
			m.set_shader_parameter('arm', _texture(p, 'arm'))
			m.set_shader_parameter('tint', Color(p.tint))
			m.set_shader_parameter('saturation', p.saturation)
		else:
			m.set_shader_parameter('tint_a', Color(p.tint[0]))
			m.set_shader_parameter('tint_b', Color(p.tint[1]))
			m.set_shader_parameter('gain', p.gain)
			m.set_shader_parameter('piece_height', tall)
			m.set_shader_parameter('season', float(p.get('season', .45)))
			m.set_shader_parameter('stiffness', p.wind[0])
			m.set_shader_parameter('bend', p.wind[1])
		return m
	var s := StandardMaterial3D.new()
	s.albedo_texture = _texture(p, 'color')
	s.normal_enabled = true
	s.normal_texture = _texture(p, 'normal')
	s.normal_scale = 1.2
	s.roughness = .92
	s.metallic_specular = .3
	return s


## Puts a worn material back to how `fresh` is, in place: others hold it too.
static func _renew(worn: Material, fresh: Material) -> void:
	_wear(worn, _values(fresh))


## Every value of a material and of the passes after it.
static func _values(of: Material) -> Array:
	var out := []
	while of is ShaderMaterial:
		var pass_ := {}
		for p: Dictionary in of.shader.get_shader_uniform_list(): pass_[p.name] = of.get_shader_parameter(p.name)
		out.append(pass_)
		of = of.next_pass
	return out


static func _wear(on: Material, values: Array) -> void:
	for pass_: Dictionary in values:
		if on is not ShaderMaterial: return
		for key: String in pass_: on.set_shader_parameter(key, pass_[key])
		on = on.next_pass


## The player is in `world`, and no other place is being built. A place built
## ahead and then not gone to has put its own values on the plants still in
## sight here: they get back what they wore.
static func settle(world: Node) -> void:
	for id: String in _lent:
		if _lent[id][0] == world.get_instance_id():
			_wear(_made[id][1], _lent[id][1])
			_made[id][2] = _lent[id][0]
	_lent.clear()


## A model read afresh from its file, so its meshes are the caller's to dress.
## Copying a loaded mesh instead reads it back from the renderer, which waits.
static func own_scene(path: String) -> Node:
	return (ResourceLoader.load(path, '', ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate()


## [[near, middle, far if it has one], ...] for every form the piece comes in.
static func forms(world, id: String) -> Array:
	if not _made.has(id):
		var scene := own_scene(PIECES[id].get('dir', DIR) + str(PIECES[id].get('glb', id)) + '.glb')
		var out := []
		var mat: Material
		while true:
			var pair := []
			for level in 3:
				var o := scene.find_child('%d_l%d' % [out.size(), level], true, false) as MeshInstance3D
				if o == null: break
				var mesh: ArrayMesh = o.mesh
				if mat == null: mat = _material(id, maxf(mesh.get_aabb().end.y, .1))
				for s in mesh.get_surface_count(): mesh.surface_set_material(s, mat)
				pair.append(mesh)
			if pair.size() < 2: break
			out.append(pair)
		scene.free()
		_made[id] = [out, mat, world.get_instance_id()]
	elif _made[id][2] != world.get_instance_id():
		# The meshes outlive the place, and so does what they wear. The last place
		# may have fed it its own ground, wind and greens.
		_lent[id] = [_made[id][2], _values(_made[id][1])]
		_renew(_made[id][1], _material(id, maxf(_made[id][0][0][0].get_aabb().end.y, .1)))
		_made[id][2] = world.get_instance_id()
	if PIECES[id].has('wind') or PIECES[id].has('weed'): world.windy(_made[id][1])
	# Each place says for itself how far round the
	# player its weeds lean aside (0: they stand).
	if PIECES[id].has('wind'): _made[id][1].set_shader_parameter('parting', float(world.get('weeds_part') if world.get('weeds_part') != null else 0.0) if id in ['shrub', 'herb', 'willow'] else 0.0)
	return _made[id][0]


## The material every form of the piece wears.
static func skin(world, id: String) -> Material:
	forms(world, id)
	return _made[id][1]


## poses: transforms; near and far: metres where the light mesh takes over and
## where the piece ends; shade: whether it casts a shadow (from the light mesh);
## hard: pieces standing at least this many metres high stop the player (0 none).
static func spread(world, id: String, poses: Array, near: float, far: float, shade := false, hard := 0.0) -> void:
	if poses.is_empty(): return
	var kinds := forms(world, id)
	if kinds.is_empty(): return
	var cells := {}
	for i in poses.size():
		var t: Transform3D = poses[i]
		var c := Vector3i(floori(t.origin.x / TILE), i % kinds.size(), floori(t.origin.z / TILE))
		if not cells.has(c): cells[c] = []
		cells[c].append(t)
		if hard > 0.0:
			var box: AABB = kinds[c.y][1].get_aabb()
			var size := box.size * t.basis.get_scale()
			if size.y >= hard:
				world.solid_at(Transform3D(t.basis.orthonormalized(), t * box.get_center()), size * Vector3(.74, .9, .74))
	for c: Vector3i in cells:
		var at := Vector3((c.x + .5) * TILE, cells[c][0].origin.y, (c.z + .5) * TILE)
		var tail: bool = kinds[c.y].size() > 2 and far > FAR_FROM and near < FAR_FROM
		# 0 near, 1 middle, 2 the shadow (of the middle one), 3 far.
		for level in [0, 1] + ([2] if shade else []) + ([3] if tail else []):
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = kinds[c.y][2 if level == 3 else mini(level, 1)]
			mm.instance_count = cells[c].size()
			var there: Array = cells[c].map(func(t: Transform3D) -> Transform3D: return Transform3D(t.basis, t.origin - at))
			for i in there.size(): mm.set_instance_transform(i, there[i])
			var node := MultiMeshInstance3D.new()
			node.multimesh = mm
			node.position = at
			node.name = 'ScanCover_%s_%d_%d_%d_%d' % [id, c.x, c.y, c.z, level]
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if level == 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if level == 1: node.visibility_range_begin = near
			if level == 3: node.visibility_range_begin = FAR_FROM
			if level == 0: WaterBlocks.laid(node, there)
			node.visibility_range_end = [near, FAR_FROM if tail else far, minf(far, 50.0), far][level]
			world.add_child(node)
