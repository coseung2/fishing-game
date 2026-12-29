extends SceneTree
## Measures how much of each place's walkable ground is seen from the arrival
## spot and the fishing spots, and how the walking between them goes. It reads
## the built place and changes nothing in it.
##   godot --path . --rendering-method forward_plus --script res://tools/SightCheck.gd [++ <place id> ...]
##   godot --headless --path . --script res://tools/SightCheck.gd ++ selftest
## Headless builds the plain look (maps/Fidelity.gd), which has other trees and
## reeds, so places are refused there unless "plain" is passed.
## Output: builds/sight-check/ (sight.md, sight.csv, <id>.png, <id>_plants.txt).

const MapCatalog := preload('res://maps/MapCatalog.gd')
const Fidelity := preload('res://maps/Fidelity.gd')

const EYE := 1.59          # Walker.EYE_HEIGHT
const WALK_MPS := 3.1      # Walker's walking speed
const NAV := .5            # walking grid, metres
const CELL := 2.0          # sight grid, metres
const TARGET_UP := .1      # the point looked at, above the ground
const RISE := .6           # one step or hop up
const DROP := 2.0          # one step down
const MIN_PLANT := .6      # lower plants hide nothing
const FILL := .6           # quantile of vertex distance taken as a slice's radius
const SLICES := 8
const BUCKET := 4.0
const WIDE := 24.0         # a wider mesh is many plants in one, not a cylinder
const MAX_NODES := 400000
const MAX_SPOTS := 6
const SPOTS_FILE := 'res://tools/sight_spots.json'
const PLANT_SHADERS := ['NatureFoliage', 'TreeScan', 'TreeBark', 'BayouTree', 'Crown', 'CrownLit', 'SolidCrown',
	'Blade', 'Frond', 'Moss', 'CypressSprayLeaf', 'SprayLeaf', 'GroundLeaf', 'Weed', 'TidalPlant',
	'CasimbuGrass', 'CasimbuLeafBlades', 'CasimbuMidSpray', 'IgapoCanopy', 'CypressMarsh', 'CypressAquatics']
const NOT_PLANT_SHADERS := ['CrownShade', 'SprayShade', 'LeafShade', 'LeafDrift', 'Leaf', 'Glow', 'ScanStone']
const PLANT_NAMES := '(^|[^a-z])(leaf|leaves|bark|grass|reed|fern|shrub|tree|pine|oak|bush|weed|nettle|cattail|foliage|branch|bamboo|palm)'

var _space: PhysicsDirectSpaceState3D
var _pos := PackedVector3Array()
var _cols := {}            # Vector2i -> ids of the nodes in that column
var _astar := AStar3D.new()
var _plants := []          # [center x, center z, widest, [x, z, r, y0, y1, ...]]
var _buckets := {}
var _seen := PackedInt32Array()
var _stamp := 0
var _level := {}           # Vector2i(half metres) -> terrain height
var _profiles := {}
var _name_rx := RegEx.create_from_string(PLANT_NAMES)
var _out := ''
var _rows := []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has('selftest'):
		await _selftest()
		return
	var plain := args.has('plain')
	if not Fidelity.photoreal() and not plain:
		printerr('SIGHT needs Forward+ (a window): the headless look has other trees and reeds. Pass "plain" to measure it anyway.')
		quit(1)
		return
	_out = ProjectSettings.globalize_path('res://').path_join('../builds/sight-check').simplify_path()
	DirAccess.make_dir_recursive_absolute(_out)
	var wanted := Array(args).filter(func(a: String) -> bool: return a != 'plain')
	var failed := 0
	for place: Dictionary in MapCatalog.PLACES:
		var id: String = place.id
		if not wanted.is_empty() and id not in wanted: continue
		var started := Time.get_ticks_msec()
		var map = MapCatalog.create(id)
		root.add_child(map)
		for i in 4: await physics_frame
		var row := _measure(map, id, place.title)
		if row.is_empty(): failed += 1
		else:
			_rows.append(row)
			_write(plain)
			print('SIGHT %s %s (%d s)' % [id, str(row), (Time.get_ticks_msec() - started) / 1000])
		map.queue_free()
		for i in 3: await physics_frame
	print('SIGHT done: %d places, %d failed, table in %s' % [_rows.size(), failed, _out])
	quit(1 if failed > 0 or _rows.is_empty() else 0)


func _reset(map: Node3D) -> void:
	_space = map.get_world_3d().direct_space_state
	_pos = PackedVector3Array()
	_cols = {}
	_astar = AStar3D.new()
	_plants = []
	_buckets = {}
	_level = {}
	_profiles = {}


## Everything is read in one frame, so tides, boats and wind stand still.
func _measure(map, id: String, title: String) -> Dictionary:
	_reset(map)
	var radius: float = map.get('walk_radius')
	var wade: float = map.get('wade')
	var spawn: Dictionary = map.spawn()
	var start := _floor(spawn.position + Vector3.UP * .5, 10.0)
	if not start.is_finite():
		printerr('SIGHT_FAIL %s: no floor under the arrival spot' % id)
		return {}
	_walk(start, radius, wade)
	var grown := _gather(map, radius)
	var spots := _spots(map, id, radius)
	var cells := _cells()
	var from_arrival := _sight(map, start, cells)
	var best_bare := 0.0
	var best_leafy := 0.0
	for spot: Dictionary in spots.list:
		var got := _sight(map, _pos[spot.node], cells)
		best_bare = maxf(best_bare, got.bare)
		best_leafy = maxf(best_leafy, got.leafy)
		spot.merge(got)
	var far := -1
	var straight := 0.0
	for spot: Dictionary in spots.list:
		var d := _flat(_pos[spot.node]).distance_to(_flat(start))
		if d > straight:
			straight = d
			far = spot.node
	var walked := 0.0
	if far >= 0: walked = _walking(0, far, wade).x
	var stops := [0]
	for spot: Dictionary in spots.list:
		if _flat(_pos[spot.node]).distance_to(_flat(start)) > 3.0: stops.append(spot.node)
	var times := []
	var unreachable := 0
	for i in stops.size():
		for j in range(i + 1, stops.size()):
			var t := _walking(stops[i], stops[j], wade).y
			if t < 0.0: unreachable += 1
			else: times.append(t)
	var total := 0.0
	var longest := 0.0
	for t: float in times:
		total += t
		longest = maxf(longest, t)
	_picture(id, start, spots.list, cells, from_arrival, radius)
	var lines := PackedStringArray(grown)
	lines.append('spots (%s):' % spots.source)
	for spot: Dictionary in spots.list:
		var p: Vector3 = _pos[spot.node]
		lines.append('  %s x=%.1f z=%.1f seen %.1f%% / %.1f%%' % [spot.name, p.x, p.z, spot.bare, spot.leafy])
	lines.append('unreachable pairs: %d' % unreachable)
	var note := FileAccess.open(_out.path_join(id + '_plants.txt'), FileAccess.WRITE)
	note.store_string('\n'.join(lines) + '\n')
	return {'id': id, 'title': title, 'area': int(cells.size() * CELL * CELL), 'here_bare': from_arrival.bare,
		'here_leafy': from_arrival.leafy, 'spot_bare': best_bare, 'spot_leafy': best_leafy,
		'detour': walked / straight if straight > 0.0 else 0.0, 'far': straight, 'forks': _forks(radius),
		'walk_mean': total / times.size() if not times.is_empty() else 0.0, 'walk_max': longest,
		'spots': '%d %s' % [spots.list.size(), spots.source], 'plants': _plants.size()}


# --- Walking ---------------------------------------------------------------

func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


func _ray(a: Vector3, b: Vector3) -> Dictionary:
	return _space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1))


## The walkable floor straight under `from`, or INF.
func _floor(from: Vector3, reach: float) -> Vector3:
	var hit := _ray(from, from + Vector3.DOWN * reach)
	if hit.is_empty() or hit.normal.y < .7: return Vector3.INF
	return hit.position


func _room(at: Vector3) -> bool:
	var body := CapsuleShape3D.new()
	body.radius = .3
	body.height = 1.56
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = body
	query.transform = Transform3D(Basis(), at + Vector3.UP * .98)
	query.collision_mask = 1
	return _space.intersect_shape(query, 1).is_empty()


func _node_at(col: Vector2i, y: float, up: float, down: float) -> int:
	for id: int in _cols.get(col, []):
		if _pos[id].y - y <= up and y - _pos[id].y <= down: return id
	return -1


func _add(col: Vector2i, at: Vector3) -> int:
	var id := _pos.size()
	_pos.append(at)
	if not _cols.has(col): _cols[col] = []
	_cols[col].append(id)
	_astar.add_point(id, at)
	return id


## Floods the ground the angler can reach from the arrival spot, within the
## place's walk radius and no deeper than it lets them wade.
func _walk(start: Vector3, radius: float, wade: float) -> void:
	var limit := minf(-.04, -wade)
	_add(Vector2i(roundi(start.x / NAV), roundi(start.z / NAV)), start)
	var next := 0
	while next < _pos.size() and _pos.size() < MAX_NODES:
		var at: Vector3 = _pos[next]
		var col := Vector2i(roundi(at.x / NAV), roundi(at.z / NAV))
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				if dx == 0 and dz == 0: continue
				var to_col := col + Vector2i(dx, dz)
				var x := to_col.x * NAV
				var z := to_col.y * NAV
				if Vector2(x, z).length() > radius: continue
				var to := _node_at(to_col, at.y, RISE, .5)
				var there := Vector3.INF
				if to >= 0: there = _pos[to]
				else:
					there = _floor(Vector3(x, at.y + .75, z), .75 + DROP)
					if not there.is_finite() or there.y < limit or there.y - at.y > RISE: continue
					to = _node_at(to_col, there.y, .5, .5)
					if to >= 0: there = _pos[to]
				var high := maxf(at.y, there.y) + .65
				if not _ray(Vector3(at.x, high, at.z), Vector3(there.x, high, there.z)).is_empty(): continue
				if to < 0:
					if not _room(there): continue
					to = _add(to_col, there)
				_astar.connect_points(next, to, false)
		next += 1


func _open_line(a: Vector3, b: Vector3) -> bool:
	var steps := ceili(_flat(a).distance_to(_flat(b)) / .25)
	for i in range(1, steps):
		var p := a.lerp(b, float(i) / steps)
		if _node_at(Vector2i(roundi(p.x / NAV), roundi(p.z / NAV)), p.y, .7, .7) < 0: return false
	return true


## (metres, seconds) of the walk from node a to node b with the grid's zigzags
## pulled straight; (-1, -1) when there is no way.
func _walking(a: int, b: int, wade: float) -> Vector2:
	if a == b: return Vector2.ZERO
	var path := _astar.get_point_path(a, b)
	if path.is_empty(): return Vector2(-1, -1)
	var metres := 0.0
	var seconds := 0.0
	var i := 0
	while i < path.size() - 1:
		var j := i + 1
		var hop := 16
		while hop > 0:
			if j + hop < path.size() and _open_line(path[i], path[j + hop]): j += hop
			else: hop /= 2
		var leg := _flat(path[i]).distance_to(_flat(path[j]))
		var speed := WALK_MPS
		var depth := -(path[i].y + path[j].y) * .5
		if wade > .04: speed *= lerpf(1.0, .5, smoothstep(.05, wade, depth))
		metres += leg
		seconds += leg / speed
		i = j
	return Vector2(metres, seconds)


# --- Fishing spots -----------------------------------------------------------

func _nearest_node(x: float, z: float) -> int:
	var best := -1
	var near := INF
	for i in _pos.size():
		var d := Vector2(_pos[i].x - x, _pos[i].z - z).length_squared()
		if d < near:
			near = d
			best = i
	return best


## tools/sight_spots.json ({"<id>": [[x, z, "name"], ...]}, standing places)
## first; else the place's own POINTS (water, so the nearest bank); else up to
## MAX_SPOTS stands beside castable water, spread as far apart as they go.
func _spots(map, id: String, radius: float) -> Dictionary:
	var out := []
	var given: Array = []
	var source := 'file'
	if FileAccess.file_exists(SPOTS_FILE):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(SPOTS_FILE))
		if parsed is Dictionary: given = parsed.get(id, [])
	if given.is_empty():
		source = 'POINTS'
		given = map.get_script().get_script_constant_map().get('POINTS', [])
	for row: Array in given:
		var node := _nearest_node(float(row[0]), float(row[1]))
		if node >= 0: out.append({'node': node, 'name': str(row[row.size() - 1])})
	if not out.is_empty(): return {'list': out, 'source': source}
	var banks := []
	for col: Vector2i in _cols:
		if posmod(col.x, 4) != 0 or posmod(col.y, 4) != 0: continue
		var at: Vector3 = _pos[_cols[col][0]]
		for k in 8:
			var p := at + Vector3(3, 0, 0).rotated(Vector3.UP, TAU * k / 8.0)
			if map.height(p.x, p.z) <= -.12 and not map.cast_blocked(Vector3(p.x, 0, p.z)):
				banks.append(_cols[col][0])
				break
	var apart := minf(15.0, radius * .5)
	while out.size() < MAX_SPOTS and not banks.is_empty():
		var pick := -1
		var best := -1.0
		for node: int in banks:
			var d := INF
			for spot: Dictionary in out: d = minf(d, _flat(_pos[node]).distance_to(_flat(_pos[spot.node])))
			if out.is_empty(): d = 100000.0 - _flat(_pos[node]).distance_to(_flat(_pos[0]))
			if d > best:
				best = d
				pick = node
		if not out.is_empty() and best < apart: break
		out.append({'node': pick, 'name': 'bank%d' % (out.size() + 1)})
	return {'list': out, 'source': 'auto'}


# --- Plants as stacked cylinders ----------------------------------------------

func _shader_names(node: GeometryInstance3D, mesh: Mesh) -> Array:
	var out := []
	for s in mesh.get_surface_count():
		var m: Material = node.material_override
		if m == null and node is MeshInstance3D: m = (node as MeshInstance3D).get_active_material(s)
		if m == null: m = mesh.surface_get_material(s)
		if m is ShaderMaterial and m.shader != null: out.append(m.shader.resource_path.get_file().get_basename())
		elif m != null: out.append(m.resource_name + ' ' + m.resource_path.get_file())
	return out


func _is_plant(node: GeometryInstance3D, mesh: Mesh) -> bool:
	var shaders := _shader_names(node, mesh)
	for s: String in shaders:
		if s in PLANT_SHADERS: return true
	for s: String in shaders:
		if s in NOT_PLANT_SHADERS: return false
	var words := '%s %s %s %s' % [node.name, node.get_parent().name, mesh.resource_path.get_file(), ' '.join(shaders)]
	return _name_rx.search(words.to_snake_case()) != null


## [center x, center z, radius] per height slice of the mesh, in its own space.
func _profile(mesh: Mesh) -> Array:
	if _profiles.has(mesh): return _profiles[mesh]
	var box := mesh.get_aabb()
	var points := []
	for i in SLICES: points.append([])
	for s in mesh.get_surface_count():
		var verts: PackedVector3Array = mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		var skip := maxi(1, verts.size() / 3000)
		for i in range(0, verts.size(), skip):
			var v: Vector3 = verts[i]
			var k := clampi(int((v.y - box.position.y) / maxf(box.size.y, .001) * SLICES), 0, SLICES - 1)
			points[k].append(Vector2(v.x, v.z))
	var out := []
	for k in SLICES:
		if points[k].is_empty():
			out.append(null)
			continue
		var mid := Vector2.ZERO
		for p: Vector2 in points[k]: mid += p
		mid /= points[k].size()
		var reach: Array = points[k].map(func(p: Vector2) -> float: return p.distance_to(mid))
		reach.sort()
		out.append(Vector3(mid.x, mid.y, reach[int((reach.size() - 1) * FILL)]))
	# Slices with no vertex of their own (a plain cylinder has only its ends).
	for k in SLICES:
		if out[k] != null: continue
		var lo := k - 1
		var hi := k + 1
		while hi < SLICES and out[hi] == null: hi += 1
		if lo >= 0 and hi < SLICES: out[k] = out[lo].lerp(out[hi], 1.0 / (hi - lo))
		elif lo >= 0: out[k] = out[lo]
		elif hi < SLICES: out[k] = out[hi]
		else: out[k] = Vector3.ZERO
	_profiles[mesh] = out
	return out


func _plant(mesh: Mesh, xf: Transform3D, radius: float) -> bool:
	var box := mesh.get_aabb()
	var whole := xf * box
	if whole.size.y < MIN_PLANT or _flat(whole.get_center()).length() > radius + 10.0: return false
	var slices := PackedFloat32Array()
	var wide := (xf.basis.x.length() + xf.basis.z.length()) * .5
	if xf.basis.y.length() < .0001: return false
	if xf.basis.y.normalized().y < .8:
		var c := whole.get_center()
		slices.append_array([c.x, c.z, minf(whole.size.x, whole.size.z) * .5, whole.position.y, whole.end.y])
	else:
		var profile := _profile(mesh)
		for k in SLICES:
			var y0 := box.position.y + box.size.y * k / SLICES
			var y1 := box.position.y + box.size.y * (k + 1) / SLICES
			var slice: Vector3 = profile[k]
			var c := xf * Vector3(slice.x, (y0 + y1) * .5, slice.y)
			var r := slice.z * wide
			if r < .02: continue
			slices.append_array([c.x, c.z, r, (xf * Vector3(slice.x, y0, slice.y)).y, (xf * Vector3(slice.x, y1, slice.y)).y])
	if slices.is_empty(): return false
	var mid := _flat(whole.get_center())
	var widest := 0.0
	for i in range(0, slices.size(), 5):
		widest = maxf(widest, mid.distance_to(Vector2(slices[i], slices[i + 1])) + slices[i + 2])
	var id := _plants.size()
	_plants.append([mid.x, mid.y, widest, slices])
	for bx in range(floori((mid.x - widest) / BUCKET), floori((mid.x + widest) / BUCKET) + 1):
		for bz in range(floori((mid.y - widest) / BUCKET), floori((mid.y + widest) / BUCKET) + 1):
			var key := Vector2i(bx, bz)
			if not _buckets.has(key): _buckets[key] = []
			_buckets[key].append(id)
	return true


## Collects what grows in the place and lists what was and was not counted.
func _gather(map: Node3D, radius: float) -> Array:
	var counted := {}
	var left := {}
	var merged := {}
	var rx := RegEx.create_from_string('[_0-9@-]+$')
	for node in map.find_children('*', 'GeometryInstance3D', true, false):
		if not node.is_visible_in_tree() or node.visibility_range_begin > 0.0: continue
		if node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY: continue
		if String(node.name).begins_with('ScanTreeMirror'): continue
		var mesh: Mesh = null
		var poses := []
		if node is MultiMeshInstance3D and node.multimesh != null:
			mesh = node.multimesh.mesh
			var n: int = node.multimesh.visible_instance_count
			if n < 0: n = node.multimesh.instance_count
			for i in n: poses.append(node.global_transform * node.multimesh.get_instance_transform(i))
		elif node is MeshInstance3D:
			mesh = node.mesh
			poses.append(node.global_transform)
		if mesh == null or mesh.get_surface_count() == 0 or poses.is_empty(): continue
		var grows := _is_plant(node, mesh)
		var tally: Dictionary = counted if grows else left
		var label := '%s [%s]' % [rx.sub(String(node.name), ''), ','.join(_shader_names(node, mesh))]
		var added := 0
		for xf: Transform3D in poses:
			if grows:
				var size := (xf * mesh.get_aabb()).size
				if maxf(size.x, size.z) > WIDE: merged[label] = merged.get(label, 0) + 1
				elif _plant(mesh, xf, radius): added += 1
			else: added += 1
		if added > 0: tally[label] = tally.get(label, 0) + added
	_seen = PackedInt32Array()
	_seen.resize(_plants.size())
	_stamp = 0
	var out := ['counted as plants:']
	for key: String in counted: out.append('  %d %s' % [counted[key], key])
	out.append('NOT counted, wider than %d m (check these):' % WIDE)
	for key: String in merged: out.append('  %d %s' % [merged[key], key])
	out.append('not counted as plants (20 largest):')
	var keys := left.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return left[a] > left[b])
	for key: String in keys.slice(0, 20): out.append('  %d %s' % [left[key], key])
	return out


func _through_plants(eye: Vector3, to: Vector3) -> bool:
	_stamp += 1
	var a := _flat(eye)
	var d := _flat(to) - a
	var aa := d.length_squared()
	if aa < .01: return false
	var steps := ceili(sqrt(aa))
	var last := Vector2i(1 << 20, 0)
	for i in steps + 1:
		var p := a + d * (float(i) / steps)
		var key := Vector2i(floori(p.x / BUCKET), floori(p.y / BUCKET))
		if key == last: continue
		last = key
		for id: int in _buckets.get(key, []):
			if _seen[id] == _stamp: continue
			_seen[id] = _stamp
			var plant: Array = _plants[id]
			var rel := a - Vector2(plant[0], plant[1])
			var t := clampf(-rel.dot(d) / aa, 0.0, 1.0)
			if (rel + d * t).length_squared() > plant[2] * plant[2]: continue
			var s: PackedFloat32Array = plant[3]
			for k in range(0, s.size(), 5):
				var f := a - Vector2(s[k], s[k + 1])
				var bb := 2.0 * f.dot(d)
				var cc := f.length_squared() - s[k + 2] * s[k + 2]
				var disc := bb * bb - 4.0 * aa * cc
				if disc < 0.0: continue
				# Leaves round the angler's own head are looked past.
				if cc <= 0.0 and eye.y >= s[k + 3] and eye.y <= s[k + 4]: continue
				var t0 := maxf((-bb - sqrt(disc)) / (2.0 * aa), 0.0)
				var t1 := minf((-bb + sqrt(disc)) / (2.0 * aa), 1.0)
				if t0 >= t1: continue
				var y0 := lerpf(eye.y, to.y, t0)
				var y1 := lerpf(eye.y, to.y, t1)
				if maxf(y0, y1) >= s[k + 3] and minf(y0, y1) <= s[k + 4]: return true
	return false


# --- Sight ---------------------------------------------------------------

func _ground(map, x: float, z: float) -> float:
	var key := Vector2i(roundi(x * 2.0), roundi(z * 2.0))
	if not _level.has(key): _level[key] = float(map.drawn_height(key.x * .5, key.y * .5))
	return _level[key]


## One node for every CELL square (and floor) the angler can stand in.
func _cells() -> Array:
	var best := {}
	for i in _pos.size():
		var p: Vector3 = _pos[i]
		var key := Vector3i(floori(p.x / CELL), floori(p.z / CELL), floori(p.y / 2.5))
		var mid := Vector2((key.x + .5) * CELL, (key.y + .5) * CELL)
		if not best.has(key) or _flat(p).distance_squared_to(mid) < _flat(_pos[best[key]]).distance_squared_to(mid):
			best[key] = i
	return best.values()


## bare: terrain height and colliders only. leafy: plants as well.
func _sight(map, stand: Vector3, cells: Array) -> Dictionary:
	var eye := stand + Vector3.UP * EYE
	var bare := []
	var leafy := []
	for node: int in cells:
		var to: Vector3 = _pos[node] + Vector3.UP * TARGET_UP
		var hit := _ray(eye, to)
		if not hit.is_empty() and hit.position.distance_to(to) > .3: continue
		var across := _flat(eye).distance_to(_flat(to))
		var blocked := false
		var m := 1.0
		while m < across - 1.0 and not blocked:
			var p := eye.lerp(to, m / across)
			blocked = _ground(map, p.x, p.z) > p.y + .15
			m += 1.0
		if blocked: continue
		bare.append(node)
		if not _through_plants(eye, to): leafy.append(node)
	var n := maxf(cells.size(), 1)
	return {'bare': 100.0 * bare.size() / n, 'leafy': 100.0 * leafy.size() / n, 'seen': bare, 'open': leafy}


# --- Forks -----------------------------------------------------------------

const RING := [Vector2i(0, -1), Vector2i(1, -1), Vector2i(1, 0), Vector2i(1, 1),
	Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1)]


func _around(set_: Dictionary, p: Vector2i) -> PackedByteArray:
	var ring := PackedByteArray()
	ring.resize(8)
	for i in 8:
		if set_.has(p + RING[i]): ring[i] = 1
	return ring


func _turns(ring: PackedByteArray) -> int:
	var n := 0
	for i in 8:
		if ring[i] == 0 and ring[(i + 1) % 8] == 1: n += 1
	return n


## Places where the way splits: the walkable ground on a 1 m grid with holes of
## 6 m² or less filled, thinned to its middle lines (Zhang-Suen), spurs under
## 6 m cut, then the branch points counted (those within 4 m count once).
func _forks(radius: float) -> int:
	var lines := {}
	for i in _pos.size(): lines[Vector2i(roundi(_pos[i].x), roundi(_pos[i].z))] = true
	var sides: Array = [RING[0], RING[2], RING[4], RING[6]]
	var checked := {}
	for p: Vector2i in lines.keys():
		for side: Vector2i in sides:
			var q: Vector2i = p + side
			if lines.has(q) or checked.has(q): continue
			var hole := [q]
			checked[q] = true
			var i := 0
			while i < hole.size() and hole.size() <= 6:
				for d: Vector2i in sides:
					var r: Vector2i = hole[i] + d
					if not lines.has(r) and not checked.has(r) and Vector2(r).length() <= radius + 2.0:
						checked[r] = true
						hole.append(r)
				i += 1
			if hole.size() <= 6:
				for r: Vector2i in hole: lines[r] = true
	# Only pixels beside a removed one can become removable.
	var todo: Array = lines.keys()
	while not todo.is_empty():
		var next := {}
		for half in 2:
			var gone := []
			for p: Vector2i in todo:
				if not lines.has(p): continue
				var n := _around(lines, p)
				var full := n.count(1)
				if full < 2 or full > 6 or _turns(n) != 1: continue
				if half == 0 and ((n[0] and n[2] and n[4]) or (n[2] and n[4] and n[6])): continue
				if half == 1 and ((n[0] and n[2] and n[6]) or (n[0] and n[4] and n[6])): continue
				gone.append(p)
			for p: Vector2i in gone: lines.erase(p)
			for p: Vector2i in gone:
				for d: Vector2i in RING:
					if lines.has(p + d): next[p + d] = true
		todo = next.keys()
	for p: Vector2i in lines.keys():
		if not lines.has(p) or _around(lines, p).count(1) != 1: continue
		var chain := [p]
		var here: Vector2i = p
		while chain.size() < 6:
			var onward := []
			for d: Vector2i in RING:
				if lines.has(here + d) and not chain.has(here + d): onward.append(here + d)
			if onward.is_empty(): break
			here = onward[0]
			if _turns(_around(lines, here)) >= 3:
				for c: Vector2i in chain: lines.erase(c)
				break
			chain.append(here)
	var found := []
	for p: Vector2i in lines:
		if _turns(_around(lines, p)) < 3: continue
		if found.all(func(q: Vector2i) -> bool: return Vector2(p - q).length() > 4.0): found.append(p)
	return found.size()


# --- Output --------------------------------------------------------------

## Top view, 1 px = NAV: grey walkable, dark green seen from arrival by terrain
## and colliders alone, light green still seen with plants; red arrival, yellow spots.
func _picture(id: String, start: Vector3, spots: Array, cells: Array, got: Dictionary, radius: float) -> void:
	var half := ceili(radius / NAV) + 2
	var img := Image.create_empty(half * 2, half * 2, false, Image.FORMAT_RGB8)
	img.fill(Color(.08, .1, .14))
	var tone := {}
	for n: int in cells: tone[n] = Color(.45, .45, .45)
	for n: int in got.seen: tone[n] = Color(.1, .45, .2)
	for n: int in got.open: tone[n] = Color(.45, .95, .4)
	var side := int(CELL / NAV)
	var put := func(x: float, z: float, size: int, colour: Color) -> void:
		var at := Vector2i(roundi(x / NAV) + half, roundi(z / NAV) + half)
		img.fill_rect(Rect2i(at - Vector2i(size, size) / 2, Vector2i(size, size)), colour)
	for n: int in tone:
		put.call((floorf(_pos[n].x / CELL) + .5) * CELL, (floorf(_pos[n].z / CELL) + .5) * CELL, side, tone[n])
	for spot: Dictionary in spots: put.call(_pos[spot.node].x, _pos[spot.node].z, 5, Color.YELLOW)
	put.call(start.x, start.z, 7, Color.RED)
	img.save_png(_out.path_join(id + '.png'))


func _write(plain: bool) -> void:
	var md := PackedStringArray()
	if plain: md.append('**간이 모습(plain)으로 잰 값: 실사 나무·갈대가 아니다.**\n')
	md.append('| 맵 | 걷는 땅 ㎡ | 도착 시야 % 지형·충돌체 | 도착 +식생 | 자리 최고 % 지형·충돌체 | 자리 최고 +식생 | 걷기/직선 | 먼 자리 직선 m | 갈림길 | 자리 사이 걷기 평균/최장 초 | 자리 |')
	md.append('|---|--:|--:|--:|--:|--:|--:|--:|--:|--:|---|')
	for r: Dictionary in _rows:
		md.append('| %s | %d | %.1f | %.1f | %.1f | %.1f | %.2f | %.0f | %d | %.0f / %.0f | %s |' % [r.title, r.area,
			r.here_bare, r.here_leafy, r.spot_bare, r.spot_leafy, r.detour, r.far, r.forks, r.walk_mean, r.walk_max, r.spots])
	FileAccess.open(_out.path_join('sight.md'), FileAccess.WRITE).store_string('\n'.join(md) + '\n')
	var csv := PackedStringArray([','.join(PackedStringArray(_rows[0].keys()))])
	for r: Dictionary in _rows:
		csv.append(','.join(PackedStringArray(r.values().map(func(v) -> String: return str(v)))))
	FileAccess.open(_out.path_join('sight.csv'), FileAccess.WRITE).store_string('\n'.join(csv) + '\n')


# --- Self test ---------------------------------------------------------------

## A flat field with one wall and one tree, to prove the measures before the
## numbers are trusted.
const FIELD := """extends Node3D
var walk_radius := 30.0
var wade := 0.04
func height(x, _z): return -1.0 if x > 20.0 else 0.0
func drawn_height(x, z): return height(x, z)
func cast_blocked(_p): return false
func spawn(): return {'position': Vector3(0, 0.3, 0)}
"""


func _box(parent: Node, at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	body.position = at
	parent.add_child(body)


func _corridors(rects: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for r: Rect2i in rects:
		for x in range(r.position.x, r.end.x):
			for z in range(r.position.y, r.end.y): out.append(Vector3(x, 0, z))
	return out


func _selftest() -> void:
	var script := GDScript.new()
	script.source_code = FIELD
	script.reload()
	var field: Node3D = script.new()
	root.add_child(field)
	_box(field, Vector3(-20, -.5, 0), Vector3(80, 1, 80))
	_box(field, Vector3(0, 1.5, -8), Vector3(12, 3, .4))
	var trunk := CylinderMesh.new()
	trunk.top_radius = 1.0
	trunk.bottom_radius = 1.0
	trunk.height = 4.0
	var tree := MeshInstance3D.new()
	tree.name = 'tree'
	tree.mesh = trunk
	tree.position = Vector3(0, 2, 8)
	field.add_child(tree)
	for i in 4: await physics_frame
	_reset(field)
	var start := _floor(Vector3(0, 1, 0), 5.0)
	_walk(start, 30.0, .04)
	_gather(field, 30.0)
	var behind_wall := _nearest_node(0, -14)
	var behind_tree := _nearest_node(0, 16)
	var beside := _nearest_node(10, 0)
	var got := _sight(field, start, [behind_wall, behind_tree, beside])
	var walk := _walking(0, behind_wall, .04)
	var checks := {
		'floor found': start.is_finite(),
		'water is not walked': _pos[_nearest_node(28, 0)].x <= 20.6,
		'wall hides': not got.seen.has(behind_wall),
		'tree has no collider': got.seen.has(behind_tree),
		'tree hides as a plant': not got.open.has(behind_tree),
		'open ground is seen': got.open.has(beside),
		'walking round the wall is longer': walk.x > 15.0 and walk.x < 24.0,
	}
	_pos = _corridors([Rect2i(-15, -1, 30, 3)])
	checks['a straight way has no fork'] = _forks(30.0) == 0
	_pos = _corridors([Rect2i(-15, -1, 30, 3), Rect2i(-1, 2, 3, 15)])
	checks['a T has one fork'] = _forks(30.0) == 1
	var failed := 0
	for name_: String in checks:
		if not checks[name_]:
			failed += 1
			printerr('SIGHT_SELFTEST_FAIL: ', name_)
	print('SIGHT_SELFTEST: %d checks, %d failures' % [checks.size(), failed])
	quit(1 if failed > 0 else 0)
