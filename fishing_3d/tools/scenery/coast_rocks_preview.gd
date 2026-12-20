extends SceneTree
## Jeju's coast kit (the sea cliff and the stacks, JejuRocks.coast_kit), with
## the place built whole as the game builds it (MapCatalog.create), on Forward+.
## godot --rendering-method forward_plus --audio-driver Dummy --path . --script tools/scenery/coast_rocks_preview.gd [++ <output.png>]
## Checks every piece in the group coast_kit: how many of its feet
## (MapBase.kit_feet) stand within 8 cm of the drawn ground or in it
## (ShoreLap, the ground mesh the shader draws), that it is wet to the water
## node's height with a splash line above it, and that it reaches from under
## the water to above it, so the water's own lapping edge foams round it; and
## that nothing is planted in the wave band (Blade or NatureFoliage plants
## where the shore distance is between -3 and 3 m); and that a cast is refused
## on the rock but not on the open water round it (JejuRocks._kit_blocks, fitted
## to where the water's surface cuts each piece): Dots' pair, a landing on the
## cliff (CAST_REFUSED) refused and open water off it (CAST_OPEN) allowed;
## along every 0.5 m of the cliff's water line, a point inside refused and one
## 75 cm out left open by the kit; round each stack and each rock at the
## cliff's ends that stands in the water, every point of a 25 cm grid more
## than 5 cm from their outlines at the water (off the cliff itself), worked
## out here on its own (rays toward +z, where the map's go toward +x), refused
## when inside and left open by the kit when not; and Dots' west stack pair
## (WEST_INSIDE rock and refused, WEST_OPEN water and allowed). The rocks that
## step the cliff's cut ends down (group coast_kit_ends) must stand at both
## ends, each with at least 3 feet on the drawn ground and wet, and the
## solids of the larger ones must stop a walker going through the rock but
## not one going past it (_walk); each cliff module's open end must be cut
## back in three steps, deepest and lowest at the end, without moving the
## face at the water line much or anything before the cut (_cut), and the
## cliff's solids must stop a walker at the cut rock and not in front of it
## (_cliff_walk). Last it builds
## Jeju again with one kit piece made to fail to load: then no kit piece may
## stand and every loose coast rock must be laid as without the kit. Given a PNG, it also
## draws each piece from the sea and the spawn view, one cell each, which
## takes minutes on a software renderer; without one it draws nothing (3D
## off), as the web gate runs it. Needs a window, so on a shared PC run it
## through tools/hidden.ps1. Prints
## COAST_ROCKS_PIECE <name> at=<x>,<z> touch=<n>/<feet> gaps=<m,...>,
## COAST_ROCKS jeju_rocks pieces=<n> least=<n> wet=<n> cross=<n> planted=<n>
## (it fails under 3 feet touching, with any piece dry, out of the water or
## clear of it, or with any plant in the wave band),
## COAST_ROCKS_END <name> at=<x>,<z> touch=<n>/<feet>,
## COAST_ROCKS_ENDS jeju_rocks pieces=<n> least=<n> wet=<n> west=<n> east=<n>,
## COAST_ROCKS_CUT_END <name> back=<m,m,m> drop=<m,m,m> water=<m> moved_before=<n>,
## COAST_ROCKS_CUT jeju_rocks ends=<n> steps=<n>/6 water=<n>/2 kept=<n>/2,
## COAST_ROCKS_CLIFF_WALK jeju_rocks blocked=<n>/<n> clear=<n>/<n>,
## COAST_ROCKS_WALK jeju_rocks hulls=<n> blocked=<n>/<n> clear=<n>/<n>,
## COAST_ROCKS_FALLBACK jeju_rocks drop=<piece> kit=<n> ends=<n> left=<n> laid=<n>/<n>,
## COAST_ROCKS_WEST jeju_rocks inside=<refused|open> control=<refused|open> rock=<yes|no> water=<yes|no>,
## COAST_ROCKS_CAST jeju_rocks target=<refused|open> control=<refused|open> inside=<n>/<n> open=<n>/<n>
## (it fails unless both pairs come out as Dots set them and every point as
## it should be) and COAST_ROCKS OK.
const MapCatalog := preload('res://maps/MapCatalog.gd')
const ShoreLap := preload('res://tools/scenery/ShoreLap.gd')
const PLACE := 'jeju_rocks'
const CELL := Vector2i(800, 450)
const PLANTS := ['res://maps/Blade.gdshader', 'res://maps/photoreal/NatureFoliage.gdshader']
## Dots' pair on #209: a landing on the cliff, and open water off it.
const CAST_REFUSED := Vector3(53.695, 0, -4.354)
const CAST_OPEN := Vector3(36, 0, -12)
## Dots' pair on the west stack: inside its outline at the water, and open
## water in a notch just off it.
const WEST_INSIDE := Vector3(-39.229, 0, -5.974)
const WEST_OPEN := Vector3(-39.338, 0, -6.422)
## The kit piece the fallback build treats as failing to load.
const FALLBACK_DROP := 'jeju_shard_b'


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 1:
		printerr("Pass at most an output PNG.")
		quit(2)
		return
	var draw := args.size() == 1
	root.size = CELL
	root.disable_3d = not draw
	var world = MapCatalog.create(PLACE)
	root.add_child(world)
	if not draw:
		for view: SubViewport in world.find_children("*", "SubViewport", true, false):
			view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	await process_frame
	world.process_mode = Node.PROCESS_MODE_DISABLED
	var ok := true
	if not world.scanned:
		printerr("coast_rocks_preview: not the photoreal tier; run it with --rendering-method forward_plus")
		ok = false
	var pieces: Array[Node] = world.get_tree().get_nodes_in_group(&'coast_kit')
	if ok and pieces.is_empty():
		printerr("coast_rocks_preview: ", PLACE, " has no coast kit (is assets/photoreal/nature checked out?)")
		ok = false
	var shore = ShoreLap.new()
	shore.index(world._land)
	var rest: float = world.water.position.y if world.water is Node3D else 0.0
	var least := 5
	var wet := 0
	var cross := 0
	for piece: Node3D in pieces:
		var feet: PackedVector3Array = world.kit_feet(piece)
		var touch := 0
		var gaps := PackedStringArray()
		for foot in feet:
			var gap: float = foot.y - shore.ground_y(world, Vector2(foot.x, foot.z))
			gaps.append("%.2f" % gap)
			if gap <= .08:
				touch += 1
		least = mini(least, touch)
		print("COAST_ROCKS_PIECE %s at=%.1f,%.1f touch=%d/%d gaps=%s" % [piece.name, piece.position.x, piece.position.z, touch, feet.size(), ",".join(gaps)])
		var low := INF
		var high := -INF
		var damp := true
		for mesh: MeshInstance3D in piece.find_children('*', 'MeshInstance3D', true, false):
			var box: AABB = mesh.global_transform * mesh.get_aabb()
			low = minf(low, box.position.y)
			high = maxf(high, box.end.y)
			var level = mesh.get_instance_shader_parameter('water_level')
			var reach = mesh.get_instance_shader_parameter('wet_reach')
			damp = damp and level != null and is_equal_approx(float(level), rest) and reach != null and float(reach) > 0.0
		if damp:
			wet += 1
		if low < rest - .3 and high > rest + 1.0:
			cross += 1
	var planted := 0
	for node: MultiMeshInstance3D in world.find_children('*', 'MultiMeshInstance3D', true, false):
		var mat := node.material_override as ShaderMaterial
		if mat == null or mat.shader == null or not PLANTS.has(mat.shader.resource_path) or node.multimesh == null:
			continue
		for i in node.multimesh.instance_count:
			var at: Vector3 = node.global_transform * node.multimesh.get_instance_transform(i).origin
			if absf(float(world.shore(at.x, at.z))) < 3.0:
				planted += 1
	print("COAST_ROCKS %s pieces=%d least=%d wet=%d cross=%d planted=%d" % [PLACE, pieces.size(), least, wet, cross, planted])
	if least < 3:
		printerr("coast_rocks_preview: a coast piece stands on fewer than 3 points of the drawn ground")
		ok = false
	if wet < pieces.size():
		printerr("coast_rocks_preview: a coast piece is not wet to the water's height")
		ok = false
	if cross < pieces.size():
		printerr("coast_rocks_preview: a coast piece does not reach from under the water to above it")
		ok = false
	if planted > 0:
		printerr("coast_rocks_preview: plants stand in the wave band")
		ok = false
	var ends: Array[Node] = world.get_tree().get_nodes_in_group(&'coast_kit_ends')
	var end_least := 5
	var end_wet := 0
	var sides := {}
	for piece: Node3D in ends:
		var feet: PackedVector3Array = world.kit_feet(piece)
		var touch := 0
		for foot in feet:
			if foot.y - shore.ground_y(world, Vector2(foot.x, foot.z)) <= .08:
				touch += 1
		end_least = mini(end_least, touch)
		var damp := true
		for mesh: MeshInstance3D in piece.find_children('*', 'MeshInstance3D', true, false):
			var level = mesh.get_instance_shader_parameter('water_level')
			var reach = mesh.get_instance_shader_parameter('wet_reach')
			damp = damp and level != null and is_equal_approx(float(level), rest) and reach != null and float(reach) > 0.0
		if damp:
			end_wet += 1
		var along: float = (Basis(Vector3.UP, -_cliff(world).y) * (piece.position - Vector3(_cliff(world).x, 0, _cliff(world).z))).x
		sides[signf(along)] = int(sides.get(signf(along), 0)) + 1
		print("COAST_ROCKS_END %s at=%.1f,%.1f touch=%d/%d" % [piece.name, piece.position.x, piece.position.z, touch, feet.size()])
	print("COAST_ROCKS_ENDS %s pieces=%d least=%d wet=%d west=%d east=%d" % [PLACE, ends.size(), end_least, end_wet, int(sides.get(-1.0, 0)), int(sides.get(1.0, 0))])
	if world.scanned and (ends.is_empty() or end_least < 3 or end_wet < ends.size() or sides.size() < 2):
		printerr("coast_rocks_preview: the cliff's ends are not stepped down to the ground at both ends, or a piece there floats or is dry")
		ok = false
	if world.scanned and not pieces.is_empty() and not _cut(world, rest):
		ok = false
	if world.scanned and not pieces.is_empty() and not _cast(world):
		ok = false
	if world.scanned and not ends.is_empty() and not await _walk(world, ends):
		ok = false
	if world.scanned and not pieces.is_empty() and not await _cliff_walk(world):
		ok = false
	if ok and draw:
		ok = await _draw(world, pieces, args[0])
	var shore_rocks: int = world.coast_rocks_laid + world.coast_rocks_left
	root.remove_child(world)
	world.free()
	await process_frame
	if ok and not await _fallback(shore_rocks, draw):
		ok = false
	if ok:
		print("COAST_ROCKS OK")
	quit(0 if ok else 1)


## Whether each cliff module's open end is cut back as JejuRocks.CLIFF_CUT
## says, measured against the module as baked (the same points, in the same
## order): along the sea face between 4.5 and 5.5 m up in the module's space,
## each of the three steps (its points more than 15 cm from the joints) goes
## back, and its top comes down, more than 15 cm, each step more than the one
## inside it; where the water stands against the face, it goes back no more
## than 45 cm (so the face line casts are judged by stays near where it was);
## and nothing before the cut starts has moved (so Dots' landing on the
## cliff is judged by the face as it was). Prints COAST_ROCKS_CUT_END for each
## end and COAST_ROCKS_CUT jeju_rocks ends=<n> steps=<n>/6 water=<n>/2 kept=<n>/2.
func _cut(world, rest: float) -> bool:
	var kit = load('res://maps/photoreal/NatureKit.gd')
	var cuts: Array = world.get_script().get_script_constant_map().get('CLIFF_CUT', [])
	var found := 0
	var steps := 0
	var water := 0
	var kept := 0
	for k in mini(cuts.size(), 2):
		var cut: Array = cuts[k]
		var part: Node3D = world.get_node_or_null('JejuCliff%d' % k)
		var whole: Node3D = kit.piece('jeju_cliff_%d' % k)
		if part == null or whole == null:
			if whole != null:
				whole.free()
			continue
		var now_meshes := part.find_children('*', 'MeshInstance3D', true, false)
		var was_meshes := whole.find_children('*', 'MeshInstance3D', true, false)
		if now_meshes.is_empty() or was_meshes.is_empty():
			whole.free()
			continue
		var mesh: MeshInstance3D = now_meshes[0]
		var now: PackedVector3Array = mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var was: PackedVector3Array = (was_meshes[0] as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		whole.free()
		if now.size() != was.size():
			printerr("coast_rocks_preview: ", part.name, " is not the baked module cut back")
			continue
		found += 1
		var level: float = rest - mesh.global_position.y
		var back := [0.0, 0.0, 0.0]
		var count := [0, 0, 0]
		var top_was := [-INF, -INF, -INF]
		var top_now := [-INF, -INF, -INF]
		var at_water := 0.0
		var moved := 0
		for i in was.size():
			var p: Vector3 = was[i]
			var q: Vector3 = now[i]
			var u: float = float(cut[0]) * p.x
			if u < float(cut[1]) and not q.is_equal_approx(p):
				moved += 1
			if absf(p.y - level) < .15 and p.z < -1.5:
				at_water = maxf(at_water, q.z - p.z)
			var b1: float = float(cut[3][0]) + float(cut[3][1]) * (p.y - 3.5)
			var b2: float = float(cut[4][0]) + float(cut[4][1]) * (p.y - 3.5)
			var step := -1
			if u > b1 + .15:
				step = 0
			elif u > b2 + .15 and u < b1 - .15:
				step = 1
			elif u > float(cut[2]) + .05 and u < b2 - .15:
				step = 2
			if step < 0:
				continue
			if p.z < -1.5 and p.y > 4.5 and p.y < 5.5:
				back[step] += q.z - p.z
				count[step] += 1
			top_was[step] = maxf(top_was[step], p.y)
			top_now[step] = maxf(top_now[step], q.y)
		var deep := PackedStringArray()
		var down := PackedStringArray()
		var last_back := INF
		var last_down := INF
		for s in 3:
			var b: float = back[s] / maxf(count[s], 1)
			var d: float = top_was[s] - top_now[s]
			deep.append("%.2f" % b)
			down.append("%.2f" % d)
			if count[s] > 0 and b > .15 and d > .15 and b < last_back and d < last_down:
				steps += 1
			last_back = b
			last_down = d
		if at_water <= .45:
			water += 1
		if moved == 0:
			kept += 1
		print("COAST_ROCKS_CUT_END %s back=%s drop=%s water=%.2f moved_before=%d" % [part.name, ",".join(deep), ",".join(down), at_water, moved])
	print("COAST_ROCKS_CUT %s ends=%d steps=%d/6 water=%d/2 kept=%d/2" % [PLACE, found, steps, water, kept])
	if found < 2 or steps < 6 or water < 2 or kept < 2:
		printerr("coast_rocks_preview: the cliff's open ends are not cut back in three steps, or the cut reaches the water line or Dots' landing")
		return false
	return true


## Whether the solids at the cliff's ends follow the rock you see: for each
## rock there with a hull (meta hull, JejuRocks._kit_hull), a walker (a
## capsule 0.35 m round and 1.7 m tall, standing on the drawn ground) on a
## path straight through the rock is stopped by its hull, and on paths
## running past it in 8 directions, each 15 cm clear of the farthest point
## of its mesh that way, never touches it. Only that rock's own hull counts,
## so the cliff and its other rocks do not get in the way.
func _walk(world, ends: Array[Node]) -> bool:
	# A disabled node's bodies leave the physics space, so let the place run
	# for the check.
	world.process_mode = Node.PROCESS_MODE_INHERIT
	for i in 3:
		await physics_frame
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	var walker := CapsuleShape3D.new()
	walker.radius = .35
	walker.height = 1.7
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = walker
	var hulls := 0
	var blocked := 0
	var clear := 0
	var clear_of := 0
	for piece: Node3D in ends:
		if not piece.has_meta(&'hull'):
			continue
		hulls += 1
		var body: StaticBody3D = piece.get_meta(&'hull')
		var points := PackedVector2Array()
		for mesh: MeshInstance3D in piece.find_children('*', 'MeshInstance3D', true, false):
			var xf := mesh.global_transform
			for surface in mesh.mesh.get_surface_count():
				for v: Vector3 in mesh.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
					var q := xf * v
					points.append(Vector2(q.x, q.z))
		var mid := Vector2.ZERO
		for p in points:
			mid += p
		mid /= points.size()
		var reach := 0.0
		for p in points:
			reach = maxf(reach, p.distance_to(mid))
		# Straight through: from one side to the other along x.
		var hit := false
		var t := -reach - 1.0
		while t <= reach + 1.0 and not hit:
			hit = _touches(world, space, query, mid + Vector2(t, 0), body)
			t += .2
		if hit:
			blocked += 1
		# Past it, 8 ways round.
		for k in 8:
			var out := Vector2.from_angle(k * TAU / 8.0)
			var far := -INF
			for p in points:
				far = maxf(far, (p - mid).dot(out))
			var side := mid + out * (far + walker.radius + .15)
			var along := Vector2(-out.y, out.x)
			var touched := false
			t = -reach - 1.0
			while t <= reach + 1.0 and not touched:
				touched = _touches(world, space, query, side + along * t, body)
				t += .2
			clear_of += 1
			if not touched:
				clear += 1
	world.process_mode = Node.PROCESS_MODE_DISABLED
	print("COAST_ROCKS_WALK %s hulls=%d blocked=%d/%d clear=%d/%d" % [PLACE, hulls, blocked, hulls, clear, clear_of])
	var ok := hulls > 0 and blocked == hulls and clear == clear_of
	if not ok:
		printerr("coast_rocks_preview: a solid at the cliff's ends does not follow its rock")
	return ok


## Whether the cliff's solids (JejuRocks.cliff_solids: the box over its
## middle and the cut ends' cells) follow its cut ends: every 30 cm along
## each cut, a walker standing on the drawn ground 15 cm off the rock's
## farthest point seaward within its reach (its radius either way along the
## face, its height up) never touches them, and one standing 30 cm into the
## rock does. Prints COAST_ROCKS_CLIFF_WALK jeju_rocks blocked=<n>/<n> clear=<n>/<n>.
func _cliff_walk(world) -> bool:
	var cuts: Array = world.get_script().get_script_constant_map().get('CLIFF_CUT', [])
	var solids: Array = world.cliff_solids
	world.process_mode = Node.PROCESS_MODE_INHERIT
	for i in 3:
		await physics_frame
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	var walker := CapsuleShape3D.new()
	walker.radius = .35
	walker.height = 1.7
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = walker
	var tried := 0
	var blocked := 0
	var clear := 0
	for k in mini(cuts.size(), 2):
		var cut: Array = cuts[k]
		var part: Node3D = world.get_node_or_null('JejuCliff%d' % k)
		if part == null:
			continue
		var mesh: MeshInstance3D = part.find_children('*', 'MeshInstance3D', true, false)[0]
		var points: PackedVector3Array = mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var xf := mesh.global_transform
		var u := float(cut[1]) + .15
		while u < 5.0:
			tried += 1
			var x := float(cut[0]) * u
			# Clear: off the farthest rock within the walker's reach.
			var front := _cliff_front(world, points, xf, x, -2.6, walker)
			if front < INF and not _touches_any(world, space, query, xf * Vector3(x, 0, front - walker.radius - .15), solids):
				clear += 1
			# Blocked: 30 cm into the rock straight ahead.
			var face := _cliff_front(world, points, xf, x, -2.6, null)
			if face < INF and _touches_any(world, space, query, xf * Vector3(x, 0, face + .3), solids):
				blocked += 1
			print("COAST_ROCKS_CLIFF_STEP %s u=%.2f front=%.2f face=%.2f" % [part.name, u, front, face])
			u += .3
	world.process_mode = Node.PROCESS_MODE_DISABLED
	print("COAST_ROCKS_CLIFF_WALK %s blocked=%d/%d clear=%d/%d" % [PLACE, blocked, tried, clear, tried])
	var ok := tried > 0 and blocked == tried and clear == tried
	if not ok:
		printerr("coast_rocks_preview: the cliff's solids do not follow its cut ends")
	return ok


## How far seaward (least z in the module's own space) the cliff's rock comes
## at x along its face, for a walker standing on the drawn ground just off it
## (from z, seaward of the face): within the walker's radius along the face
## and its height up, or along the line itself without a walker.
func _cliff_front(world, points: PackedVector3Array, xf: Transform3D, x: float, z: float, walker: CapsuleShape3D) -> float:
	var at := xf * Vector3(x, 0, z)
	var ground: float = world.drawn_height(at.x, at.z)
	var low: float = (xf.affine_inverse() * Vector3(at.x, ground, at.z)).y
	var reach := .1
	var high := low + 1.8
	if walker != null:
		reach = walker.radius + .05
	var front := INF
	for p in points:
		if absf(p.x - x) < reach and p.y > low and p.y < high:
			front = minf(front, p.z)
	return front


## Whether a walker standing on the drawn ground at at (its x, z) touches any
## of bodies.
func _touches_any(world, space: PhysicsDirectSpaceState3D, query: PhysicsShapeQueryParameters3D, at: Vector3, bodies: Array) -> bool:
	var ground: float = world.drawn_height(at.x, at.z)
	query.transform = Transform3D(Basis(), Vector3(at.x, ground + .9, at.z))
	for found in space.intersect_shape(query, 32):
		if bodies.has(found.collider):
			return true
	return false


## Whether a walker standing on the drawn ground at at (x, z) touches body.
func _touches(world, space: PhysicsDirectSpaceState3D, query: PhysicsShapeQueryParameters3D, at: Vector2, body: StaticBody3D) -> bool:
	var ground: float = world.drawn_height(at.x, at.y)
	query.transform = Transform3D(Basis(), Vector3(at.x, ground + .9, at.y))
	for found in space.intersect_shape(query, 32):
		if found.collider == body:
			return true
	return false


## Builds Jeju again with one kit piece made to fail to load (FALLBACK_DROP,
## one of the cliff's end rocks, after others have loaded): no kit piece may
## stand, and every loose coast rock the kit would have taken away must be
## laid as before (shore_rocks, all of them from the first build).
func _fallback(shore_rocks: int, draw: bool) -> bool:
	var world = MapCatalog.create(PLACE)
	world.coast_kit_drop = FALLBACK_DROP
	root.add_child(world)
	if not draw:
		for view: SubViewport in world.find_children("*", "SubViewport", true, false):
			view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	await process_frame
	world.process_mode = Node.PROCESS_MODE_DISABLED
	var kit: int = world.get_tree().get_nodes_in_group(&'coast_kit').size()
	var ends: int = world.get_tree().get_nodes_in_group(&'coast_kit_ends').size()
	var left: int = world.coast_rocks_left
	var laid: int = world.coast_rocks_laid
	var rims: bool = world._kit_rims.is_empty() and world._cliff_face.is_empty()
	root.remove_child(world)
	world.free()
	await process_frame
	print("COAST_ROCKS_FALLBACK %s drop=%s kit=%d ends=%d left=%d laid=%d/%d" % [PLACE, FALLBACK_DROP, kit, ends, left, laid, shore_rocks])
	var ok := kit == 0 and ends == 0 and left == 0 and laid == shore_rocks and rims
	if not ok:
		printerr("coast_rocks_preview: with a kit piece failing to load, the old shore is not left as it was")
	return ok


## Whether casts are refused on the kit's rock and not on the water round it.
func _cast(world) -> bool:
	var target: bool = world.cast_blocked(CAST_REFUSED)
	var control: bool = world.cast_blocked(CAST_OPEN)
	var inside := 0
	var inside_of := 0
	var open := 0
	var open_of := 0
	var cliff: Vector3 = _cliff(world)
	var turn := Basis(Vector3.UP, cliff.y)
	var face := Vector3(cliff.x, 0, cliff.z)
	var line: PackedFloat32Array = world._cliff_face
	for bin in line.size():
		if line[bin] == 0.0:
			continue  # the cliff stands on land there
		var x := -10.0 + bin * .5 + .25
		inside_of += 1
		open_of += 1
		if world.cast_blocked(face + turn * Vector3(x, 0, line[bin] + .25)):
			inside += 1
		if not world._kit_blocks(face + turn * Vector3(x, 0, line[bin] - .75)):
			open += 1
	var west := ""
	var west_ok := true
	var rocks: Array[Node3D] = []
	for piece: Node3D in world.get_tree().get_nodes_in_group(&'coast_kit') + world.get_tree().get_nodes_in_group(&'coast_kit_ends'):
		if not piece.name.begins_with('JejuCliff'):
			rocks.append(piece)
	var all := PackedVector2Array()
	var cuts := []
	for piece in rocks:
		var cut := _outline(piece)
		cuts.append(cut)
		all.append_array(cut)
	for k in rocks.size():
		var cut: PackedVector2Array = cuts[k]
		if cut.is_empty():
			continue  # the water does not reach it
		var low := Vector2(INF, INF)
		var high := Vector2(-INF, -INF)
		for i in range(0, cut.size(), 3):
			for e in 2:
				var q: Vector2 = cut[i + e]
				low = Vector2(minf(low.x, q.x), minf(low.y, q.y))
				high = Vector2(maxf(high.x, q.x), maxf(high.y, q.y))
		low -= Vector2.ONE
		high += Vector2.ONE
		var p := low
		while p.y <= high.y:
			p.x = low.x
			while p.x <= high.x:
				var at := Vector3(p.x, 0, p.y)
				var l := turn.inverse() * (at - face)
				# The cliff itself is judged along its water line above.
				var on_cliff := absf(l.x) < 10.0 and l.z > -3.0 and l.z < 5.0
				if not on_cliff and _edge_gap(p, all) > .05:
					if _rock(p, all):
						inside_of += 1
						if world.cast_blocked(at):
							inside += 1
					else:
						open_of += 1
						if not world._kit_blocks(at):
							open += 1
				p.x += .25
			p.y += .25
		if rocks[k].name == 'JejuStack0':
			var rock := _rock(Vector2(WEST_INSIDE.x, WEST_INSIDE.z), cut)
			var water := not _rock(Vector2(WEST_OPEN.x, WEST_OPEN.z), cut)
			var refused: bool = world.cast_blocked(WEST_INSIDE)
			var allowed: bool = not world.cast_blocked(WEST_OPEN)
			west = "inside=%s control=%s rock=%s water=%s" % ["refused" if refused else "open",
				"open" if allowed else "refused", "yes" if rock else "no", "yes" if water else "no"]
			if not (rock and water and refused and allowed):
				printerr("coast_rocks_preview: Dots' west stack pair is wrong: ", west)
				west_ok = false
	print("COAST_ROCKS_WEST %s %s" % [PLACE, west])
	if west.is_empty():
		printerr("coast_rocks_preview: no west stack (JejuStack0)")
		west_ok = false
	print("COAST_ROCKS_CAST %s target=%s control=%s inside=%d/%d open=%d/%d" % [PLACE,
		"refused" if target else "open", "refused" if control else "open", inside, inside_of, open, open_of])
	var ok := west_ok and target and not control and inside == inside_of and open == open_of and inside_of > 0
	if not ok:
		printerr("coast_rocks_preview: a cast lands on the coast kit's rock, or open water round it is refused")
	return ok


## The map's CLIFF: the middle of the face (x, z) and its turn (y).
func _cliff(world) -> Vector3:
	return world.get_script().get_script_constant_map()['CLIFF']


## Where the water's surface (y 0) cuts a piece, worked out here and not by the
## map: three entries per cut triangle, its two points (x, z) and, in the
## third's x, which way (+1 toward +z, -1 toward -z) the rock's face there
## looks (the triangle's own face, turned the way its smooth normals point).
func _outline(piece: Node3D) -> PackedVector2Array:
	var cut := PackedVector2Array()
	for mesh: MeshInstance3D in piece.find_children('*', 'MeshInstance3D', true, false):
		var xf := mesh.global_transform
		for surface in mesh.mesh.get_surface_count():
			var arrays := mesh.mesh.surface_get_arrays(surface)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var order := PackedInt32Array()
			if arrays[Mesh.ARRAY_INDEX] != null:
				order = arrays[Mesh.ARRAY_INDEX]
			var count := order.size() if not order.is_empty() else points.size()
			for t in range(0, count - 2, 3):
				var corner: Array[Vector3] = []
				var smooth := Vector3.ZERO
				for e in 3:
					var v: int = order[t + e] if not order.is_empty() else t + e
					corner.append(xf * points[v])
					smooth += xf.basis * normals[v]
				var flat := (corner[1] - corner[0]).cross(corner[2] - corner[0])
				if flat.dot(smooth) < 0.0:
					flat = -flat
				var ends := PackedVector2Array()
				for e in 3:
					var a := corner[e]
					var b := corner[(e + 1) % 3]
					if a.y * b.y < 0.0:
						var q := a.lerp(b, -a.y / (b.y - a.y))
						ends.append(Vector2(q.x, q.z))
				if ends.size() == 2:
					cut.append_array(ends)
					cut.append(Vector2(signf(flat.z), 0))
	return cut


## Whether p is rock in an outline from _outline: walking from p toward +z,
## each edge crossed on the way out of the rock counts +1 and on the way in -1.
func _rock(p: Vector2, cut: PackedVector2Array) -> bool:
	var turns := 0.0
	for i in range(0, cut.size(), 3):
		var a := cut[i]
		var b := cut[i + 1]
		if (a.x - p.x) * (b.x - p.x) < 0.0 and a.y + (p.x - a.x) / (b.x - a.x) * (b.y - a.y) > p.y:
			turns += cut[i + 2].x
	return turns > 0.0


## How far p is from the nearest edge of an outline from _outline.
func _edge_gap(p: Vector2, cut: PackedVector2Array) -> float:
	var gap := INF
	for i in range(0, cut.size(), 3):
		gap = minf(gap, p.distance_to(Geometry2D.get_closest_point_to_segment(p, cut[i], cut[i + 1])))
	return gap


## One cell per piece, seen from the sea 28 m off it, and the spawn view.
func _draw(world, pieces: Array[Node], path: String) -> bool:
	var camera := Camera3D.new()
	camera.fov = 60.0
	world.add_child(camera)
	camera.current = true
	var views: Array = []
	var spawn: Dictionary = world.spawn()
	views.append([spawn.position + Vector3.UP * 1.6, spawn.position + Vector3.UP * 1.6 + Basis(Vector3.UP, float(spawn.yaw)) * Vector3(0, -.16, -1)])
	for piece: Node3D in pieces:
		var out := Basis(Vector3.UP, piece.rotation.y) * Vector3.FORWARD
		if piece.name.begins_with('JejuStack'):
			out = Vector3(piece.position.x * .02, 0, -1).normalized()
		var target := Vector3(piece.position.x, 2.5, piece.position.z)
		views.append([target + out * 28.0 + Vector3(-out.z, 0, out.x) * 8.0 + Vector3.UP * 3.0, target])
	var sheet := Image.create(CELL.x * 2, CELL.y * ceili(views.size() / 2.0), false, Image.FORMAT_RGBA8)
	for k in views.size():
		camera.look_at_from_position(views[k][0], views[k][1])
		world.reflect_lake(camera)
		for i in 6:
			await RenderingServer.frame_post_draw
		var shot := root.get_texture().get_image()
		shot.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(shot, Rect2i(Vector2i.ZERO, CELL), Vector2i((k % 2) * CELL.x, floori(k / 2.0) * CELL.y))
	return sheet.save_png(path) == OK
