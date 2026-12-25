extends RefCounted
## Roots that show round the bayou's trees: arches running out from the stems
## on land and the bank, and cypress knees standing in the shallow edge. Laid by
## the trees and the ground alone, over the whole map. Drawn only: arches are
## low enough to step over and the knees stand where nobody can wade.
## Models by grow_roots.py (tools/scenery/cypress/loose_roots).

const Trees := preload('res://maps/photoreal/CypressTrees.gd')
const Ground := preload('res://maps/photoreal/CypressGround.gd')
const DIR := 'res://assets/photoreal/cypress/loose_roots/'
const LONG := [.76, 1.04, 1.37, 1.69]
const SEED := 18490791
const NEAR := Vector4(-1, 1, 15, 2)
const FAR := Vector4(15, 2, 48, 4)


static func _mesh(id: String, level: int, r: Vector4) -> ArrayMesh:
	var scene := (load(DIR + '%s_l%d.glb' % [id, level]) as PackedScene).instantiate()
	var from := scene.find_children('*', 'MeshInstance3D', true, false)[0] as MeshInstance3D
	var mesh := (from.mesh as ArrayMesh).duplicate(false) as ArrayMesh
	scene.free()
	var bark := (load(DIR + 'RootBark.tres') as ShaderMaterial).duplicate(false) as ShaderMaterial
	bark.set_shader_parameter('ranges', r)
	bark.set_shader_parameter('tone', .74)
	mesh.surface_set_material(0, bark)
	return mesh


## stems: Vector3(x, radius at the ground, z) of every tree standing on land.
static func plant(world, stems: Array) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = SEED
	var laid := {}
	for i in 4:
		laid['arch_0%d' % (i + 1)] = []
		laid['knee_0%d' % (i + 1)] = []
	for stem: Vector3 in stems:
		if Vector2(stem.x, stem.z).length() > float(world.walk_radius) + 6.0: continue
		# Water has washed the soil from the trees nearest the bank.
		var wash := 1.0 - smoothstep(5.0, 22.0, float(world.shore(stem.x, stem.z)))
		var n := dice.randi_range(2, 4) + (dice.randi_range(1, 3) if dice.randf() < .30 + .60 * wash else 0)
		var turn := dice.randf() * TAU
		for k in n:
			_arch(world, laid, dice, stem, turn + TAU * float(k) / n + dice.randf_range(-.45, .45))
	for t: Vector3 in world._trunks:
		if float(world.shore(t.x, t.z)) > -5.5: _knees(world, laid, dice, Vector2(t.x, t.z))
	for id: String in laid:
		if laid[id].is_empty(): continue
		Trees._batch(world, 'loose_' + id + '_near', _mesh(id, 0, NEAR), laid[id], NEAR, 14.0, Trees.BOTH, GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
		Trees._batch(world, 'loose_' + id + '_far', _mesh(id, 1, FAR), laid[id], FAR, 14.0, Trees.BOTH, Trees.OFF)


## One end under the bark, the other gone into the soil further out, whatever
## the ground does between.
static func _arch(world, laid: Dictionary, dice: RandomNumberGenerator, stem: Vector3, a: float) -> void:
	var kind := dice.randi_range(0, 3)
	var size := dice.randf_range(1.05, 2.1)
	var out := Vector2(cos(a), sin(a))
	var from := Vector2(stem.x, stem.z) + out * (stem.y - .10)
	var to := from + out.rotated(dice.randf_range(-.5, .5)) * float(LONG[kind]) * size
	if Ground._hard(to, .25) or Ground._hard(from, .25): return
	var a3 := Vector3(from.x, world.drawn_height(from.x, from.y), from.y)
	var b3 := Vector3(to.x, world.drawn_height(to.x, to.y), to.y)
	if a3.y < -.5 or absf(a3.y - b3.y) > .8: return
	var mid := (from + to) * .5
	# A hollow between would leave it hanging; a hump would swallow it.
	var hump := float(world.drawn_height(mid.x, mid.y)) - (a3.y + b3.y) * .5
	if hump < -.22 or hump > .15: return
	var along := (b3 - a3).normalized()
	var side := along.cross(Vector3.UP).normalized()
	var basis := Basis(along, side.cross(along).normalized(), side) * Basis.from_scale(Vector3(size, size * dice.randf_range(.45, .8), size * dice.randf_range(.9, 1.25)))
	laid['arch_0%d' % (kind + 1)].append(Transform3D(basis, (a3 + b3) * .5 + Vector3.UP * (hump * .45 - .03 * size)))


static func _knees(world, laid: Dictionary, dice: RandomNumberGenerator, at: Vector2) -> void:
	for k in dice.randi_range(9, 20):
		var p := at + Vector2.from_angle(dice.randf() * TAU) * dice.randf_range(1.5, 4.8)
		var y := float(world.drawn_height(p.x, p.y))
		if y < -.42 or y > .10 or Ground._channel(p, .4): continue
		if not Ground._clear_trunks(world, p, .3): continue
		var kind := dice.randi_range(0, 3)
		var tall := dice.randf_range(.7, 1.35)
		var basis := Basis(Vector3.UP, dice.randf() * TAU) * Basis.from_scale(Vector3(tall * .9, tall, tall * .9))
		laid['knee_0%d' % (kind + 1)].append(Transform3D(basis, Vector3(p.x, y - .04, p.y)))
