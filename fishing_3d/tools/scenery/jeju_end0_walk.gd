extends SceneTree
## Forward+ regression at the west basalt shoulder. Uses the actual Lake,
## Walker, capsule, terrain and physical W, not camera translation.
const PLACE := 'jeju_rocks'
const OLD_STOP := Vector3(36.721,1.432,7.071)
const TARGET := Vector2(38.05,3.15) # Submerged, steep: never a required destination.
const HEIGHTS := [.25,.60,.95,1.30,1.60]
const RAY_LENGTH := 2.0
const SKIN_TOL := .025
const CAPSULE_TOL := .006

func _initialize() -> void:
	_run.call_deferred()

func _key_w(down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = KEY_W
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _xz(p: Vector3) -> Vector2:
	return Vector2(p.x,p.z)

## An independent ray against the imported visible mesh, not the physics shape.
func _visible(origin: Vector3, dir: Vector3, faces: PackedVector3Array) -> float:
	var nearest := INF
	for k in range(0,faces.size(),3):
		var q = Geometry3D.ray_intersects_triangle(origin,dir,faces[k],faces[k+1],faces[k+2])
		if q != null:
			var distance := origin.distance_to(q)
			if distance <= RAY_LENGTH: nearest = minf(nearest,distance)
	return nearest

## Distance from the *entire vertical capsule axis* to a visible triangle,
## not a point sample on the player. The closest pair is either a crossing,
## a segment endpoint facing the triangle interior, or an edge on the triangle.
func _axis_triangle(lo:Vector3,hi:Vector3,a:Vector3,b:Vector3,c:Vector3)->float:
	if Geometry3D.segment_intersects_triangle(lo,hi,a,b,c)!=null: return 0.0
	var n:=(b-a).cross(c-a)
	var denom:=n.length_squared()
	var d:=INF
	if denom>1e-10:
		for p:Vector3 in [lo,hi]:
			var t:=(p-a).dot(n)/denom
			var projected:=p-t*n
			if (b-a).cross(projected-a).dot(n)>=0.0 and (c-b).cross(projected-b).dot(n)>=0.0 and (a-c).cross(projected-c).dot(n)>=0.0:
				d=minf(d,p.distance_to(projected))
	for pair in [[a,b],[b,c],[c,a]]:
		var points:=Geometry3D.get_closest_points_between_segments(lo,hi,pair[0],pair[1])
		d=minf(d,points[0].distance_to(points[1]))
	return d

func _axis_clearance(center:Vector3,half_axis:float,faces:PackedVector3Array,bounds:Array[AABB])->float:
	var lo:=center-Vector3.UP*half_axis
	var hi:=center+Vector3.UP*half_axis
	var best:=INF
	for i in bounds.size():
		var box:=bounds[i]
		if center.x<box.position.x or center.x>box.end.x or center.z<box.position.z or center.z>box.end.z or hi.y<box.position.y or lo.y>box.end.y: continue
		var k:=3*i
		best=minf(best,_axis_triangle(lo,hi,faces[k],faces[k+1],faces[k+2]))
	return best

func _run() -> void:
	root.size = Vector2i(96,64)
	root.disable_3d = true
	var lake = preload('res://Lake.tscn').instantiate()
	lake.save_path = 'user://jeju-end0-%s.json' % Time.get_ticks_usec()
	root.add_child(lake)
	lake.set_physics_process(false)
	lake.set_process_input(false)
	if not lake.travel(PLACE) or not lake.w.scanned:
		printerr('JEJU_END0: requires desktop Forward+ and the Jeju kit')
		quit(2)
		return
	var world:Node3D = lake.w
	var player = lake.p
	for view:SubViewport in world.find_children('*','SubViewport',true,false):
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var end := world.get_node_or_null('JejuEnd0') as Node3D
	var body := world.get_node_or_null('JejuEnd0Hull') as StaticBody3D
	if end==null or body==null:
		printerr('JEJU_END0: missing shoulder or collision body'); quit(1); return
	# No shared material, or missing scan: assert the runtime bindings too.
	var stock:ShaderMaterial = load('res://maps/photoreal/NatureKit.gd').rock_material()
	var coast_mat:ShaderMaterial
	var pieces := 0
	var material_ok := stock.shader.resource_path=='res://maps/photoreal/NatureRock.gdshader'
	for piece:Node3D in get_nodes_in_group(&'coast_kit'):
		pieces += 1
		for mesh:MeshInstance3D in piece.find_children('*','MeshInstance3D',true,false):
			var mat:=mesh.material_override as ShaderMaterial
			if mat==null or mat==stock or mat.shader==null:
				material_ok=false
				continue
			if coast_mat==null: coast_mat=mat
			material_ok=material_ok and mat==coast_mat and mat.resource_path=='res://maps/photoreal/JejuBasaltPbr.tres' and mat.shader.resource_path=='res://maps/RockTriplanar.gdshader'
			for key in ['rock_albedo','rock_normal','rock_aor']:
				var tex:=mat.get_shader_parameter(key) as Texture2D
				material_ok=material_ok and tex!=null and tex.resource_path.begins_with('res://assets/photoreal/jeju/')
	print('JEJU_END0_MATERIAL pieces=%d local=%s' % [pieces,str(material_ok)])
	var faces := PackedVector3Array()
	for mesh:MeshInstance3D in end.find_children('*','MeshInstance3D',true,false):
		faces.append_array(mesh.global_transform * mesh.mesh.get_faces())
	var colshape:=player.find_children('*','CollisionShape3D',true,false)[0] as CollisionShape3D
	var capsule:=colshape.shape as CapsuleShape3D
	var half_axis:=capsule.height*.5-capsule.radius
	var bounds:Array[AABB]=[]
	for k in range(0,faces.size(),3):
		bounds.append(AABB(faces[k],Vector3.ZERO).expand(faces[k+1]).expand(faces[k+2]).grow(capsule.radius+.60))
	var min_axis:=INF
	var samples:=0
	for i in 3: await physics_frame
	var space := world.get_world_3d().direct_space_state
	# Isolate only End0 for this ray, without changing layers, the walker or terrain.
	var others:Array[RID] = []
	for other:CollisionObject3D in lake.find_children('*','CollisionObject3D',true,false):
		if other != body: others.append(other.get_rid())
	var fwd := Vector3(TARGET.x-OLD_STOP.x,0,TARGET.y-OLD_STOP.z).normalized()
	var clear := 0
	var contact := 0
	var aligned := 0
	for h:float in HEIGHTS:
		var origin := OLD_STOP + Vector3.UP*h
		var vis := _visible(origin,fwd,faces)
		var rq := PhysicsRayQueryParameters3D.create(origin,origin+fwd*RAY_LENGTH)
		rq.exclude = others
		var hit := space.intersect_ray(rq)
		var col := INF if hit.is_empty() else origin.distance_to(hit.position)
		if vis==INF: clear+=1
		else: contact+=1
		if (vis==INF and col==INF) or (vis!=INF and col!=INF and absf(vis-col)<=SKIN_TOL):
			aligned+=1
		print('JEJU_END0_RAY h=%.2f visible=%.3f collision=%.3f' % [h,vis,col])
	# Begin at the recorded dry west approach, rather than moving the camera
	# through the wall. There is one initial spawn, then only the normal W key.
	player.position=Vector3(33.0,1.309,8.0)
	player.velocity=Vector3.ZERO
	player.rotation.y=-PI*.5
	for i in 18:
		await physics_frame
		player.step(1.0/60.0,true)
	var start:=_xz(player.position)
	_key_w(true)
	var pressed:=Input.is_physical_key_pressed(KEY_W)
	for i in 114:
		await physics_frame
		player.step(1.0/60.0,true)
	_key_w(false)
	for i in 18:
		await physics_frame
		player.step(1.0/60.0,true)
	var turn:=_xz(player.position)
	var closest:=turn.distance_to(TARGET)
	var dry:=true
	var saw_contact:=false
	_key_w(true)
	for i in 360:
		await physics_frame
		var to_goal:=TARGET-_xz(player.position)
		player.rotation.y=atan2(-to_goal.x,-to_goal.y)
		player.step(1.0/60.0,true)
		closest=minf(closest,_xz(player.position).distance_to(TARGET))
		dry=dry and player.position.y>=-.041 and _xz(player.position).length()<=world.walk_radius+.01
		if i%3==0:
			min_axis=minf(min_axis,_axis_clearance(colshape.global_position,half_axis,faces,bounds))
			samples+=1
		for j in player.get_slide_collision_count():
			if player.get_slide_collision(j).get_collider()==body: saw_contact=true
	_key_w(false)
	var destination_y:float=world.drawn_height(TARGET.x,TARGET.y)
	# Do not require getting closer to the submerged target: a visible lip can
	# legitimately stop this approach earlier than sliding on the obsolete hull.
	# Instead replay the *captured, reachable dry stop* as a separate fixture.
	# What must now move is the player into previously occupied, visible air.
	var route_end:Vector3=player.position
	player.position=OLD_STOP
	player.velocity=Vector3.ZERO
	for i in 18:
		await physics_frame
		player.step(1.0/60.0,true)
	var dry_start:Vector3=player.position
	var grounded:bool=player.is_on_floor()
	var pocket:=0.0
	player.rotation.y=atan2(-fwd.x,-fwd.z)
	_key_w(true)
	for i in 90:
		await physics_frame
		player.step(1.0/60.0,true)
		pocket=maxf(pocket,(player.position-dry_start).dot(fwd))
		dry=dry and player.position.y>=-.041 and _xz(player.position).length()<=world.walk_radius+.01
		if i%3==0:
			min_axis=minf(min_axis,_axis_clearance(colshape.global_position,half_axis,faces,bounds))
			samples+=1
	_key_w(false)
	var advanced:=turn.x-start.x>4.5 and turn.distance_to(_xz(route_end))>.10 and grounded and pocket>.10
	print('JEJU_END0_POCKET start=%s end=%s forward=%.3f grounded=%s' % [str(dry_start),str(player.position),pocket,str(grounded)])
	var no_clip:=min_axis>=capsule.radius-CAPSULE_TOL
	var met_visible:=min_axis<=capsule.radius+.02
	print('JEJU_END0_CAPSULE samples=%d axis=%.4f radius=%.3f clear=%s' % [samples,min_axis,capsule.radius,str(no_clip)])
	var ok:=no_clip and met_visible and material_ok and pieces==20 and aligned==5 and clear==3 and contact==2 and advanced and dry and pressed and saw_contact and destination_y<-.65
	print('JEJU_END0_WALK east=%.3f nearest=%.3f final=%s terrain=%.3f shoulder=%s' % [turn.x-start.x,closest,str(route_end),destination_y,str(saw_contact)])
	print('JEJU_END0 %s rays=%d/5 empty=%d solid=%d W=%s dry=%s' % [PLACE,aligned,clear,contact,str(advanced and pressed),str(dry)])
	quit(0 if ok else 1)
