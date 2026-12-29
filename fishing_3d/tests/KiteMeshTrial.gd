extends SceneTree
## The soaring kite's skins are whole: every edge is shared by two triangles
## that run along it in opposite ways, and every skin faces out. A quill is
## bent more than it is thick, and its faces were once turned one by one: some
## faced in, and with back faces culled the fingers and tail were see-through.
## --headless --path fishing_3d --script res://tests/KiteMeshTrial.gd
## CI: (?m)^KITE PASS triangles=[1-9]\d* normals_wrong=0 check_sees=true$

func _init() -> void:
	var arrays: Array = load('res://maps/photoreal/FlockLooks.gd').kite().surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var bad := faults(points, indices)
	# The check itself: one triangle turned round must be seen.
	var turned := indices.duplicate()
	turned[0] = indices[1]
	turned[1] = indices[0]
	var blind := faults(points, turned).is_empty()
	var short := 0
	for n: Vector3 in normals:
		if absf(n.length() - 1.0) > .01: short += 1
	var ok := bad.is_empty() and not blind and short == 0
	for line: String in bad: print('KITE ', line)
	print('KITE %s triangles=%d normals_wrong=%d check_sees=%s' % ['PASS' if ok else 'FAIL', indices.size() / 3, short, not blind])
	quit(0 if ok else 1)


## What is wrong with a mesh of closed skins that share no points.
func faults(points: PackedVector3Array, indices: PackedInt32Array) -> Array:
	var out := []
	var edges := {}
	var skin := PackedInt32Array()
	skin.resize(points.size())
	for i in points.size(): skin[i] = i
	for i in range(0, indices.size(), 3):
		for k in 3:
			var a := indices[i + k]
			var b := indices[i + (k + 1) % 3]
			edges[Vector2i(a, b)] = int(edges.get(Vector2i(a, b), 0)) + 1
			skin[_root(skin, a)] = _root(skin, b)
	var loose := 0
	for e: Vector2i in edges:
		if edges[e] != 1 or not edges.has(Vector2i(e.y, e.x)): loose += 1
	if loose > 0: out.append('%d edges are not shared by two triangles running opposite ways' % loose)
	var volumes := {}
	for i in range(0, indices.size(), 3):
		var s := _root(skin, indices[i])
		volumes[s] = float(volumes.get(s, 0.0)) + points[indices[i]].dot(points[indices[i + 1]].cross(points[indices[i + 2]])) / 6.0
	# A body, two arms, ten fingers and a tail; clockwise fronts give a negative volume.
	if volumes.size() != 14: out.append('%d skins, not 14' % volumes.size())
	for s: int in volumes:
		if volumes[s] >= 0.0: out.append('a skin faces in (volume %.6f)' % volumes[s])
	return out


func _root(skin: PackedInt32Array, i: int) -> int:
	while skin[i] != i: i = skin[i]
	return i
