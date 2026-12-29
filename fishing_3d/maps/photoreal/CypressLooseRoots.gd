extends RefCounted
## Roots that show round the bayou's trees: branching ones that leave the feet
## of the cypresses on land and sink into the soil, and knees standing at the
## water's edge. Laid by the trees and the ground alone, over the whole map. The
## roots are only drawn, their backs a few centimetres high; a group of knees
## on ground that can be walked stops a boot.
## Roots by grow_branch_roots.py (tools/scenery/cypress); knees: knee_clusters.

const Trees := preload('res://maps/photoreal/CypressTrees.gd')
const Ground := preload('res://maps/photoreal/CypressGround.gd')
const BRANCH := 'res://assets/photoreal/cypress/ground_branch_roots/'
const KNEE := 'res://assets/photoreal/cypress/knee_clusters/'
## From the bark to the last tip, in the model's metres.
const LONG := [1.87, 2.12, 2.47, 2.45]
const SEED := 18490791
const NEAR := Vector4(-1, 1, 15, 2)
const FAR := Vector4(15, 2, 48, 4)
const KNEE_AT := [Vector4(-1, 1, 9, 2), Vector4(9, 2, 24, 2), Vector4(24, 2, 48, 4)]


static func _mesh(id: String, level: int, r: Vector4) -> ArrayMesh:
	var branch := id.begins_with('branch')
	var dir := BRANCH if branch else KNEE
	var path := dir + (id if branch else id.replace('knee', 'knee_cluster')) + '_l%d.glb' % level
	# A private imported scene gives us new internal meshes without copying
	# their already uploaded arrays back from the renderer. External resources
	# (including the bark textures) still use the ordinary resource cache.
	var packed := ResourceLoader.load(path, 'PackedScene', ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	var scene := packed.instantiate()
	var from := scene.find_children('*', 'MeshInstance3D', true, false)[0] as MeshInstance3D
	var mesh := from.mesh as ArrayMesh
	# A future external or shared mesh must still be cloned before we change
	# its surface material. Never edit the cached import in place.
	var source := mesh.resource_path
	if not source.begins_with(path + '::') or ResourceLoader.get_cached_ref(source) == mesh:
		mesh = mesh.duplicate(false) as ArrayMesh
	else:
		# Match the identity fields of the former anonymous mesh duplicate.
		mesh.set_path_cache('')
		mesh.resource_scene_unique_id = ''
	scene.free()
	var bark := (load(BRANCH + 'BranchRootBark.tres') as ShaderMaterial).duplicate(false) as ShaderMaterial
	if not branch:
		bark.set_shader_parameter('unbleached', .72)
		for map: Array in [['base_map', 'diff.jpg'], ['relief_map', 'nor.png'], ['orm_map', 'orm.png']]:
			bark.set_shader_parameter(map[0], load(KNEE + 'knee_bark_' + map[1]))
	bark.set_shader_parameter('ranges', r)
	bark.set_shader_parameter('tone', .78 if branch else .52)
	mesh.surface_set_material(0, bark)
	return mesh


## stands: species -> the Transform3D of every one of its trees on land. others: what else
## stands there, which they keep clear of.
static func _plan(world, stands: Dictionary, others: Array) -> Dictionary:
	var dice := RandomNumberGenerator.new()
	dice.seed = SEED
	var laid := {}
	for i in 4:
		laid['branch_0%d' % (i + 1)] = []
		laid['knee_0%d' % (i + 1)] = []
	# Every foot's spot by 4 m cell, so that no root runs into a neighbour's.
	var near := {}
	for stand: Array in stands.values() + [others]:
		# How far the widest of its feet reaches over the soil.
		var reach := 2.5 if is_same(stand, others) else 1.95
		for tree: Transform3D in stand:
			var c := Vector2i(floori(tree.origin.x / 4.0), floori(tree.origin.z / 4.0))
			if not near.has(c): near[c] = []
			near[c].append(Vector3(tree.origin.x, tree.origin.z, reach))
	for id: String in stands:
		if not Trees._has_forms(id): continue
		var girths := []
		for v in Trees.form_count(id): girths.append(Trees.girth(id, v))
		var forms := Trees.forms(id, stands[id])
		for i in stands[id].size():
			var tree: Transform3D = stands[id][i]
			if Vector2(tree.origin.x, tree.origin.z).length() < float(world.walk_radius) + 6.0:
				_foot(world, laid, dice, tree, girths[forms[i]], near)
	var taken := {}
	var solids:Array=[]
	for t: Vector3 in world._trunks:
		if float(world.shore(t.x, t.z)) > -5.5: _knees(world, laid, dice, taken, Vector2(t.x, t.z),solids)
	return {"laid":laid,"near":near,"solids":solids}

static func plant(world, stands: Dictionary, others: Array) -> void:
	# Same fixed stands, private RNG and deterministic foot profiles each arrival.
	var plan:Dictionary=world.keep("cypress_loose_roots",_plan.bind(world,stands,others)) if world._construction_rng != null else _plan(world,stands,others)
	var laid:Dictionary=plan.laid
	# Outer pines are appended to the neighbor grid below; keep the baked input immutable.
	var near:Dictionary=plan.near.duplicate(true)
	var knees := StaticBody3D.new()
	knees.name = 'Knees_bank'
	world.add_child(knees)
	for spec:Array in plan.solids:
		var stump:=CylinderShape3D.new()
		stump.radius=spec[0]
		stump.height=spec[1]
		var shape:=CollisionShape3D.new()
		shape.shape=stump
		shape.position=spec[2]
		knees.add_child(shape)
	var groups: Array[Vector2] = []
	for id: String in laid:
		if id.begins_with('knee'):
			for t: Transform3D in laid[id]: groups.append(Vector2(t.origin.x, t.origin.z))
	knees.set_meta(&'groups', groups)
	for id: String in laid:
		if laid[id].is_empty(): continue
		if id.begins_with('knee'):
			for level in 3: Trees._batch(world, 'loose_%s_l%d' % [id, level], _mesh(id, level, KNEE_AT[level]), laid[id], KNEE_AT[level], 14.0, Trees.BOTH, GeometryInstance3D.SHADOW_CASTING_SETTING_ON if level == 0 else Trees.OFF)
			continue
		Trees._batch(world, 'loose_' + id + '_near', _mesh(id, 0, NEAR), laid[id], NEAR, 14.0, Trees.BOTH, GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
		Trees._batch(world, 'loose_' + id + '_far', _mesh(id, 1, FAR), laid[id], FAR, 14.0, Trees.BOTH, Trees.OFF)

	# 외곽 군락도 같은 밑동 색인을 쓴다.
	# The 220 outer pines were planted separately; use only their retained
	# CPU first-LOD transforms, never read a renderer buffer or duplicate LODs.
	var outer_feet := near
	for node:Node in world.find_children("ScanTree_pine_?_0_*","MultiMeshInstance3D",false,false):
		for t:Transform3D in node.get_meta(&"laid",[]):
			var at:Vector3=node.position+t.origin
			var c:=Vector2i(floori(at.x/4.),floori(at.z/4.))
			if not outer_feet.has(c): outer_feet[c]=[]
			outer_feet[c].append(Vector3(at.x,at.z,.65))
	world.set_meta(&"_cypress_outer_feet", outer_feet)


## Roots run on from the ridges of the foot, where it reaches out furthest.
static func _foot(world, laid: Dictionary, dice: RandomNumberGenerator, tree: Transform3D, girth: Array, near: Dictionary) -> void:
	var n := Trees.GIRTH_BINS
	var reach := PackedFloat32Array()
	for k in n:
		var a := (k + .5) * TAU / n
		var out := tree.basis * Vector3(cos(a), 0, sin(a))
		var r := 1.0
		for again in 2:
			var y: float = world.drawn_height(tree.origin.x + out.x * r, tree.origin.z + out.z * r)
			var row := clampi(floori((y - tree.origin.y) / tree.basis.y.length() / Trees.GIRTH_STEP), 0, girth.size() - 1)
			r = girth[row][k]
		reach.append(r)
	var ridges := []
	for k in n:
		var best := reach[k] > .3
		for d in [-2, -1, 1, 2]:
			if reach[posmod(k + d, n)] > reach[k]: best = false
		if best: ridges.append(k)
	var share := dice.randf_range(.35, .9)
	for k: int in ridges:
		if dice.randf() > share: continue
		var a := (k + .5) * TAU / n
		var out3 := tree.basis * Vector3(cos(a), 0, sin(a))
		var out := Vector2(out3.x, out3.z)
		_branch(world, laid, dice, Vector2(tree.origin.x, tree.origin.z), Vector2(tree.origin.x, tree.origin.z) + out * reach[k], out.angle() + dice.randf_range(-.12, .12), near)


## The model's pivot is where its back leaves the bark at ground level; behind
## it a heel goes on into the wood.
static func _branch(world, laid: Dictionary, dice: RandomNumberGenerator, own: Vector2, bark: Vector2, a: float, near: Dictionary) -> void:
	var kind := dice.randi_range(0, 3)
	var size := dice.randf_range(.75, 1.2)
	var way := Vector2.from_angle(a)
	var from := bark - way * .14
	var to := from + way * float(LONG[kind]) * size
	if Ground._hard(to, .3) or Ground._hard(from, .3): return
	var c := Vector2i(floori(to.x / 4.0), floori(to.y / 4.0))
	for ox in [-1, 0, 1]:
		for oy in [-1, 0, 1]:
			for spot: Vector3 in near.get(c + Vector2i(ox, oy), []):
				var other := Vector2(spot.x, spot.y)
				if not other.is_equal_approx(own) and other.distance_to(Geometry2D.get_closest_point_to_segment(other, from, to)) < spot.z: return
	var a3 := Vector3(from.x, world.drawn_height(from.x, from.y), from.y)
	var b3 := Vector3(to.x, world.drawn_height(to.x, to.y), to.y)
	# Under water one is only a dark crooked stroke.
	if minf(a3.y, b3.y) < .02 or absf(a3.y - b3.y) > 1.1: return
	# The soil has to be near a plane along it, or it hangs or drowns.
	for u: float in [.25, .5, .75]:
		var p := from.lerp(to, u)
		if absf(float(world.drawn_height(p.x, p.y)) - lerpf(a3.y, b3.y, u)) > .075: return
	var mid := from.lerp(to, .5)
	var across := way.orthogonal() * .45
	var tilt := float(world.drawn_height(mid.x + across.x, mid.y + across.y)) - float(world.drawn_height(mid.x - across.x, mid.y - across.y))
	if absf(tilt) > .5: return
	var along := (b3 - a3).normalized()
	var up := Vector3(across.x * 2.0, tilt, across.y * 2.0).cross(along).normalized()
	if up.y < 0.0: up = -up
	var basis := Basis(along, up, along.cross(up).normalized()) * Basis.from_scale(Vector3(size, size * dice.randf_range(.85, 1.25), size * dice.randf_range(.7, 1.35)))
	laid['branch_0%d' % (kind + 1)].append(Transform3D(basis, a3 + Vector3.DOWN * dice.randf_range(.015, .055) * size))


## Knees rise together from one runner: whole groups of them, blunt, low ones
## round a taller, in the shallow edge and just out of it.
static func _knees(world, laid: Dictionary, dice: RandomNumberGenerator, taken: Dictionary, at: Vector2, solids: Array) -> void:
	for k in dice.randi_range(12, 26):
		var p := at + Vector2.from_angle(dice.randf() * TAU) * dice.randf_range(1.5, 6.0)
		var size := lerpf(.34, 1.12, pow(dice.randf(), 1.7)) # mostly small, a few full grown
		var turn := dice.randf() * TAU
		var kind := dice.randi_range(0, 3)
		var y := float(world.drawn_height(p.x, p.y))
		if y < -.58 or y > .24 or Ground._channel(p, .4): continue
		if not Ground._clear_trunks(world, p, .55 * size) or not Ground._spread_ok(taken, p, .95): continue
		var up := Vector3.UP.slerp(Ground._ground_normal(world, p), .8)
		var basis := Basis(Quaternion(Vector3.UP, up) * Quaternion(Vector3.UP, turn)) * Basis.from_scale(Vector3(size, size * dice.randf_range(.82, 1.0), size))
		laid['knee_0%d' % (kind + 1)].append(Transform3D(basis, Vector3(p.x, y - .01, p.y)))
		# On soil that can be walked it stops a boot.
		if y < -float(world.wade) - .02: continue
		solids.append([.45 * size,.9 * size,Vector3(p.x,y+.4*size,p.y)])
