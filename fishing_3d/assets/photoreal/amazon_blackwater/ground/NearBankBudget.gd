extends Node
## No change to the coarse bed. Skip the 480x480 near grid over deep water and
## stop either grid before it would read outside the actual 230x230 terrain.
var _skin:Node3D
var _world:Node3D
var _last:=Vector2(INF,INF)
func setup(w:Node3D,s:Node3D) -> void:
	_world=w;_skin=s
	var at:Vector3=w.spawn().position
	_apply(Vector2(at.x,at.z))

func needed(at:Vector2) -> Vector2i:
	# dr/dx: south <= .41; north <= .48. An ellipse measured in (x/1.6,z)
	# is Lipschitz with constant 1. Expand each square by 1 m for camera snap.
	var s:=at.y-float(_world.zb(at.x))
	var n:=float(_world.zf(at.x))-at.y
	var delta:=(at-Vector2(64.,-46.)).abs()
	var edge:=maxf(absf(at.x),absf(at.y))
	var show:=Vector2i.ZERO
	for i in 2:
		var h:float=5. if i==0 else 21.
		var q:=(delta-Vector2.ONE*(h+1.)).max(Vector2.ZERO)
		var island:=Vector2(q.x/1.6,q.y).length_squared()<=13.*13.
		show[i]=int(edge+h+.25<132.25 and (s>=-h*1.41-1.0 or n>=-h*1.48-1.0 or island))
	return show
func _apply(at:Vector2) -> void:
	_last=at
	var show:=needed(at)
	_skin.get_child(0).visible=show.x!=0
	_skin.get_child(1).visible=show.y!=0
func _process(_dt:float) -> void:
	var cam:=get_viewport().get_camera_3d()
	if cam==null or _skin==null:return
	var at:=Vector2(cam.global_position.x,cam.global_position.z)
	if _last.distance_squared_to(at)>.25:_apply(at)
