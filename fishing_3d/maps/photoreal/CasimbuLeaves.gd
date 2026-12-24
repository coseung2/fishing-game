extends RefCounted
## Leaves for Casimbu's gallery forest, its babaçu and the Brazil nut: sprays
## photographed from modelled leaves (tools/scenery/tropical/leaves.py) hung on
## the twig ends CasimbuTrees records. October, the end of the dry season: the
## crowns are full but dusty, and here and there one is turning.
const DIR := 'res://assets/photoreal/tropical/'
const LEAF := preload('res://maps/photoreal/SprayLeaf.gdshader')
const Trees := preload('res://maps/photoreal/CasimbuTrees.gd')
const LeafRanges := preload('res://maps/photoreal/CasimbuLeafRanges.gd')
## Seen by the eye alone, and by the water's mirror too.
const EYE := 4
const BOTH := 1
const LEVELS: Array[Vector4] = [Vector4(-1, 1, 26, 2), Vector4(26, 2, 54, 3), Vector4(54, 3, 96, 6), Vector4(96, 6, -1, 1)]
## Cards at every twig end, and how large, by level.
const MANY := [8, 5, 4, 3]
const LARGE := [1.0, 1.26, .56, .74]
const FROND_LONG := 5.4

static var _book := {}


static func _page(plant: String, far: bool) -> Dictionary:
	if _book.is_empty(): _book = JSON.parse_string(FileAccess.get_file_as_string(DIR + 'sprays.json'))
	return _book[plant]['far' if far else 'near']


static func _skin(world, plant: String, far: bool, high: float, reach: Vector4, tints: Array, mirror := false, lean := .075) -> ShaderMaterial:
	var stem := DIR + plant + ('' if plant in ['frond', 'vine'] else ('_far' if far else '_near'))
	var m := ShaderMaterial.new()
	m.shader = LEAF
	m.set_shader_parameter('base_map', load(stem + '_color.webp'))
	m.set_shader_parameter('relief_map', load(stem + '_nt.webp'))
	m.set_shader_parameter('keep', PackedFloat32Array(_page(plant, far).keep))
	m.set_shader_parameter('model_height', high)
	m.set_shader_parameter('ranges', reach)
	m.set_shader_parameter('mirror_only', mirror)
	m.set_shader_parameter('lean', lean)
	m.set_shader_parameter('tint_a', Color(tints[0]))
	m.set_shader_parameter('tint_b', Color(tints[1]))
	m.set_shader_parameter('waxy', .55)
	m.set_shader_parameter('gain', .70)
	m.set_shader_parameter('through', .85)
	return world.windy(m)


## A leaf card from `base` along `way`, folded down the middle, its tip hanging.
static func _card(st: SurfaceTool, base: Vector3, way: Vector3, up: Vector3, wide: float, long: float, cell: Array, own: float, rows: int, flip: bool, middle: Vector3, radii: Vector3) -> void:
	way = way.normalized()
	var side := way.cross(up)
	if side.length_squared() < 1e-6: side = way.cross(Vector3.RIGHT)
	side = side.normalized()
	up = side.cross(way).normalized()
	var points := []
	for j in rows + 1:
		var t := float(j) / rows
		var c := base + way * long * t + Vector3.DOWN * .10 * long * t * t
		for i in 3:
			var s := i - 1.0
			points.append([c + side * s * wide * .5 - up * absf(s) * .24 * wide * .5, Vector2(cell[0] + cell[2] * (.5 + .5 * s * (-1.0 if flip else 1.0)), cell[1] + cell[3] * (1.0 - t)), t])
	var mid := base + way * long * .5
	var off := (mid - middle) / radii
	# Lit as part of one round crown, a little by its own lie; dark inside it.
	var out := ((mid - middle) / (radii * radii)).normalized()
	var normal := (out + Vector3.UP * .42 + up * .35).normalized()
	var open := clampf(.16 + .84 * smoothstep(.35, 1.05, off.length()) * (.62 + .38 * smoothstep(-.8, .7, off.y)), 0.0, 1.0)
	for j in rows:
		for i in 2:
			var a := j * 3 + i
			for k: int in [a, a + 1, a + 4, a, a + 4, a + 3]:
				var p: Array = points[k]
				st.set_normal(normal)
				st.set_uv(p[1])
				st.set_color(Color(open, .35 + .65 * p[2], .002 + own * .992, 1))
				st.add_vertex(p[0])


static func _crown(sockets: Array, plant: String, level: int, metre: float, seed_value: int) -> ArrayMesh:
	var far := level >= 2
	var page := _page(plant, far)
	var cells: Array = page.cells.values()
	var size: float = float(page.metres[0]) * metre
	var low := Vector3.ONE * INF
	var high := -low
	for s: Dictionary in sockets:
		low = low.min(s.position)
		high = high.max(s.position)
	var middle := (low + high) * .5
	var radii := ((high - low) * .5 + Vector3.ONE * size * .55).max(Vector3.ONE * .001)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 7 + level
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for n in sockets.size():
		if level == 3 and n % 2: continue
		var s: Dictionary = sockets[n]
		var way: Vector3 = s.direction
		var side := way.cross(Vector3.UP).normalized()
		for k in MANY[level]:
			var d := way if k == 0 else (way * rng.randf_range(.3, 1.0) + side * (1.0 if k % 2 else -1.0) * rng.randf_range(.4, 1.1) + Vector3.UP * rng.randf_range(-.45, .75)).normalized()
			var long: float = size * LARGE[level] * rng.randf_range(.80, 1.14)
			# They clothe the twig back from its end, not its tip alone.
			var from: Vector3 = s.position - way * long * (rng.randf_range(.05, .95) if k else .55)
			var up := (Vector3.UP + Vector3(rng.randf_range(-.9, .9), rng.randf_range(-.2, .2), rng.randf_range(-.9, .9))).normalized()
			_card(st, from, d, up, long, long, cells[rng.randi() % cells.size()], rng.randf(), 2 if level == 0 else 1, rng.randf() < .5, middle, radii)
	st.index()
	st.generate_tangents()
	return st.commit()


static func _hang(world, mesh: ArrayMesh, skin: Material, poses: Array, pivot: Vector3, label: String, reach: Vector4, layers: int, shade := false, allow_split := true) -> void:
	# The two nearest gallery tiers have the highest triangle cost. Split
	# only dense 24m batches into up to four 12m groups, keeping transforms
	# and shader seeds byte-for-byte. Never split sparse/far proxy draws.
	if allow_split and poses.size()>=8 and label.begins_with('CasimbuGallery_') and (label.ends_with('_leaves_0') or label.ends_with('_leaves_1')):
		var groups := LeafRanges.partition(poses)
		if groups.size()>1:
			var suffix := label.right(9)
			var stem := label.left(-9)
			for k: Vector2i in groups:
				_hang(world,mesh,skin,groups[k],pivot,stem+'_s%d_%d'%[k.x,k.y]+suffix,reach,layers,shade,false)
			return
	# All crown/frond/stalk meshes have exactly one surface. Share their
	# geometry resources across batches and bind the same skin per node,
	# rather than duplicating identical arrays for each tile/subtile.
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = poses.size()
	var pad := 0.0
	for i in poses.size():
		mm.set_instance_transform(i, poses[i])
		pad = maxf(pad, Vector2(poses[i].origin.x, poses[i].origin.z).length())
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = skin
	node.name = label
	node.position = pivot
	node.layers = layers
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if shade else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Each tree hands over by its own distance; the tile only has to cover them.
	if reach.x >= 0.0: node.visibility_range_begin = maxf(0.0, reach.x - reach.y - pad - 14.0)
	if reach.z >= 0.0: node.visibility_range_end = reach.z + reach.w + pad + 14.0
	world.add_child(node)
	# The shader knows the actual root distance in each viewport. Replace
	# loose tile-plus-14m bounds with conservative exact root-to-AABB bounds.
	# Non-leaf stalks and unbounded hero crowns keep their original behavior.
	if skin is ShaderMaterial and (label.begins_with('CasimbuGallery_') or label.begins_with('CasimbuFrond_')):
		LeafRanges.configure(node,poses,reach)


## What grows on each of the four gallery skeletons and on the tall ones.
const KINDS := [
	['broad', ['ffffff', 'e3e6b0'], 1.0], ['broad', ['d8ecc8', 'fff0b8'], .92],
	['pinnate', ['f4ffe0', 'ffe9a8'], .95], ['palmate', ['ffffff', 'dfe8b8'], .95]]


static func gallery(world) -> void:
	var meshes := {}
	var skins := {}
	for node in world.get_children():
		if not node.has_meta('leaf_sockets') or not node.has_meta('tree_poses'): continue
		var v: int = node.get_meta('tree_variant')
		var tall: bool = node.get_meta('tree_tall')
		var kind: Array = KINDS[(v + 2) % 4] if tall else KINDS[v]
		var metre: float = kind[2] / (27.0 if tall else 15.2)
		var poses: Array = node.get_meta('tree_poses')
		for level in 7:
			# 4: mirror proxy; 5: original near shade; 6: far shade only.
			var form: int = [0, 1, 2, 3, 2, 2, 3][level]
			var reach: Vector4 = LEVELS[level] if level < 4 else [Vector4(-1, 1, LEVELS[2].x, LEVELS[2].y), Vector4(-1, 1, 54, 3), Vector4(54, 3, 72, 3)][level-4]
			var key := '%d_%s_%d' % [v, tall, form]
			if not meshes.has(key): meshes[key] = _crown(node.get_meta('leaf_sockets'), kind[0], form, metre, v + (10 if tall else 0))
			var dress := '%d_%s_%d' % [v, tall, level]
			if not skins.has(dress): skins[dress] = _skin(world, kind[0], form >= 2, 1.0, reach, kind[1], level == 4)
			_hang(world, meshes[key], skins[dress], poses, node.position, '%s_leaves_%d' % [node.name, level], reach, EYE if level < 2 or level >= 5 else BOTH, level >= 5)


## Babaçu: stiff plumes six metres long, two rows of leaflets off one stalk that
## stand in a trough near the crown and droop toward the end.
static func _frond_mesh(level: int) -> ArrayMesh:
	var page := _page('frond', false)
	var cells: Array = page.cells.values()
	var steps: int = [11, 6, 3][level]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var spine := func(t: float) -> Vector3: return Vector3(.10 * sin(PI * t), -FROND_LONG * t, 1.15 * t * t - .55 * sin(PI * t) * (1.0 - t))
	for side: float in [-1.0, 1.0]:
		var cell: Array = cells[1 if side > 0.0 else 2]
		var rows := []
		for i in steps + 1:
			var t := float(i) / steps
			var p: Vector3 = spine.call(t)
			# Held up beside the stalk at first, hanging by the end.
			var rise := lerpf(-.55, .50, smoothstep(.05, .9, t))
			var row := []
			for j in 3:
				var run: float = [0.0, .45, 1.0][j]
				var bend := rise + run * .55
				row.append([p + (Vector3(side * cos(bend), 0, sin(bend)) + Vector3(0, -.12, 0)) * 1.05 * run, Vector2(cell[0] + cell[2] * (.004 + .992 * run), cell[1] + cell[3] * (1.0 - t)), Vector3(side * sin(bend) * .8, -.1, -cos(bend)).normalized(), Color(.55 + .45 * t, .2 + .8 * maxf(t, run * .5), .5 + .2 * side, 1)])
			rows.append(row)
		for i in steps:
			for j in 2:
				for k: Array in [[i, j], [i, j + 1], [i + 1, j + 1], [i, j], [i + 1, j + 1], [i + 1, j]]:
					var q: Array = rows[k[0]][k[1]]
					st.set_normal(q[2])
					st.set_uv(q[1])
					st.set_color(q[3])
					st.add_vertex(q[0])
	st.index()
	st.generate_tangents()
	return st.commit()


static func _stalk_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var path := PackedVector3Array()
	var wide := []
	for i in 9:
		var t := i / 8.0
		path.append(Vector3(.10 * sin(PI * t), -FROND_LONG * t, 1.15 * t * t - .55 * sin(PI * t) * (1.0 - t)))
		wide.append(.046 * pow(1.0 - t, .8) + .005)
	Trees._tube(st, path, wide, 5, 17)
	st.index()
	st.generate_tangents()
	return st.commit()


static func palms(world) -> void:
	var wood: Node = null
	for node in world.get_children():
		if node.has_meta('frond_sockets'): wood = node
	if wood == null: return
	var bins := {}
	for pose: Transform3D in wood.get_meta('frond_sockets'):
		var tile := Vector2i(floori(pose.origin.x / 20.0), floori(pose.origin.z / 20.0))
		if not bins.has(tile): bins[tile] = []
		var pivot := Vector3((tile.x + .5) * 20.0, 0, (tile.y + .5) * 20.0)
		bins[tile].append(Transform3D(pose.basis, pose.origin - pivot))
	var reaches: Array[Vector4] = [Vector4(-1, 1, 24, 2), Vector4(24, 2, 60, 3), Vector4(60, 3, -1, 1), Vector4(-1, 1, 60, 3), Vector4(-1, 1, 72, 3)]
	var forms := [_frond_mesh(0), _frond_mesh(1), _frond_mesh(2)]
	var skins := []
	for level in 5: skins.append(_skin(world, 'frond', false, 1.0, reaches[level], ['f2ffe0', 'e8e2a0'], level == 3, 0.0))
	for skin: ShaderMaterial in skins: skin.set_shader_parameter('gain', .52)
	var stalk := _stalk_mesh()
	var green: Material = world.paint('8c8f52', .8)
	for tile: Vector2i in bins:
		var pivot := Vector3((tile.x + .5) * 20.0, 0, (tile.y + .5) * 20.0)
		for level in 5: _hang(world, forms[[0, 1, 2, 2, 1][level]], skins[level], bins[tile], pivot, 'CasimbuFrond_%d_%d_%d' % [tile.x, tile.y, level], reaches[level], EYE if level < 2 or level == 4 else BOTH, level == 4)
		_hang(world, stalk, green, bins[tile], pivot, 'CasimbuFrondStalk_%d_%d' % [tile.x, tile.y], Vector4(-1, 1, 60, 3), BOTH)


## The Brazil nut's great umbrella, forty metres up: whole branch ends at a time.
static func castanheira(world) -> void:
	for node in world.get_children():
		if not node.has_meta('original_crown_poses'): continue
		var sockets := []
		var rng := RandomNumberGenerator.new()
		rng.seed = 90071
		for s: Dictionary in node.get_meta('leaf_sockets'):
			for k in 16:
				var off := Vector3(rng.randfn(0, 2.3), rng.randfn(.3, 1.0), rng.randfn(0, 2.3))
				sockets.append({'position': s.position + off, 'direction': (s.direction + off * .35 + Vector3.UP * .3).normalized()})
		var reach := Vector4(-1, 1, -1, 1)
		_hang(world, _crown(sockets, 'broad', 2, 1.5, 77), _skin(world, 'broad', true, 48.0, reach, ['e6f2d0', 'f0ecc0'], false, .02), [Transform3D.IDENTITY], node.position, 'CasimbuCastanheiraLeaves', reach, BOTH)


## The wood's edge comes down to the ground: saplings and shrubs under the first
## rows of trees, so no one looks through bare trunks to a bare hill.
static func thicket(world) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 440117
	var bins := {}
	for i in 11500:
		# The last of them close the bend above the falls, where one looks
		# straight up the river into the bank.
		var bend := i >= 9000
		var x := rng.randf_range(-118.0, 118.0) if not bend else rng.randf_range(-75.0, 30.0)
		var z := rng.randf_range(-118.0, 118.0) if not bend else rng.randf_range(-118.0, -44.0)
		var d: float = world.shore(x, z)
		var beach: float = world._beach(x, z)
		if d < (5.0 if not bend else 1.0) + beach * 10.5 or d > (34.0 if not bend else 20.0) + beach * 10.0: continue
		# The bank the angler walks stays open.
		if Vector2(x - world.SHELF.x, z - world.SHELF.z).length() < 17.0: continue
		# In clumps, thinning as the shade deepens.
		var clump := sin(x * .31 + sin(z * .17) * 2.0) * sin(z * .27 + sin(x * .13) * 2.0)
		if not bend and clump < rng.randf_range(-1.2, .25) + d * .008: continue
		var high := (rng.randf_range(1.3, 3.2) + (d * .09 if bend else 0.0)) * (1.0 + .5 * maxf(0.0, clump))
		var tile := Vector3i(floori(x / 24.0), rng.randi() % 3, floori(z / 24.0))
		if not bins.has(tile): bins[tile] = []
		var pivot := Vector3((tile.x + .5) * 24.0, 0, (tile.z + .5) * 24.0)
		bins[tile].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(rng.randf_range(.85, 1.25), 1, rng.randf_range(.85, 1.25)) * high), Vector3(x, world.height(x, z) - .08, z) - pivot))
	var meshes := []
	for v in 3:
		var sockets := []
		for n in 26:
			var a := n * 2.399963 + v
			var up := (n + .5) / 26.0
			var out := .42 * sqrt(sin(PI * clampf(up * .78 + .18, 0.0, 1.0))) * rng.randf_range(.6, 1.1)
			var at := Vector3(cos(a) * out, .10 + up * .86, sin(a) * out)
			sockets.append({'position': at, 'direction': (Vector3(cos(a), .55 + up * .8, sin(a))).normalized()})
		var plant: String = ['broad', 'pinnate', 'broad'][v]
		meshes.append([_crown(sockets, plant, 1, .34, 300 + v), _crown(sockets, plant, 2, .34, 300 + v), plant])
	var near := Vector4(-1, 1, 30, 3)
	var away := Vector4(30, 3, -1, 1)
	var skins := []
	for v in 3:
		var tints: Array = KINDS[v][1]
		skins.append([_skin(world, meshes[v][2], false, 1.0, near, tints, false, .03), _skin(world, meshes[v][2], true, 1.0, away, tints, false, .03)])
	for tile: Vector3i in bins:
		var pivot := Vector3((tile.x + .5) * 24.0, 0, (tile.z + .5) * 24.0)
		for level in 2: _hang(world, meshes[tile.y][level], skins[tile.y][level], bins[tile], pivot, 'CasimbuThicket_%d_%d_%d_%d' % [tile.x, tile.z, tile.y, level], [near, away][level], BOTH if level else EYE)


## What stands on the wood's floor on the angler's own bank: ferns, seedlings,
## fallen branches, thickest where the big trees leave a little light.
static func floor_cover(world) -> void:
	var cover := load('res://maps/photoreal/ScanCover.gd')
	if not cover.ready(): return
	var rng := RandomNumberGenerator.new()
	rng.seed = 440213
	var by := {'fern': [], 'shrub': [], 'herb': [], 'branch': []}
	for i in 5200:
		var x := rng.randf_range(-70.0, 70.0)
		var z := rng.randf_range(-70.0, 70.0)
		var d: float = world.shore(x, z)
		if d < 4.2 + world._beach(x, z) * 11.0 or d > 40.0: continue
		if Vector2(x - world.SHELF.x, z - world.SHELF.z).length() < 6.5: continue
		var pick := rng.randf()
		var id := 'fern' if pick < .34 else ('shrub' if pick < .62 else ('herb' if pick < .84 else 'branch'))
		for k in (1 if id == 'branch' else rng.randi_range(2, 6)):
			var at := Vector2(x + rng.randfn(0, .8), z + rng.randfn(0, .8))
			var size := rng.randf_range(.55, 1.5) * float({'fern': 1.2, 'shrub': 1.0, 'herb': 1.1, 'branch': 1.0}[id])
			by[id].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * size), Vector3(at.x, world.drawn_height(at.x, at.y) - .04, at.y)))
	var budget := preload('res://maps/photoreal/CasimbuFloorBudget.gd')
	budget.spread(world, 'fern', by.fern, 13.0, 70.0)
	budget.spread(world, 'shrub', by.shrub, 14.0, 90.0, true)
	budget.spread(world, 'herb', by.herb, 11.0, 46.0)
	cover.spread(world, 'branch', by.branch, 12.0, 40.0)
