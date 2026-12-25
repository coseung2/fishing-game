extends SceneTree
## Counts walkable ground points whose eye-height band (floor+1.4 .. +1.9 m)
## has leaf geometry within 1.2 m horizontally. Leaves cut by the shared
## TreeScan shader's `pruned` / `prune_floor` rule are not counted.
## Run: godot --headless --path fishing_3d --audio-driver Dummy --script res://tools/scenery/harbour/LeafClearanceTrial.gd

const CELL := 1.2
const STRIDE := 5

func _initialize() -> void:
	run.call_deferred()

func _rand(p: Vector2) -> float:
	return fposmod(sin(p.dot(Vector2(12.9898, 78.233))) * 43758.5453, 1.0)

func _shader(node: MultiMeshInstance3D) -> ShaderMaterial:
	if node.material_override is ShaderMaterial:
		return node.material_override
	var mesh := node.multimesh.mesh if node.multimesh != null else null
	if mesh == null:
		return null
	for s in mesh.get_surface_count():
		var m := mesh.surface_get_material(s)
		if m is ShaderMaterial:
			return m
	return null

func _height(map, x: float, z: float) -> float:
	return float(map.drawn_height(x, z))

func run() -> void:
	var map = load("res://maps/MapCatalog.gd").create("estuary_breakwater")
	map.scanned = true
	root.add_child(map)
	for _i in 30:
		await process_frame
	var points: Array[Vector3] = []
	var step := 3.0
	var x := -48.0
	while x <= 45.0:
		var z := -56.0
		while z <= 78.0:
			var h := _height(map, x, z)
			if h >= 0.18 and h <= 7.5 and Vector2(x, z).length() <= 92.0:
				var gx := (_height(map, x + .5, z) - _height(map, x - .5, z))
				var gz := (_height(map, x, z + .5) - _height(map, x, z - .5))
				if 1.0 / sqrt(1.0 + gx * gx + gz * gz) >= .86:
					points.append(Vector3(x, h, z))
			z += step
		x += step
	var buckets: Dictionary = {}
	var leaves := 0
	var scanned := 0
	for node in map.find_children("*", "MultiMeshInstance3D", true, false):
		scanned += 1
		var mm := node as MultiMeshInstance3D
		var n := String(mm.name)
		if OS.get_environment("LEAF_DEBUG") != "": print("MM ", n, " layers=", mm.layers, " range=", mm.visibility_range_begin, "..", mm.visibility_range_end, " mat=", mm.material_override, " mesh=", mm.multimesh != null)
		if not n.begins_with("ScanTree_") or n.contains("Shade") or n.contains("Mirror"):
			continue
		if mm.visibility_range_begin > 0.01 or mm.multimesh == null or mm.multimesh.mesh == null:
			continue
		if (mm.layers & 4) == 0 or not mm.is_visible_in_tree():
			continue
		var mat := _shader(mm)
		if mat == null:
			continue
		var shader_path := mat.shader.resource_path if mat.shader != null else ""
		if not shader_path.ends_with("TreeScan.gdshader"):
			continue
		var pruned := float(mat.get_shader_parameter("pruned")) if mat.get_shader_parameter("pruned") != null else 0.0
		var prune_floor := float(mat.get_shader_parameter("prune_floor")) if mat.get_shader_parameter("prune_floor") != null else 0.0
		var piece_height := float(mat.get_shader_parameter("piece_height")) if mat.get_shader_parameter("piece_height") != null else 10.0
		var mesh := mm.multimesh.mesh
		for s in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var cs: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
			if vs.is_empty():
				continue
			for i in mm.multimesh.instance_count:
				var inst := mm.multimesh.get_instance_transform(i)
				var xf := mm.global_transform * inst
				var root_p := xf.origin
				if root_p.x < -66.0 or root_p.x > 63.0 or root_p.z < -74.0 or root_p.z > 96.0:
					continue
				var sy := xf.basis.y.length()
				var tall := piece_height * sy
				var own_y := _rand(Vector2(floor(root_p.z * 5.0), floor(root_p.x * 5.0) + 3.7))
				var cut := (pruned * smoothstep(4.0, 8.0, tall) + prune_floor * smoothstep(2.5, 4.0, tall)) * (0.7 + 0.6 * own_y)
				var j := 0
				while j < vs.size():
					var lift := vs[j].y * sy - cut
					var cb := cs[j].b if j < cs.size() else .5
					if lift + (cb - .5) * 1.6 >= -0.35:
						var p := xf * vs[j]
						if p.y >= 1.15 and p.y <= 9.2:
							var key := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
							if not buckets.has(key):
								buckets[key] = []
							(buckets[key] as Array).append(Vector4(p.x, p.y, p.z, float(mat.get_shader_parameter('near_fade')) if mat.get_shader_parameter('near_fade') != null else 0.0))
							leaves += 1
					j += STRIDE
	var covered := 0
	for p in points:
		var eye_lo := p.y + 1.4
		var eye_hi := p.y + 1.9
		var hit := false
		var cx := floori(p.x / CELL)
		var cz := floori(p.z / CELL)
		for ox in [-1, 0, 1]:
			for oz in [-1, 0, 1]:
				var k := Vector2i(cx + ox, cz + oz)
				if not buckets.has(k):
					continue
				for q: Vector4 in buckets[k]:
					if q.y >= eye_lo and q.y <= eye_hi and Vector2(q.x - p.x, q.z - p.z).length_squared() <= 1.44:
						if q.w > 0.0 and Vector3(q.x, q.y, q.z).distance_to(Vector3(p.x, p.y + 1.65, p.z)) < q.w:
							continue
						hit = true
						break
				if hit:
					break
			if hit:
				break
		if hit:
			covered += 1
	var fraction := float(covered) / maxf(1.0, float(points.size()))
	print("LEAF_CLEARANCE points=%d covered=%d fraction=%.4f sampled_leaf_vertices=%d multimeshes=%d" % [points.size(), covered, fraction, leaves, scanned])
	quit(0)
