extends 'res://tools/CheckedTree.gd'
## 땅이나 다른 바위에서 0.3 m 넘게 뜬 바위를 찾아 적는다. 장소는 읽기만 한다.
##   godot --audio-driver Dummy --path . --rendering-method forward_plus --script res://tests/FloatingRockTrial.gd [++ <장소 id> ...]
## 헤드리스는 단순 화면(maps/Fidelity.gd)을 짓는데 바위가 달라서 CI에는 올리지 않는다.
## 표: builds/floating-rocks/floating-rocks.md. 끝 값: 뜬 바위 없음 0, 있음 1, 못 돌림 2.
##
## 재는 것: 바위 메시의 밑면(높이의 아래 12%) 점이 그 아래 땅이나 다른 물체에서 얼마나
## 떨어져 있는가(비탈에서는 땅에 수직으로). 점의 10분의 1 이상이 LIFT보다 멀면 적는다.
## 다른 물체 안에 박힌 점은 받쳐진 것이다. 물에 잠긴 점은 빼고,
## 지형 덩어리(절벽, 능선)와 쌓은 돌(어살, 테트라포드, 밭담)은 바위로 세지 않는다.

const MapCatalog := preload('res://maps/MapCatalog.gd')
const Fidelity := preload('res://maps/Fidelity.gd')

const LIFT := .3
const SIZE := .5          # 가장 긴 변이 이보다 작은 돌은 보지 않는다
const BLOCK := 4.0        # 받침을 찾는 칸
const ROCK_FILES := '(?i)boulder|rock_moss|rock_0|slab_|shore_forms|cobbles'
const ROCK_TEXTURES := '(?i)rock|boulder'
const SCATTER_SHADERS := ['ScanStone', 'GroundStone', 'NatureRock', 'HarbourGranite', 'JejuBasalt', 'MistGraniteStone', 'WetStone', 'Basalt', 'LajeStone']
const NOT_ROCK := '(?i)weir|tetra|batdam|wall|apron|pavilion|bridge|ridge|cliff|shelf|crown|batholith|granite_joint|jointmass'
const PLANT_SHADERS := ['NatureFoliage', 'TreeScan', 'TreeBark', 'BayouTree', 'Crown', 'CrownLit', 'SolidCrown',
	'Blade', 'Frond', 'Moss', 'CypressSprayLeaf', 'SprayLeaf', 'GroundLeaf', 'Weed', 'TidalPlant',
	'CasimbuGrass', 'CasimbuLeafBlades', 'CasimbuMidSpray', 'IgapoCanopy', 'CypressMarsh', 'CypressAquatics',
	'CrownShade', 'SprayShade', 'LeafShade', 'LeafDrift', 'Leaf', 'Glow']
const WATER_WORDS := '(?i)water|runnel|cascade|flow|foam|splash'

var _meshes := {}         # Mesh -> {tri, base}
var _solids := []         # [mesh, xform, box, water]
var _cells := {}          # Vector2i -> [index]
var _wide := []


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	if not Fidelity.photoreal():
		printerr('FLOATING_ROCK needs --rendering-method forward_plus and a window')
		quit(2)
		return
	var ids: Array = Array(OS.get_cmdline_user_args())
	if ids.is_empty(): ids = MapCatalog.ids()
	var table := ['| 장소 | 위치 x, y, z | 뜬 높이 | 크기 | 종류 | 도착에서 |', '|---|---|---|---|---|---|']
	var total := 0
	var failed := 0
	for id: String in ids:
		if MapCatalog.find(id).get('id', '') != id:
			printerr('FLOATING_ROCK no such place: ', id)
			failed += 1
			continue
		var map = MapCatalog.create(id)
		root.add_child(map)
		for i in 3: await process_frame
		var found := _check(map)
		var spawn: Vector3 = map.spawn().position
		print('FLOATING_ROCK %s: %d rocks, %d floating' % [id, found[0], found[1].size()])
		for r: Array in found[1]:
			var p: Vector3 = r[1]
			var line := '| %s | %.1f, %.1f, %.1f | %.2f m%s | %.1f m | %s | %.0f m |' % [id, p.x, p.y, p.z, r[0],
				' (닿은 데 없음)' if r[2] > .05 else '', r[3], r[4], Vector2(p.x - spawn.x, p.z - spawn.z).length()]
			table.append(line)
			print(line)
		total += found[1].size()
		map.queue_free()
		_meshes.clear()
		for i in 2: await process_frame
	var out := ProjectSettings.globalize_path('res://').path_join('../builds/floating-rocks').simplify_path()
	DirAccess.make_dir_recursive_absolute(out)
	var file := FileAccess.open(out.path_join('floating-rocks.md'), FileAccess.WRITE)
	if file == null:
		printerr('FLOATING_ROCK cannot write ', out)
		quit(2)
		return
	file.store_string('\n'.join(table) + '\n')
	file.close()
	print('FLOATING_ROCK done: %d places, %d floating, table in %s' % [ids.size(), total, out])
	quit(2 if failed > 0 else (1 if total > 0 else 0))


# [바위 수, [[뜬 높이, 위치, 가장 낮은 틈, 크기, 종류], ...]]
func _check(map) -> Array:
	_solids.clear()
	_cells.clear()
	_wide.clear()
	var rocks := []       # [index in _solids, kind]
	var files := RegEx.create_from_string(ROCK_FILES)
	var textures := RegEx.create_from_string(ROCK_TEXTURES)
	var not_rock := RegEx.create_from_string(NOT_ROCK)
	var water_words := RegEx.create_from_string(WATER_WORDS)
	var seen := {}
	for node in map.find_children('*', 'GeometryInstance3D', true, false):
		if not node.is_visible_in_tree(): continue
		# 물은 둘째 층에만 그려진다. 잠긴 점을 가리려면 읽어야 한다.
		if node != map.water and node.layers & 1 == 0: continue
		if node.visibility_range_begin > 0.0 or node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY: continue
		var multi: bool = node is MultiMeshInstance3D
		var mesh: Mesh = null
		if multi and node.multimesh != null: mesh = node.multimesh.mesh
		elif node is MeshInstance3D: mesh = node.mesh
		if mesh == null or mesh.get_surface_count() == 0: continue
		var mat: Material = node.material_override
		if mat == null: mat = mesh.surface_get_material(0)
		var shader := ''
		if mat is ShaderMaterial and mat.shader != null: shader = mat.shader.resource_path.get_file().get_basename()
		if shader in PLANT_SHADERS: continue
		var texture := ''
		if mat is BaseMaterial3D and mat.albedo_texture != null: texture = mat.albedo_texture.resource_path.get_file()
		var path := mesh.resource_path.get_slice('::', 0).get_file()
		var label := String(node.name) + ' ' + path
		var water: bool = node == map.water or water_words.search(shader + ' ' + String(node.name)) != null and not shader.ends_with('Stone') and not shader.ends_with('Granite')
		# 상자 모양은 받침돌 같은 구조물이다.
		var rock := not water and not mesh is BoxMesh and not_rock.search(label) == null and (files.search(path) != null
			or multi and shader in SCATTER_SHADERS or textures.search(texture) != null)
		var kind := path.get_basename() if not path.is_empty() else (shader if not shader.is_empty() else texture.get_basename())
		var count: int = node.multimesh.instance_count if multi else 1
		var box: AABB = mesh.get_aabb()
		for i in count:
			var xform: Transform3D = node.global_transform * node.multimesh.get_instance_transform(i) if multi else node.global_transform
			var world: AABB = xform * box
			var widest := maxf(world.size.x, maxf(world.size.y, world.size.z))
			if widest < .25 and not water: continue
			var index := _solids.size()
			_solids.append([mesh, xform, world, water])
			if maxf(world.size.x, world.size.z) > 48.0:
				_wide.append(index)
			else:
				for x in range(floori(world.position.x / BLOCK), floori(world.end.x / BLOCK) + 1):
					for z in range(floori(world.position.z / BLOCK), floori(world.end.z / BLOCK) + 1):
						var cell := Vector2i(x, z)
						if not _cells.has(cell): _cells[cell] = []
						_cells[cell].append(index)
			# 큰 메시 하나는 지형이다. 쌓인 복제(물 비침 등)는 한 번만 센다.
			if rock and widest >= SIZE and (multi or widest <= 4.0):
				var spot := Vector3i((world.get_center() * 4.0).round())
				if seen.has(spot): continue
				seen[spot] = true
				rocks.append([index, kind, widest])
	var out := []
	for r: Array in rocks:
		var gaps := _gaps(map, r[0])
		if gaps.is_empty(): continue
		gaps.sort()
		# 가장 먼 10분의 1 가운데 제일 가까운 값: 이것이 LIFT를 넘으면 10% 이상이 넘는다.
		var high: float = gaps[gaps.size() - ceili(gaps.size() / 10.0)]
		if high > LIFT and not _resting(map, r[0]):
			out.append([high, (_solids[r[0]][2] as AABB).get_center(), gaps[0], r[2], r[1]])
	out.sort_custom(func(a, b): return a[0] > b[0])
	return [rocks.size(), out]


## 땅에서는 떠 있어도 가운데가 다른 물체에 얹혀 있으면 받쳐진 돌이다(석등 갓처럼).
func _resting(map, index: int) -> bool:
	var world: AABB = _solids[index][2]
	var middle := world.get_center()
	if world.position.y - map.drawn_height(middle.x, middle.z) <= LIFT: return false
	for step: Vector2 in [Vector2.ZERO, Vector2(.2, 0), Vector2(-.2, 0), Vector2(0, .2), Vector2(0, -.2)]:
		var under := _under(Vector3(middle.x + world.size.x * step.x, world.position.y + .15, middle.z + world.size.z * step.y), index)
		if not under[1] and under[0] >= world.position.y - LIFT: return true
	return false


## 밑면 점마다 아래 받침까지의 틈. 물에 잠긴 점은 뺀다.
func _gaps(map, index: int) -> Array:
	var mesh: Mesh = _solids[index][0]
	var xform: Transform3D = _solids[index][1]
	var middle: Vector3 = (_solids[index][2] as AABB).get_center()
	var slope := _ground_up(map, middle.x, middle.z)
	var points := PackedVector3Array()
	if xform.basis.y.normalized().dot(slope) > .6:
		for p in _mesh(mesh, true).base: points.append(xform * p)
	else:
		# 뒤집히듯 놓인 돌은 지금 땅 쪽을 보는 면이 밑면이다.
		var all := PackedVector3Array()
		var low := INF
		var high := -INF
		for p: Vector3 in _mesh(mesh, true).all:
			var q := xform * p
			all.append(q)
			low = minf(low, q.dot(slope))
			high = maxf(high, q.dot(slope))
		for q in all:
			if q.dot(slope) <= low + (high - low) * .12: points.append(q)
	var gaps := []
	for p in points:
		# 비탈에서는 곧게 내려 잰 높이가 아니라 땅에서 떨어진 거리다.
		var gap: float = (p.y - map.drawn_height(p.x, p.z)) * _ground_up(map, p.x, p.z).y
		if gap > LIFT:
			var under := _under(p, index)
			if under[1]: continue
			gap = minf(gap, maxf(p.y - under[0], 0.0))
		gaps.append(gap)
	return gaps


func _ground_up(map, x: float, z: float) -> Vector3:
	return Vector3(map.drawn_height(x - .55, z) - map.drawn_height(x + .55, z), 1.1,
		map.drawn_height(x, z - .55) - map.drawn_height(x, z + .55)).normalized()


## [p 아래 가장 높은 면의 y, p가 물속인가]
func _under(p: Vector3, own: int) -> Array:
	var best := -INF
	var near: Array = _cells.get(Vector2i(floori(p.x / BLOCK), floori(p.z / BLOCK)), [])
	for list: Array in [near, _wide]:
		for index: int in list:
			if index == own: continue
			var box: AABB = _solids[index][2]
			if p.x < box.position.x or p.x > box.end.x or p.z < box.position.z or p.z > box.end.z: continue
			var water: bool = _solids[index][3]
			if water and box.end.y < p.y: continue
			if not water and (box.position.y > p.y or box.end.y < best): continue
			var xform: Transform3D = _solids[index][1]
			var back := xform.affine_inverse()
			var toward := Vector3.UP if water else Vector3.DOWN
			var tri: TriangleMesh = _mesh(_solids[index][0], false).tri
			if tri == null: continue
			var from := p + (Vector3.ZERO if water else Vector3(0, .05, 0))
			var hit: Dictionary = tri.intersect_ray(back * from, (back.basis * toward).normalized())
			if hit.is_empty(): continue
			if water: return [p.y, true]
			# 위로도 같은 물체에 닿으면 점이 그 안에 박혀 있다.
			if not tri.intersect_ray(back * p, (back.basis * Vector3.UP).normalized()).is_empty():
				best = maxf(best, p.y)
				continue
			best = maxf(best, (xform * (hit.position as Vector3)).y)
	return [best, false]


func _mesh(mesh: Mesh, points: bool) -> Dictionary:
	if not _meshes.has(mesh): _meshes[mesh] = {'tri': mesh.generate_triangle_mesh()}
	var made: Dictionary = _meshes[mesh]
	if points and not made.has('base'):
		var faces := mesh.get_faces()
		var box := mesh.get_aabb()
		# 가로세로 12×12칸마다 가장 낮은 점 하나씩이면 밑면 모양이 남는다.
		var lowest := {}
		var every := {}
		for p in faces:
			var cell := Vector2i(int((p.x - box.position.x) / maxf(box.size.x, .001) * 11.999), int((p.z - box.position.z) / maxf(box.size.z, .001) * 11.999))
			if not lowest.has(cell) or p.y < lowest[cell].y: lowest[cell] = p
			every[Vector3i(((p - box.position) / maxf(box.get_longest_axis_size(), .001) * 10.0).round())] = p
		made.base = lowest.values().filter(func(p): return p.y <= box.position.y + box.size.y * .12)
		made.all = every.values()
	return made
