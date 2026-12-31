extends Node3D
## What stands in the water, for what is drawn through it. The rocks, sunken
## trees and posts of a place are only pictures; here each gets a plain solid
## of its own, on a layer nobody walks on, so that a line lies over a rock, a
## lure climbs it and a hooked fish goes round it. Read from the finished place,
## a little each frame, nearest first.

const LAYER := 1 << 9
## The ground, the docks and the walls are in the way as well.
const ALL := LAYER | 1
## From where the angler stands, and how big and how near the water (m).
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
const BUDGET_US := 900
## Keep triangle boundaries and native bulk transform arithmetic, but never
## transform the entire accepted (up to 72,000 vertex) mesh in one step.
const FACE_SLICE := 192
const MOST := 1800
## The angler gone this far, it is looked round again.
const MOVED := 8.0
const FOREVER := 1 << 62

var count := 0
var ready_all := false
## Discovery tasks own their pose and bounds cursors, even across recentering.
var _unread: Array = []
var _ranked: Array = []
var _reading := {}
var _rekey: Array = []
## Too far off when they were read: whole meshes of many, and single ones.
var _far_off: Array = []
var _far_pending: Array = []
var _later: Array = []
var _again: Array = []
var _from := Vector3.ZERO
## A heap during discovery, nearest-first array during collider creation.
var _queue: Array = []
var _queue_dirty := false
var _select_left := -1
var _selected: Array = []
var _make_at := 0
var _sequence := 0
## Collider preparation is resumed at its exact CPU cursor. Scene/physics
## insertion stays on this thread, and only happens for a completed shape.
var _build_phase := &""
var _build_index := 0
var _build_stride := 1
var _build_read: Array[PackedVector3Array] = []
var _build_read_count := 0
var _build_samples := PackedVector3Array()
var _build_hull := PackedVector3Array()
var _build_faces := PackedVector3Array()
var _build_wet := PackedVector3Array()
var _build_high := 0.0
var _build_up := 0.0
var _build_shape: Shape3D
## Permanently unreadable eligible groups do not manufacture solids. Known
## work finishes normally; unresolved coverage stays visible and not ready.
var _unresolved := {}
var unresolved_cpu := 0
var _hulls := {}
var _ways := PackedVector3Array()
var _world: Node3D
var _skip: Array[RID] = []
var _under: Array[RID] = []
var _rays := 0
# Only this instance's completed shape construction can register a proxy.
var _boat_proxy_sources:Dictionary={}


## The boat's real runtime owners. OpenSea already follows the constructed
## TravelSign root with its helm (along with Boat/BoatBody); capture that
## actual root, not a whitelist of collider names or a broad collision layer.
static func boat_owns_node(world:Node3D,node:Node)->bool:
	if not is_instance_valid(world) or not world.has_method('boat_at') or not is_instance_valid(node): return false
	for attached in [world.get('_boat_body'),world.get('_boat_visual'),world.get_node_or_null('TravelSign')]:
		if is_instance_valid(attached) and (node==attached or attached.is_ancestor_of(node)): return true
	return false

static func boat_owns_collision(world:Node3D,node:Node)->bool:
	if not is_instance_valid(world) or not world.has_method('boat_at'): return false
	if boat_owns_node(world,node): return true
	var generated=world.get('blocks')
	if not is_instance_valid(generated) or not generated.has_method('_owns_generated_boat_proxy'): return false
	return generated._owns_generated_boat_proxy(world,node)

func _owns_generated_boat_proxy(world:Node3D,node:Node)->bool:
	if world!=_world or not node is StaticBody3D or node.get_parent()!=self or node.collision_layer!=LAYER or node.collision_mask!=0: return false
	var source_id:int=int(_boat_proxy_sources.get(node.get_instance_id(),0))
	if source_id==0 or int(node.get_meta(&"boat_source_id",0))!=source_id: return false
	var holds:CollisionShape3D=node.get_child(0) as CollisionShape3D if node.get_child_count()>0 else null
	if not is_instance_valid(holds) or holds.get_parent()!=node or holds.disabled or not is_instance_valid(holds.shape): return false
	var source=instance_from_id(source_id)
	return source is Node and boat_owns_node(world,source)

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
		if (known[mat] or n.has_meta(&"trunk")) and n.visibility_range_begin <= 0.0 and n.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			_unread.append({"node": n, "mesh": mesh, "order": -_unread.size(), "cursor": 0, "bound_cursor": 0})


## `trunk`, for trees that are trunk and leaves in one mesh: how thick the trunk
## is for a mesh of no other size. Only that is in the way, and only in the water.
static func planted(n: MultiMeshInstance3D, poses: Variant, trunk: float) -> void:
	laid(n, poses)
	n.set_meta(&"trunk", trunk)


## What lays many of one mesh leaves word of where they went, in the node's own
## space: transforms, or the renderer's numbers, sixteen to each. Asking the
## renderer instead means waiting for it.
static func laid(n: MultiMeshInstance3D, poses: Variant) -> void: n.set_meta(&"laid", poses)


## Minimum heaps, using distance and an explicit deterministic tie key.
## Each insertion/pop is one small operation; nothing sorts a whole field
## on the frame that discovery finishes.
static func _less(a: Array, b: Array, key: int) -> bool:
	return a[key] < b[key] or (a[key] == b[key] and a[key + 1] < b[key + 1])


static func _push(heap: Array, row: Array, key: int) -> void:
	heap.append(row)
	var i := heap.size() - 1
	while i > 0:
		var parent := (i - 1) / 2
		if not _less(row, heap[parent], key): break
		heap[i] = heap[parent]
		i = parent
	heap[i] = row


static func _pop(heap: Array, key: int) -> Array:
	var first: Array = heap[0]
	var last: Array = heap.pop_back()
	if heap.is_empty(): return first
	var i := 0
	while i * 2 + 1 < heap.size():
		var child := i * 2 + 1
		if child + 1 < heap.size() and _less(heap[child + 1], heap[child], key): child += 1
		if not _less(heap[child], last, key): break
		heap[i] = heap[child]
		i = child
	heap[i] = last
	return first


## Each new recenter schedules bounded rechecks, rather than applying one
## group's cursor to a different newly appended LIFO node.
func near(at: Vector3) -> void:
	if Vector2(at.x - _from.x, at.z - _from.z).length() < MOVED: return
	_from = at
	if not _later.is_empty():
		_again.append(_later)
		_later = []
	if not _far_off.is_empty():
		_far_pending.append(_far_off)
		_far_off = []
	if not _reading.is_empty():
		_ranked.append([0.0, 0, _reading])
		_reading = {}
	if not _ranked.is_empty():
		_rekey.append(_ranked)
		_ranked = []
	# A previously selected queue already contains only the allowed nearest
	# candidates. Keep its unmade tail when more discovery is requested.
	if _make_at > 0:
		_queue = _queue.slice(_make_at)
		_make_at = 0
	# A partial CPU shape has not been inserted yet. The new discovery
	# can change which remaining candidate is nearest; resume its chosen
	# replacement from scratch, never publish the old partial shape.
	if _build_phase != &"": _clear_build()
	_prune_unresolved()
	ready_all = false
	set_process(true)


static func _gravel(n: MultiMeshInstance3D) -> bool:
	var one := n.multimesh.mesh.get_aabb().size
	return maxf(one.x, maxf(one.y, one.z)) < LEAST * .4


static func _pose(word: Variant, i: int) -> Variant:
	var how: Variant
	if word is Array: how = word[i]
	else:
		var k := i * 16
		how = Transform3D(Vector3(word[k], word[k + 4], word[k + 8]), Vector3(word[k + 1], word[k + 5], word[k + 9]), Vector3(word[k + 2], word[k + 6], word[k + 10]), Vector3(word[k + 3], word[k + 7], word[k + 11]))
	return how if how is Transform3D and how.is_finite() else null


func _prune_unresolved() -> void:
	for id in _unresolved.keys():
		if not is_instance_valid(_unresolved[id]): _unresolved.erase(id)
	unresolved_cpu = _unresolved.size()


func _mark_unresolved(n: MultiMeshInstance3D) -> void:
	_unresolved[n.get_instance_id()] = n
	unresolved_cpu = _unresolved.size()


func _box_distance(here: AABB) -> float:
	return Vector2(_from.x - clampf(_from.x, here.position.x, here.end.x), _from.z - clampf(_from.z, here.position.z, here.end.z)).length()


func _rank(task: Dictionary) -> void:
	if not is_instance_valid(task.node): return
	var n: GeometryInstance3D = task.node
	var here: AABB = n.global_transform * task.bounds
	_push(_ranked, [_box_distance(here), task.order, task], 0)


## Authored custom bounds are already CPU data. Otherwise construct the
## equivalent local union from the very transforms uploaded by the producer,
## a pose at a time. Do not request a renderer-derived MultiMesh AABB.
func _prepare(task: Dictionary, until: int) -> bool:
	if not is_instance_valid(task.node): return true
	var n: GeometryInstance3D = task.node
	if n is MeshInstance3D:
		task.bounds = task.mesh.get_aabb()
		_rank(task)
		return true
	if not task.has("word"):
		var many: MultiMesh = n.multimesh
		if many == null or many.mesh == null or _gravel(n): return true
		var all := mini(many.instance_count, many.visible_instance_count) if many.visible_instance_count >= 0 else many.instance_count
		if all <= 0: return true
		var word: Variant = n.get_meta(&"laid") if n.has_meta(&"laid") else null
		var size := 0
		if word is Array: size = word.size()
		elif word is PackedFloat32Array and word.size() % 16 == 0: size = word.size() / 16
		if size < all or (size != all and size != many.instance_count):
			_mark_unresolved(n)
			return true
		task.mesh = many.mesh
		task.word = word
		task.all = all
		task.bound_all = size
		task.many = many
		task.trunk = float(n.get_meta(&"trunk", 0.0))
		task.small = pow(LEAST / many.mesh.get_aabb().size.length(), 2.0)
		var custom := many.custom_aabb
		if custom != AABB() and custom.position.is_finite() and custom.size.is_finite():
			task.bounds = custom
			_rank(task)
			return true
	var mesh_box: AABB = task.mesh.get_aabb()
	while task.bound_cursor < task.bound_all and Time.get_ticks_usec() < until:
		var how: Variant = _pose(task.word, task.bound_cursor)
		if how == null:
			_mark_unresolved(n)
			return true
		var box: AABB = how * mesh_box
		task.bounds = box if task.bound_cursor == 0 else task.bounds.merge(box)
		task.bound_cursor += 1
	if task.bound_cursor < task.bound_all: return false
	_rank(task)
	return true


func _near_task(task: Dictionary) -> bool:
	if not is_instance_valid(task.node): return false
	var n: MultiMeshInstance3D = task.node
	var here: AABB = n.global_transform * task.bounds
	var far := _box_distance(here)
	return far <= REACH and here.end.y >= DEEPEST and here.position.y <= (_from.y + ON_BANK if far < CLOSE else HIGHEST)


func _read_ranked(until: int) -> void:
	if _reading.is_empty(): _reading = _pop(_ranked, 0)[2]
	var task := _reading
	if not is_instance_valid(task.node):
		_reading = {}
		return
	var n: GeometryInstance3D = task.node
	var boat_source:int=n.get_instance_id() if boat_owns_node(_world,n) else 0
	if n is MeshInstance3D:
		_ask(n.mesh, n.global_transform, true,boat_source)
		_reading = {}
		return
	if n.multimesh != task.many:
		_mark_unresolved(n)
		_reading = {}
		return
	if task.cursor == 0 and not _near_task(task):
		_far_off.append(task)
		_reading = {}
		return
	while task.cursor < task.all and Time.get_ticks_usec() < until:
		var how: Variant = _pose(task.word, task.cursor)
		task.cursor += 1
		if how == null:
			_mark_unresolved(n)
			_reading = {}
			return
		if task.trunk > 0.0: _ask_trunk(n.global_transform * how, task.trunk,boat_source)
		elif maxf(how.basis.x.length_squared(), maxf(how.basis.y.length_squared(), how.basis.z.length_squared())) >= task.small:
			_ask(task.mesh, n.global_transform * how, false,boat_source)
	if task.cursor >= task.all: _reading = {}


func _discovering() -> bool:
	return not (_unread.is_empty() and _ranked.is_empty() and _reading.is_empty() and _again.is_empty() and _far_pending.is_empty() and _rekey.is_empty())


## Select the exact allowed nearest work before creating any colliders,
## retaining the old cumulative MOST cap even if a shape later fails.
func _select_on(until: int) -> void:
	if _select_left < 0:
		if not _queue_dirty: return
		_select_left = mini(_queue.size(), maxi(0, MOST - count))
		_selected = []
	while _select_left > 0 and Time.get_ticks_usec() < until:
		_selected.append(_pop(_queue, 3))
		_select_left -= 1
	if _select_left == 0:
		_queue = _selected
		_selected = []
		_select_left = -1
		_queue_dirty = false


func _read_on(until: int) -> void:
	# Finish the previous selection before discovering newly requeued work.
	# This preserves the cap/truncation from the previous scan epoch.
	if _select_left >= 0:
		_select_on(until)
		if _select_left >= 0: return
	while not _again.is_empty() and Time.get_ticks_usec() < until:
		var batch: Array = _again[-1]
		var one: Array = batch.pop_back()
		if batch.is_empty(): _again.pop_back()
		_ask(one[0], one[1], one[2],one[3] if one.size()>3 else 0)
	while not _far_pending.is_empty() and Time.get_ticks_usec() < until:
		var batch: Array = _far_pending[-1]
		var task: Dictionary = batch.pop_back()
		if batch.is_empty(): _far_pending.pop_back()
		if not is_instance_valid(task.node): continue
		if _near_task(task): _rank(task)
		else: _far_off.append(task)
	while not _rekey.is_empty() and Time.get_ticks_usec() < until:
		var batch: Array = _rekey[-1]
		var row: Array = batch.pop_back()
		if batch.is_empty(): _rekey.pop_back()
		_rank(row[2])
	while not _unread.is_empty() and Time.get_ticks_usec() < until:
		if not _prepare(_unread[-1], until): return
		_unread.pop_back()
	while (not _ranked.is_empty() or not _reading.is_empty()) and Time.get_ticks_usec() < until:
		_read_ranked(until)
	if not _discovering(): _select_on(until)


func _offer(mesh: Mesh, how: Transform3D, whole: bool, far: float,boat_source:=0) -> void:
	_push(_queue, [mesh, how, whole, far, _sequence,boat_source], 3)
	_sequence += 1
	_queue_dirty = true


func _ask(mesh: Mesh, how: Transform3D, alone: bool,boat_source:=0) -> void:
	if mesh == null: return _ask_trunk(how, 0.0,boat_source)
	var here := how * mesh.get_aabb()
	var span := maxf(here.size.x, maxf(here.size.y, here.size.z))
	if span < LEAST or here.end.y < DEEPEST: return
	var c := here.get_center()
	var far := maxf(0.0, Vector2(c.x - _from.x, c.z - _from.z).length() - span * .5)
	if far > REACH or here.position.y > (_from.y + ON_BANK if far < CLOSE else HIGHEST):
		_later.append([mesh, how, alone,boat_source])
		return
	if span < WHOLE and far >= CLOSE:
		var bed: float = _world.height(c.x, c.z)
		if bed > -.05: # On the bank: in the way only from close by.
			_later.append([mesh, how, alone,boat_source])
			return
		if here.end.y < bed + .12: return # Lying in the bed it is ground already.
	_offer(mesh, how, alone and span >= WHOLE, far,boat_source)


## `how` with a thickness of none has it in its basis already.
func _ask_trunk(how: Transform3D, thick: float,boat_source:=0) -> void:
	var at := how.origin
	var bed: float = _world.height(at.x, at.z)
	if bed > -.05: return
	if thick > 0.0: how = Transform3D(Basis.from_scale(Vector3(how.basis.x.length() * thick, 1.0, how.basis.z.length() * thick)), at)
	var far := Vector2(at.x - _from.x, at.z - _from.z).length()
	if far > REACH: _later.append([null, how, false,boat_source])
	else: _offer(null, how, false, far,boat_source)


func _done() -> void:
	_queue.clear()
	_make_at = 0
	_clear_build()
	_prune_unresolved()
	ready_all = unresolved_cpu == 0
	_hulls.clear()
	set_process(false)


func _process(_dt: float) -> void:
	var until := Time.get_ticks_usec() + BUDGET_US
	if _discovering() or _select_left >= 0 or _queue_dirty:
		_read_on(until)
		return
	# Mesh hull/shape creation and PhysicsServer registration are atomic:
	# the deadline bounds starting work, not the longest single operation.
	while _make_at < _queue.size() and Time.get_ticks_usec() < until:
		if not _make_step(_queue[_make_at], until): return
		_make_at += 1
	if _make_at == _queue.size(): _done()


## All at once (trials, films). Unresolved data never causes a busy loop.
func finish() -> void:
	while _discovering() or _select_left >= 0 or _queue_dirty: _read_on(FOREVER)
	while _make_at < _queue.size():
		if _make_step(_queue[_make_at], FOREVER): _make_at += 1
	_done()


## Godot 4.8 Mesh::generate_triangle_mesh counts indexed/unindexed
## triangle-list entries before constructing the CPU BVH; TriangleMesh
## keeps the number of faces (including degenerate triangles). For an
## ordinary ArrayMesh or generated PlaneMesh triangle list this is exactly
## get_faces().size(). Dense TidalMud grids are PlaneMeshes.
## Leave strips, unusual/empty/malformed surfaces and other mesh classes
## to the original get_faces predicate, where exactness isn't established.
static func _oversized_whole(mesh: Mesh) -> bool:
	# PlaneMesh generates two triangles per cell, including degenerate
	# sizes. Its PrimitiveMesh surface count/format methods are not
	# exposed to GDScript. Use the exact generated grid index count.
	if mesh is PlaneMesh:
		return (mesh.subdivide_width + 1) * (mesh.subdivide_depth + 1) * 6 > MOST_FACES * 3
	if not mesh is ArrayMesh: return false
	var entries := 0
	for s in mesh.get_surface_count():
		if mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES: return false
		var format: int = mesh.surface_get_format(s)
		if format & Mesh.ARRAY_FLAG_USES_EMPTY_VERTEX_ARRAY: return false
		var len: int = mesh.surface_get_array_index_len(s) if format & Mesh.ARRAY_FORMAT_INDEX else mesh.surface_get_array_len(s)
		if len < 0 or len % 3 != 0: return false
		entries += len
	return entries > MOST_FACES * 3


func _clear_build() -> void:
	_build_phase = &""
	_build_index = 0
	_build_stride = 1
	_build_read.clear()
	_build_read_count = 0
	_build_samples = PackedVector3Array()
	_build_hull = PackedVector3Array()
	_build_faces = PackedVector3Array()
	_build_wet = PackedVector3Array()
	_build_high = 0.0
	_build_up = 0.0
	_build_shape = null


## Native get_faces, shape setters and PhysicsServer registration are
## individually atomic, not subject to a strict script-side deadline.
func _get_whole_faces(mesh: Mesh) -> PackedVector3Array: return mesh.get_faces()


func _set_whole_shape(faces: PackedVector3Array) -> Shape3D:
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	return shape


func _attach_shape(one: Array, shape: Shape3D) -> void:
	var how: Transform3D = one[1]
	var body := StaticBody3D.new()
	body.collision_layer = LAYER
	body.collision_mask = 0
	var holds := CollisionShape3D.new()
	holds.shape = shape
	if one[0] == null: holds.position = Vector3(how.origin.x, 3.0 + minf(0.0, how.origin.y) * .5, how.origin.z)
	body.add_child(holds)
	# Only a real, completed generated attachment confers provenance.
	# Copying a source id onto a different collision body is insufficient.
	if one.size()>5 and int(one[5])!=0 and is_instance_valid(shape):
		var source_id:int=int(one[5])
		var source=instance_from_id(source_id)
		if source is Node and boat_owns_node(_world,source):
			var proxy_id:int=body.get_instance_id()
			body.set_meta(&"boat_source_id",source_id)
			_boat_proxy_sources[proxy_id]=source_id
			body.tree_exiting.connect(func(): _boat_proxy_sources.erase(proxy_id),CONNECT_ONE_SHOT)
	add_child(body)
	count += 1


## Same point sampling, triangle order, wet cutoff and winding as the
## original _corners/_whole. Pure CPU loops may resume next frame; an
## incomplete shape is never added to the physics world.
func _make_step(one: Array, until: int) -> bool:
	var mesh: Mesh = one[0]
	var how: Transform3D = one[1]
	if _build_phase == &"": _build_phase = &"start"
	while Time.get_ticks_usec() < until:
		match _build_phase:
			&"start":
				if mesh == null:
					var shape := CylinderShape3D.new()
					shape.radius = maxf(.05, how.basis.x.x)
					shape.height = 6.0 + maxf(0.0, -how.origin.y)
					_build_shape = shape
					_build_phase = &"attach"
				elif one[2]:
					if _oversized_whole(mesh):
						_clear_build()
						return true
					_build_phase = &"faces"
				elif _hulls.has(mesh): _build_phase = &"convex"
				else: _build_phase = &"surface"
			&"surface":
				if _build_index < mesh.get_surface_count():
					# The server read remains atomic. Retain the CPU vertex array
					# without copying/concatenating all previous surfaces into it.
					var vertices: PackedVector3Array = mesh.surface_get_arrays(_build_index)[Mesh.ARRAY_VERTEX]
					_build_read.append(vertices)
					_build_read_count += vertices.size()
					_build_index += 1
				else:
					_build_stride = maxi(1, _build_read_count / READ)
					# Sample the old global stride once (fewer than 2*READ points),
					# not the concatenation and not every surface's own stride.
					var offset := 0
					for vertices in _build_read:
						for i in range(posmod(-offset, _build_stride), vertices.size(), _build_stride):
							_build_samples.append(vertices[i])
						offset += vertices.size()
					_build_read.clear()
					_build_read_count = 0
					_build_index = 0
					_build_phase = &"dot"
			&"dot":
				if _build_index < _ways.size():
					var way := _ways[_build_index]
					var best := -INF
					var at := Vector3.ZERO
					for point in _build_samples:
						var d := way.dot(point)
						if d > best:
							best = d
							at = point
					if not _build_hull.has(at): _build_hull.append(at)
					_build_index += 1
				else:
					_hulls[mesh] = _build_hull
					_build_samples = PackedVector3Array()
					_build_phase = &"convex"
			&"convex":
				var points: PackedVector3Array = how * _hulls[mesh]
				if points.size() < 4:
					_clear_build()
					return true
				var shape := ConvexPolygonShape3D.new()
				shape.points = points
				_build_shape = shape
				_build_phase = &"attach"
			&"faces":
				_build_faces = _get_whole_faces(mesh)
				if _build_faces.size() > MOST_FACES * 3 or _build_faces.is_empty():
					_clear_build()
					return true
				_build_index = 0
				_build_phase = &"wet"
			&"wet":
				while _build_index < _build_faces.size() and Time.get_ticks_usec() < until:
					var end := mini(_build_index + FACE_SLICE, _build_faces.size())
					var points: PackedVector3Array = how * _build_faces.slice(_build_index, end)
					for i in range(0, points.size(), 3):
						if minf(points[i].y, minf(points[i + 1].y, points[i + 2].y)) < 3.0:
							_build_wet.append_array([points[i], points[i + 1], points[i + 2]])
					_build_index = end
				if _build_index == _build_faces.size():
					if _build_wet.is_empty():
						_clear_build()
						return true
					_build_faces = PackedVector3Array()
					var box := how * mesh.get_aabb()
					_build_high = box.end.y - box.size.y * .35
					_build_index = 0
					_build_phase = &"winding"
			&"winding":
				while _build_index < _build_wet.size() and Time.get_ticks_usec() < until:
					var i := _build_index
					if (_build_wet[i].y + _build_wet[i + 1].y + _build_wet[i + 2].y) / 3.0 > minf(_build_high, 2.0):
						_build_up += (_build_wet[i + 2] - _build_wet[i]).cross(_build_wet[i + 1] - _build_wet[i]).y
					_build_index += 3
				if _build_index == _build_wet.size():
					_build_index = 0
					_build_phase = &"flip" if _build_up < 0.0 else &"whole_shape"
			&"flip":
				while _build_index < _build_wet.size() and Time.get_ticks_usec() < until:
					var i := _build_index
					var other := _build_wet[i + 1]
					_build_wet[i + 1] = _build_wet[i + 2]
					_build_wet[i + 2] = other
					_build_index += 3
				if _build_index == _build_wet.size(): _build_phase = &"whole_shape"
			&"whole_shape":
				_build_shape = _set_whole_shape(_build_wet)
				_build_phase = &"attach"
			&"attach":
				_attach_shape(one, _build_shape)
				_clear_build()
				return true
	return false


# --- What is asked of it ------------------------------------------------------------

## Never in the way: the angler.
func leave_out(one: CollisionObject3D) -> void:
	_skip = [one.get_rid()]


func _hit(from: Vector3, to: Vector3, mask := ALL) -> Dictionary:
	_rays += 1
	var ray := PhysicsRayQueryParameters3D.create(from, to, mask, _skip + _under)
	return get_world_3d().direct_space_state.intersect_ray(ray)


## How high the stone or wood standing here goes, or -INF for open water.
func top(x: float, z: float) -> float:
	if count == 0: return -INF
	var hit := _hit(Vector3(x, 14.0, z), Vector3(x, DEEPEST, z), LAYER)
	return -INF if hit.is_empty() else float(hit.position.y)


## Whether this very place is in the stone: under its top, and with no underside
## of it overhead.
func inside(at: Vector3) -> bool:
	return not _hit(at + Vector3.UP * 14.0, at, LAYER).is_empty() and _hit(at, at + Vector3.UP * 14.0, LAYER).is_empty()


const BLOCKED := -.10
## What a line draws after it is pulled up over a rock no higher than this; what
## stands higher it can only go round.
const CLIMBS := 1.5
## Whether something stands up through this height here: through the water,
## unless told. A trunk is an open shell cut off over the water, so its inside
## is told by its wall: gone into, and with no way in from where one stands.
func stands(x: float, z: float, level := BLOCKED) -> bool:
	var at := Vector3(x, level, z)
	# Under a brow of it there is water still.
	if top(x, z) >= level: return inside(at)
	for way: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
		var into := _hit(at - way * WIDE, at, LAYER)
		if into.is_empty() or not _hit(at, into.position + way * .001, LAYER).is_empty(): return false
	return true


## A step in the water kept out of what stands up through it: along its foot,
## by the side it was begun on, until the way is open again. `side` is the
## caller's to keep between steps.
func along(from: Vector3, to: Vector3, room: float, side: Array, level := BLOCKED) -> Vector3:
	var step := (to - from) * Vector3(1, 0, 1)
	var far := step.length()
	if count == 0 or far < .00001: return to
	var way := step / far
	if _open(from, way, far + room, level):
		side[0] = 0
		return to
	if stands(from.x, from.z, level): return to # Already in it: let it out.
	var ways := [1, -1] if side[0] == 0 else [side[0]]
	for turn: float in [.5, .9, 1.3, 1.7, 2.1, 2.6]:
		for s: int in ways:
			var round_ := way.rotated(Vector3.UP, turn * s)
			if not _open(from, round_, far + room, level) or stands(from.x + round_.x * far, from.z + round_.z * far, level): continue
			side[0] = s
			return Vector3(from.x + round_.x * far, to.y, from.z + round_.z * far)
	side[0] = 0
	return Vector3(from.x, to.y, from.z)


func _open(from: Vector3, way: Vector3, far: float, level: float) -> bool:
	var a := Vector3(from.x, level, from.z)
	return _hit(a, a + way * far, LAYER).is_empty() and not stands(from.x + way.x * far, from.z + way.z * far, level)


## The last look at a step already chosen: when an edge lies on the very way
## there it goes up or down first where it is, and on with the next step.
func clear_step(from: Vector3, to: Vector3) -> Vector3:
	if count == 0 or _hit(from, to, LAYER).is_empty(): return to
	var here := Vector3(from.x, maxf(from.y, to.y), from.z)
	return here if _hit(from, here, LAYER).is_empty() else from


## What lies between the top of the water and something in it, or -INF: a stone
## under another's brow is not seen from above.
func beneath(at: Vector3) -> float:
	var hit := _hit(Vector3(at.x, -.04, at.z), at, LAYER) if count > 0 and at.y < -.04 else {}
	return -INF if hit.is_empty() else float(hit.position.y)


## Whether something is overhead: a deck one stands on.
func covered(at: Vector3) -> bool:
	return not _hit(at + Vector3.UP * .1, at + Vector3.UP * 4.0).is_empty()


## How high something drawn this way has to ride to be over what lies here and
## just ahead and behind: up a slope before a wall, and down one after it. What it cannot climb is left out.
func crest(at: Vector3, way: Vector3, climbs := CLIMBS) -> float:
	if count == 0: return -INF
	var high := -INF
	for s: float in [-.18, -.07, 0.0, .07, .18, .35, .6, .9]:
		var one := top(at.x + way.x * s, at.z + way.z * s)
		if one < climbs: high = maxf(high, one - maxf(0.0, absf(s) - .07) * 1.4)
	return high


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
## Rays spent on one line's way in one frame, at most; then it is laid over the top.
const RAYS := 320
## Where a line drawn tight from `a` to `b` bends, and lies on what is between:
## over it or round either side, whichever is shortest, and the same way until
## it is clear again. Empty when nothing is in the way. `kept` is that line's
## own, for as long as it is out: which way it went, and how lately none was found.
## Where no way at all is clear, `kept.stops` is set and the last point is where the
## line meets the stone: what lies past that is behind it, and is not to be drawn.
func bends(a: Vector3, b: Vector3, kept := {}) -> PackedVector3Array:
	var none := PackedVector3Array()
	var chord := b - a
	var long := chord.length()
	if long < .02 or count == 0: return none
	var way := chord / long
	_under = []
	if meets(a, b) == Vector3.INF:
		kept.clear()
		return none
	# Nor is it kept from its end by the unseen box one walks on, when that end is in it.
	for i in 3:
		var lid := _hit(b + Vector3.UP * 4.0, b)
		if lid.is_empty() or lid.collider.collision_layer & LAYER: break
		_under.append(lid.rid)
	var first := _hit(a, b)
	if meets(a, b) == Vector3.INF:
		_under = []
		kept.clear()
		return none
	var out := _way_round(a, b, way, long, first, kept)
	kept.erase("stops")
	var whole := PackedVector3Array([a]) + out + PackedVector3Array([b])
	for i in whole.size() - 1:
		var met := meets(whole[i], whole[i + 1], i == whole.size() - 2)
		if met == Vector3.INF: continue
		kept.stops = true
		out = whole.slice(1, i + 1) + PackedVector3Array([met])
		break
	_under = []
	return out


## Where this stretch of a line goes into something, or INF. The end of the line
## may be a finger deep in what it lies on, but not on the far side of anything.
## (A cut, open mesh has no inside, and is not seen from behind.)
func meets(from: Vector3, to: Vector3, ends := true, mask := ALL) -> Vector3:
	var hit := _hit(from, to, mask)
	if hit.is_empty(): return Vector3.INF
	if ends and to.distance_to(hit.position) <= .101 and _hit(to, to.move_toward(from, .11), mask).is_empty() \
			and PhysicsServer3D.shape_get_type(PhysicsServer3D.body_get_shape(hit.rid, hit.shape)) != PhysicsServer3D.SHAPE_CONCAVE_POLYGON: return Vector3.INF
	return hit.position


## Whether a line hanging along these points is clear of every stone.
func clears(points: PackedVector3Array) -> bool:
	if count == 0: return true
	for i in points.size() - 1:
		if meets(points[i], points[i + 1], i == points.size() - 2, LAYER) != Vector3.INF: return false
	return true


func _way_round(a: Vector3, b: Vector3, way: Vector3, long: float, first: Dictionary, kept: Dictionary) -> PackedVector3Array:
	var rest: int = kept.get("rest", 0)
	if rest > 0:
		kept.rest = rest - 1
		return _over_all(a, b, long)
	var back := _hit(b - way * .10, a)
	var from: float = maxf(.05, way.dot(first.position - a) - .05)
	var to: float = maxf(from + .01, minf(long - .05, (way.dot(back.position - a) if not back.is_empty() else long) + .05))
	var side := way.cross(Vector3.UP).normalized()
	if side == Vector3.ZERO: side = Vector3.RIGHT
	var up := side.cross(way).normalized()
	var ways := [up, side, -side, (up + side).normalized(), (up - side).normalized(), -up]
	var held: int = kept.get("way", -1)
	var best := PackedVector3Array()
	var least := INF
	_rays = 0
	for turn in ([held] if held >= 0 else range(ways.size())):
		if held < 0 and turn == 3 and not best.is_empty(): break # The odd ways only when none of the plain ones is clear.
		for wide: float in [WIDE, WIDE * .3]: # Something else may stand farther out on that side.
			var path := _taut(a, b, way, ways[turn], from, to, long, wide)
			if path.is_empty(): continue
			var length := a.distance_to(path[0]) + path[-1].distance_to(b)
			for i in path.size() - 1: length += path[i].distance_to(path[i + 1])
			# Over the top is where a line held high goes, all else being near equal.
			if turn > 0: length += .25
			if length < least:
				least = length
				best = path
				kept.way = turn
			break
	if not best.is_empty(): return best
	kept.erase("way")
	# None was found. Not looked for again at once, unless it was only the one it had.
	if held < 0: kept.rest = 30
	return _over_all(a, b, long)


## The points a tight line rests on, of all that stick out to its one side.
static func _hull(points: Array[Vector2], long: float) -> Array[Vector2]:
	points.sort_custom(func(p: Vector2, q: Vector2) -> bool: return p.x < q.x)
	var hull: Array[Vector2] = [Vector2.ZERO]
	for p: Vector2 in points + [Vector2(long, 0.0)]:
		while hull.size() >= 2 and (hull[-1] - hull[-2]).cross(p - hull[-1]) >= 0.0: hull.pop_back()
		hull.append(p)
	return hull.slice(1, -1)


## Laid over whatever is between, seen from above: longer than it might be, but
## never through.
func _over_all(a: Vector3, b: Vector3, long: float, by_side := true) -> PackedVector3Array:
	var points: Array[Vector2] = []
	var steps := clampi(ceili(long / .25), 8, 60)
	var sky := maxf(a.y, b.y) + 3.0
	var look := func(part: float) -> void:
		var on := a.lerp(b, part)
		var hit := _hit(Vector3(on.x, sky, on.z), on)
		if not hit.is_empty(): points.append(Vector2(long * part, hit.position.y - on.y + ROOM * 2.0))
	for i in range(1, steps): look.call(float(i) / steps)
	var out := PackedVector3Array()
	var through := false
	for again in 6:
		out = PackedVector3Array()
		for p in _hull(points, long): out.append(a.lerp(b, p.x / long) + Vector3.UP * p.y)
		var whole := PackedVector3Array([a]) + out + PackedVector3Array([b.move_toward(a if out.is_empty() else out[-1], .10)])
		through = false
		for i in whole.size() - 1:
			var hit := _hit(whole[i], whole[i + 1])
			if hit.is_empty(): continue
			through = true
			# The edge that lay between two looks, wherever in this stretch it is.
			for k in range(1, 8): look.call(_part(whole[i].lerp(whole[i + 1], k / 8.0), a, b))
			look.call(_part(hit.position, a, b))
		if not through: return out
	if not by_side: return out
	# What lies close under a rock's brow is come at from the side that is open.
	var back := ((a - b) * Vector3(1, 0, 1)).normalized()
	for turn: float in [0.0, .8, -.8, 1.6, -1.6, 2.4, -2.4, PI]:
		for far: float in [.5, 1.2, 2.2]:
			var gate := b + back.rotated(Vector3.UP, turn) * far
			if _hit(gate, b).is_empty() and _hit(b, gate).is_empty() and _hit(gate + Vector3.UP * WIDE, gate).is_empty():
				return _over_all(a, gate, a.distance_to(gate), false) + PackedVector3Array([gate])
	return out


## How far along from `a` to `b` something is, seen from above.
static func _part(at: Vector3, a: Vector3, b: Vector3) -> float:
	var flat := (b - a) * Vector3(1, 0, 1)
	return clampf((at - a).dot(flat) / maxf(flat.length_squared(), .0001), .001, .999)


func _taut(a: Vector3, b: Vector3, way: Vector3, up: Vector3, from: float, to: float, long: float, wide: float) -> PackedVector3Array:
	var points: Array[Vector2] = []
	for i in SAMPLES + 1:
		if not _feel(points, a + way * lerpf(from, to, float(i) / SAMPLES), way, up, a, wide): return PackedVector3Array()
	# An edge lies between two samples: where the line still goes through is
	# where it is, and is felt for again.
	for look in 7:
		if _rays > RAYS: break
		var out := PackedVector3Array()
		for p in _hull(points, long): out.append(a + way * p.x + up * p.y)
		var whole := PackedVector3Array([a]) + out + PackedVector3Array([b.move_toward(a if out.is_empty() else out[-1], .10)])
		var through := false
		for i in whole.size() - 1:
			var hit := _hit(whole[i], whole[i + 1])
			var back := _hit(whole[i + 1], whole[i])
			if hit.is_empty() and back.is_empty(): continue
			through = true
			for at: Vector3 in [hit.get("position", whole[i]), back.get("position", whole[i + 1])]:
				for more: float in [-.03, 0.0, .03]:
					var s := way.dot(at - a) + more
					if s > .02 and s < long - .05 and not _feel(points, a + way * s, way, up, a, wide): return PackedVector3Array()
			break
		if not through: return out
	return PackedVector3Array()


## How far what is in the way goes to this side of the straight line at `on`.
## False when it goes too far for the line to get past there.
func _feel(points: Array[Vector2], on: Vector3, way: Vector3, up: Vector3, a: Vector3, wide: float) -> bool:
	var hit := _hit(on + up * wide, on)
	if hit.is_empty(): return true
	var h := up.dot(hit.position - on)
	if h > wide - .05: return false
	points.append(Vector2(way.dot(on - a), h + ROOM))
	return true
