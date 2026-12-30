extends "res://tools/CheckedTree.gd"
## CI: (?m)^NEGRO_WALK_TRIAL checks=\d+, failures=0$
## A real Walker goes from the dock to the veranda, down the steps to the sand,
## to the great kapok and all the way back without one jump. The gangway's treads
## once stood over each other and its edge over the sand: who stepped off could
## not come back, and nobody got up to the house.
const DT := 1.0 / 60.0
var map: Node3D
var man
var checks := 0
var failures := 0


func _initialize() -> void: run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr('FAILED: %s (stands at %s)' % [what, man.position])


func hold(down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = KEY_W
	e.keycode = KEY_W
	e.pressed = down
	Input.parse_input_event(e)


## Walks straight at the place; true when he comes within half a metre.
func go(to: Vector3, most := 900) -> bool:
	hold(true)
	for i in most:
		var d := Vector2(to.x - man.position.x, to.z - man.position.z)
		if d.length() < .5:
			hold(false)
			return true
		man.rotation.y = atan2(-d.x, -d.y)
		await physics_frame
		man.step(DT, true)
	hold(false)
	return false


func path(t: float) -> Vector3:
	var p: Vector2 = load('res://maps/photoreal/IgapoTrees.gd').trail(map, t)
	return Vector3(p.x, 0, p.y)


## Every ucuuba stands with all its plank roots in the ground, off the path, and
## its solid stems run up inside its bark.
func planks(trees) -> void:
	var stood := 0
	var loose := 0
	var nearest := INF
	var set_out: Array = map.get_meta(&'ucuuba', [[], []])
	for i in set_out[0].size():
		var t: Transform3D = set_out[0][i]
		stood += 1
		for root: Vector3 in trees.UCUUBA_ROOTS[int(set_out[1][i])]:
			# The upper edge of the root's end, not its foot: none of it shows.
			var tip := t * Vector3(root.x, .03, root.z)
			if tip.y > map.drawn_height(tip.x, tip.z) + .01: loose += 1
			nearest = minf(nearest, trees.off_trail(map, tip.x, tip.z))
	print('ucuuba stood=%d loose=%d, the nearest root %.2f m off the path' % [stood, loose, nearest])
	check(stood > 60, 'the wood has its ucuuba: %d' % stood)
	check(loose == 0, '%d plank roots end in the air' % loose)
	check(nearest >= 1.0, 'a ucuuba root reaches to %.2f m of the path' % nearest)
	var palms: Array = map.get_meta(&'jara', [[], []])
	var low := 0
	for t: Transform3D in palms[0]:
		if absf(t.origin.y - map.drawn_height(t.origin.x, t.origin.z)) > .03 or trees.off_trail(map, t.origin.x, t.origin.z) < 1.6: low += 1
	print('jara stood=%d' % palms[0].size())
	check(palms[0].size() > 80, 'the shade has its jara palms: %d' % palms[0].size())
	check(low == 0, '%d jara palms off the ground or on the path' % low)
	for form in 3:
		var mesh: ArrayMesh = trees._meshes('ucuuba', trees.SPECIES.ucuuba.forms[form])[0]
		for stem: Array in trees.UCUUBA_STEMS[form]:
			var seen := 0
			var off := 0.0
			for s in mesh.get_surface_count():
				if not String(mesh.surface_get_material(s).resource_name).begins_with('Bark'): continue
				for v in mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
					if v.y < 1.7 or v.y > 2.7: continue
					var f: float = (v.y - .3) / 1.9
					var far := Vector2(v.x - lerpf(stem[0].x, stem[0].z, f), v.z - lerpf(stem[0].y, stem[0].w, f)).length()
					if far > .55: continue
					seen += 1
					off = maxf(off, absf(far - stem[1]))
			check(seen > 6 and off < .14, 'ucuuba %d: bark %.2f m from the solid (%d points)' % [form, off, seen])


## Nobody walks through a tree: straight at the ten stems nearest the path's
## middle, he stops at the bark.
func stems() -> void:
	var body := map.get_node_or_null('IgapoBoles')
	check(body != null and body.get_child_count() > 100, 'the trees are solid')
	if body == null: return
	# The solid stands where the drawn bark is, at the shin, the chest and overhead.
	var trees = load('res://maps/photoreal/IgapoTrees.gd')
	for id: String in ['jacareuba', 'jauari']:
		for form in trees.SPECIES[id].forms.size():
			var mesh: ArrayMesh = trees._meshes(id, trees.SPECIES[id].forms[form])[0]
			var bark := PackedVector3Array() # three to a face
			for s in mesh.get_surface_count():
				if not String(mesh.surface_get_material(s).resource_name).begins_with('Bark'): continue
				var parts := mesh.surface_get_arrays(s)
				for v: int in parts[Mesh.ARRAY_INDEX]: bark.append(parts[Mesh.ARRAY_VERTEX][v])
			var lean: Vector4 = trees.LEANS[id][form]
			for y: float in [.3, 1.2, 2.2]:
				# The middle of the cut through it at that height. The median of the
				# points near it lies on one side of a stem of six.
				var f := (y - .3) / 1.9
				var at := Vector2(lerpf(lean.x, lean.z, f), lerpf(lean.y, lean.w, f))
				var cut := Rect2()
				for v in bark.size():
					var a := bark[v]
					var b := bark[v + 1 if v % 3 < 2 else v - 2]
					if (a.y < y) == (b.y < y): continue
					var on := a.lerp(b, (y - a.y) / (b.y - a.y))
					cut = cut.expand(Vector2(on.x, on.z)) if cut.has_area() or cut.position != Vector2.ZERO else Rect2(on.x, on.z, 0, 0)
				if cut.size == Vector2.ZERO: continue
				var off := cut.get_center().distance_to(at)
				check(off < .10, '%s %d: the solid is %.2f m off the stem at %.1f m' % [id, form, off, y])
	var middle := path(.5)
	planks(trees)
	var near := body.get_children().filter(func(n): return n.shape is CylinderShape3D)
	near.sort_custom(func(a, b): return Vector2(a.position.x - middle.x, a.position.z - middle.z).length() < Vector2(b.position.x - middle.x, b.position.z - middle.z).length())
	var back: Vector3 = man.position
	for i in 10:
		var stem: Vector3 = near[i].position
		var from := (middle - stem) * Vector3(1, 0, 1)
		from = from.normalized() * minf(from.length(), 1.6)
		man.position = Vector3(stem.x + from.x, map.drawn_height(stem.x + from.x, stem.z + from.z) + .05, stem.z + from.z)
		for k in 10:
			await physics_frame
			man.step(DT, true)
		var closest := 9.0
		hold(true)
		for k in 90:
			var d := Vector2(stem.x - man.position.x, stem.z - man.position.z)
			closest = minf(closest, d.length())
			man.rotation.y = atan2(-d.x, -d.y)
			await physics_frame
			man.step(DT, true)
		hold(false)
		check(closest > near[i].shape.radius, 'stopped by the stem %d, closest %.2f' % [i, closest])
	await over_roots(trees, middle)
	man.position = back


## How far down from the middle of this solid the ground is.
func above(piece: CollisionShape3D) -> float:
	return clampf((piece.position.y - map.drawn_height(piece.position.x, piece.position.z)) / piece.transform.basis.y.normalized().y, 0.0, 1.7)


## No stem stands inside another. Asked of the solid stems, not of the rule that
## set them out. The two of one tree do meet, at its root.
func apart() -> void:
	var body: Node = map.get_node_or_null('IgapoBoles')
	var stood := []
	if body:
		for piece in body.get_children():
			if piece is CollisionShape3D and piece.shape is CylinderShape3D: stood.append(piece)
	var inside := 0
	for i in stood.size():
		var a: CollisionShape3D = stood[i]
		# From the ground to 2.2 m, where the solid follows the wood: it runs on
		# into the ground, where roots may cross, and straight on overhead.
		var up_a := a.transform.basis.y.normalized()
		for j in i:
			var b: CollisionShape3D = stood[j]
			if a.position.distance_to(b.position) > 4.0 or a.get_meta(&'tree') == b.get_meta(&'tree'): continue
			var up_b := b.transform.basis.y.normalized()
			var near := Geometry3D.get_closest_points_between_segments(a.position - up_a * above(a), a.position + up_a, b.position - up_b * above(b), b.position + up_b)
			if near[0].distance_to(near[1]) >= a.shape.radius + b.shape.radius: continue
			inside += 1
			print('  a stem of %.2f m on %s in one of %.2f m on %s' % [a.shape.radius, a.get_meta(&'tree'), b.shape.radius, b.get_meta(&'tree')])
	print('stems=%d, through each other=%d' % [stood.size(), inside])
	check(stood.size() > 100 and inside == 0, 'no stem stands inside another (%d)' % inside)


## Nor over a ucuuba's plank root: walked at from the side, a third and three
## fifths of the way out, he comes up against it and does not reach its far side.
func over_roots(trees, middle: Vector3) -> void:
	var set_out: Array = map.get_meta(&'ucuuba', [[], []])
	var order := range(set_out[0].size())
	order.sort_custom(func(a, b): return (set_out[0][a].origin - middle).length() < (set_out[0][b].origin - middle).length())
	var met := 0
	var passed := 0
	var shares := []
	for i: int in order.slice(0, 8):
		var t: Transform3D = set_out[0][i]
		for root: Vector3 in trees.UCUUBA_ROOTS[int(set_out[1][i])]:
			var out := (t.basis * Vector3(root.x, 0, root.z)) * Vector3(1, 0, 1)
			for part: float in [.35, .60]:
				var mid := t.origin + out * part
				var side := out.normalized().cross(Vector3.UP)
				var from := mid + side * 1.3
				man.position = Vector3(from.x, map.drawn_height(from.x, from.z) + .05, from.z)
				man.rotation.y = atan2(side.x, side.z)
				for k in 10:
					await physics_frame
					man.step(DT, true)
				var nearest := 9.0
				var across := 0
				hold(true)
				for k in 80:
					var off: float = (man.position - mid).dot(side)
					nearest = minf(nearest, off)
					# Round its end is a way past, and a step over where the slope leaves
					# less than a step of it showing; across it where it stands higher is not.
					if off < 0.0:
						var share: float = (man.position - t.origin).dot(out) / out.length_squared()
						var top: float = trees.plank_top(root.y, share)
						var at: Vector3 = t.origin + out * share
						var shows: float = at.y + top * t.basis.get_scale().y - map.drawn_height(at.x, at.z)
						if share > .1 and share < .94 and shows > man.STEP_UP + .03: across += 1
						shares.append('%.2f:%.2f' % [share, shows])
						break
					await physics_frame
					man.step(DT, true)
				hold(false)
				# Another tree in the way: that one says nothing.
				if nearest > .8: continue
				met += 1
				passed += across
	print('roots met=%d passed=%d, went by at %s' % [met, passed, shares])
	check(met > 5, 'he walked up to %d plank roots' % met)
	check(passed == 0, 'he walked through %d plank roots' % passed)


func run() -> void:
	# Four times as fast by the clock and the same sixtieth to every step: the
	# whole walk took 156 of the gate's 180 seconds.
	Engine.physics_ticks_per_second = 240
	Engine.max_physics_steps_per_frame = 32
	Engine.time_scale = 4.0
	map = load('res://maps/MapCatalog.gd').create('amazon_blackwater')
	map.scanned = true # the photoreal wood, whose trees are solid
	root.add_child(map)
	man = load('res://Walker.gd').new()
	root.add_child(man)
	man.bound = map.walk_radius
	man.wade = map.wade
	man.position = map.spawn().position
	for i in 30:
		await physics_frame
		man.step(DT, true)
	check(await go(Vector3(0, 0, 31.8)), 'from the dock up the gangway to the veranda')
	check(absf(man.position.y - map.FLOOR_Y) < .06, 'stands on the veranda')
	var steps := map.get_node_or_null('Negro_bank_steps') as Node3D
	check(steps != null, 'the gangway has steps to the sand')
	if steps != null:
		var z := steps.position.z
		for lane: float in [0.0, -.33, .33]:
			check(await go(Vector3(0, 0, z + lane)), 'to the head of the steps, lane %.2f' % lane)
			check(await go(Vector3(-4.2, 0, z + lane)), 'down the steps, lane %.2f' % lane)
			check(absf(man.position.y - map.drawn_height(man.position.x, man.position.z)) < .12, 'stands on the sand, lane %.2f' % lane)
			check(await go(Vector3(-.2, 0, z + lane)), 'up the steps, lane %.2f' % lane)
			check(man.position.y > steps.position.y - .2, 'stands on the gangway, lane %.2f' % lane)
		check(await go(Vector3(0, 0, z)) and await go(Vector3(-4.2, 0, z)), 'down again')
		var there := true
		for i in range(1, 9): there = there and await go(path(i / 8.0))
		check(there, 'along the path to the kapok')
		there = true
		for i in range(7, -1, -1): there = there and await go(path(i / 8.0))
		check(there and await go(Vector3(-4.2, 0, z)), 'back along the path to the steps')
		await stems()
		apart()
		check(await go(Vector3(-4.2, 0, z)), 'to the steps again')
		check(await go(Vector3(0, 0, z)), 'up on the gangway')
	check(await go(Vector3(0, 0, 14.0), 1500), 'back on the dock')
	# The third flock is no bird of this river; the weather may not bring it back.
	map.hear('day', 'clear')
	check(map._flocks[2].node.multimesh.visible_instance_count == 0, 'the unknown flock stays away on a clear day')
	print('NEGRO_WALK_TRIAL checks=%d, failures=%d' % [checks, failures])
	quit(1 if failures else 0)
