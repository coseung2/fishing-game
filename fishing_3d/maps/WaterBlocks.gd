extends Node3D
## What stands in the water, for what is drawn through it. The rocks, sunken
## trees and posts of a place are only pictures; here each gets a plain solid
## of its own, on a layer nobody walks on, so that a line lies over a rock, a
## lure climbs it and a hooked fish goes round it. Read from the finished place,
## a little each frame, nearest first.

const LAYER := 1 << 9
## The ground, the docks and the walls are in the way as well.
const ALL := LAYER | 1
## From the place's spawn, and how big and how near the water (m).
const REACH := 55.0
const LEAST := .32
const DEEPEST := -12.0
const HIGHEST := .15
## This near the angler what lies on the bank counts too: the line comes in over it.
const CLOSE := 9.0
const ON_BANK := 2.0
## Rock, wood and concrete by what they are painted with; the rest is weed,
## water, weather, boats and things that are carried about.
const HARD_SHADERS := ["WetStone", "ScanStone", "GroundStone", "DeadWood", "HarbourTetra", "HarbourCastConcrete", "Basalt", "ReefRock", "RockKit",
	"Granite", "RiverStone", "WornStone", "Mud"]
const HARD_SCANS := ["rock", "boulder", "bark", "trunk", "wood", "plank", "concrete", "stone"]
## The corners a rock's solid is made of: the mesh's farthest points this many ways.
const WAYS := 40
const READ := 900
## One mesh larger than this is taken as it is, not as its hull.
const WHOLE := 4.0
const MOST_FACES := 24000
const BUDGET_US := 1500
const MOST := 900
const FOREVER := 1 << 62

var count := 0
var ready_all := false
var _unread: Array = []
var _nth := 0
var _from := Vector3.ZERO
var _queue: Array = []
var _hulls := {}
var _ways := PackedVector3Array()
var _world: Node3D
var _skip: Array[RID] = []


static func hard(mat: Material) -> bool:
	if mat is ShaderMaterial:
		var file: String = mat.shader.resource_path.get_file() if mat.shader != null else ""
		return HARD_SHADERS.any(func(one: String) -> bool: return file.contains(one))
	if mat is StandardMaterial3D and mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and mat.albedo_texture != null:
		var file: String = mat.albedo_texture.resource_path.get_file()
		return HARD_SCANS.any(func(one: String) -> bool: return file.contains(one))
	return false


func gather(world: Node3D) -> void:
	_world = world
	for i in WAYS:
		var y := 1.0 - 2.0 * (i + .5) / WAYS
		var turn := i * 2.39996
		_ways.append(Vector3(cos(turn) * sqrt(1.0 - y * y), y, sin(turn) * sqrt(1.0 - y * y)))
	_from = world.spawn().get("position", Vector3.ZERO) if world.has_method("spawn") else Vector3.ZERO
	var known := {}
	for n: GeometryInstance3D in world.find_children("*", "GeometryInstance3D", true, false):
		if not n.visible: continue
		var mesh: Mesh = n.mesh if n is MeshInstance3D else (n.multimesh.mesh if n is MultiMeshInstance3D and n.multimesh != null else null)
		if mesh == null or mesh.get_surface_count() == 0: continue
		var mat := n.material_override
		if mat == null and n is MeshInstance3D: mat = n.get_surface_override_material(0)
		if mat == null: mat = mesh.surface_get_material(0)
		if not known.has(mat): known[mat] = hard(mat)
		# The far meshes and the shadows are the same stones once more.
		if known[mat] and n.visibility_range_begin <= 0.0 and n.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY: _unread.append(n)


## What lays many of one mesh leaves word of where they went, in the node's own
## space: transforms, or the renderer's numbers, sixteen to each. Asking the
## renderer instead means waiting for it.
static func laid(n: MultiMeshInstance3D, poses: Variant) -> void: n.set_meta(&"laid", poses)


## Reads on where the rocks stand, within the frame's time.
func _read_on(until: int) -> void:
	while not _unread.is_empty() and Time.get_ticks_usec() < until:
		var n: GeometryInstance3D = _unread[-1]
		if n is MeshInstance3D:
			if is_instance_valid(n): _ask(n.mesh, n.mesh.get_aabb(), n.global_transform, true)
			_unread.pop_back()
			continue
		# Without a renderer nobody knows where the many of one mesh stand.
		if (DisplayServer.get_name() == "headless" and not n.has_meta(&"laid")) or not _near(n):
			_unread.pop_back()
			continue
		var many: MultiMesh = n.multimesh
		var all := many.instance_count if many.visible_instance_count < 0 else many.visible_instance_count
		var word: Variant = n.get_meta(&"laid", null)
		if word is Array: all = mini(all, word.size())
		var box := many.mesh.get_aabb()
		var small := pow(LEAST / box.size.length(), 2.0)
		while _nth < all and (_nth % 64 != 0 or Time.get_ticks_usec() < until):
			var how: Transform3D
			if word is Array: how = word[_nth]
			elif word is PackedFloat32Array:
				var k := _nth * 16
				how = Transform3D(Vector3(word[k], word[k + 4], word[k + 8]), Vector3(word[k + 1], word[k + 5], word[k + 9]), Vector3(word[k + 2], word[k + 6], word[k + 10]), Vector3(word[k + 3], word[k + 7], word[k + 11]))
			else: how = many.get_instance_transform(_nth)
			_nth += 1
			if maxf(how.basis.x.length_squared(), maxf(how.basis.y.length_squared(), how.basis.z.length_squared())) >= small:
				_ask(many.mesh, box, n.global_transform * how, false)
		if _nth < all: return
		_nth = 0
		_unread.pop_back()
	if _unread.is_empty():
		_queue.sort_custom(func(a: Array, b: Array) -> bool: return a[3] < b[3])
		if _queue.size() > MOST: _queue.resize(MOST)


## Whether any of the many may be in the way: told by the box round them all,
## since asking where each one stands takes longer.
func _near(n: MultiMeshInstance3D) -> bool:
	var one := n.multimesh.mesh.get_aabb().size
	if maxf(one.x, maxf(one.y, one.z)) < LEAST * .4: return false # Gravel, at any size it is laid in.
	var here := n.global_transform * n.get_aabb()
	var far := Vector2(_from.x - clampf(_from.x, here.position.x, here.end.x), _from.z - clampf(_from.z, here.position.z, here.end.z)).length()
	return far <= REACH and here.end.y >= DEEPEST and here.position.y <= (_from.y + ON_BANK if far < CLOSE else HIGHEST)


func _ask(mesh: Mesh, box: AABB, how: Transform3D, alone: bool) -> void:
	var here := how * box
	var span := maxf(here.size.x, maxf(here.size.y, here.size.z))
	if span < LEAST or here.end.y < DEEPEST: return
	var c := here.get_center()
	var far := maxf(0.0, Vector2(c.x - _from.x, c.z - _from.z).length() - span * .5)
	if far > REACH or here.position.y > (_from.y + ON_BANK if far < CLOSE else HIGHEST): return
	if span < WHOLE and far >= CLOSE:
		# Lying in the bed it is ground already.
		var bed: float = _world.height(c.x, c.z)
		if bed > -.05 or here.end.y < bed + .12: return
	_queue.append([mesh, how, alone and span >= WHOLE, far])


func _process(_dt: float) -> void:
	var until := Time.get_ticks_usec() + BUDGET_US
	if not _unread.is_empty():
		_read_on(until)
		return
	while not _queue.is_empty() and Time.get_ticks_usec() < until: _make(_queue.pop_front())
	if _queue.is_empty():
		ready_all = true
		_hulls.clear()
		set_process(false)


## All at once (trials, films).
func finish() -> void:
	while not _unread.is_empty(): _read_on(FOREVER)
	while not _queue.is_empty(): _make(_queue.pop_front())
	ready_all = true
	set_process(false)


func _make(one: Array) -> void:
	var how: Transform3D = one[1]
	var shape: Shape3D
	if one[2]: shape = _whole(one[0], how)
	else:
		if not _hulls.has(one[0]): _hulls[one[0]] = _corners(one[0])
		var points: PackedVector3Array = how * _hulls[one[0]]
		if points.size() < 4: return
		shape = ConvexPolygonShape3D.new()
		shape.points = points
	if shape == null: return
	var body := StaticBody3D.new()
	body.collision_layer = LAYER
	body.collision_mask = 0
	var holds := CollisionShape3D.new()
	holds.shape = shape
	body.add_child(holds)
	add_child(body)
	count += 1


func _corners(mesh: Mesh) -> PackedVector3Array:
	var read := PackedVector3Array()
	for s in mesh.get_surface_count(): read.append_array(mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX])
	var step := maxi(1, read.size() / READ)
	var out := PackedVector3Array()
	for way in _ways:
		var best := -INF
		var at := Vector3.ZERO
		for i in range(0, read.size(), step):
			var d := way.dot(read[i])
			if d > best:
				best = d
				at = read[i]
		if not out.has(at): out.append(at)
	return out


func _whole(mesh: Mesh, how: Transform3D) -> Shape3D:
	var faces := mesh.get_faces()
	if faces.size() > MOST_FACES * 3 or faces.is_empty(): return null
	faces = how * faces
	var wet := PackedVector3Array()
	for i in range(0, faces.size(), 3):
		if minf(faces[i].y, minf(faces[i + 1].y, faces[i + 2].y)) < 3.0: wet.append_array([faces[i], faces[i + 1], faces[i + 2]])
	if wet.is_empty(): return null
	# Some are drawn from both sides and wound the wrong way: up is out.
	var box := how * mesh.get_aabb()
	var high := box.end.y - box.size.y * .35
	var up := 0.0
	for i in range(0, wet.size(), 3):
		if (wet[i].y + wet[i + 1].y + wet[i + 2].y) / 3.0 > minf(high, 2.0): up += (wet[i + 2] - wet[i]).cross(wet[i + 1] - wet[i]).y
	if up < 0.0:
		for i in range(0, wet.size(), 3):
			var other := wet[i + 1]
			wet[i + 1] = wet[i + 2]
			wet[i + 2] = other
	var out := ConcavePolygonShape3D.new()
	out.set_faces(wet)
	return out


# --- What is asked of it ------------------------------------------------------------

## Never in the way: the angler.
func leave_out(one: CollisionObject3D) -> void:
	_skip = [one.get_rid()]


func _hit(from: Vector3, to: Vector3, mask := ALL) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(from, to, mask, _skip)
	return get_world_3d().direct_space_state.intersect_ray(ray)


## How high the stone or wood standing here goes, or -INF for open water.
func top(x: float, z: float) -> float:
	if count == 0: return -INF
	var hit := _hit(Vector3(x, 14.0, z), Vector3(x, DEEPEST, z), LAYER)
	return -INF if hit.is_empty() else float(hit.position.y)


const BLOCKED := -.10
## Whether something stands up through the water here. A trunk is an open shell
## cut off over the water, so its inside is told by its wall: gone into, and
## with no way in from where one stands.
func stands(x: float, z: float) -> bool:
	if top(x, z) >= BLOCKED: return true
	var at := Vector3(x, BLOCKED, z)
	for way: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
		var into := _hit(at - way * WIDE, at, LAYER)
		if into.is_empty() or not _hit(at, into.position + way * .001, LAYER).is_empty(): return false
	return true


## A step in the water kept out of what stands up through it: along its foot,
## by the side it was begun on. `side` is the caller's to keep between steps.
func along(from: Vector3, to: Vector3, room: float, side: Array) -> Vector3:
	var step := (to - from) * Vector3(1, 0, 1)
	var far := step.length()
	if count == 0 or far < .00001: return to
	var way := step / far
	if _open(from, way, far + room):
		side[0] = 0
		return to
	if stands(from.x, from.z): return to # Already in it: let it out.
	var ways := [1, -1] if side[0] == 0 else [side[0]]
	for turn: float in [.5, .9, 1.3, 1.7, 2.1]:
		for s: int in ways:
			var round_ := way.rotated(Vector3.UP, turn * s)
			if not _open(from, round_, far + room) or stands(from.x + round_.x * far, from.z + round_.z * far): continue
			side[0] = s
			return Vector3(from.x + round_.x * far, to.y, from.z + round_.z * far)
	side[0] = 0
	return Vector3(from.x, to.y, from.z)


func _open(from: Vector3, way: Vector3, far: float) -> bool:
	var a := Vector3(from.x, BLOCKED, from.z)
	return _hit(a, a + way * far, LAYER).is_empty() and top(from.x + way.x * far, from.z + way.z * far) < BLOCKED


## The nearest open water to a place, across the line from there to `eye`: how
## far aside to go, by the side it is already on.
func aside(at: Vector3, eye: Vector3, was: Vector3) -> Vector3:
	if count == 0 or not stands(at.x, at.z): return Vector3.ZERO
	var across := ((at - eye) * Vector3(1, 0, 1)).normalized().cross(Vector3.UP)
	var first := -1.0 if across.dot(was) < 0.0 else 1.0
	for far: float in [.35, .7, 1.1, 1.6, 2.2, 3.0, 4.0]:
		for s: float in [first, -first]:
			var there := at + across * far * s
			if not stands(there.x, there.z) and float(_world.height(there.x, there.z)) < -.12: return across * far * s
	return Vector3.ZERO


const SAMPLES := 12
const ROOM := .02
## Looked for this far to a side of the straight line.
const WIDE := 3.0
var _over := -1
var _rest := 0
var _wide := WIDE
## Where a line drawn tight from `a` to `b` bends, and lies on what is between:
## over it or round either side, whichever is shortest, and the same way until
## it is clear again. Empty when nothing is in the way.
func bends(a: Vector3, b: Vector3) -> PackedVector3Array:
	var none := PackedVector3Array()
	var chord := b - a
	var long := chord.length()
	if long < .5: return none
	var way := chord / long
	# What it ends on may lie against a stone.
	var last := b - way * .10
	var first := _hit(a, last)
	if first.is_empty():
		_over = -1
		return none
	var back := _hit(last, a)
	var from: float = maxf(.05, way.dot(first.position - a) - .05)
	var to: float = minf(long - .05, (way.dot(back.position - a) if not back.is_empty() else long) + .05)
	if to <= from: return none
	if _rest > 0:
		_rest -= 1
		return none
	var side := way.cross(Vector3.UP).normalized()
	var up := side.cross(way).normalized()
	var ways := [up, side, -side, (up + side).normalized(), (up - side).normalized(), -up]
	var best := none
	var least := INF
	for k in ways.size() if _over < 0 else 1:
		if k == 3 and not best.is_empty(): break # The odd ways only when none of the plain ones is clear.
		var turn: int = k if _over < 0 else _over
		_wide = WIDE
		var path := _taut(a, b, way, ways[turn], from, to, long)
		if path.is_empty():
			_wide = WIDE * .3 # Something else may stand farther out on that side.
			path = _taut(a, b, way, ways[turn], from, to, long)
		if path.is_empty(): continue
		var length := a.distance_to(path[0]) + path[-1].distance_to(b)
		for i in path.size() - 1: length += path[i].distance_to(path[i + 1])
		# Over the top is where a line held high goes, all else being near equal.
		if turn > 0: length += .25
		if length < least:
			least = length
			best = path
			_over = turn
	if best.is_empty():
		_over = -1
		_rest = 8 # No way was found: not looked for again at once.
	return best


func _taut(a: Vector3, b: Vector3, way: Vector3, up: Vector3, from: float, to: float, long: float) -> PackedVector3Array:
	var points: Array[Vector2] = []
	for i in SAMPLES + 1:
		if not _feel(points, a + way * lerpf(from, to, float(i) / SAMPLES), way, up, a): return PackedVector3Array()
	# An edge lies between two samples: where the line still goes through is
	# where it is, and is felt for again.
	for look in 7:
		points.sort_custom(func(p: Vector2, q: Vector2) -> bool: return p.x < q.x)
		var hull: Array[Vector2] = [Vector2.ZERO]
		for p: Vector2 in points + [Vector2(long, 0.0)]:
			while hull.size() >= 2 and (hull[-1] - hull[-2]).cross(p - hull[-1]) >= 0.0: hull.pop_back()
			hull.append(p)
		var out := PackedVector3Array()
		for i in range(1, hull.size() - 1): out.append(a + way * hull[i].x + up * hull[i].y)
		var whole := PackedVector3Array([a]) + out + PackedVector3Array([b - way * .10])
		var through := false
		for i in whole.size() - 1:
			var end := whole[i + 1].lerp(whole[i], .01)
			var hit := _hit(whole[i], end)
			if hit.is_empty(): continue
			through = true
			var back := _hit(end, whole[i])
			for at: Vector3 in [hit.position, back.position if not back.is_empty() else end]:
				for more: float in [-.03, 0.0, .03]:
					var s := way.dot(at - a) + more
					if s > .02 and s < long - .05 and not _feel(points, a + way * s, way, up, a): return PackedVector3Array()
			break
		if not through: return out
	return PackedVector3Array()


## How far what is in the way goes to this side of the straight line at `on`.
## False when it goes too far for the line to get past there.
func _feel(points: Array[Vector2], on: Vector3, way: Vector3, up: Vector3, a: Vector3) -> bool:
	var hit := _hit(on + up * _wide, on)
	if hit.is_empty(): return true
	var h := up.dot(hit.position - on)
	if h > _wide - .05: return false
	points.append(Vector2(way.dot(on - a), h + ROOM))
	return true
