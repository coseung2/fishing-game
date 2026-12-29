extends "res://tools/CheckedTree.gd"
## CI: (?m)^HARBOUR_NIGHT_TRIAL: \d+ checks, 0 failures$
## The harbour's painted lamplight lies on what it lights, and the props with
## their own levels show one of them at a time.

var checks := 0
var failures := 0


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print('FAILED: ' + what)


func _initialize() -> void: run.call_deferred()


func run() -> void:
	var map = load('res://maps/MapCatalog.gd').create('estuary_breakwater')
	map.scanned = true
	root.add_child(map)
	for i in 3: await physics_frame
	pools(map)
	levels(map)
	registrations(map)
	print('HARBOUR_NIGHT_TRIAL: %d checks, %d failures' % [checks, failures])
	quit(1 if failures else 0)


## Wherever a pool is bright enough to be seen there is a floor just under it.
func pools(map) -> void:
	var space: PhysicsDirectSpaceState3D = map.get_world_3d().direct_space_state
	var cards := []
	for mesh: MeshInstance3D in map.find_children('*', 'MeshInstance3D', true, false):
		var paint := mesh.material_override as ShaderMaterial
		if paint != null and paint.shader.resource_path.ends_with('NightPool.gdshader') and paint.get_shader_parameter('wall_mode') == null: cards.append(mesh)
	check(cards.size() >= 6, 'the harbour has its pools of light: %d' % cards.size())
	for card: MeshInstance3D in cards:
		var arrays := card.mesh.surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var hung := []
		for i in points.size():
			if (uvs[i] * 2.0 - Vector2.ONE).length() > .75: continue
			var p := card.global_transform * points[i]
			var ray := PhysicsRayQueryParameters3D.create(p + Vector3(0, .05, 0), p - Vector3(0, .30, 0))
			ray.hit_from_inside = true
			if space.intersect_ray(ray).is_empty() and absf(p.y - map.drawn_height(p.x, p.z)) > .15: hung.append(p.snappedf(.01))
		check(hung.is_empty(), 'light hangs in the air at %s' % str(hung))


func levels(map) -> void:
	var drums: Array = map.find_children('SolbaramDrum_*', 'Node3D', false, false)
	check(drums.size() >= 3, 'the harbour has its drums: %d' % drums.size())
	for drum: Node3D in drums:
		var before := 0.0
		for level in ['L0', 'L1', 'L2']:
			for mesh: MeshInstance3D in drum.get_node(level).find_children('*', 'MeshInstance3D', true, false):
				check(is_equal_approx(mesh.visibility_range_begin, before) and mesh.visibility_range_end > before,
					'%s %s shows from %.1f to %.1f m, the last ended at %.1f' % [drum.name, level, mesh.visibility_range_begin, mesh.visibility_range_end, before])
			before = (drum.get_node(level).find_children('*', 'MeshInstance3D', true, false)[0] as MeshInstance3D).visibility_range_end


## Both sides of each skiff use the bundled face, not a host-dependent fallback.
func registrations(map) -> void:
	var font: FontFile = preload('res://Gowun.ttf')
	var ts := TextServerManager.get_primary_interface()
	var font_rids := font.get_rids()
	var skiffs: Array = map.find_children('HarbourSkiff_*', 'Node3D', false, false)
	check(skiffs.size() == 4, 'the four skiffs have registration plates')
	for skiff: Node3D in skiffs:
		var number := int(String(skiff.name).get_slice('_', 1)) + 11
		var text := '솔바람 %d호' % number
		var plates := skiff.find_children('*', 'Label3D', false, false)
		check(plates.size() == 2, '%s has two registration plates' % skiff.name)
		var sides := []
		for plate: Label3D in plates:
			var covered := plate.font == font and font_rids.size() == 1 and font_rids[0].is_valid()
			for codepoint in text:
				covered = covered and ts.font_has_char(font_rids[0], codepoint.unicode_at(0))
			check(covered, '%s registration glyphs come from the bundled face' % skiff.name)
			var side := signf(plate.position.x)
			sides.append(side)
			check(plate.text == text and plate.font_size == 64 and is_equal_approx(plate.pixel_size, .00125)
				and plate.modulate == Color('1c2b3a') and plate.outline_size == 0 and plate.shaded
				and plate.alpha_cut == Label3D.ALPHA_CUT_DISCARD and not plate.double_sided
				and plate.position.is_equal_approx(Vector3(side * .487, 1.02, 1.38))
				and is_equal_approx(plate.rotation.y, side * PI * .5) and is_equal_approx(plate.visibility_range_end, 60.0),
				'%s registration design and placement are unchanged' % skiff.name)
		check(sides.has(-1.0) and sides.has(1.0), '%s has a registration on each side' % skiff.name)
