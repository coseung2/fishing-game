extends SceneTree
## Jeju's staged basalt masses, on the Forward+ branch as the game builds
## them. No long cliff or rectangular cast blocker. Checks physical ground
## contact, wet parameters, connected dry volumes, and a conservative proof
## that the new stones have no intersections below the water plane.
## Every collision hull is compared to its rendered triangles with rays
## and capsule sweeps, and every wet outline is compared with an independent
## cast oracle. Missing GLBs must leave the original procedural shore intact.
## Pass an optional output PNG; without it no 3D frames are drawn.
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
		var low := INF
		var high := -INF
		for v in _faces(piece):
			low = minf(low,v.y)
			high = maxf(high,v.y)
		var damp := true
		for mesh: MeshInstance3D in piece.find_children('*', 'MeshInstance3D', true, false):
			var level = mesh.get_instance_shader_parameter('water_level')
			var reach = mesh.get_instance_shader_parameter('wet_reach')
			damp = damp and level != null and is_equal_approx(float(level), rest) and reach != null and is_equal_approx(float(reach),.25)
		if damp:
			wet += 1
		if piece.get_meta(&'coast_kind')!='end' and low < rest-.025 and high > rest+.025:
			cross += 1
		print("COAST_ROCKS_PIECE %s at=%.2f,%.2f,%.2f touch=%d/%d y=%.2f..%.2f gaps=%s" % [piece.name, piece.position.x, piece.position.y, piece.position.z, touch, feet.size(), low, high, ",".join(gaps)])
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
	if pieces.size()!=20 or least<3 or wet!=pieces.size() or cross<6 or planted!=0:
		printerr('coast_rocks_preview: wrong placement, foot contact, wet crossing or plants')
		ok = false
	if not _layout(pieces,rest):
		ok = false
	if not _cast(world,pieces):
		ok = false
	if not await _walk(world,pieces):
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


func _faces(piece:Node3D)->PackedVector3Array:
	var result:=PackedVector3Array()
	for mesh:MeshInstance3D in piece.find_children('*','MeshInstance3D',true,false):
		result.append_array(mesh.global_transform*mesh.mesh.get_faces())
	return result


## The convex hull of the whole submerged volume's projection: include
## vertices below the plane AND edge intersections. If these checked hulls
## are disjoint, even two irregular submerged triangles cannot interpenetrate.
func _submerged(faces:PackedVector3Array,level:float)->PackedVector2Array:
	var points:=PackedVector2Array()
	var below:=false
	for i in range(0,faces.size(),3):
		for j in 3:
			var p:=faces[i+j]
			var q:=faces[i+(j+1)%3]
			if p.y<level-.001: below=true
			if p.y<=level:
				points.append(Vector2(p.x,p.z))
			if (p.y-level)*(q.y-level)<0.0:
				var cut:=p.lerp(q,(level-p.y)/(q.y-p.y))
				points.append(Vector2(cut.x,cut.z))
	return Geometry2D.convex_hull(points) if below and points.size()>=3 else PackedVector2Array()


func _separation(a:PackedVector2Array,b:PackedVector2Array)->float:
	var best:=-INF
	for outline in [a,b]:
		for i in range(outline.size()-1):
			var edge:Vector2=outline[i+1]-outline[i]
			if edge.length_squared()<.0000001: continue
			var axis:=edge.orthogonal().normalized()
			var a0:=INF
			var a1:=-INF
			var b0:=INF
			var b1:=-INF
			for p in a:
				a0=minf(a0,p.dot(axis))
				a1=maxf(a1,p.dot(axis))
			for p in b:
				b0=minf(b0,p.dot(axis))
				b1=maxf(b1,p.dot(axis))
			best=maxf(best,maxf(a0-b1,b0-a1))
	return best


## A witness at a strictly above-water slice where both real meshes contain
## the same point. Unlike AABB intersection this excludes false dry overlaps.
func _dry_join(a:PackedVector2Array,b:PackedVector2Array)->bool:
	if a.is_empty() or b.is_empty(): return false
	var alo:=Vector2(INF,INF)
	var ahi:=-alo
	var blo:=alo
	var bhi:=ahi
	for i in range(0,a.size(),3):
		alo=alo.min(a[i]).min(a[i+1])
		ahi=ahi.max(a[i]).max(a[i+1])
	for i in range(0,b.size(),3):
		blo=blo.min(b[i]).min(b[i+1])
		bhi=bhi.max(b[i]).max(b[i+1])
	var lo:=alo.max(blo)
	var hi:=ahi.min(bhi)
	if hi.x-lo.x<.10 or hi.y-lo.y<.10: return false
	var p:=lo+Vector2.ONE*.05
	while p.y<hi.y:
		p.x=lo.x+.05
		while p.x<hi.x:
			if _rock(p,a) and _rock(p,b) and _edge_gap(p,a)>.025 and _edge_gap(p,b)>.025:
				return true
			p.x+=.10
		p.y+=.10
	return false


func _layout(pieces:Array[Node],rest:float)->bool:
	var wet_hulls:Dictionary={}
	var names:=PackedStringArray()
	var masses:Array[Node3D]=[]
	var depths:=Vector2(INF,-INF)
	var widths:=0.0
	var frame:=load('res://maps/JejuRocks.gd').BASALT_FRAME as Vector3
	var to_frame:=Basis(Vector3.UP,-frame.y)
	var origin:=Vector3(frame.x,0.0,frame.z)
	var ends:=0
	for piece:Node3D in pieces:
		var f:=_faces(piece)
		var submerged:=_submerged(f,rest)
		if submerged.size()>3:
			wet_hulls[piece.name]=submerged
			names.append(piece.name)
		var kind:String=piece.get_meta(&'coast_kind')
		if kind=='end': ends+=1
		if kind!='mass': continue
		masses.append(piece)
		var depth:float=(to_frame*(piece.position-origin)).z
		depths.x=minf(depths.x,depth)
		depths.y=maxf(depths.y,depth)
		var width:=Vector2(INF,-INF)
		for p in f:
			var x:float=(to_frame*(p-origin)).x
			width.x=minf(width.x,x)
			width.y=maxf(width.y,x)
		widths=maxf(widths,width.y-width.x)
	var min_gap:=INF
	var wet_pairs:=0
	var intersections:=0
	for i in names.size():
		for j in range(i+1,names.size()):
			wet_pairs+=1
			var clear:=_separation(wet_hulls[names[i]],wet_hulls[names[j]])
			min_gap=minf(min_gap,clear)
			if clear<.01:
				print('COAST_ROCKS_SUB_PAIR %s %s gap=%.3f' % [names[i],names[j],clear])
				intersections+=1
	# Test an intentional impossible overlap as a control for the separator.
	var control:=names.size()>0 and _separation(wet_hulls[names[0]],wet_hulls[names[0]])<-.10
	var joins:Dictionary={}
	for h in [.4,1.0,1.7,2.5,3.4,4.2]:
		var sections:Array[PackedVector2Array]=[]
		for piece in masses:
			sections.append(_outline(piece,rest+h))
		for i in masses.size():
			for j in range(i+1,masses.size()):
				var edge:=Vector2i(i,j)
				if not joins.has(edge) and _dry_join(sections[i],sections[j]): joins[edge]=h
	for pair:Vector2i in joins:
		print('COAST_ROCKS_DRY_JOIN %s %s y=%.2f' % [masses[pair.x].name,masses[pair.y].name,joins[pair]])
	print('COAST_ROCKS_LAYOUT %s masses=%d ends=%d depth=%.2f widest=%.2f dry_joins=%d wet_pairs=%d wet_overlap=%d gap=%.3f control=%s' % [PLACE,masses.size(),ends,depths.y-depths.x,widths,joins.size(),wet_pairs,intersections,min_gap,str(control)])
	return masses.size()==8 and ends==10 and widths<5.5 and depths.y-depths.x>3.8 and intersections==0 and wet_pairs>=21 and control and joins.size()>=4


func _ray(faces:PackedVector3Array,from:Vector3,dir:Vector3)->float:
	var d:=INF
	for i in range(0,faces.size(),3):
		var p=Geometry3D.ray_intersects_triangle(from,dir,faces[i],faces[i+1],faces[i+2])
		if p!=null:
			d=minf(d,from.distance_to(p))
	return d


## From eight bearings, sweep a real-sized capsule towards each solid
## where an independent ray sees the mesh. Past the same support plane,
## a parallel sweep must be clear. Compare each collision ray to the mesh,
## not to locations expected to lie inside a convex filling of a rock.
func _walk(world,pieces:Array[Node])->bool:
	world.process_mode=Node.PROCESS_MODE_INHERIT
	for i in 3: await physics_frame
	var space:PhysicsDirectSpaceState3D=world.get_world_3d().direct_space_state
	var walker:=CapsuleShape3D.new()
	walker.radius=.32
	walker.height=1.76
	var bodies:Array[Node]=world.find_children('*','CollisionObject3D',true,false)
	var total:=0
	var block:=0
	var clear:=0
	var aligned:=0
	for piece:Node3D in pieces:
		if not piece.has_meta(&'hull'): continue
		var body:StaticBody3D=piece.get_meta(&'hull')
		var exclude:Array[RID]=[]
		for other:CollisionObject3D in bodies:
			if other!=body: exclude.append(other.get_rid())
		var faces:=_faces(piece)
		var box:=AABB(faces[0],Vector3.ZERO)
		for p in faces: box=box.expand(p)
		var mid:=box.get_center()
		var hits:=0
		var misses:=0
		var rays:=0
		for index in 8:
			var az:=float(index)*TAU/8.0
			var dir:=Vector3(cos(az),0,sin(az))
			var side:=Vector3(-dir.z,0,dir.x)
			var far:=0.0
			var wide:=0.0
			for p in faces:
				far=maxf(far,(p-mid).dot(dir))
				wide=maxf(wide,(p-mid).dot(side))
			var test:=PhysicsShapeQueryParameters3D.new()
			test.shape=walker
			test.exclude=exclude
			var start:=mid+dir*(far+walker.radius+.20)
			var expected:=INF
			# Irregular meshes do not necessarily pass through the AABB centre
			# at every height. The exact same visible ray is used for the sweep.
			for delta in [0.0,.20,-.20,.35,-.35]:
				start.y=mid.y+box.size.y*delta
				expected=_ray(faces,start,-dir)
				if expected!=INF: break
			if expected==INF:
				printerr('coast_rocks_preview: no positive witness for ',piece.name,' bearing ',index)
				continue
			var qr:=PhysicsRayQueryParameters3D.create(start,start-dir*(expected+1.0))
			qr.exclude=exclude
			var hit:=space.intersect_ray(qr)
			if not hit.is_empty() and absf(start.distance_to(hit.position)-expected)<.010:
				rays+=1
			test.transform=Transform3D(Basis.IDENTITY,start)
			test.motion=-dir*(expected+.15)
			var sweep:=space.cast_motion(test)
			if not sweep.is_empty() and sweep[0]<.999: hits+=1
			test.transform=Transform3D(Basis.IDENTITY,start+side*(wide+walker.radius+.15))
			sweep=space.cast_motion(test)
			if not sweep.is_empty() and sweep[0]>=.999: misses+=1
		print('COAST_ROCKS_HULL %s blocked=%d/8 clear=%d/8 rays=%d/8' % [piece.name,hits,misses,rays])
		total+=1
		block+=hits
		clear+=misses
		aligned+=rays
	var tests:=8*total
	world.process_mode=Node.PROCESS_MODE_DISABLED
	print('COAST_ROCKS_WALK %s hulls=%d blocked=%d/%d clear=%d/%d rays=%d/%d' % [PLACE,total,block,tests,clear,tests,aligned,tests])
	return total==14 and block==tests and clear==tests and aligned==tests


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
	var rims: bool = world._kit_rims.is_empty() and world._kit_footprints.is_empty()
	root.remove_child(world)
	world.free()
	await process_frame
	print("COAST_ROCKS_FALLBACK %s drop=%s kit=%d ends=%d left=%d laid=%d/%d" % [PLACE, FALLBACK_DROP, kit, ends, left, laid, shore_rocks])
	var ok := kit == 0 and ends == 0 and left == 0 and laid == shore_rocks and rims
	if not ok:
		printerr("coast_rocks_preview: with a kit piece failing to load, the old shore is not left as it was")
	return ok


## Whether casts are refused on the kit's rock and not on the water round it.
func _cast(world,rocks:Array[Node])->bool:
	var target:bool=world.cast_blocked(CAST_REFUSED)
	var control:bool=world.cast_blocked(CAST_OPEN)
	var inside:=0
	var inside_of:=0
	var open:=0
	var open_of:=0
	var west:=""
	var west_ok:=true
	var all := PackedVector2Array()
	var cuts := []
	var closed:=0
	var wet_slices:=0
	for piece in rocks:
		var cut := _outline(piece)
		cuts.append(cut)
		all.append_array(cut)
		if not cut.is_empty():
			wet_slices+=1
			if _closed(cut): closed+=1
			else: printerr('coast_rocks_preview: open rim on ',piece.name)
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
				if _edge_gap(p,all)>.05:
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
	print('COAST_ROCKS_RIMS %s closed=%d/%d' % [PLACE,closed,wet_slices])
	var anchor:=_rock(Vector2(CAST_REFUSED.x,CAST_REFUSED.z),all)
	var ok := wet_slices>=6 and closed==wet_slices and west_ok and target and anchor and not control and inside==inside_of and open==open_of and inside_of>0
	if not ok:
		printerr("coast_rocks_preview: a cast lands on the coast kit's rock, or open water round it is refused")
	return ok


## Where the water's surface (y 0) cuts a piece, worked out here and not by the
## map: three entries per cut triangle, its two points (x, z) and, in the
## third's x, which way (+1 toward +z, -1 toward -z) the rock's face there
## looks (the triangle's own face, turned the way its smooth normals point).
func _outline(piece:Node3D,level:=0.0)->PackedVector2Array:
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
					if (a.y-level)*(b.y-level)<0.0:
						var q:=a.lerp(b,(level-a.y)/(b.y-a.y))
						ends.append(Vector2(q.x, q.z))
				if ends.size() == 2:
					cut.append_array(ends)
					cut.append(Vector2(signf(flat.z), 0))
	return cut


## Reject any open water slice. Casting through a stack's exposed model
## base would otherwise make the two independent ray directions disagree.
func _closed(cut:PackedVector2Array)->bool:
	var unique:=PackedVector2Array()
	var degree:=PackedInt32Array()
	for i in range(0,cut.size(),3):
		var edge:=PackedInt32Array()
		for end in [cut[i],cut[i+1]]:
			var slot:=-1
			for j in unique.size():
				if unique[j].distance_squared_to(end)<.00000004:
					slot=j
					break
			if slot<0:
				slot=unique.size()
				unique.append(end)
				degree.append(0)
			edge.append(slot)
		# Sub-millimetre fragments may collapse to a point when welded.
		if edge[0]!=edge[1]:
			degree[edge[0]]+=1
			degree[edge[1]]+=1
	var active:=0
	for count in degree:
		if count%2!=0: return false
		if count>0: active+=1
	return active>=3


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
