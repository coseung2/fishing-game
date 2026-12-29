extends RefCounted
## Photoscanned trees for the photoreal tier: Poly Haven scans simplified by
## tools/scenery/trees, each with its scanned trunk, its own branches and
## sprays photographed from its real needles or leaves. Four meshes per tree
## take over from each other with distance; the farthest is still a solid
## tree, never a camera-facing sheet.
const WaterBlocks := preload('res://maps/WaterBlocks.gd')

const DIR := 'res://assets/photoreal/trees/'
const SHADER := 'res://maps/photoreal/TreeScan.gdshader'
## bark: the texture of each bark surface in the GLB, in order.
const KINDS := {
	'pine_a': {'bark': ['bark_pine', 'bark_pine'], 'tint': ['dcecb8', 'b8d098'], 'gain': 1.75, 'pruned': 2.7},
	'pine_b': {'bark': ['bark_pine', 'bark_pine'], 'tint': ['e6f4c0', 'c4d8a0'], 'gain': 1.75, 'pruned': 2.7},
	'fir_a': {'bark': ['bark_fir', 'trunk_fir_a', 'bark_fir'], 'tint': ['b4c4a4', '94b094'], 'gain': 1.0, 'pruned': 1.6},
	'fir_b': {'bark': ['bark_fir', 'trunk_fir_b', 'bark_fir'], 'tint': ['c0cba0', '9cb48c'], 'gain': 1.0, 'pruned': 1.6, 'turned': ['c89a34', 'a8782a', 'd0a83c']},
	'broad_a': {'bark': ['twig_broad_a', 'bark_broad_a'], 'tint': ['f4f0c8', 'c8dca4'], 'gain': 1.15, 'pruned': 1.5},
	'broad_b': {'bark': ['bark_broad_b'], 'tint': ['fff0b0', 'd0dc90'], 'gain': 1.15, 'pruned': 1.5},
}
## Metres from the eye where the middle and the far mesh take over.
const NEAR := 27.0
const MIDDLE := 92.0
## The finer trees (FINER) go from their middle mesh to a lighter one here, and at
## MIDDLE to their far one.
const FINER_TO := 60.0
## Whose leaf pictures a kind's finer middle (l1p) and lighter (l1f) meshes wear
## (tools/scenery/trees/lod_trees.py, lod_far.py): many small sprays on the real boughs,
## where the old ones cover the crown with few big ones that read as daubs of paint.
const FINER := {'broad': 'l1s', 'other': 'l0'}
## How far trees cast the sun's shadow (the shadow map ends at 72 m).
const SHADE := 86.0
const TILE := 20.0
const FAR_TILE := 72.0
## Past this far from the place's middle, hill trees take the lightest mesh.
const HILL := 235.0
## And past this far the water's mirror leaves them out.
const MIRRORED := 330.0

static var _meshes := {}
static var _heights := {}
static var _mirrors := {}
static var _shades := {}


static func ready() -> bool:
	return ResourceLoader.exists(DIR + 'pine_a.glb') and ResourceLoader.exists(SHADER)


static func _bark(id: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load('res://maps/photoreal/TreeBark.gdshader')
	m.set_shader_parameter('colour', load(DIR + id + '_color.webp'))
	m.set_shader_parameter('relief', load(DIR + id + '_normal.webp'))
	return m


## The four meshes of a tree in this world's wind, dressed; then its finer
## middle, lighter, far and hillside ones, if it has them. A broadleaf's hillside
## mesh falls apart into single sprays and a bare stem any nearer than that.
static func meshes(world, id: String, turning := 0.0) -> Array:
	var key := '%s|%.2f' % [id, turning]
	var out: Array = _meshes.get(key, [])
	if out.is_empty():
		# Read afresh, not copied: a copy reads each mesh back from the renderer.
		var scene: Node = (ResourceLoader.load(DIR + id + '.glb', '', ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate()
		var spec: Dictionary = KINDS[id]
		var models := []
		for level in 4:
			var model: ArrayMesh = (scene.find_child('l%d' % level, true, false) as MeshInstance3D).mesh
			# Levels that share a mesh still each need their own to dress.
			models.append(model.duplicate() if model in models else model)
		var paints := ['l0', 'l1', 'l2', 'l3']
		var finer: String = FINER.get('broad' if id.begins_with('broad') else 'other')
		var fine := ['l1p', 'l1f', 'l2s' if id.begins_with('broad') else 'l2f', 'l2f'].map(func(n: String) -> Node: return scene.find_child(n, true, false))
		if not null in fine:
			models.append_array(fine.map(func(n: Node) -> Mesh: return n.mesh))
			paints.append_array([finer, finer, 'l1', 'l1'])
		for level in models.size():
			var mesh: ArrayMesh = models[level]
			var tall := mesh.get_aabb().end.y
			if level == 0: _heights[id] = tall
			for s in mesh.get_surface_count():
				var was := mesh.surface_get_material(s)
				var part: String = was.resource_name if was != null else 'leaf'
				var m: ShaderMaterial
				if part.begins_with('bark'):
					m = _bark(spec.bark[clampi(int(part.trim_prefix('bark')), 0, spec.bark.size() - 1)])
					m.set_shader_parameter('flare', 1.0 if level in [0, 4, 5] else 0.7)
					if id.begins_with('pine') or id.begins_with('fir'):
						m.set_shader_parameter('plated', 0.92)
						m.set_shader_parameter('plate_colour', load('res://assets/photoreal/knotted_pine_bark_diff.webp'))
						m.set_shader_parameter('plate_relief', load('res://assets/photoreal/knotted_pine_bark_nor.webp'))
				else:
					m = ShaderMaterial.new()
					m.shader = load(SHADER)
					m.set_shader_parameter('colour', load(DIR + '%s_%s_color.webp' % [id, paints[level]]))
					m.set_shader_parameter('relief', load(DIR + '%s_%s_normal.webp' % [id, paints[level]]))
					m.set_shader_parameter('tint_a', Color(spec.tint[0]))
					m.set_shader_parameter('tint_b', Color(spec.tint[1]))
					m.set_shader_parameter('gain', spec.gain)
					m.set_shader_parameter('turning', turning)
					m.set_shader_parameter('wooded', 1.0)
					# Where few trees have turned, the rest are greener too.
					m.set_shader_parameter('season', (.62 if turning >= .5 else .22 + turning * .8) if id.begins_with('broad') else .42)
					m.set_shader_parameter('pruned', spec.get('pruned', 0.0))
					if spec.has('turned'):
						m.set_shader_parameter('turned_a', Color(spec.turned[0]))
						m.set_shader_parameter('turned_b', Color(spec.turned[1]))
						m.set_shader_parameter('turned_c', Color(spec.turned[2]))
				m.set_shader_parameter('piece_height', _heights[id])
				mesh.surface_set_material(s, m)
			out.append(mesh)
		scene.free()
		_meshes[key] = out
	for mesh: ArrayMesh in out:
		for s in mesh.get_surface_count(): world.windy(mesh.surface_get_material(s))
	return out


## What the eye is shown of a set of meshes(), near to far.
static func eye_tiers(set_: Array) -> Array:
	return [set_[0], set_[4], set_[5], set_[6]] if set_.size() > 4 else set_.slice(0, 3)


## How far off each of eye_tiers() takes over.
static func eye_from(set_: Array) -> Array:
	return [0.0, NEAR, FINER_TO, MIDDLE] if set_.size() > 4 else [0.0, NEAR, MIDDLE]


static func height(id: String) -> float:
	return _heights.get(id, 1.0)


## Render layers: the eye sees layer 3, the water's mirror camera only layer 1.
const EYE_LAYER := 4
const MIRROR_LAYER := 1

static func _batch(world, mesh: Mesh, poses: Array, at: Vector3, unit: float, name: String) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = poses.size()
	for i in poses.size():
		var t: Transform3D = poses[i]
		mm.set_instance_transform(i, Transform3D(t.basis * unit, t.origin - at))
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.position = at
	node.name = name
	WaterBlocks.laid(node, poses.map(func(t: Transform3D) -> Transform3D: return Transform3D(t.basis * unit, t.origin - at)))
	world.add_child(node)
	return node


## The far mesh's material for the nodes only the water's mirror draws.
static func _mirrored(world, mesh: Mesh) -> ShaderMaterial:
	var was := mesh.surface_get_material(0) as ShaderMaterial
	if not _mirrors.has(was):
		_mirrors[was] = was.duplicate()
		_mirrors[was].set_shader_parameter('mirror_only', true)
	world.windy(_mirrors[was])
	return _mirrors[was]


## The far mesh's material for the nodes that only cast shade: open here and
## there, so the sun comes through to the forest floor.
static func _shading(world, mesh: Mesh) -> ShaderMaterial:
	var was := mesh.surface_get_material(0) as ShaderMaterial
	if not _shades.has(was):
		_shades[was] = was.duplicate()
		_shades[was].set_shader_parameter('gaps', 0.47)
	world.windy(_shades[was])
	return _shades[was]


static func _tiles(poses: Array, tile: float) -> Dictionary:
	var cells := {}
	for t: Transform3D in poses:
		var c := Vector2i(floori(t.origin.x / tile), floori(t.origin.z / tile))
		if not cells.has(c): cells[c] = []
		cells[c].append(t)
	return cells


## Plants trees: poses maps a tree id to transforms whose basis carries the
## tree's height in metres as its scale. The near and middle meshes are for
## the eye alone; the light far mesh stands in for them in the sun's shadow
## maps and in the water's mirror, which would otherwise draw the whole
## forest again for each.
static func plant(world, poses: Dictionary, turning := {}) -> void:
	for id: String in poses:
		if poses[id].is_empty(): continue
		var set_: Array = meshes(world, id, turning.get(id, 0.0))
		var eye := eye_tiers(set_)
		var from := eye_from(set_)
		var unit := 1.0 / height(id)
		var cells := _tiles(poses[id], TILE)
		for c: Vector2i in cells:
			var at := Vector3((c.x + .5) * TILE, cells[c][0].origin.y, (c.y + .5) * TILE)
			for level in eye.size():
				var node := _batch(world, eye[level], cells[c], at, unit, 'ScanTree_%s_%d_%d_%d' % [id, level, c.x, c.y])
				node.layers = EYE_LAYER
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				node.visibility_range_begin = from[level]
				if level + 1 < from.size(): node.visibility_range_end = from[level + 1]
			var shade := _batch(world, set_[2], cells[c], at, unit, 'ScanTreeShade_%s_%d_%d' % [id, c.x, c.y])
			shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			shade.layers = EYE_LAYER
			shade.material_override = _shading(world, set_[2])
			shade.visibility_range_end = SHADE
			var below := _batch(world, set_[2], cells[c], at, unit, 'ScanTreeMirror_%s_%d_%d' % [id, c.x, c.y])
			below.layers = MIRROR_LAYER
			below.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			below.material_override = _mirrored(world, set_[2])


## Trees no one walks among, by wide tile: [id, tile, middle, count, MultiMesh
## buffer]. poses as in plant().
static func far_rows(poses: Dictionary) -> Array:
	var rows := []
	for id: String in poses:
		var unit := 1.0 / height(id)
		var cells := _tiles(poses[id], FAR_TILE)
		for c: Vector2i in cells:
			var at := Vector3((c.x + .5) * FAR_TILE, cells[c][0].origin.y, (c.y + .5) * FAR_TILE)
			var buffer := PackedFloat32Array()
			for t: Transform3D in cells[c]:
				var b := t.basis * unit
				var o := t.origin - at
				buffer.append_array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z])
			rows.append([id, c, at, cells[c].size(), buffer])
	return rows


## Where the woods beyond those planted tree by tree, but not yet the hills, change
## for the eye: a tile's nearest trees stand half a tile and more before its middle.
const WOODS := [0.0, 120.0, 160.0]

## Draws far_rows(): the far mesh alone, and to the eye, short of the hills, the
## finer ones by how far off they are. By the place's middle alone, trees a short
## cast from the angler stood as if on the horizon.
static func plant_far(world, rows: Array, turning := {}) -> void:
	for row in rows:
		var id: String = row[0]
		var at: Vector3 = row[2]
		var set_: Array = meshes(world, id, turning.get(id, 0.0))
		var away := Vector2(at.x, at.z).length()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = set_[2 if away < HILL else 3]
		mm.instance_count = row[3]
		mm.buffer = row[4]
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.position = at
		node.name = 'ScanTreeFar_%s_%d_%d' % [id, row[1].x, row[1].y]
		node.set_meta(&'laid_rows', row[4]) # Read in place of the buffer.
		# The lake never mirrors the farthest hills' trees over the near ones.
		if away > MIRRORED: node.layers = EYE_LAYER
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(node)
		if away >= HILL or set_.size() <= 4: continue
		node.layers = MIRROR_LAYER
		node.material_override = _mirrored(world, set_[2])
		var seen := [set_[5], set_[6], set_[7]]
		for level in WOODS.size():
			var near := MultiMeshInstance3D.new()
			var trees := MultiMesh.new()
			trees.transform_format = MultiMesh.TRANSFORM_3D
			trees.mesh = seen[level]
			trees.instance_count = row[3]
			trees.buffer = row[4]
			near.multimesh = trees
			near.position = at
			near.name = 'ScanTreeWoods_%s_%d_%d_%d' % [id, level, row[1].x, row[1].y]
			near.set_meta(&'laid_rows', row[4])
			near.layers = EYE_LAYER
			near.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			near.visibility_range_begin = WOODS[level]
			if level + 1 < WOODS.size(): near.visibility_range_end = WOODS[level + 1]
			world.add_child(near)
