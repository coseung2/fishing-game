extends SceneTree
## Numeric channel-glyph geometry and actual hall/cooperative masonry contacts.
const Fishery=preload("res://maps/photoreal/harbour/HarbourFisheryArchitecture.gd")
const M=preload("res://assets/AquariumMeshes.gd")
var fail:=0
var samples:=0
func _initialize():run.call_deferred()
func ck(ok:bool,message:String)->void:
	if not ok:
		fail+=1
		if fail<25:printerr(message)
func first(faces:PackedVector3Array,start:Vector3,end:Vector3)->float:
	var d:=(end-start).normalized()
	var best:=INF
	for i in range(0,faces.size(),3):
		var h=Geometry3D.segment_intersects_triangle(start,end,faces[i],faces[i+1],faces[i+2])
		if h!=null:best=minf(best,(h-start).dot(d))
	return best
func fixture(w:Node3D,kind:int,at:Transform3D,size:Vector2,floors:int,storey:float)->void:
	var t:=Fishery.tools()
	Fishery.shell(t,at,size,floors,storey,kind)
	var center:=Vector3(0,storey-.425,size.y*.5+(.135 if kind==0 else .12))
	var board:=Vector2(9.2 if kind==0 else minf(size.x*.75,6.4),.82)
	Fishery.sign_board(t,at,center,board)
	w._channel_sign("솔바람항 위판장" if kind==0 else "솔바람 어민회",at,center,board,Color("06122e"))
	for key:String in t:
		var a:Array=t[key].commit_to_arrays()
		if a.is_empty() or a[Mesh.ARRAY_VERTEX]==null or a[Mesh.ARRAY_VERTEX].is_empty():continue
		var mesh:=MeshInstance3D.new()
		mesh.name=("AuctionHall_" if kind==0 else "Cooperative_")+key
		mesh.mesh=M.finish(t[key]);w.add_child(mesh)
func run():
	var w=load("res://maps/EstuaryBreakwater.gd").new()
	# Exact production hall shell/sign and first qualifying village shell/sign,
	# with the same dimensions, RNG, placement and material-independent mesh.
	w._made=true;w.process_mode=Node.PROCESS_MODE_DISABLED;root.add_child(w)
	var office_rng:=RandomNumberGenerator.new();office_rng.seed=5
	fixture(w,0,Transform3D(Basis(Vector3.UP,PI),Vector3(17.4,4.78,41.4)),Vector2(18.4,7.2),1,office_rng.randf_range(2.75,3.05))
	var rng:=RandomNumberGenerator.new();rng.seed=9014
	var x:=-7.;var serial:=0
	while x<44.:
		var ww:=rng.randf_range(6.,10.5);var dd:=rng.randf_range(6.,7.6)
		var p0:=Vector3(x+ww*.5,0,49.+rng.randf_range(-.8,.8))
		p0.y=w.height(p0.x,p0.z-dd*.5)
		var gable:=rng.randf()<.42
		var floors:=1 if gable else rng.randi_range(2,3)
		var yaw:=PI+rng.randfn(0.,.03)
		if not gable:
			var rr:=RandomNumberGenerator.new();rr.seed=200+serial
			fixture(w,1,Transform3D(Basis(Vector3.UP,yaw),p0),Vector2(ww,dd),floors,rr.randf_range(2.75,3.05));break
		x+=ww+rng.randf_range(1.2,3.4);serial+=1
	await process_frame
	var signs:=0
	for m in w.find_children("*","MeshInstance3D",true,false):
		if not m.has_meta("channel_text"):continue
		signs+=1
		var board:Transform3D=m.get_meta("channel_board")
		var size:Vector2=m.get_meta("channel_size")
		var inv:=board.affine_inverse()
		var tf:Transform3D=inv*m.global_transform
		var bounds:AABB=tf*m.mesh.get_aabb()
		ck(absf(bounds.size.y-.66*1.08)<.001,"glyph ink height, as the map enlarges it")
		ck(absf(bounds.size.z-.03)<.0001,"3cm physical letter depth")
		ck(absf(bounds.position.z-.0345)<.0001,"2mm mounted gap")
		ck(bounds.size.x<size.x-.15 and bounds.size.y<size.y-.08,"actual lettering within sign plate")
		var faces:=PackedVector3Array()
		var sign_faces:=PackedVector3Array()
		var coarse:=AABB(Vector3(-size.x*.5-.5,-size.y*.5-.5,-.45),Vector3(size.x+1.,size.y+1.,.9))
		for n in w.find_children("*","MeshInstance3D",true,false):
			if n==m or n.mesh==null or n.has_meta("channel_text"):continue
			var tr:Transform3D=inv*n.global_transform
			if not (tr*n.mesh.get_aabb()).intersects(coarse):continue
			var f:PackedVector3Array=n.mesh.get_faces()
			for i in range(0,f.size(),3):
				var a:=tr*f[i];var b:=tr*f[i+1];var c:=tr*f[i+2]
				if not AABB(a,Vector3.ZERO).expand(b).expand(c).intersects(coarse):continue
				faces.append_array(PackedVector3Array([a,b,c]))
				if str(n.name).ends_with("_sign"):sign_faces.append_array(PackedVector3Array([a,b,c]))
		var text_faces:PackedVector3Array=m.mesh.get_faces()
		var front:=0
		for i in range(0,text_faces.size(),90):
			var a:=tf*text_faces[i];var b:=tf*text_faces[i+1];var c:=tf*text_faces[i+2]
			if minf(a.z,minf(b.z,c.z))<bounds.end.z-.0001:continue
			var p:Vector3=(a+b+c)/3.
			front+=1
			# Every real front triangle centroid, plus 4 oblique audience angles.
			for sight:Vector3 in [Vector3.BACK,Vector3(.5,0,1),Vector3(-.5,0,1),Vector3(0,.4,1),Vector3(0,-.4,1)]:
				sight=sight.normalized();var o:=p+sight*.30
				var hit:=first(faces,o,p)
				samples+=1
				ck(not is_finite(hit),"opaque geometry in front of letter "+str(m.get_meta("channel_text")))
			if front%5==0:
				var back:=first(sign_faces,p,p-Vector3.BACK*.10)
				ck(absf(back-.032)<.001,"actual board face behind raised text")
		ck(front>30,"real triangulated Korean letter faces")
		print("CHANNEL_SIGN ",m.get_meta("channel_text")," bounds=",bounds," board=",size," triangles=",front," all_mesh=",text_faces.size()/3)
	ck(signs==2,"both actual map signs")
	print("CHANNEL_TRIAL signs=",signs," samples=",samples," failures=",fail)
	w.queue_free();await process_frame;quit(1 if fail else 0)
