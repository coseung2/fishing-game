extends SceneTree
## Every hill tree's foot on Fuji lake against the triangles actually drawn
## under it (the ground and the three hills), read apart from the code that
## placed it. Needs Forward+:
##   godot --path . --rendering-method forward_plus --script res://tools/scenery/fuji_hill_trees_check.gd

const MapCatalog := preload('res://maps/MapCatalog.gd')
const CELL := 8.0
## Metres out from the middle of the trunk where its foot is tried as well.
const FOOT := .4
## Metres under the surface past which a tree counts as buried. Trunks are set
## by the lowest ground round them, so on a steep spot one may go deeper than
## 1 m at its middle: the first baked wood had 16 such, the deepest 1.34 m, and
## none looked wrong in photographs from four sides.
const DEEP := 1.5

var _cells := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world: Node3D = MapCatalog.create('fuji_lake')
	world.make()
	var rows: Array = world.get_meta('hill_trees', [])
	if rows.is_empty():
		printerr('HILL_TREES none planted (needs Forward+)')
		quit(1)
		return
	var meshes: Array = [world._land]
	meshes.append_array(world.get_meta('hill_meshes'))
	for node: MeshInstance3D in meshes:
		_take(node)
	var trees := 0
	var lost := 0
	var floating := 0
	var buried := 0
	var low := INF
	var high := -INF
	for row: Array in rows:
		var buffer: PackedFloat32Array = row[4]
		for k in int(row[3]):
			var root: Vector3 = (row[2] as Vector3) + Vector3(buffer[k * 12 + 3], buffer[k * 12 + 7], buffer[k * 12 + 11])
			trees += 1
			var under := _surface(root.x, root.z)
			if under == -INF:
				lost += 1
				continue
			var gap := root.y - under
			low = minf(low, gap)
			high = maxf(high, gap)
			if gap < -DEEP: buried += 1
			# Floating: the middle or any side of the foot clear of the surface.
			var clear := gap > 0.0
			for side: Vector2 in [Vector2(FOOT, 0), Vector2(-FOOT, 0), Vector2(0, FOOT), Vector2(0, -FOOT)]:
				var there := _surface(root.x + side.x, root.z + side.y)
				if there != -INF and root.y > there + .05: clear = true
			if clear: floating += 1
	print('HILL_TREES %d trees, foot minus surface %.2f to %.2f m, floating %d, buried over %.1f m %d, over nothing %d' % [trees, low, high, floating, DEEP, buried, lost])
	world.free()
	quit(1 if floating or buried or lost else 0)


## The mesh's triangles, filed by the squares of ground they cross.
func _take(node: MeshInstance3D) -> void:
	var arrays := node.mesh.surface_get_arrays(0)
	var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var ids := PackedInt32Array()
	if arrays[Mesh.ARRAY_INDEX] != null: ids = arrays[Mesh.ARRAY_INDEX]
	var count := ids.size() if not ids.is_empty() else pos.size()
	for t in range(0, count, 3):
		var tri := []
		for n in 3:
			tri.append(node.transform * pos[ids[t + n] if not ids.is_empty() else t + n])
		var a: Vector3 = tri[0]
		var b: Vector3 = tri[1]
		var c: Vector3 = tri[2]
		for i in range(floori(minf(a.x, minf(b.x, c.x)) / CELL), floori(maxf(a.x, maxf(b.x, c.x)) / CELL) + 1):
			for j in range(floori(minf(a.z, minf(b.z, c.z)) / CELL), floori(maxf(a.z, maxf(b.z, c.z)) / CELL) + 1):
				var cell := Vector2i(i, j)
				if not _cells.has(cell): _cells[cell] = []
				_cells[cell].append(tri)


## The highest of them over (x, z), -INF where there is none.
func _surface(x: float, z: float) -> float:
	var top := -INF
	for tri: Array in _cells.get(Vector2i(floori(x / CELL), floori(z / CELL)), []):
		var hit: Variant = Geometry3D.ray_intersects_triangle(Vector3(x, 500, z), Vector3.DOWN, tri[0], tri[1], tri[2])
		if hit != null: top = maxf(top, (hit as Vector3).y)
	return top
