extends SceneTree
## Names what stands at a pixel of one of look.gd's pictures, nearest first:
## the node, the instance when it is one of many, its material and where it is.
## godot --rendering-method forward_plus --path . --script tools/scenery/look/what_is.gd ++ <place id> <view>:<x>,<y> [...]
## The pixels are those of the 1920x1080 picture. Through tools/hidden.ps1.


func _initialize() -> void: run.call_deferred()


func run() -> void:
	var a := OS.get_cmdline_user_args()
	var views: Dictionary = JSON.parse_string(FileAccess.get_file_as_string('res://tools/scenery/look/views/%s.json' % a[0]))
	root.size = Vector2i(1920, 1080)
	var map = load('res://maps/MapCatalog.gd').create(a[0])
	root.add_child(map)
	var wt: String = OS.get_environment('LOOK_TIME')
	if wt != '': map.hear(wt, 'clear')
	var eye := Camera3D.new()
	eye.fov = 70
	eye.far = 2000.0
	root.add_child(eye)
	eye.current = true
	for i in 30: await process_frame
	for asked: String in a.slice(1):
		var v: Array = views[asked.get_slice(':', 0)]
		eye.position = Vector3(v[0][0], v[0][1], v[0][2])
		eye.rotation_degrees = Vector3(v[1][0], v[1][1], v[1][2])
		if v.size() > 2: eye.position.y = map.drawn_height(eye.position.x, eye.position.z) + 1.62
		if OS.get_environment('MIRROR') != '':
			eye.position.y = -eye.position.y
			eye.rotation.x = -eye.rotation.x
		for _f in 3: await process_frame
		# The game's canvas is stretched: a ray is asked for in its units, not in pixels.
		var at := asked.get_slice(':', 1).split(',')
		var from := eye.global_position
		var way := eye.project_ray_normal(Vector2(float(at[0]), float(at[1])) * root.get_visible_rect().size / Vector2(1920, 1080))
		var found := []
		for n: Node in map.find_children('*', 'GeometryInstance3D', true, false):
			if not n.is_visible_in_tree(): continue
			if n is MeshInstance3D and n.mesh != null: _meet(found, n, n.mesh, n.global_transform, -1, from, way)
			elif n is MultiMeshInstance3D and n.multimesh != null and n.multimesh.mesh != null:
				if (n.global_transform * n.get_aabb()).grow(.1).intersects_ray(from, way) == null: continue
				var many: MultiMesh = n.multimesh
				for i in (many.visible_instance_count if many.visible_instance_count >= 0 else many.instance_count):
					_meet(found, n, many.mesh, n.global_transform * many.get_instance_transform(i), i, from, way)
		found.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
		print('WHAT %s visible=%s' % [asked, root.get_visible_rect().size])
		for one: Array in found.slice(0, 4): print('WHAT   %.2f m  %s  at %s  %s' % [one[0], one[1], one[2], one[3]])
	quit(0)


func _meet(found: Array, n: GeometryInstance3D, mesh: Mesh, how: Transform3D, i: int, from: Vector3, way: Vector3) -> void:
	if absf(how.basis.determinant()) < 1e-12: return
	var back := how.affine_inverse()
	var o := back * from
	var d := (back.basis * way)
	if mesh.get_aabb().grow(.01).intersects_ray(o, d) == null: return
	var faces := mesh.get_faces()
	var best := INF
	for k in range(0, faces.size(), 3):
		var hit: Variant = Geometry3D.ray_intersects_triangle(o, d, faces[k], faces[k + 1], faces[k + 2])
		if hit != null: best = minf(best, (how * (hit as Vector3)).distance_to(from))
	if best == INF: return
	var mat: Material = n.material_override
	if mat == null: mat = n.get_active_material(0) if n is MeshInstance3D else mesh.surface_get_material(0)
	var said: String = '-' if mat == null else (mat.shader.resource_path.get_file() if mat is ShaderMaterial and mat.shader != null else mat.get_class() + ' ' + str(mat.get('albedo_color')))
	found.append([best, '%s%s (%d faces)' % [n.name, '' if i < 0 else '[%d]' % i, faces.size() / 3], from + way * best, said])
