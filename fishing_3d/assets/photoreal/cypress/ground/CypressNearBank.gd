extends Node
## Only skip a micro-grid when *all* of it is over deep water. The original
## bottom mesh is never hidden or punched out, so far-bank reflections remain.
var _skin:Node3D
var _rim:=PackedVector2Array()
var _last:=Vector2(INF,INF)
func setup(world, ground:Node3D) -> void:
	_skin=ground
	for i in 257:
		var a:=i*TAU/256.
		_rim.append(Vector2(0,-24)+Vector2.from_angle(a)*float(world.radius_at(a)))
func needed(at:Vector2) -> Vector2i:
	var outside:=not Geometry2D.is_point_in_polygon(at,_rim)
	var d2:=INF
	for i in _rim.size()-1:
		var near:=Geometry2D.get_closest_point_to_segment(at,_rim[i],_rim[i+1])
		d2=minf(d2,at.distance_squared_to(near))
	# Half diagonal of each grid + two metres for a curving shoreline,
	# camera motion and underwater shallows. Never read beyond the base mesh.
	var edge:=maxf(absf(at.x),absf(at.y))
	return Vector2i(1 if (outside or d2<9.5*9.5) and edge<94.8 else 0,1 if (outside or d2<32.*32.) and edge<78.8 else 0)
func _process(_dt:float) -> void:
	var cam:=get_viewport().get_camera_3d()
	if cam==null or _skin==null:return
	var at:=Vector2(cam.global_position.x,cam.global_position.z)
	if _last.distance_squared_to(at)<.36:return
	_last=at
	var show:=needed(at)
	_skin.get_child(0).visible=show.x!=0
	_skin.get_child(1).visible=show.y!=0
