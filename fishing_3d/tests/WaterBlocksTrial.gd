extends "res://tools/CheckedTree.gd"
## CI: (?m)^WATER_BLOCKS_TRIAL: [1-9]\d* checks, 0 failures$
## What is drawn through the water meets what stands in it (WaterBlocks): the
## line lies over a stone or round it and never through, a lure climbs one and
## goes round another, weed and water stop nothing, and a lure is caught fast
## very seldom and always comes free.
const Blocks := preload("res://maps/WaterBlocks.gd")
const Spinning := preload("res://scripts/fishing/Spinning.gd")
const ROCK := preload("res://assets/photoreal/mossy_rock_diff.webp")
const WORLD := """extends Node3D
var blocks
func height(x, _z): return -3.0
func spawn(): return {"position": Vector3(0, 1, 12)}
"""

var checks := 0
var failures := 0
var world: Node3D
var stones


func _initialize() -> void: run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("WATER_BLOCKS_FAIL: ", what)


func rocks(places: Array, clear := false) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ROCK
	if clear: mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	for one: Array in places:
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.material_override = mat
		node.transform = Transform3D(Basis.from_scale(one[1]), one[0])
		world.add_child(node)


## CPU-only scan with both exact metadata encodings and deliberately
## missing/malformed metadata. Unresolved work must not fabricate a solid.
func check_batch_poses(world_script: GDScript) -> void:
	var array_pose := Transform3D(Basis.IDENTITY, Vector3(2, -1, 8))
	var packed_pose := Transform3D(Basis.IDENTITY, Vector3(-2, -1, 8))
	var native_pose := Transform3D(Basis.IDENTITY, Vector3(0, -1, 8))
	var cases := {
		"absent": null,
		"array": [array_pose],
		"packed": PackedFloat32Array([1, 0, 0, -2, 0, 1, 0, -1, 0, 0, 1, 8, 0, 0, 0, 0]),
		"wrong type": true,
		"short": [],
		"extra": [array_pose, packed_pose],
		"truncated packed": PackedFloat32Array([1, 0, 0]),
		"wrong pose": [true],
	}
	for kind: String in cases:
		var field: Node3D = world_script.new()
		root.add_child(field)
		var batch := MultiMeshInstance3D.new()
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = ROCK
		batch.material_override = mat
		var layout := MultiMesh.new()
		layout.transform_format = MultiMesh.TRANSFORM_3D
		layout.mesh = SphereMesh.new()
		layout.instance_count = 1
		layout.set_instance_transform(0, native_pose)
		batch.multimesh = layout
		if kind != "absent": Blocks.laid(batch, cases[kind])
		field.add_child(batch)
		var scan := Blocks.new()
		field.add_child(scan)
		scan.gather(field)
		check(scan._unread.size() == 1, "%s batch enters the water-block scan" % kind)
		scan._read_on(Blocks.FOREVER)
		check(scan._unread.is_empty(), "%s batch is consumed" % kind)
		var valid := kind in ["array", "packed"]
		var expected := array_pose if kind == "array" else packed_pose
		check(scan._queue.size() == 1 and scan._queue[0][1] == expected if valid else scan._queue.is_empty(),
			"%s batch uses exact recorded poses or no invented solid: %s" % [kind, scan._queue])
		scan.finish()
		check(scan.ready_all == valid and scan.unresolved_cpu == int(not valid) and scan.count == int(valid) and not scan.is_processing(),
			"%s known work finishes and unresolved coverage is explicit" % kind)
		field.free()


## Engine 4.8 triangle-list entry count is exact even with repeated
## indices/degenerate faces. Unsupported strip and primitive paths must
## still call the original get_faces predicate, never approximate it.
func face_mesh(n:int,indexed:bool,degenerate:=false,primitive:=Mesh.PRIMITIVE_TRIANGLES)->ArrayMesh:
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	var vertices:=PackedVector3Array([Vector3.ZERO,Vector3.RIGHT,Vector3.BACK])
	if indexed:
		var indices:=PackedInt32Array()
		indices.resize(n)
		for i in n:indices[i]=0 if degenerate else i%3
		arrays[Mesh.ARRAY_INDEX]=indices
	else:
		vertices.resize(n)
		for i in n:vertices[i]=[Vector3.ZERO,Vector3.RIGHT,Vector3.BACK][i%3]
	arrays[Mesh.ARRAY_VERTEX]=vertices
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(primitive,arrays)
	return mesh


func check_face_preflight()->void:
	var limit:=Blocks.MOST_FACES*3
	for indexed:bool in [true,false]:
		for extra:int in [0,3]:
			var mesh:=face_mesh(limit+extra,indexed)
			var actual:=mesh.get_faces().size()
			check(actual==limit+extra and Blocks._oversized_whole(mesh)==(actual>limit),"face preflight exact at limit, indexed=%s extra=%d faces=%d"%[indexed,extra,actual])
	var degenerate:=face_mesh(limit+3,true,true)
	check(degenerate.get_faces().size()==limit+3 and Blocks._oversized_whole(degenerate),"degenerate faces still count exactly")
	var strip:=face_mesh(5,true,false,Mesh.PRIMITIVE_TRIANGLE_STRIP)
	check(strip.get_faces().size()==9 and not Blocks._oversized_whole(strip),"unsupported triangle strip falls back to actual face predicate")
	# Dense production TidalMud grids are generated PlaneMeshes, not
	# ArrayMeshes. Verify exact native face counts at and beyond the limit.
	for cells:Vector2i in [Vector2i(120,100),Vector2i(121,100),Vector2i(256,256),Vector2i(288,288),Vector2i(384,384),Vector2i(434,434),Vector2i(512,512)]:
		var plane:=PlaneMesh.new()
		plane.subdivide_width=cells.x-1
		plane.subdivide_depth=cells.y-1
		var faces:=plane.get_faces().size()
		check(faces==cells.x*cells.y*6 and Blocks._oversized_whole(plane)==(faces>limit),"PlaneMesh exact grid %s faces=%d"%[cells,faces])
	check(not Blocks._oversized_whole(BoxMesh.new()),"other PrimitiveMesh falls back to actual face predicate")


## Direct native oracle for both old collider preparation paths. Two surfaces
## cross a non-trivial global stride; whole faces cross the 192-vertex slice,
## wet/dry boundary and winding test under nonuniform/mirrored transforms.
class ShapeReceipt:
	extends "res://maps/WaterBlocks.gd"
	var received: Array[Shape3D] = []
	var received_faces := PackedVector3Array()
	func _set_whole_shape(faces: PackedVector3Array) -> Shape3D:
		received_faces = faces
		return super._set_whole_shape(faces)
	func _attach_shape(one: Array, shape: Shape3D) -> void:
		received.append(shape)
		super._attach_shape(one, shape)


func check_sliced_shapes(world_script: GDScript) -> void:
	var field: Node3D = world_script.new()
	root.add_child(field)
	var scan := ShapeReceipt.new()
	field.add_child(scan)
	scan.gather(field)
	scan.set_process(false)
	var arrays_all := PackedVector3Array()
	var multi := ArrayMesh.new()
	for size: int in [993, 1272]:
		var vertices := PackedVector3Array()
		for i in size:
			vertices.append(Vector3(sin(i*.731)*2.1, cos(i*.217)*1.7, sin(i*.137)*2.3))
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		multi.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		arrays_all.append_array(vertices)
	var expected_hull := PackedVector3Array()
	var stride := maxi(1, arrays_all.size()/Blocks.READ)
	for way in scan._ways:
		var best := -INF
		var at := Vector3.ZERO
		for i in range(0, arrays_all.size(), stride):
			var d := way.dot(arrays_all[i])
			if d > best:
				best = d
				at = arrays_all[i]
		if not expected_hull.has(at): expected_hull.append(at)
	var how := Transform3D(Basis.from_euler(Vector3(.24,-.38,.12)).scaled(Vector3(-1.2,.7,1.5)), Vector3(11,-.4,8))
	var row: Array = [multi, how, false]
	var hull_turns := 0
	while not scan._make_step(row, Time.get_ticks_usec()+100):
		hull_turns += 1
		if hull_turns > 20000: break
	check(scan.received.size()==1 and scan.received[0] is ConvexPolygonShape3D and scan.received[0].points.to_byte_array()==(how*expected_hull).to_byte_array(), "multi-surface global stride and convex points exactly match old concatenation")
	var plane := PlaneMesh.new()
	plane.size = Vector2(11,9)
	plane.subdivide_width = 118
	plane.subdivide_depth = 99
	for t: Transform3D in [how, Transform3D(Basis.from_euler(Vector3(-.48,.3,.51)).scaled(Vector3(1.1,1.3,.9)), Vector3(-5,2,7))]:
		var full: PackedVector3Array = t * plane.get_faces()
		var wet := PackedVector3Array()
		for i in range(0, full.size(), 3):
			if minf(full[i].y,minf(full[i+1].y,full[i+2].y))<3.0:
				wet.append_array([full[i],full[i+1],full[i+2]])
		var box := t * plane.get_aabb()
		var high := box.end.y - box.size.y*.35
		var up := 0.0
		for i in range(0, wet.size(), 3):
			if (wet[i].y + wet[i+1].y + wet[i+2].y)/3.0>minf(high,2.0):
				up+=(wet[i+2]-wet[i]).cross(wet[i+1]-wet[i]).y
		if up<0.0:
			for i in range(0, wet.size(), 3):
				var other := wet[i+1]
				wet[i+1]=wet[i+2]
				wet[i+2]=other
		var old_shape := ConcavePolygonShape3D.new()
		old_shape.set_faces(wet)
		var previous := scan.received.size()
		var one: Array = [plane,t,true]
		var turns := 0
		while not scan._make_step(one, Time.get_ticks_usec()+100):
			turns+=1
			if turns > 20000: break
		check(turns>1 and turns<=20000 and scan.received.size()==previous+1 and scan.received[-1] is ConcavePolygonShape3D and scan.received_faces.to_byte_array()==wet.to_byte_array() and scan.received[-1].get_faces().to_byte_array()==old_shape.get_faces().to_byte_array(), "chunked native transform, wet faces, winding and attached shape byte-exact, turns=%d" % turns)
	check(scan.count==3, "only three finished shapes registered")
	var pending: Array = [plane, how, true]
	var interrupted := false
	var face_count := plane.get_faces().size()
	for i in 1000:
		if scan._make_step(pending,Time.get_ticks_usec()+100): break
		if scan._build_phase==&"wet" and scan._build_index>0 and scan._build_index<face_count:
			interrupted=true
			break
	check(interrupted and scan.count==3, "mid-face slice did not publish partial collision")
	scan.near(Vector3(20,1,12))
	scan.set_process(false)
	check(scan._build_phase==&"" and scan._build_index==0 and scan._build_faces.is_empty() and scan._build_wet.is_empty() and scan.count==3, "recenter drops partial face work")
	field.free()

## No part of the way from one end to the other lies inside a stone.
func clear_of_stone(path: PackedVector3Array) -> bool:
	for i in path.size() - 1:
		var hit: Dictionary = stones._hit(path[i], path[i + 1], Blocks.LAYER)
		if not hit.is_empty(): return false
	return true


func line(a: Vector3, b: Vector3) -> PackedVector3Array:
	return PackedVector3Array([a]) + stones.bends(a, b) + PackedVector3Array([b])


func run() -> void:
	var script := GDScript.new()
	script.source_code = WORLD
	script.reload()
	check_batch_poses(script)
	check_face_preflight()
	check_sliced_shapes(script)
	world = script.new()
	root.add_child(world)
	# One under the water, one that stands far out of it, and weed.
	rocks([[Vector3(0, -2.6, 0), Vector3(1.6, 1.4, 1.2)], [Vector3(8, -.5, 0), Vector3(1.3, 6.5, 1.3)], [Vector3(0, -40, 0), Vector3.ONE], [Vector3(0, -1, 300), Vector3.ONE]])
	rocks([[Vector3(-8, -1.5, 0), Vector3.ONE * 1.4]], true)
	stones = Blocks.new()
	world.add_child(stones)
	stones.gather(world)
	stones._read_on(stones.FOREVER)
	check(stones._queue.size() == 2, "only what is hard and near and in the water is taken: %d" % stones._queue.size())
	stones.finish()
	world.blocks = stones
	for i in 3: await physics_frame
	check(absf(stones.top(0, 0) + 1.2) < .12 and stones.stands(8, 0) and not stones.stands(0, 0) and not stones.stands(5, 0) and stones.top(-8, 0) == -INF, "each is where it looks: %.2f" % stones.top(0, 0))

	var tip := Vector3(0, 2.4, 10)
	check(stones.bends(tip, Vector3(-4, -1.0, -6)).is_empty(), "in open water the line is straight")
	var over := line(tip, Vector3(0, -2.8, -4))
	check(over.size() > 2 and clear_of_stone(over), "it lies over a sunken stone: %s" % over)
	var longer := 0.0
	for i in over.size() - 1: longer += over[i].distance_to(over[i + 1])
	check(longer < tip.distance_to(over[-1]) + 1.0, "and no longer than it must be")
	var around := line(Vector3(8, 2.4, 10), Vector3(8.2, -1.0, -5))
	check(around.size() > 2 and clear_of_stone(around), "it goes round one that stands out")
	check(around[1].x > 8.0, "on the nearer side")
	check(absf(around[1].y - lerpf(2.4, -1.0, .6)) < 1.2, "and not over the top of it")
	var straight := true
	for i in 60:
		var at := Vector3(8.2 + i * .05, -1.0, -5)
		straight = straight and clear_of_stone(line(Vector3(8, 2.4, 10), at))
	check(straight, "and so all the while what is on it swims clear")

	# A lure wound in over the first and past the second.
	for lane: float in [0.0, .2, 8.0, 8.4, 7.7]:
		var lure := Spinning.new()
		lure.dice.seed = 4
		lure.drop(Vector3(lane, 0, -7))
		var feet := Vector3(lane, 1, 12)
		for i in 60: lure.step(1.0 / 60.0, false, feet, world)
		var inside := 0
		var aside := 0.0
		var steps := 0
		while not lure.home and steps < 6000:
			lure.step(1.0 / 60.0, true, feet, world)
			steps += 1
			if lure.stuck: lure._tries = 0
			var top: float = stones.top(lure.at.x, lure.at.z)
			inside += int(lure.at.y < top - .06 or (lane > 5.0 and stones.stands(lure.at.x, lure.at.z)))
			aside = maxf(aside, absf(lure.at.x - lane))
		check(lure.home, "the lure comes home along %.1f" % lane)
		check(inside == 0, "and never through the stone: %d steps in it along %.1f" % [inside, lane])
		check(aside > .6 if lane > 5.0 else aside < .4, "%s: %.2f m aside" % ["round it" if lane > 5.0 else "over it", aside])

	# In a bay of standing rocks, open only to the sea, it is not left for good.
	rocks([[Vector3(20, -.5, 0), Vector3(1.0, 1.6, 1.0)], [Vector3(18.6, -.5, -1.2), Vector3(1.0, 1.6, 1.0)], [Vector3(21.4, -.5, -1.2), Vector3(1.0, 1.6, 1.0)]])
	var more := Blocks.new()
	world.add_child(more)
	more.gather(world)
	more.finish()
	world.blocks = more
	for i in 3: await physics_frame
	var shut := Spinning.new()
	shut.dice.seed = 4
	shut.drop(Vector3(20, 0, -5))
	var wound := 0
	var through := 0
	var rose := -9.0
	while not shut.home and wound < 4000:
		var was := shut.at
		shut.step(1.0 / 60.0, true, Vector3(20, 1, 12), world)
		# Now and then it holds in a crack until the line is eased: not asked here.
		if shut.stuck: shut._tries = 0
		wound += 1
		through += int(not more._hit(was, shut.at, Blocks.LAYER).is_empty() or more.inside(shut.at + Vector3.UP * .06))
		rose = maxf(rose, shut.at.y)
	check(shut.home, "a lure in a corner of the rocks still comes home: %d steps" % wound)
	check(through == 0 and rose > .5, "over them and not through: %d steps in them, %.2f m up" % [through, rose])
	# Walked away from with the reel turning in open water it is not lifted.
	var led := Spinning.new()
	led.drop(Vector3(-20, 0, 0))
	for i in 400: led.step(1.0 / 60.0, true, Vector3(-20, 1, 6.0 + i * .03), world)
	check(led.at.y < .1 and not led._climbing, "backing away lifts nothing")
	world.blocks = stones
	more.free()
	for i in 3: await physics_frame

	# A fish kept from under a stone's feet.
	var by: Vector3 = stones.aside(Vector3(8.1, -.3, 0), Vector3(8, 1, 12), Vector3.ZERO)
	check(by.length() > .5 and not stones.stands(8.1 + by.x, by.z), "a fish is led round")
	check(stones.aside(Vector3(3, -.3, 0), Vector3(3, 1, 12), Vector3.ZERO) == Vector3.ZERO, "and left be in open water")

	# The shortest of the ways, whichever is looked at first.
	var kept := {}
	var tight: PackedVector3Array = PackedVector3Array([Vector3(8.9, 2.4, 10)]) + stones.bends(Vector3(8.9, 2.4, 10), Vector3(8.9, -1.0, -5), kept) + PackedVector3Array([Vector3(8.9, -1.0, -5)])
	check(tight.size() > 2 and tight[1].x > 8.9 and clear_of_stone(tight), "the shorter side is taken: %s" % tight)
	# Two rods' lines at once, each by its own way.
	var other := {}
	var both := true
	for i in 40:
		for one: Array in [[Vector3(8.9, 2.4, 10), Vector3(8.9, -1.0, -5), kept], [Vector3(7.1, 2.4, 10), Vector3(7.1, -1.0, -5), other], [Vector3(-3, 2.4, 10), Vector3(-3, -1, -5), {}]]:
			var bent: PackedVector3Array = stones.bends(one[0], one[1], one[2])
			both = both and clear_of_stone(PackedVector3Array([one[0]]) + bent + PackedVector3Array([one[1]]))
	check(both and kept.way != other.way, "two lines keep each its own side: %s, %s" % [kept, other])

	# Where no way is clear the line ends at the stone and is not drawn through:
	# a wall wider than is looked for to either side, and higher than over the top.
	var wall := StaticBody3D.new()
	wall.collision_layer = Blocks.LAYER
	var slab := CollisionShape3D.new()
	slab.shape = BoxShape3D.new()
	slab.shape.size = Vector3(20, 17, 2)
	wall.add_child(slab)
	wall.position = Vector3(-60, 3.5, 0)
	world.add_child(wall)
	for i in 3: await physics_frame
	var shut_off := {}
	for i in 40:
		var bent: PackedVector3Array = stones.bends(Vector3(-60, 2.4, 10), Vector3(-60, -1, -5), shut_off)
		var whole := PackedVector3Array([Vector3(-60, 2.4, 10)]) + bent
		if not shut_off.has("stops"): whole.append(Vector3(-60, -1, -5))
		if not clear_of_stone(whole.slice(0, -1) + PackedVector3Array([whole[-1].move_toward(whole[-2], .01)])): shut_off.bad = true
	check(shut_off.has("stops") and not shut_off.has("bad"), "with no way past, it ends at the stone: %s" % shut_off)
	wall.free()
	for i in 3: await physics_frame
	stones.bends(Vector3(-60, 2.4, 10), Vector3(-60, -1, -5), shut_off)
	check(shut_off.is_empty(), "and is whole again when the way is")

	# A thing no thicker than a finger, a hand's breadth before the end: the line
	# is not let through it, however near the end or short it is.
	var thin := StaticBody3D.new()
	thin.collision_layer = Blocks.LAYER
	var plate := CollisionShape3D.new()
	plate.shape = BoxShape3D.new()
	plate.shape.size = Vector3(.02, 12, 12)
	thin.add_child(plate)
	thin.position = Vector3(-60.05, 1, 0)
	world.add_child(thin)
	for i in 3: await physics_frame
	for from: Vector3 in [Vector3(-70, 1, 0), Vector3(-60.3, 1, 0), Vector3(-60.2, 1.1, 0)]:
		var by_plate := {}
		var bent: PackedVector3Array = stones.bends(from, Vector3(-60, 1, 0), by_plate)
		var whole := PackedVector3Array([from]) + bent
		if not by_plate.has("stops"): whole.append(Vector3(-60, 1, 0))
		var crosses := false
		for k in whole.size() - 1: crosses = crosses or (whole[k].x < -60.061 and whole[k + 1].x > -60.039)
		check(not bent.is_empty() and not crosses, "nothing thin is gone through at the end: %s %s" % [whole, by_plate])
	check(not stones.clears(PackedVector3Array([Vector3(-61, 1, 0), Vector3(-60.5, 1, 0), Vector3(-60, 1, 0)])), "nor by the belly of it")
	check(stones.meets(Vector3(-60.4, 1, 0), Vector3(-60, 1, 0)) != Vector3.INF, "nor by one too short to hang")
	check(stones.bends(Vector3(-70, 1, 0), Vector3(-60.05, 1, 0), {}).is_empty(), "but it may end in it")
	# One open sheet of a cut mesh, seen from the front only: its far side is not its inside.
	var sheet := ConcavePolygonShape3D.new()
	sheet.set_faces(PackedVector3Array([Vector3(0, -1, -1), Vector3(0, 1, -1), Vector3(0, 1, 1), Vector3(0, -1, -1), Vector3(0, 1, 1), Vector3(0, -1, 1)]))
	plate.shape = sheet
	for turned: float in [0.0, PI]:
		thin.rotation.y = turned
		for i in 3: await physics_frame
		var ahead: Dictionary = stones._hit(Vector3(-70, 1, 0), Vector3(-60, 1, 0))
		if ahead.is_empty(): continue
		check(stones.meets(Vector3(-70, 1, 0), Vector3(-60, 1, 0)) != Vector3.INF, "nor through one open sheet, turned %.1f" % turned)
	thin.free()
	for i in 3: await physics_frame

	# Many stones of many sizes: no line through any, however it has to be laid.
	var dice := RandomNumberGenerator.new()
	dice.seed = 11
	var field := []
	for i in 40: field.append([Vector3(dice.randf_range(34, 56), dice.randf_range(-2.4, -.2), dice.randf_range(-8, 6)), Vector3(dice.randf_range(.4, 2.2), dice.randf_range(.4, 2.4), dice.randf_range(.4, 2.2))])
	rocks(field)
	var many := Blocks.new()
	world.add_child(many)
	many.gather(world)
	many.near(Vector3(45, 1, 12))
	many.finish()
	for i in 3: await physics_frame
	var cut := 0
	var laid := 0
	var worst := 0
	for i in 400:
		var a := Vector3(dice.randf_range(34, 56), 2.6, 11)
		var b := Vector3(dice.randf_range(34, 56), dice.randf_range(-2.2, -.05), dice.randf_range(-9, 4))
		if many.stands(b.x, b.z) or many.top(b.x, b.z) > b.y - .1: continue
		var bent: PackedVector3Array = many.bends(a, b, {})
		worst = maxi(worst, many._rays)
		laid += 1
		var drawn: PackedVector3Array = PackedVector3Array([a]) + bent + PackedVector3Array([b])
		var bad := false
		for k in drawn.size() - 1: bad = bad or not many._hit(drawn[k], drawn[k + 1].lerp(drawn[k], .0 if k < drawn.size() - 2 else .10 / maxf(.11, drawn[k].distance_to(drawn[k + 1]))), Blocks.LAYER).is_empty()
		cut += int(bad)
	check(laid > 150 and cut == 0, "none of %d lines among forty stones goes through one: %d" % [laid, cut])
	check(worst < 1000, "and none takes more than its share of looking: %d rays" % worst)
	# Lures among them, wherever they fall.
	world.blocks = many
	var bad_steps := 0
	var lost := 0
	for i in 30:
		var one := Spinning.new()
		one.dice.seed = i
		one.drop(Vector3(dice.randf_range(35, 55), 0, dice.randf_range(-11, -9)))
		var feet := Vector3(dice.randf_range(38, 52), 1, 13)
		var steps := 0
		while not one.home and steps < 5000:
			var was := one.at
			one.step(1.0 / 60.0, true, feet, world)
			one._tries = 0
			steps += 1
			bad_steps += int(many.inside(one.at + Vector3.UP * .06) or not many._hit(was, one.at, Blocks.LAYER).is_empty())
		lost += int(not one.home)
	check(bad_steps == 0 and lost == 0, "thirty lures come home through the field: %d steps in a stone, %d lost" % [bad_steps, lost])
	world.blocks = stones
	many.free()
	# What was too far off is there when the angler has walked to it.
	var walk := Blocks.new()
	world.add_child(walk)
	walk.gather(world)
	walk.finish()
	var before: int = walk.count
	walk.near(Vector3(0, 1, 280))
	walk.finish()
	for i in 3: await physics_frame
	check(walk.count == before + 1 and walk.top(0, 300) > -1.0, "a rock far off is there once one has gone to it: %d, %d" % [before, walk.count])
	walk.free()
	# A tree's trunk stands in the water, its crown stops nothing.
	var tree := MultiMeshInstance3D.new()
	tree.multimesh = MultiMesh.new()
	tree.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	tree.multimesh.mesh = SphereMesh.new()
	var poses := [Transform3D(Basis.from_scale(Vector3.ONE * 13.0), Vector3(-30, -3, 0))]
	tree.multimesh.instance_count = 1
	tree.multimesh.set_instance_transform(0, poses[0])
	Blocks.planted(tree, poses, .019)
	world.add_child(tree)
	var wood := Blocks.new()
	world.add_child(wood)
	wood.gather(world)
	wood.finish()
	for i in 3: await physics_frame
	check(wood.stands(-30, 0) and not wood.stands(-29.5, 0) and not wood.stands(-30, .5), "a drowned tree stands there as thick as its trunk")
	wood.free()
	for i in 3: await physics_frame

	# Caught fast: seldom, and it always comes free.
	var caught := 0
	var lure := Spinning.new()
	lure.dice.seed = 9
	for i in 20000:
		lure.winding = true
		lure.at = Vector3(0, -1.2, 0)
		lure.bed = 3.0
		lure._on_stone = false
		lure._meets(1.8)
		caught += int(lure.stuck)
		lure.stuck = false
	check(caught > 60 and caught < 260, "it sticks %.2f times in a hundred stones" % (caught / 200.0))
	lure.stuck = true
	lure._tries = 2
	lure._slack_for = 0.0
	var held := lure.at
	for i in 120: lure.step(1.0 / 60.0, true, Vector3(0, 1, 12), world)
	check(lure.stuck and lure.at == held and lure.load > .5, "wound at, it holds and the rod bends")
	for pull in 2:
		lure.pull(true)
		for i in 10: lure.step(1.0 / 60.0, false, Vector3(0, 1, 12), world)
		lure.pull(false)
		for i in 10: lure.step(1.0 / 60.0, false, Vector3(0, 1, 12), world)
	check(not lure.stuck, "two pulls free it")
	lure.stuck = true
	lure._tries = 2
	for i in 100: lure.step(1.0 / 60.0, false, Vector3(0, 1, 12), world, false, 1.0, true)
	check(not lure.stuck, "or slack line does")

	world.free()
	print("WATER_BLOCKS_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(mini(failures, 1))
