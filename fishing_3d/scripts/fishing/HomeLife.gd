extends RefCounted
## The reservoir comes alive with its household (HomeWater): the more fish the
## angler has let go there, the oftener something rises on the lake, the more
## the frogs and the heron are heard, and the more schools of fry keep to the
## shallows. What LakeLife shows on its own is the least there ever is; with
## nobody let go nothing here is touched.

## One more school of fry for each so many fish, and the bearings they keep to,
## between LakeLife's own, the banks people stand on first.
const FOR_EACH := 8.0
const WHERE := [.29, -.31, .62, -.68, 1.15]
## Seconds between two schools moving in, so that no frame builds them all.
const APART := .7
## With a full household the animals' own clocks run this much faster.
const RISES := 1.6
const CALLS := {"heron": 1.2, "pond_frog": .7, "tree_frog": .7, "frog_plop": 1.0}

var _life_id := 0
var _added := 0
var _wait := 0.0


static func schools(size: int) -> int:
	return mini(WHERE.size(), ceili(size / FOR_EACH))


func tick(dt: float, life: Node, size: int, share: float) -> void:
	if life.get_instance_id() != _life_id:
		_life_id = life.get_instance_id()
		_added = 0
	if size <= 0: return
	life._rise_in -= dt * RISES * share
	for id: String in CALLS:
		# Only while it is some way off: the call itself stays LakeLife's.
		if life._next[id] > .5: life._next[id] -= dt * CALLS[id] * share
	_wait -= dt
	# The plain tier has no schools to add to. In the diagnostic OFF tier,
	# still advance the decoration RNG when a school would have moved in.
	if life._shoals.is_empty() and (life.decorative_shoals or life._ring_mm == null): return
	if _wait > 0.0 or _added >= schools(size): return
	_wait = APART
	_move_in(life, WHERE[_added])
	_added += 1


func _move_in(life: Node, home: float) -> void:
	var fry: Array = [] if life._shoals.is_empty() else life._shoals[0].nodes.map(func(node: MultiMeshInstance3D) -> Mesh: return node.multimesh.mesh)
	var path := PackedVector3Array()
	for i in 40:
		var u := i * TAU / 40.0
		path.append(life._swum(life._bank(home + .12 * cos(u), -1.6 + .8 * sin(u)), .22))
	life._shoal(fry, life._clear_way(path, .22), 80, .066, .32, .16)
