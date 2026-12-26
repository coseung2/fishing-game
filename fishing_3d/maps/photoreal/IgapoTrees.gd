extends RefCounted
## The flooded forest's own trees (assets/photoreal/amazon_blackwater/trees):
## solid wood hung with photographed sprays, drawn as the bayou's cypresses are.
## Each species is a few forms of l0..l3 and a mesh that only casts its shadow.
const DIR := 'res://assets/photoreal/amazon_blackwater/trees/'
const WOOD := preload('res://assets/photoreal/cypress/trees/BayouTree.gdshader')
const LEAF := preload('res://maps/photoreal/CypressSprayLeaf.gdshader')
const SHADE := preload('res://maps/photoreal/SprayShade.gdshader')
## Start metres, blend half-width, end metres, blend half-width of l0..l3.
const LEVELS: Array[Vector4] = [Vector4(-1, 1, 14, 1.4), Vector4(14, 1.4, 29, 2.5), Vector4(29, 2.5, 58, 4), Vector4(58, 4, -1, 1)]
const SPECIES := {
	'arapari': {'forms': ['spread', 'fork', 'lean'], 'high': 11.0, 'tint': ['eef2dc', 'd3e0b4'], 'gain': .82, 'through': .75, 'waxy': .10, 'wood': .55},
	'jacareuba': {'forms': ['column', 'fork', 'edge'], 'high': 21.0, 'tint': ['f0f4ec', 'd7e4d3'], 'gain': .94, 'through': .70, 'waxy': .24, 'wood': .75},
	'camu': {'forms': ['flood_vase', 'channel_lean', 'low_stool'], 'high': 3.0, 'tint': ['f1f0dc', 'dce9ca'], 'gain': 1.0, 'through': .84, 'waxy': .30, 'wood': .78},
	# 'high' under three metres would have BayouTree.gdshader shape its stems as
	# cypress knees; 'end' and 'shade' are where so low a plant stops being drawn.
	'aruma': {'forms': ['thicket', 'splay', 'rise'], 'high': 3.0, 'end': 135.0, 'shade': 26.0, 'plain_stems': true, 'tint': ['eef0e2', 'cfe0c2'], 'gain': .76, 'through': .60, 'waxy': .19, 'wood': .91},
	'kapok': {'forms': ['giant'], 'high': 40.72, 'tint': ['eaf1dd', 'd8e7b9'], 'gain': .91, 'through': .82, 'waxy': .19, 'wood': .92},
	'jauari': {'forms': ['waterline', 'lean', 'young'], 'high': 8.5, 'tint': ['edf2df', 'cdddb0'], 'gain': .90, 'through': .85, 'waxy': .22, 'wood': .70},
}
## Metres to the top of each jacareuba, and of bare stem on each jauari.
const JACAREUBA_TOP: Array[float] = [21.551, 23.090, 19.187]
const JAUARI_BOLE: Array[float] = [7.05, 8.15, 4.35]
const OFF := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
const ONLY := GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
static var _raw := {}
static var _books := {}


static func ready(id: String) -> bool:
	return SPECIES.has(id) and ResourceLoader.exists(DIR + '%s/%s_%s.glb' % [id, id, SPECIES[id].forms[0]])


## Where one level of a species comes and goes.
static func _band(id: String, level: int) -> Vector4:
	if level == 4: return Vector4(-1, 1, SPECIES[id].get('shade', 72.0), 2)
	var band := LEVELS[level]
	if level == 3 and SPECIES[id].has('end'): band = Vector4(band.x, band.y, SPECIES[id].end, 5)
	return band


## [l0, l1, l2, l3, shade] of one form.
static func _meshes(id: String, form: String) -> Array:
	var key := id + '_' + form
	if not _raw.has(key):
		var scene: Node = (load(DIR + id + '/' + key + '.glb') as PackedScene).instantiate()
		var out := []
		for part in ['l0', 'l1', 'l2', 'l3', 'shade']: out.append((scene.find_child(part, true, false) as MeshInstance3D).mesh)
		scene.free()
		_raw[key] = out
	return _raw[key]


static func _wood(world, id: String, level: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = WOOD
	for map: Array in [['base_map', 'color'], ['relief_map', 'normal'], ['orm_map', 'orm']]: m.set_shader_parameter(map[0], load(DIR + '%s/%s_bark_%s.png' % [id, id, map[1]]))
	m.set_shader_parameter('modeled_bole', true)
	m.set_shader_parameter('model_height', SPECIES[id].high)
	m.set_shader_parameter('unbleached', SPECIES[id].wood)
	m.set_shader_parameter('tone', SPECIES[id].get('tone', 1.0))
	# By night the stems stood out paler than the sky through the wood.
	m.set_shader_parameter('night_fill', .22)
	m.set_shader_parameter('washed_colour', not SPECIES[id].has('plain_stems'))
	m.set_shader_parameter('ranges', _band(id, level))
	return world.windy(m)


static func _leaf(world, id: String, level: int) -> ShaderMaterial:
	var spec: Dictionary = SPECIES[id]
	if not _books.has(id): _books[id] = JSON.parse_string(FileAccess.get_file_as_string(DIR + '%s/%s_sprays.json' % [id, id]))
	var page := 'near' if level < 2 else 'far'
	var m := ShaderMaterial.new()
	m.shader = LEAF
	m.set_shader_parameter('base_map', load(DIR + '%s/%s_%s_color.png' % [id, id, page]))
	m.set_shader_parameter('relief_map', load(DIR + '%s/%s_%s_nt.webp' % [id, id, page]))
	m.set_shader_parameter('keep', PackedFloat32Array(_books[id][page].keep))
	m.set_shader_parameter('model_height', spec.high)
	m.set_shader_parameter('ranges', _band(id, level))
	m.set_shader_parameter('tint_a', Color(spec.tint[0]))
	m.set_shader_parameter('tint_b', Color(spec.tint[1]))
	for k in ['gain', 'through', 'waxy']: m.set_shader_parameter(k, spec[k])
	return world.windy(m)


## The five meshes of every form, dressed for this world once.
static func _dressed(world, id: String) -> Array:
	var skins := []
	for level in 4: skins.append([_wood(world, id, level), _leaf(world, id, level)])
	var dark := ShaderMaterial.new()
	dark.shader = SHADE
	dark.set_shader_parameter('model_height', SPECIES[id].high)
	world.windy(dark)
	var out := []
	for form: String in SPECIES[id].forms:
		var set_ := []
		for i in 5:
			var mesh: ArrayMesh = _meshes(id, form)[i].duplicate(false)
			for s in mesh.get_surface_count():
				var was: Material = _meshes(id, form)[i].surface_get_material(s)
				var leafy := was != null and was.resource_name.to_lower().begins_with('foliage')
				mesh.surface_set_material(s, dark if i == 4 else skins[i][1 if leafy else 0])
			set_.append(mesh)
		out.append(set_)
	return out


static func _lay(parent: Node3D, label: String, mesh: ArrayMesh, at: Vector3, poses: Array, band: Vector4, shade: bool) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = poses.size()
	var bound := mesh.get_aabb()
	var box := AABB()
	var pad := 0.0
	for i in poses.size():
		var t: Transform3D = poses[i]
		t.origin -= at
		mm.set_instance_transform(i, t)
		var p: Vector3 = parent.position + poses[i].origin
		mm.set_instance_custom_data(i, Color(fposmod(sin(p.x * 6.13 + p.z * 13.27) * 5135.9, 1.0), fposmod(sin(p.z * 5.49 + p.x * .81) * 4815.2, 1.0), 0.0, 0.0))
		box = t * bound if i == 0 else box.merge(t * bound)
	mm.custom_aabb = box.grow(.6)
	# The engine measures its range to the middle of this box, the shader to each
	# tree's foot: twenty metres apart under the kapok, which vanished close to.
	for i in poses.size(): pad = maxf(pad, mm.get_instance_transform(i).origin.distance_to(box.get_center()))
	var girth := parent.transform.basis.get_scale()
	pad *= maxf(girth.x, girth.y)
	var n := MultiMeshInstance3D.new()
	n.name = 'IgapoTree_' + label
	n.multimesh = mm
	n.position = at
	n.cast_shadow = ONLY if shade else OFF
	if band.x >= 0.0: n.visibility_range_begin = maxf(0.0, band.x - band.y - pad - .2)
	if band.z >= 0.0: n.visibility_range_end = band.z + band.w + pad + .2
	parent.add_child(n)


## One node to each tree, so the one a hooked fish has run into can be shaken.
static func single(world, id: String, poses: Array) -> Array:
	var kit := _dressed(world, id)
	var out := []
	for i in poses.size():
		var t: Transform3D = poses[i]
		var tree := Node3D.new()
		tree.name = 'IgapoTree_%s_%d' % [id, i]
		tree.transform = t
		world.add_child(tree)
		var form: Array = kit[(i * 7 + i / 3) % kit.size()]
		for level in 5: _lay(tree, 'l%d' % level, form[level], Vector3.ZERO, [Transform3D.IDENTITY], _band(id, level), level == 4)
		out.append(tree)
	return out


## The high wood on the bank: ordinary and emergent trees as forest() placed them
## (a unit crown scaled to its height). Jacareuba, drawn as its own height asks;
## at the edge of the wood the form with low boughs, and arapari among them.
static func bank(world, ordinary: Array, tall: Array) -> void:
	var poses := []
	var forms := []
	var low := []
	for t: Transform3D in ordinary + tall:
		var p := t.origin
		var high := t.basis.y.length()
		var luck := fposmod(sin(p.x * 12.99 + p.z * 78.23) * 43758.5, 1.0)
		if Vector2(p.x - world.KAPOK.x, p.z - world.KAPOK.z).length() < 7.4: continue
		var turn := t.basis.orthonormalized()
		var edge: bool = world.shore(p.x, p.z) < 11.0
		if edge and luck < .3 and high < 20.0:
			var k := lerpf(.72, 1.05, luck / .3)
			low.append(Transform3D(turn.scaled(Vector3(k, k, k)), p))
			continue
		var form := 2 if edge and luck < .8 else (0 if luck * 7.0 - floorf(luck * 7.0) < .55 else 1)
		# Eleven to nineteen metres as they were set out; this tree stands a little higher.
		var k: float = (high * 1.12 + 1.5 if high < 20.0 else high) / JACAREUBA_TOP[form]
		poses.append(Transform3D(turn.scaled(Vector3(k, k, k)), p + Vector3(0, .3, 0)))
		forms.append(form)
	grove(world, 'jacareuba', poses, forms)
	grove(world, 'arapari', low)


## Where palms() stood a stem (from its middle) and hung its fronds: one whole
## palm to each root, never drawn out past what such a palm grows to.
static func palms(world, stems: Array, fronds: Array) -> void:
	var poses := []
	var forms := []
	var at := 0
	for t: Transform3D in stems:
		var crown: Vector3 = fronds[at].origin
		var spin: float = fronds[at].basis.get_euler().y
		while at < fronds.size() and fronds[at].origin.is_equal_approx(crown): at += 1
		var foot := 2.0 * t.origin - crown
		if Vector2(foot.x - world.KAPOK.x, foot.z - world.KAPOK.z).length() < 6.6: continue
		var high := foot.distance_to(crown)
		var form := 2 if high < 8.6 else (0 if fposmod(foot.x * 3.1 + foot.z * 1.7, 1.0) < .55 else 1)
		var k := clampf(high / JAUARI_BOLE[form], .85, 1.2)
		# Not the stem's own basis: that was stretched along the world's height
		# after it was leaned, and would lay the palm nearly flat.
		var turn := Basis(Quaternion(Vector3.UP, (crown - foot).normalized())) * Basis(Vector3.UP, spin)
		poses.append(Transform3D(turn.scaled(Vector3(k, k, k)), foot + Vector3(0, .12, 0)))
		forms.append(form)
	grove(world, 'jauari', poses, forms)


## Camu-camu along both banks: thickets standing in the shallows and at the foot
## of the wood, wherever the bank's own noise runs high, with open white sand
## between them. None where the dock's angler, the canoe or the boat need room.
static func shrubs(world) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 90611
	var thick := FastNoiseLite.new()
	thick.seed = 41
	thick.frequency = .045
	var poses := []
	var forms := []
	for i in 9000:
		var x := rng.randf_range(-112.0, 112.0)
		var near := rng.randf() < .4
		var wet := rng.randf() < .55
		var d := rng.randf_range(-2.2, .7) if wet else rng.randf_range(4.6, 9.5)
		var size := rng.randf_range(.62, 1.08)
		var yaw := rng.randf() * TAU
		var form := rng.randi_range(0, 1) if wet else rng.randi_range(0, 2)
		var chance := rng.randf()
		if poses.size() >= 1000: continue
		var z: float = world.zb(x) + d if near else world.zf(x) - d
		if thick.get_noise_2d(x, 60.0 if near else -60.0) + (.0 if wet else .08) < lerpf(-.10 if near else -.40, .26 if near else .12, chance): continue
		if near and absf(x) < 15.0: continue
		if Vector2(x + 46.0, z - 4.0).length() < 17.0 or Vector2(x, z - world.HOUSE_Z).length() < 9.0: continue
		var crowded := false
		for t: Vector3 in world._trunks:
			if Vector2(x - t.x, z - t.z).length() < t.y + .9: crowded = true
		for p: Transform3D in poses:
			if Vector2(x - p.origin.x, z - p.origin.z).length() < 1.15: crowded = true
		if crowded: continue
		poses.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(size, size, size)), Vector3(x, world.drawn_height(x, z) - .04, z)))
		forms.append(form)
	grove(world, 'camu', poses, forms)


## Aruma on the floor of the wood, in drifts with bare leaf litter between them:
## thickest on the damp ground behind the sand, thinning up the slope.
static func floor_plants(world) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 90612
	var drift := FastNoiseLite.new()
	drift.seed = 77
	drift.frequency = .085
	var poses := []
	for i in 26000:
		var x := rng.randf_range(-112.0, 112.0)
		var near := rng.randf() < .55
		# Over the river only the foot of the slope is seen, between the stems.
		var d := 5.2 + (30.0 if near else 17.0) * pow(rng.randf(), 1.5)
		var size := rng.randf_range(.65, 1.2)
		var yaw := rng.randf() * TAU
		var tip := Vector2(rng.randf_range(-.08, .08), rng.randf_range(-.08, .08))
		var chance := rng.randf()
		if poses.size() >= 6800: continue
		var z: float = world.zb(x) + d if near else world.zf(x) - d
		if absf(z) > 112.0 or drift.get_noise_2d(x, z) < lerpf(-.02 if near else -.30, .34 if near else .16, chance) + d * .004: continue
		if near and (absf(x) < 1.7 and z < world.HOUSE_Z or Vector2(x, z - world.HOUSE_Z).length() < 7.0): continue
		var turn := Basis(Vector3.RIGHT, tip.x) * Basis(Vector3.BACK, tip.y) * Basis(Vector3.UP, yaw)
		poses.append(Transform3D(turn.scaled(Vector3(size, size, size)), Vector3(x, world.drawn_height(x, z) - .02, z)))
	grove(world, 'aruma', poses)


## The great kapok: one whole tree standing on the ground at its middle, and
## its buttresses solid as they are drawn, so one can walk in between them.
static func kapok(world, at: Vector3) -> void:
	var foot := Vector3(at.x, world.drawn_height(at.x, at.z), at.z)
	single(world, 'kapok', [Transform3D(Basis(), foot)])
	var body := StaticBody3D.new()
	body.name = 'KapokButtresses'
	body.position = foot
	world.add_child(body)
	var bole := CollisionShape3D.new()
	var round_ := CylinderShape3D.new()
	round_.radius = .98
	round_.height = 14.0
	bole.shape = round_
	bole.position.y = 6.2
	body.add_child(bole)
	var tips := PackedVector3Array()
	for b: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(DIR + 'kapok/kapok_buttresses.json')):
		var tip := foot
		for i in b.sections.size():
			var s: Dictionary = b.sections[i]
			var x: float = foot.x + s.at[0]
			var z: float = foot.z + s.at[1]
			var land: float = world.drawn_height(x, z)
			if foot.y + s.crest > land: tip = Vector3(x, land, z)
			if i == 0: continue
			var points := PackedVector3Array()
			for ring: Array in [b.sections[i - 1].ring, s.ring]:
				for q: Array in ring: points.append(Vector3(q[0], q[1], q[2]))
			var piece := CollisionShape3D.new()
			var hull := ConvexPolygonShape3D.new()
			hull.points = points
			piece.shape = hull
			body.add_child(piece)
		if b.main: tips.append(tip)
	# Where the ground's own contact shading goes (AmazonGround.root_contacts).
	world.set_meta(&'amazon_kapok_root_tips', tips)


## A wood of them, in tiles: smaller ones where the near meshes are drawn.
## forms names each tree's form; without it they are dealt out by place.
static func grove(world, id: String, poses: Array, forms := []) -> void:
	var kit := _dressed(world, id)
	for level in 5:
		var tile: float = [9.0, 11.0, 16.0, 24.0, 16.0][level]
		var bins := {}
		for i in poses.size():
			var p: Vector3 = poses[i].origin
			var c := Vector3i(floori(p.x / tile), int(fposmod(p.x * 3.7 + p.z * 5.3, kit.size())) if forms.is_empty() else int(forms[i]), floori(p.z / tile))
			if not bins.has(c): bins[c] = []
			bins[c].append(poses[i])
		for c: Vector3i in bins:
			var mid := Vector3.ZERO
			for t: Transform3D in bins[c]: mid += t.origin
			_lay(world, '%s_%d_%d_%d_l%d' % [id, c.x, c.y, c.z, level], kit[c.y][level], mid / bins[c].size(), bins[c], _band(id, level), level == 4)
