extends SceneTree
## Photographs a place from fixed eye positions and times each view.
## Run it through look.ps1. ++ <out dir> <tag> <place id> [view,view...] [weather as period:sky]
## Views are kept in views/<place id>.json: name -> [[x, y, z], [pitch, yaw, roll], "stand"?].
## "stand" puts the eye 1.62 m over the drawn ground there.
## walk:<seed>:<n> instead of view names stands at n places drawn by lot from all
## the angler can walk to, looking any way: fixed views flatter a place that was
## dressed for them, these do not. The same seed gives the same places as long as
## nothing solid moved. To compare two states of a place whose solids differ, use
## at:<file.json>, the SPOT lines of both walks: a spot inside something is left out.


func _initialize() -> void: run.call_deferred()


func run() -> void:
	var a := OS.get_cmdline_user_args()
	var views: Dictionary = JSON.parse_string(FileAccess.get_file_as_string('res://tools/scenery/look/views/%s.json' % a[2]))
	DirAccess.make_dir_recursive_absolute(a[0])
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.size = Vector2i(1920, 1080)
	var began := Time.get_ticks_msec()
	var map = load('res://maps/MapCatalog.gd').create(a[2])
	root.add_child(map)
	var eye := Camera3D.new()
	eye.fov = 70
	root.add_child(eye)
	eye.current = true
	var far = map.get('view_far')
	eye.far = maxf(420.0, float(far) if far != null else 0.0)
	print('LOOK built %d ms' % (Time.get_ticks_msec() - began))
	if a.size() > 4: map.hear(a[4].get_slice(':', 0), a[4].get_slice(':', 1))
	if a.size() > 3 and a[3].begins_with('walk:'):
		for i in 3: await physics_frame
		views = _by_lot(map, int(a[3].get_slice(':', 1)), int(a[3].get_slice(':', 2)))
	var chosen := a.size() > 3 and a[3] != 'all' and not a[3].begins_with('walk:')
	if a.size() > 3 and a[3].begins_with('at:'):
		for i in 3: await physics_frame
		views = _free(map, JSON.parse_string(FileAccess.get_file_as_string(a[3].substr(3))))
		chosen = false
	for id: String in (Array(a[3].split(',')) if chosen else views.keys()):
		var v: Array = views[id]
		eye.position = Vector3(v[0][0], v[0][1], v[0][2])
		eye.rotation_degrees = Vector3(v[1][0], v[1][1], v[1][2])
		if v.size() > 2: eye.position.y = map.drawn_height(eye.position.x, eye.position.z) + 1.62
		for i in 24:
			map.reflect_lake(eye)
			await process_frame
		var times := []
		var last := Time.get_ticks_usec()
		for i in 60:
			map.reflect_lake(eye)
			await process_frame
			times.append((Time.get_ticks_usec() - last) / 1000.0)
			last = Time.get_ticks_usec()
		times.sort()
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(a[0].path_join('%s_%s.png' % [a[1], id]))
		print('LOOK %s %s med %.2f p95 %.2f ms, draws %d, prims %.1fM' % [a[1], id, times[30], times[57],
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1e6])
	quit(0)


const STEP := 1.0
## The most one steps up or down over a metre.
const RISE := .62


## Where a foot comes down at (x, z) near the height y, or INF: on a deck or a
## rock, else on the ground, never deeper than the angler wades nor inside anything.
func _foot(map, x: float, z: float, y: float) -> float:
	var space: PhysicsDirectSpaceState3D = map.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(Vector3(x, y + 1.7, z), Vector3(x, y - 1.7, z))
	var hit := space.intersect_ray(ray)
	var ground := float(map.height(x, z))
	var at := maxf(ground, hit.position.y if not hit.is_empty() else -INF)
	if absf(at - y) > RISE or at < -float(map.wade): return INF
	var body := PhysicsShapeQueryParameters3D.new()
	var round_him := SphereShape3D.new()
	round_him.radius = .28
	body.shape = round_him
	body.transform.origin = Vector3(x, at + 1.05, z)
	return INF if not space.intersect_shape(body, 1).is_empty() else at


## Those of the spots with room for an eye and what is right before it.
func _free(map, spots: Dictionary) -> Dictionary:
	var out := {}
	var room := SphereShape3D.new()
	room.radius = .45
	for id: String in spots:
		var body := PhysicsShapeQueryParameters3D.new()
		body.shape = room
		body.transform.origin = Vector3(spots[id][0][0], spots[id][0][1], spots[id][0][2])
		if map.get_world_3d().direct_space_state.intersect_shape(body, 1).is_empty(): out[id] = spots[id]
	print('LOOK at: %d of %d spots are free' % [out.size(), spots.size()])
	return out


func _by_lot(map, lot: int, n: int) -> Dictionary:
	var from: Vector3 = map.spawn().position
	var start := Vector2i(roundi(from.x / STEP), roundi(from.z / STEP))
	# spawn() is where the angler is dropped, a little above the floor.
	var down := PhysicsRayQueryParameters3D.create(from + Vector3.UP * .5, from + Vector3.DOWN * 4.0)
	var floor_hit: Dictionary = map.get_world_3d().direct_space_state.intersect_ray(down)
	var seen := {start: maxf(float(map.height(from.x, from.z)), floor_hit.position.y if not floor_hit.is_empty() else -INF)}
	var queue: Array[Vector2i] = [start]
	var head := 0
	while head < queue.size():
		var c := queue[head]
		head += 1
		for way: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var to := c + way
			if seen.has(to) or Vector2(to).length() * STEP > float(map.walk_radius): continue
			var y := _foot(map, to.x * STEP, to.y * STEP, seen[c])
			if not is_finite(y): continue
			seen[to] = y
			queue.append(to)
	var dice := RandomNumberGenerator.new()
	dice.seed = lot
	var out := {}
	var taken: Array[Vector2i] = []
	for tries in 4000:
		if out.size() >= n: break
		var c := queue[dice.randi_range(0, queue.size() - 1)]
		if taken.any(func(t: Vector2i) -> bool: return Vector2(t - c).length() * STEP < 6.0): continue
		taken.append(c)
		var yaw := dice.randf_range(-180.0, 180.0)
		out['w%d_%d' % [lot, out.size() + 1]] = [[c.x * STEP, seen[c] + 1.62, c.y * STEP], [dice.randf_range(-16.0, 2.0), yaw, 0]]
	for id: String in out: print('SPOT "%s": %s,' % [id, JSON.stringify(out[id])])
	print('LOOK walk: %d m2 to walk on, %d places by lot %d' % [int(queue.size() * STEP * STEP), out.size(), lot])
	return out
