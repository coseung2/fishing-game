extends RefCounted
## What the bayou's trees drop, as solid models: crooked twigs, cones whole and
## broken, shed sprays and peeled bark. Laid by the trees and the ground alone,
## over the whole map: thick round every stem on land, thin between.

const Ground := preload('res://maps/photoreal/CypressGround.gd')
const DIR := 'res://assets/photoreal/cypress/ground/litter_3d/'
## Model -> how often it falls.
const KINDS := {'01_CrookedTwigs': .24, '02_ConeFall': .22, '03_FeatherBranchlets': .22, '04_BarkPeelings': .14, '05_DriftMix': .18}
const SEED := 18720413
const FAR := 20.0
const TILE := 9.0


static func _plan(world) -> Dictionary:
	var dice := RandomNumberGenerator.new()
	dice.seed = SEED
	var bins := {}
	var cells := {}
	# Nothing lies where a group of knees stands.
	var knees: Node = world.get_node_or_null('Knees_bank')
	if knees != null:
		for at: Vector2 in knees.get_meta(&'groups', []):
			for ring in 7: Ground._spread_ok(cells, at + (Vector2.ZERO if ring == 6 else Vector2.from_angle(ring * TAU / 6.0) * .5), .3)
	for t: Vector3 in world._trunks:
		var foot := Vector2(t.x, t.z)
		if foot.length() > 60.0 or float(world.drawn_height(t.x, t.z)) < .05: continue
		for k in 20: _drop(world, dice, bins, cells, foot + Vector2.from_angle(dice.randf() * TAU) * (t.y * .9 + 3.2 * pow(dice.randf(), 1.4)))
	for site in 15000:
		_drop(world, dice, bins, cells, Ground._point(world, dice.randf() * TAU, .15 + 34.0 * pow(dice.randf(), 1.3)))
	return bins

static func lay(world, skin) -> void:
	# This plan owns its RNG and reads only the fixed shore, trunks and knees.
	var bins: Dictionary = world.keep("cypress_debris_bins", _plan.bind(world)) if world._construction_rng != null else _plan(world)
	var mat := ShaderMaterial.new()
	mat.shader = load('res://maps/photoreal/CypressDebris.gdshader')
	mat.set_shader_parameter('base_map', load(DIR + 'taxodium_fall_basecolor.png'))
	mat.set_shader_parameter('relief_map', load(DIR + 'taxodium_fall_normal.png'))
	mat.set_shader_parameter('orm_map', load(DIR + 'taxodium_fall_orm.png'))
	mat.set_shader_parameter('gone', FAR)
	if skin != null: skin.dress(mat)
	var meshes := {}
	for kind: String in KINDS:
		var scene := (load(DIR + 'TaxodiumFall_%s.glb' % kind) as PackedScene).instantiate()
		var from := scene.find_children('*', 'MeshInstance3D', true, false)[0] as MeshInstance3D
		var mesh := (from.mesh as ArrayMesh).duplicate(false) as ArrayMesh
		mesh.surface_set_material(0, mat)
		meshes[kind] = mesh
		scene.free()
	for key: Array in bins:
		var at := Vector3((key[1] + .5) * TILE, 0, (key[2] + .5) * TILE)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = meshes[key[0]]
		mm.instance_count = bins[key].size()
		for i in bins[key].size(): mm.set_instance_transform(i, Transform3D(bins[key][i].basis, bins[key][i].origin - at))
		var node := MultiMeshInstance3D.new()
		node.name = 'CypressDebris_%s_%d_%d' % key
		node.position = at
		node.multimesh = mm
		node.visibility_range_end = FAR + TILE * .75
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(node)


static func _drop(world, dice: RandomNumberGenerator, bins: Dictionary, cells: Dictionary, p: Vector2) -> void:
	var turn := dice.randf() * TAU
	var size := dice.randf_range(.85, 1.6)
	var pick := dice.randf()
	if maxf(absf(p.x), absf(p.y)) > 60.0 or Ground._hard(p, .25) or not Ground._clear_trunks(world, p, .4): return
	if p.x > 6.95 and p.x < 15.0 and p.y > 39.0 and p.y < 46.5: return # under the shop
	var y := float(world.drawn_height(p.x, p.y))
	if y < .03 or y > 12.0 or not Ground._spread_ok(cells, p, .46): return
	var kind := ''
	for k: String in KINDS:
		kind = k
		pick -= KINDS[k]
		if pick < 0.0: break
	var lean := Quaternion(Vector3.UP, Ground._ground_normal(world, p)) * Quaternion(Vector3.UP, turn)
	var pose := Transform3D(Basis(lean) * Basis.from_scale(Vector3.ONE * size), Vector3(p.x, y, p.y))
	var key := [kind, floori(p.x / TILE), floori(p.y / TILE)]
	if not bins.has(key): bins[key] = []
	bins[key].append(pose)
