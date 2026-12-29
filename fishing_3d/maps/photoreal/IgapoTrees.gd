extends RefCounted
## The flooded forest's own trees (assets/photoreal/amazon_blackwater/trees):
## solid wood hung with photographed sprays, drawn as the bayou's cypresses are.
## Each species is a few forms of l0..l3 and a mesh that only casts its shadow.
const DIR := 'res://assets/photoreal/amazon_blackwater/trees/'
const WOOD := preload('res://assets/photoreal/cypress/trees/BayouTree.gdshader')
const LEAF := preload('res://maps/photoreal/CypressSprayLeaf.gdshader')
const SHADE := preload('res://maps/photoreal/CrownShade.gdshader')
## Start metres, blend half-width, end metres, blend half-width of l0..l3.
const LEVELS: Array[Vector4] = [Vector4(-1, 1, 14, 1.4), Vector4(14, 1.4, 29, 2.5), Vector4(29, 2.5, 58, 4), Vector4(58, 4, -1, 1)]
const SPECIES := {
	'arapari': {'forms': ['spread', 'fork', 'lean'], 'high': 11.0, 'tint': ['eef2dc', 'd3e0b4'], 'gain': .82, 'through': .75, 'waxy': .10, 'wood': .55, 'tone': .95, 'toes': .16},
	'jacareuba': {'forms': ['column', 'fork', 'edge', 'slender', 'leaner'], 'high': 21.0, 'tint': ['f0f4ec', 'd7e4d3'], 'gain': .94, 'through': .70, 'waxy': .24, 'wood': .75, 'toes': .38},
	'ucuuba': {'forms': ['mature', 'twin', 'bend'], 'high': 18.3, 'tint': ['edf2de', 'd6dfc3'], 'gain': .93, 'through': .68, 'waxy': .17, 'wood': .85},
	'camu': {'forms': ['flood_vase', 'channel_lean', 'low_stool'], 'high': 3.0, 'tint': ['f1f0dc', 'dce9ca'], 'gain': 1.0, 'through': .84, 'waxy': .30, 'wood': .78},
	# 'high' under three metres would have BayouTree.gdshader shape its stems as
	# cypress knees; 'end' and 'shade' are where so low a plant stops being drawn.
	'aruma': {'forms': ['thicket', 'splay', 'rise'], 'high': 3.0, 'end': 135.0, 'shade': 26.0, 'plain_stems': true, 'tint': ['eef0e2', 'cfe0c2'], 'gain': .76, 'through': .60, 'waxy': .19, 'wood': .91},
	'jara': {'forms': ['sapling', 'fan', 'pair'], 'high': 3.5, 'end': 135.0, 'shade': 32.0, 'plain_stems': true, 'tint': ['edf0de', 'd7e3c3'], 'gain': .92, 'through': .79, 'waxy': .18, 'wood': .90},
	'kapok': {'forms': ['giant'], 'high': 40.72, 'tint': ['eaf1dd', 'd8e7b9'], 'gain': .91, 'through': .82, 'waxy': .19, 'wood': .92, 'tone': .80},
	'eugenia': {'forms': ['skirt', 'sweep'], 'high': 3.4, 'tint': ['eef4e4', 'cadba9'], 'gain': .92, 'through': .76, 'waxy': .24, 'wood': .68},
	'jauari': {'forms': ['waterline', 'lean', 'young'], 'high': 8.5, 'tint': ['edf2df', 'cdddb0'], 'gain': .90, 'through': .85, 'waxy': .22, 'wood': .70},
}
## Metres to the top of each jacareuba's wood (its last leaves stand up to .9
## higher), and of bare stem on each jauari. 'high' above is what the wind and
## the root flare measure by, not the tallest leaf.
const JACAREUBA_TOP: Array[float] = [21.551, 23.090, 19.187, 10.893, 18.134]
const JAUARI_BOLE: Array[float] = [7.05, 8.15, 4.35]
## Metres from the middle of a stem to its bark at the height of a chest.
const BOLES := {'jacareuba': [.24, .29, .26, .09, .20], 'arapari': [.45, .45, .42], 'jauari': [.14, .15, .12]}
## Where the middle of that stem is (x, z) at .3 m and at 2.2 m above its foot,
## measured on the models (the leaning one bends: the line runs through its bow).
const LEANS := {
	'jacareuba': [Vector4(0, -.02, 0, -.04), Vector4(0, -.02, -.02, -.01), Vector4(0, -.02, -.01, 0), Vector4(.03, 0, .33, .10), Vector4(.08, .02, .62, .21)],
	'arapari': [Vector4(.02, -.01, -.02, .13), Vector4(.02, -.01, .07, .10), Vector4(.02, -.01, .22, .03)],
	'jauari': [Vector4(.03, -.02, .08, .05), Vector4(.02, .02, .20, -.01), Vector4(0, 0, -.06, .12)],
}
## And where it has bent to by 4 m and by 6 m (its thickest limb, where it forks).
const BENDS := {
	'jacareuba': [Vector4(.01, -.05, .04, -.07), Vector4(-.05, -.01, -.08, -.02), Vector4(-.03, .02, -.06, .01), Vector4(.43, .10, .35, -.03), Vector4(.98, .40, 1.21, .60)],
	'arapari': [Vector4(-.16, .25, -.45, .27), Vector4(-.05, .26, -.38, .34), Vector4(.60, -.13, .97, -.50)],
	'jauari': [Vector4(.13, .09, .26, .07), Vector4(.39, -.07, .71, -.22), Vector4(-.20, .14, -.24, .14)],
}
## The ucuuba stands on plank roots: metres to the top of each form, its stems
## (as LEANS, the bark's distance, as BENDS), and where every root's end meets the
## ground, with how high up the stem it leaves (y).
const UCUUBA_TOP: Array[float] = [20.99, 19.30, 16.50]
const UCUUBA_STEMS := [
	[[Vector4(.04, -.03, .16, -.08), .31, Vector4(.24, -.12, .29, -.14)]],
	[[Vector4(.17, .07, .75, .24), .22, Vector4(1.0, .30, 1.25, .37)], [Vector4(-.18, -.01, -.37, .03), .24, Vector4(-.48, .03, -.60, .01)]],
	[[Vector4(-.03, .07, .52, .11), .21, Vector4(1.09, .08, 1.63, -.12)]],
]
## The jara palm's stems, in the same terms.
const JARA_STEMS := [
	[[Vector4(-.01, 0, -.15, -.03), .035]],
	[[Vector4(.01, .01, .08, .08), .048]],
	[[Vector4(-.15, .04, -.11, .05), .043], [Vector4(.24, -.09, .72, 0), .031]],
]
const UCUUBA_ROOTS := [
	[Vector3(1.87, 1.64, -0.42), Vector3(-0.19, 1.12, -1.49), Vector3(-1.03, 0.99, -0.82), Vector3(-1.89, 1.88, 0.98), Vector3(0.11, 1.29, 1.65), Vector3(0.99, 0.71, 0.42)],
	[Vector3(1.15, 1.16, -0.75), Vector3(-0.29, 1.32, -1.54), Vector3(-1.36, 1.54, 0.67), Vector3(-0.35, 0.84, 1.03), Vector3(1.09, 1.08, 0.85)],
	[Vector3(0.61, 0.72, -0.78), Vector3(-0.60, 0.87, -1.12), Vector3(-1.03, 1.02, 0.51), Vector3(0.01, 1.23, 1.46), Vector3(0.72, 0.66, 0.41)],
]
## How high the river stands in June: under the floor of the stilt house, and
## to the same height on every stem of the lower wood.
const FLOOD := 2.32
## A modelled butt is about this much wider than its bole at the chest, before
## its toes. An estimate: not measured on the models.
const BUTT_SPREAD := 1.35
## How far the ends of the roots go under the soil, and how deep a middle may go
## on a steep bank.
const SUNK := .05
const DEEPEST := .9
const OFF := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
const ONLY := GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
static var _raw := {}
static var _books := {}
static var _gaps: FastNoiseLite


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
	# Bark gives back a fifth of the light: the scans, taken in the open, glowed
	# in the shade of the wood. By night the tone is given back.
	var tone: float = SPECIES[id].get('tone', .66)
	m.set_shader_parameter('tone', tone)
	m.set_shader_parameter('day_fill', .35)
	m.set_shader_parameter('motley', 1.0)
	m.set_shader_parameter('toes', SPECIES[id].get('toes', 0.0))
	# By night the stems stood out paler than the sky through the wood.
	m.set_shader_parameter('night_fill', .22 / tone)
	m.set_shader_parameter('night_bark', SPECIES[id].get('night', .40) / tone)
	m.set_shader_parameter('washed_colour', not SPECIES[id].has('plain_stems'))
	m.set_shader_parameter('ranges', _band(id, level))
	m.set_shader_parameter('flood_level', FLOOD)
	m.set_shader_parameter('lichen', SPECIES[id].get('lichen', .60))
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


## [l0, l1, l2, l3, shade] of one form, read afresh so they are this place's to
## dress. Copying the loaded ones instead reads them back from the renderer,
## which a place being built on a thread has to wait for.
static func _own_meshes(id: String, form: String) -> Array:
	var path := DIR + id + '/' + id + '_' + form + '.glb'
	var scene: Node = (ResourceLoader.load(path, '', ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate()
	var out := []
	for part in ['l0', 'l1', 'l2', 'l3', 'shade']: out.append((scene.find_child(part, true, false) as MeshInstance3D).mesh)
	scene.free()
	return out


## The five meshes of every form, dressed for this world once.
static func _dressed(world, id: String) -> Array:
	var done: Dictionary = world.get_meta(&'igapo_dressed', {})
	if done.has(id): return done[id]
	var skins := []
	for level in 4: skins.append([_wood(world, id, level), _leaf(world, id, level)])
	var dark := ShaderMaterial.new()
	dark.shader = SHADE
	dark.set_shader_parameter('model_height', SPECIES[id].high)
	dark.set_shader_parameter('gaps', load(DIR + 'canopy_gaps.png'))
	world.windy(dark)
	var out := []
	for form: String in SPECIES[id].forms:
		var set_ := []
		var own := _own_meshes(id, form)
		for i in 5:
			var mesh: ArrayMesh = own[i]
			for s in mesh.get_surface_count():
				var was: Material = mesh.surface_get_material(s)
				var leafy := was != null and was.resource_name.to_lower().begins_with('foliage')
				mesh.surface_set_material(s, dark if i == 4 else skins[i][1 if leafy else 0])
			set_.append(mesh)
		out.append(set_)
	done[id] = out
	world.set_meta(&'igapo_dressed', done)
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
	for i in poses.size(): pad = maxf(pad, (poses[i].origin - at).distance_to(box.get_center()))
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


## The angler's own path from the foot of the gangway's steps to the great
## kapok, bent a little: how far (x, z) is from it.
static func off_trail(world, x: float, z: float) -> float:
	var from := trail(world, 0.0)
	var along := trail(world, 1.0) - from
	var t := clampf((Vector2(x, z) - from).dot(along) / along.length_squared(), 0.0, 1.0)
	return Vector2(x, z).distance_to(trail(world, t))


## Where a great tree came down some years ago and the light still reaches the
## floor: few stems, and what is young and low instead.
static func gap(world, x: float, z: float) -> bool:
	if world.shore(x, z) < 9.0 or z < 0.0: return false
	if _gaps == null:
		_gaps = FastNoiseLite.new()
		_gaps.seed = 73
		_gaps.frequency = .055
	return _gaps.get_noise_2d(x, z) > .20


## Where the path is, from the steps (0) to the kapok (1).
static func trail(world, t: float) -> Vector2:
	var from := Vector2(-3.6, world.HOUSE_Z - 5.6)
	var along := Vector2(world.KAPOK.x + 6.4, world.KAPOK.z - 3.0) - from
	return from + along * t + along.orthogonal().normalized() * sin(t * PI) * 1.8


## How far from its middle the roots of this form run out (model metres): the
## butt, and the toes BayouTree.gdshader draws round it.
static func _reach(id: String, form: int) -> float:
	var butt: float = BOLES[id][form] * BUTT_SPREAD
	return butt + float(SPECIES[id].get('toes', 0.0)) * clampf(butt * 2.7, .2, 1.2)


## Lets down the trees on a slope until no root's end stands over the lowest
## soil round it, as TreeFeet does. Only ever lowers. One whose middle stands in
## the water stays. Call it after _clear(), so the same trees stand where they
## did.
static func _seat(world, id: String, poses: Array, forms: Array) -> void:
	for i in poses.size():
		var t: Transform3D = poses[i]
		var mid: float = world.drawn_height(t.origin.x, t.origin.z)
		if mid <= 0.0: continue
		var reach := _reach(id, int(forms[i]))
		var over := 0.0
		for k in 8:
			var way := Vector2.from_angle(k * TAU / 8.0) * reach
			var tip := t * Vector3(way.x, 0, way.y)
			over = maxf(over, tip.y - world.drawn_height(tip.x, tip.z) + SUNK)
		t.origin.y = minf(t.origin.y, maxf(t.origin.y - over, mid - DEEPEST))
		poses[i] = t


## The high wood on the bank: ordinary and emergent trees as forest() placed them
## (a unit crown scaled to its height). Jacareuba, drawn as its own height asks:
## some young and slender, some leaning under vines, and at the edge of the wood
## the form with low boughs, with arapari among them.
static func bank(world, ordinary: Array, tall: Array) -> void:
	var set_out: Array = world.keep('bank_trees', _stand_out.bind(world, ordinary, tall))
	var poses: Array = set_out[0]
	var forms: Array = set_out[1]
	var low: Array = set_out[2]
	var low_forms: Array = set_out[3]
	var broad: Array = set_out[4]
	var broad_forms: Array = set_out[5]
	var stems: Array = set_out[6]
	var feet := PackedVector3Array()
	for t: Transform3D in poses + low + broad: feet.append(t.origin)
	world.set_meta(&'igapo_feet', feet)
	world.set_meta(&'igapo_stems', stems)
	world.set_meta(&'ucuuba', [broad, broad_forms])
	grove(world, 'jacareuba', poses, forms)
	grove(world, 'arapari', low, low_forms)
	grove(world, 'ucuuba', broad, broad_forms)
	planks(world, broad, broad_forms)
	boles(world, 'jacareuba', poses, forms)
	boles(world, 'arapari', low, low_forms)


## Which trees stand where, each with its form: worked out the same every time.
static func _stand_out(world, ordinary: Array, tall: Array) -> Array:
	var poses := []
	var forms := []
	var low := []
	var low_forms := []
	var broad_forms := []
	var broad := _broad(world, ordinary + tall, broad_forms)
	var stems := []
	for i in broad.size():
		for one: Array in UCUUBA_STEMS[broad_forms[i]]: stems.append([_line(broad[i], one[0], one[2]), one[1] * broad[i].basis.get_scale().x])
	# The tall first: where one was set on the very foot of another it stays.
	for t: Transform3D in tall + ordinary:
		var p := t.origin
		var high := t.basis.y.length()
		var luck := fposmod(sin(p.x * 12.99 + p.z * 78.23) * 43758.5, 1.0)
		var other := fposmod(sin(p.x * 39.35 + p.z * 11.14) * 24634.6, 1.0)
		if Vector2(p.x - world.KAPOK.x, p.z - world.KAPOK.z).length() < 7.4: continue
		if off_trail(world, p.x, p.z) < 1.5: continue
		if _among(p, broad): continue
		var open := gap(world, p.x, p.z)
		if open and other < .72: continue
		var turn := t.basis.orthonormalized()
		var edge: bool = world.shore(p.x, p.z) < 11.0
		if edge and luck < .3 and high < 20.0:
			var k := lerpf(.72, 1.05, luck / .3)
			var drowned := Transform3D(turn.scaled(Vector3(k, k, k)), p)
			var kind := int(fposmod(p.x * 3.7 + p.z * 5.3, 3.0))
			if not _clear(drowned, 'arapari', kind, stems): continue
			low.append(drowned)
			low_forms.append(kind)
			continue
		var form := 2 if edge and luck < .8 else (0 if luck * 7.0 - floorf(luck * 7.0) < .55 else 1)
		if high < 20.0 and (open or other < .34): form = 3
		elif high < 20.0 and other < .52: form = 4
		# Eleven to nineteen metres as they were set out; this tree stands a
		# little higher. The young and the leaning keep to their own size.
		var k: float = (high * 1.12 + 1.5 if high < 20.0 else high) / JACAREUBA_TOP[form]
		if form == 3: k = lerpf(.62, 1.16, (high - 11.0) / 8.0)
		elif form == 4: k = lerpf(.80, 1.10, (high - 11.0) / 8.0)
		# No two boles of a wood are of one girth, and few stand plumb.
		var girth := k * (lerpf(.72, 1.42, pow(fposmod(luck * 31.7, 1.0), 1.6)) if form < 3 else lerpf(.8, 1.25, fposmod(luck * 31.7, 1.0)))
		var tip := (fposmod(other * 17.3, 1.0) - .5) * (.10 if form < 3 else .20)
		var way := fposmod(luck * 53.9, 1.0) * TAU
		turn = Basis(Vector3(cos(way), 0, sin(way)), tip) * turn
		var pose := Transform3D(turn.scaled_local(Vector3(girth, k, girth)), p + Vector3(0, .32 if form < 3 else .30, 0))
		if not _clear(pose, 'jacareuba', form, stems): continue
		poses.append(pose)
		forms.append(form)
	_seat(world, 'jacareuba', poses, forms)
	_seat(world, 'arapari', low, low_forms)
	return [poses, forms, low, low_forms, broad, broad_forms, stems]


## The ucuuba among the places forest() set out: one every six metres or so
## where all its plank roots reach the ground. What would have stood between
## those roots gives way to it.
static func _broad(world, places: Array, forms: Array) -> Array:
	var out := []
	for t: Transform3D in places:
		var p := t.origin
		var high := t.basis.y.length()
		var luck := fposmod(sin(p.x * 21.17 + p.z * 53.71) * 31415.9, 1.0)
		if luck > .80 or world.shore(p.x, p.z) < 6.0 or gap(world, p.x, p.z): continue
		if Vector2(p.x - world.KAPOK.x, p.z - world.KAPOK.z).length() < 9.5: continue
		var kind := 0 if luck < .35 else (1 if luck < .58 else 2)
		var k := clampf((high * 1.12 + 1.5 if high < 20.0 else high) / UCUUBA_TOP[kind], .74, 1.32)
		if kind == 2: k = minf(k, 1.12)
		if off_trail(world, p.x, p.z) < 1.0 + 2.2 * k: continue
		var free := true
		for o: Transform3D in out:
			if Vector2(o.origin.x - p.x, o.origin.z - p.z).length() < 6.2: free = false
		if not free: continue
		var set_in := _footing(world, kind, p, k, luck * TAU * 9.0)
		if is_nan(set_in.x): continue
		out.append(Transform3D(Basis(Vector3.UP, set_in.x).scaled(Vector3.ONE * k), Vector3(p.x, world.drawn_height(p.x, p.z) - .05 - set_in.y, p.z)))
		forms.append(kind)
	# For the trials: a headless renderer gives no pose back.
	return out


## Whether this stem goes through none of those standing (its own line is added
## to them if so). Set out by their feet alone, one in sixteen stood inside
## another, and the leaning came out of the side of their neighbours.
static func _clear(t: Transform3D, id: String, form: int, stems: Array) -> bool:
	var bark: float = BOLES[id][form] * t.basis.get_scale().x
	var line := _line(t, LEANS[id][form], BENDS[id][form])
	for o: Array in stems:
		if through(line, bark, o[0], o[1]): return false
	stems.append([line, bark])
	return true


## The middle of a stem from its foot to six metres up.
static func _line(t: Transform3D, lean: Vector4, bend: Vector4) -> PackedVector3Array:
	var line := PackedVector3Array()
	for y: float in [0.0, 1.0, 2.2]:
		var on := (y - .3) / 1.9
		line.append(t * Vector3(lerpf(lean.x, lean.z, on), y, lerpf(lean.y, lean.w, on)))
	line.append(t * Vector3(bend.x, 4.0, bend.y))
	line.append(t * Vector3(bend.z, 6.0, bend.w))
	return line


static func through(a: PackedVector3Array, bark_a: float, b: PackedVector3Array, bark_b: float) -> bool:
	if absf(a[0].x - b[0].x) > 9.0 or absf(a[0].z - b[0].z) > 9.0: return false
	for i in a.size() - 1:
		for j in b.size() - 1:
			var near := Geometry3D.get_closest_points_between_segments(a[i], a[i + 1], b[j], b[j + 1])
			# The foot spreads: half as wide again as the stem at the chest.
			if near[0].distance_to(near[1]) < (bark_a + bark_b) * (1.5 if i == 0 and j == 0 else 1.1) + .05: return true
	return false


## Whether this foot is between a ucuuba's plank roots.
static func _among(at: Vector3, broad: Array) -> bool:
	for t: Transform3D in broad:
		if Vector2(t.origin.x - at.x, t.origin.z - at.z).length() < 2.15 * t.basis.get_scale().x + .35: return true
	return false


## The turn at which the plank roots of this form follow the ground best, and how
## far the tree is let into it so that the upper edge of none ends in the air
## (that edge ends five centimetres over the foot's own level: _broad()).
## NAN where the ground falls too steeply for any.
static func _footing(world, form: int, at: Vector3, k: float, first: float) -> Vector2:
	var mid: float = world.drawn_height(at.x, at.z)
	var best := Vector2(NAN, 0)
	var least := .19 * k
	for i in 16:
		var yaw := first + i * TAU / 16.0
		var worst := 0.0
		var deepest := 0.0
		for root: Vector3 in UCUUBA_ROOTS[form]:
			var tip := Vector3(root.x, 0, root.z).rotated(Vector3.UP, yaw) * k
			var drop: float = mid - world.drawn_height(at.x + tip.x, at.z + tip.z)
			worst = maxf(worst, maxf(drop, -drop * .7))
			deepest = maxf(deepest, drop)
		if worst < least:
			least = worst
			best = Vector2(yaw, deepest)
	return best


static func _body(world) -> StaticBody3D:
	var body: StaticBody3D = world.get_node_or_null('IgapoBoles')
	if body == null:
		body = StaticBody3D.new()
		body.name = 'IgapoBoles'
		world.add_child(body)
	return body


## How high a plank root's solid stands (model metres) a share of the way out:
## its upper edge hollows on its way down, and this keeps under it.
static func plank_top(high: float, share: float) -> float:
	var top := 0.0
	for run: Array in plank_runs(high):
		if share >= run[0].x and share <= run[1].x: top = maxf(top, lerpf(run[0].y, run[1].y, (share - run[0].x) / (run[1].x - run[0].x)))
	return top


## Two wedges to a root, one steep and one low; each end is its share of the way
## out, height and half width.
static func plank_runs(high: float) -> Array:
	var knee := minf(.44, high * .62)
	return [[Vector3(0, high * .72, .13), Vector3(.55, knee * .95, .09)], [Vector3(.50, knee, .10), Vector3(.94, .06, .05)]]


## The ucuuba's stems and each of its plank roots, solid.
static func planks(world, poses: Array, forms: Array) -> void:
	var body := _body(world)
	for i in poses.size():
		var t: Transform3D = poses[i]
		if t.origin.z < 0.0 or Vector2(t.origin.x, t.origin.z).length() > float(world.walk_radius) + 2.9: continue
		for stem: Array in UCUUBA_STEMS[int(forms[i])]: _stem(body, t, stem[0], stem[1])
		for root: Vector3 in UCUUBA_ROOTS[int(forms[i])]:
			var out := Vector3(root.x, 0, root.z)
			var side := out.cross(Vector3.UP).normalized()
			for run: Array in plank_runs(root.y):
				var fin := PackedVector3Array()
				for s: float in [-1.0, 1.0]:
					for end: Vector3 in run:
						fin.append(t * (out * end.x + side * s * end.z + Vector3(0, end.y, 0)))
						fin.append(t * (out * end.x + side * s * end.z + Vector3(0, -.25, 0)))
				var wedge := ConvexPolygonShape3D.new()
				wedge.points = fin
				var piece := CollisionShape3D.new()
				piece.shape = wedge
				body.add_child(piece)


## Solid stems wherever the angler can walk: nobody passes through a tree.
static func boles(world, id: String, poses: Array, forms: Array) -> void:
	var body := _body(world)
	for i in poses.size():
		var t: Transform3D = poses[i]
		if t.origin.z < 0.0 or Vector2(t.origin.x, t.origin.z).length() > float(world.walk_radius) + 1.0: continue
		var form := int(forms[i]) if not forms.is_empty() else 0
		_stem(body, t, LEANS[id][form], BOLES[id][form])


## One stem, along the wood itself: through where it stands at the shin (at.xy)
## and overhead (at.zw).
static func _stem(body: StaticBody3D, t: Transform3D, at: Vector4, bark: float) -> void:
	var k := t.basis.get_scale()
	var stem := CylinderShape3D.new()
	stem.radius = bark * k.x
	stem.height = 3.4
	var piece := CollisionShape3D.new()
	piece.shape = stem
	piece.set_meta(&'tree', t.origin) # the two stems of one tree share it
	var low := t * Vector3(at.x, .3, at.y)
	var high := t * Vector3(at.z, 2.2, at.w)
	var up := (high - low).normalized()
	piece.transform = Transform3D(Basis(Quaternion(Vector3.UP, up)), low + up * .9 * k.y)
	body.add_child(piece)


## Where palms() stood a stem (from its middle) and hung its fronds: one whole
## palm to each root, never drawn out past what such a palm grows to.
static func palms(world, stems: Array, fronds: Array) -> void:
	var laid: Array = world.keep('palms', _palms_places.bind(world, stems, fronds))
	var poses: Array = laid[0]
	var forms: Array = laid[1]
	world.set_meta(&'wood_stems', laid[2])
	grove(world, 'jauari', poses, forms)
	boles(world, 'jauari', poses, forms)


static func _palms_places(world, stems: Array, fronds: Array) -> Array:
	var poses := []
	var forms := []
	var at := 0
	var others: Array = world.get_meta(&'igapo_stems', []).duplicate()
	for t: Transform3D in stems:
		var crown: Vector3 = fronds[at].origin
		var spin: float = fronds[at].basis.get_euler().y
		while at < fronds.size() and fronds[at].origin.is_equal_approx(crown): at += 1
		var foot := 2.0 * t.origin - crown
		if Vector2(foot.x - world.KAPOK.x, foot.z - world.KAPOK.z).length() < 6.6: continue
		if off_trail(world, foot.x, foot.z) < 1.2: continue
		var high := foot.distance_to(crown)
		var form := 2 if high < 8.6 else (0 if fposmod(foot.x * 3.1 + foot.z * 1.7, 1.0) < .55 else 1)
		var k := clampf(high / JAUARI_BOLE[form], .85, 1.2)
		# Not the stem's own basis: that was stretched along the world's height
		# after it was leaned, and would lay the palm nearly flat.
		var turn := Basis(Quaternion(Vector3.UP, (crown - foot).normalized())) * Basis(Vector3.UP, spin)
		var pose := Transform3D(turn.scaled(Vector3(k, k, k)), foot + Vector3(0, .12, 0))
		if not _clear(pose, 'jauari', form, others): continue
		poses.append(pose)
		forms.append(form)
	_seat(world, 'jauari', poses, forms)
	return [poses, forms, others]


## Camu-camu along both banks: thickets standing in the shallows and at the foot
## of the wood, wherever the bank's own noise runs high, with open white sand
## between them. None where the dock's angler, the canoe or the boat need room.
static func shrubs(world) -> void:
	var laid: Array = world.keep('shrubs', _shrubs_places.bind(world))
	var poses: Array = laid[0]
	var forms: Array = laid[1]
	grove(world, 'camu', poses, forms)
	thicket(world)


static func _shrubs_places(world) -> Array:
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
		if Vector2(x + 46.0, z - 4.0).length() < 17.0 or Vector2(x, z - world.HOUSE_Z).length() < 9.0 or off_trail(world, x, z) < 1.6: continue
		var crowded := false
		for t: Vector3 in world._trunks:
			if Vector2(x - t.x, z - t.z).length() < t.y + .9: crowded = true
		for p: Transform3D in poses:
			if Vector2(x - p.origin.x, z - p.origin.z).length() < 1.15: crowded = true
		if crowded: continue
		poses.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(size, size, size)), Vector3(x, world.drawn_height(x, z) - .04, z)))
		forms.append(form)
	return [poses, forms]


## Eugenia closing the front of the wood: an unbroken double row over the river,
## where the eye looks in under the crowns; broken thickets on the near bank.
static func thicket(world) -> void:
	var laid: Array = world.keep('thicket', _thicket_places.bind(world))
	var poses: Array = laid[0]
	var forms: Array = laid[1]
	grove(world, 'eugenia', poses, forms)
	jara(world, poses)


static func _thicket_places(world) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 90613
	var thick := FastNoiseLite.new()
	thick.seed = 59
	thick.frequency = .05
	var poses := []
	var forms := []
	for side: float in [-1.0, 1.0]:
		for row in 2:
			var x := -113.0 + row * 1.5
			while x < 113.0:
				x += rng.randf_range(2.0, 3.3) if side < 0.0 else rng.randf_range(2.6, 4.4)
				var d := (5.4 if row == 0 else 8.0) + rng.randf_range(-.9, .9)
				var size := rng.randf_range(.72, 1.12)
				var yaw := rng.randf() * TAU
				var form := rng.randi_range(0, 1)
				var z: float = world.zb(x) + d if side > 0.0 else world.zf(x) - d
				if side > 0.0:
					if thick.get_noise_2d(x, 0.0) < .04 or absf(x) < 12.0: continue
					if Vector2(x, z - world.HOUSE_Z).length() < 11.0 or off_trail(world, x, z) < 2.6: continue
				poses.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(size, size, size)), Vector3(x, world.drawn_height(x, z) - .06, z)))
				forms.append(form)
	# Inside the wood: scattered in the shade, thick where a tree fell.
	for i in 2600:
		var x := rng.randf_range(-78.0, 78.0)
		var z: float = world.zb(x) + rng.randf_range(11.0, 56.0)
		var size := rng.randf_range(.38, .92)
		var yaw := rng.randf() * TAU
		var form := rng.randi_range(0, 1)
		var chance := rng.randf()
		if chance > (.62 if gap(world, x, z) else .10): continue
		if Vector2(x, z - world.HOUSE_Z).length() < 9.0 or off_trail(world, x, z) < 1.9: continue
		if Vector2(x - world.KAPOK.x, z - world.KAPOK.z).length() < 7.0: continue
		var crowded := false
		for p: Transform3D in poses:
			if Vector2(x - p.origin.x, z - p.origin.z).length() < 1.7: crowded = true
		if crowded: continue
		poses.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(size, size, size)), Vector3(x, world.drawn_height(x, z) - .06, z)))
		forms.append(form)
	return [poses, forms]


## Jara palms in the shade of the high wood, in companies of a dozen or two on
## the lower slope as they grow there, never where a tree fell and let the sun in.
static func jara(world, bushes: Array) -> void:
	if not ready('jara'): return
	var laid: Array = world.keep('jara', _jara_places.bind(world, bushes))
	var poses: Array = laid[0]
	var forms: Array = laid[1]
	grove(world, 'jara', poses, forms)
	var body := _body(world)
	for i in poses.size():
		if Vector2(poses[i].origin.x, poses[i].origin.z).length() > float(world.walk_radius) + 1.0: continue
		for stem: Array in JARA_STEMS[int(forms[i])]: _stem(body, poses[i], stem[0], stem[1])
	world.set_meta(&'jara', [poses, forms])


static func _jara_places(world, bushes: Array) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 90615
	var company := FastNoiseLite.new()
	company.seed = 83
	company.frequency = .048
	var feet: PackedVector3Array = world.get_meta(&'igapo_feet', PackedVector3Array())
	var standing: Array = world.get_meta(&'wood_stems', world.get_meta(&'igapo_stems', []))
	var poses := []
	var forms := []
	for i in 9000:
		var x := rng.randf_range(-82.0, 82.0)
		var d := 9.0 + 38.0 * pow(rng.randf(), 1.2)
		var luck := rng.randf()
		var k := rng.randf_range(.78, 1.16)
		var yaw := rng.randf() * TAU
		var tip := Vector2(rng.randf_range(-.05, .05), rng.randf_range(-.05, .05))
		var chance := rng.randf()
		if poses.size() >= 260: break
		var z: float = world.zb(x) + d
		if company.get_noise_2d(x, z) < lerpf(.12, .34, chance) or gap(world, x, z): continue
		if Vector2(x, z - world.HOUSE_Z).length() < 9.5 or off_trail(world, x, z) < 1.7: continue
		if Vector2(x - world.KAPOK.x, z - world.KAPOK.z).length() < 7.6 or Vector2(x, z).length() > 88.0: continue
		var at := Vector3(x, world.drawn_height(x, z), z)
		var crowded := false
		for t: Transform3D in poses:
			if Vector2(x - t.origin.x, z - t.origin.z).length_squared() < 2.25:
				crowded = true
				break
		if crowded: continue
		for foot in feet:
			if absf(x - foot.x) < 1.3 and absf(z - foot.z) < 1.3:
				crowded = true
				break
		if crowded: continue
		for t: Transform3D in bushes:
			if absf(x - t.origin.x) < 1.2 and absf(z - t.origin.z) < 1.2:
				crowded = true
				break
		if crowded or _among(at, world.get_meta(&'ucuuba', [[], []])[0]): continue
		var turn := Basis(Vector3.RIGHT, tip.x) * Basis(Vector3.BACK, tip.y) * Basis(Vector3.UP, yaw)
		var pose := Transform3D(turn.scaled(Vector3.ONE * k), at - Vector3(0, .01, 0))
		var form := 0 if luck < .42 else (1 if luck < .78 else 2)
		# A tree that stands clear of it may still lean over its foot.
		for stem: Array in JARA_STEMS[form]:
			var line := _line(pose, stem[0], Vector4.ZERO).slice(0, 3)
			for o: Array in standing:
				if through(line, stem[1] * k, o[0], o[1]): crowded = true
		if crowded: continue
		poses.append(pose)
		forms.append(form)
	return [poses, forms]


const FLOOR := 'res://assets/photoreal/amazon_blackwater/floor/'


## Rotten logs, and heaps of leaves blown together against the stems, wherever
## the angler can walk in the wood. The logs keep the material they were made with.
static func deadfall(world) -> void:
	var laid: Array = world.keep('deadfall', _deadfall_places.bind(world))
	var logs: Array = laid[0]
	var heaps: Array = laid[1]
	var body := StaticBody3D.new()
	body.name = 'IgapoLogs'
	body.set_meta(&'footstep_surface', &'wood')
	world.add_child(body)
	for lie: Transform3D in logs:
		var stem := CapsuleShape3D.new()
		stem.radius = .21
		stem.height = 5.0
		var piece := CollisionShape3D.new()
		piece.shape = stem
		piece.transform = Transform3D(lie.basis.orthonormalized() * Basis(Vector3.BACK, PI * .5), lie * Vector3(0, .2, 0))
		body.add_child(piece)
	_strew(world, 'deadfall', 0, logs, 12.0, 60.0)
	for form in 2: _strew(world, 'litter', form, heaps[form], 6.5, 19.0)


## [logs, [leaf heaps of each form]].
static func _deadfall_places(world) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 90614
	var logs := []
	var heaps := [[], []]
	for i in 5200:
		var x := rng.randf_range(-78.0, 78.0)
		var d := rng.randf_range(7.0, 46.0)
		var yaw := rng.randf() * TAU
		var size := rng.randf_range(.5, .85)
		var form := rng.randi_range(0, 1)
		var z: float = world.zb(x) + d
		if Vector2(x, z).length() > float(world.walk_radius) + 4.0 or Vector2(x, z - world.HOUSE_Z).length() < 9.0: continue
		if Vector2(x - world.KAPOK.x, z - world.KAPOK.z).length() < 7.6: continue
		var at := Vector3(x, world.drawn_height(x, z), z)
		if i % 40 == 0:
			if logs.size() >= 34 or off_trail(world, x, z) < 4.0: continue
			# Lying along the ground from end to end, sunk where it is hollow.
			var way := Vector3(cos(yaw), 0, sin(yaw))
			var a := at + way * 2.0
			var b := at - way * 2.0
			a.y = world.drawn_height(a.x, a.z)
			b.y = world.drawn_height(b.x, b.z)
			var along := (a - b).normalized()
			var side := along.cross(Vector3.UP).normalized()
			var middle := (a + b) * .5
			middle.y = minf(middle.y, at.y) - .05
			var lie := Transform3D(Basis(along, side.cross(along).normalized(), side).orthonormalized().scaled_local(Vector3.ONE * lerpf(.85, 1.15, (size - .5) / .35)), middle)
			logs.append(lie)
			continue
		if heaps[form].size() >= 1500: continue
		var e := .45
		var up := Vector3(world.drawn_height(x - e, z) - world.drawn_height(x + e, z), 2.0 * e, world.drawn_height(x, z - e) - world.drawn_height(x, z + e)).normalized()
		var turn := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, yaw)
		heaps[form].append(Transform3D(turn.scaled(Vector3(size, size * .9, size)), at - up * .012))
	# What falls is blown up against the stems and stays there: no bole of a wood
	# comes out of a swept floor.
	for foot: Vector3 in world.get_meta(&'igapo_feet', PackedVector3Array()):
		if foot.z < 0.0 or Vector2(foot.x, foot.z).length() > float(world.walk_radius) + 4.0 or world.shore(foot.x, foot.z) < 9.0: continue
		var a := rng.randf() * TAU
		for k in rng.randi_range(3, 6):
			a += rng.randf_range(.8, 1.6)
			var off := rng.randf_range(.38, .60)
			var x := foot.x + cos(a) * off
			var z := foot.z + sin(a) * off
			var size := rng.randf_range(.36, .58)
			var up := Vector3(world.drawn_height(x - .45, z) - world.drawn_height(x + .45, z), .9, world.drawn_height(x, z - .45) - world.drawn_height(x, z + .45)).normalized()
			# Leant on the bark: higher toward the stem.
			up = (up + Vector3(cos(a), 0, sin(a)) * .22).normalized()
			var turn := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, rng.randf() * TAU)
			heaps[rng.randi_range(0, 1)].append(Transform3D(turn.scaled(Vector3(size, size * 1.3, size)), Vector3(x, world.drawn_height(x, z) + .015, z)))
	return [logs, heaps]


static func _strew(world, kind: String, form: int, poses: Array, near: float, far: float) -> void:
	if poses.is_empty() or not ResourceLoader.exists(FLOOR + '%s/%s.glb' % [kind, kind]): return
	# Litter is dressed below: read afresh, so that needs no copy of its mesh.
	var path := FLOOR + '%s/%s.glb' % [kind, kind]
	var model := ResourceLoader.load(path, '', ResourceLoader.CACHE_MODE_IGNORE if kind == 'litter' else ResourceLoader.CACHE_MODE_REUSE) as PackedScene
	var scene: Node = model.instantiate()
	var tile := 7.0 if kind == 'litter' else 24.0
	var bins := {}
	for t: Transform3D in poses:
		var c := Vector2i(floori(t.origin.x / tile), floori(t.origin.z / tile))
		if not bins.has(c): bins[c] = []
		bins[c].append(t)
	for level in 2:
		var mesh: Mesh = (scene.find_child('%d_l%d' % [form, level], true, false) as MeshInstance3D).mesh
		if kind == 'litter':
			# Scanned dry and in the open: damp and of the wood's own floor here.
			var damp := mesh.surface_get_material(0).duplicate() as BaseMaterial3D
			damp.albedo_color = Color(.36, .31, .19).linear_to_srgb()
			mesh.surface_set_material(0, damp)
		for c: Vector2i in bins:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh
			mm.instance_count = bins[c].size()
			for i in bins[c].size(): mm.set_instance_transform(i, bins[c][i])
			var n := MultiMeshInstance3D.new()
			n.name = 'IgapoFloor_%s%d_%d_%d_l%d' % [kind, form, c.x, c.y, level]
			n.multimesh = mm
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if kind == 'deadfall' and level == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if level == 0: n.visibility_range_end = near
			else:
				n.visibility_range_begin = near
				n.visibility_range_end = far
			world.add_child(n)
	scene.free()


## Aruma on the floor of the wood, in drifts with bare leaf litter between them:
## thickest on the damp ground behind the sand, thinning up the slope.
static func floor_plants(world) -> void:
	var poses: Array = world.keep('floor_plants', _floor_plants_places.bind(world))
	grove(world, 'aruma', poses)
	deadfall(world)


static func _floor_plants_places(world) -> Array:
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
		var d := 5.2 + (46.0 if near else 17.0) * pow(rng.randf(), 1.25)
		var size := rng.randf_range(.65, 1.2)
		var yaw := rng.randf() * TAU
		var tip := Vector2(rng.randf_range(-.08, .08), rng.randf_range(-.08, .08))
		var chance := rng.randf()
		if poses.size() >= 8600: continue
		var z: float = world.zb(x) + d if near else world.zf(x) - d
		if absf(z) > 112.0 or drift.get_noise_2d(x, z) < lerpf(-.06 if near else -.30, .30 if near else .16, chance) + d * .002: continue
		if near and (absf(x) < 1.7 and z < world.HOUSE_Z or Vector2(x, z - world.HOUSE_Z).length() < 7.0 or off_trail(world, x, z) < .8): continue
		var turn := Basis(Vector3.RIGHT, tip.x) * Basis(Vector3.BACK, tip.y) * Basis(Vector3.UP, yaw)
		poses.append(Transform3D(turn.scaled(Vector3(size, size, size)), Vector3(x, world.drawn_height(x, z) - .02, z)))
	return poses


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
