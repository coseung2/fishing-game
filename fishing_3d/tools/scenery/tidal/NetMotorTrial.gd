extends SceneTree
const Kit=preload("res://maps/photoreal/TidalNetMotor.gd")
const Shape=preload("res://maps/photoreal/TidalShape.gd")
const Timber=preload("res://maps/photoreal/Timber.gd")
const Mesher=preload("res://assets/AquariumMeshes.gd")
var checks:=0
var failures:=0
var triangles:=0
var reversals:=0
var degenerate:=0

func _ok(ok:bool)->void:
	checks+=1
	if not ok:failures+=1

func _audit(mesh:MeshInstance3D)->void:
	_ok(mesh.material_override!=null)
	for s in mesh.mesh.get_surface_count():
		var arrays:Array=mesh.mesh.surface_get_arrays(s)
		var points:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
		var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
		var n:int=indices.size() if not indices.is_empty() else points.size()
		for i in range(0,n,3):
			var ia:int=indices[i] if not indices.is_empty() else i
			var ib:int=indices[i+1] if not indices.is_empty() else i+1
			var ic:int=indices[i+2] if not indices.is_empty() else i+2
			var a:=points[ia];var b:=points[ib];var c:=points[ic]
			triangles+=1
			_ok(a.is_finite() and b.is_finite() and c.is_finite())
			var face:Vector3=-(b-a).cross(c-a)
			if face.length_squared()<1e-18:
				degenerate+=1
				continue
			var normal:Vector3=normals[ia]+normals[ib]+normals[ic]
			if face.normalized().dot(normal.normalized())<-.03:reversals+=1

func _initialize()->void:
	var w:=Node3D.new()
	# Recreate the exact Timber.pole renderer rings and assert the attachment
	# point is inside each actual sampled cross section, not merely nearby.
	for k in 5:
		var lean:=Vector3(.08*sin(k*2.1),0,.085*cos(k*1.4))
		var pose:=Transform3D((Basis(Vector3.RIGHT,.08)*Basis(Vector3.UP,k*.7)).scaled_local(Vector3(.88,1.05,1.2)),Vector3(22,-.3,-30))
		var tool:=Mesher.surface()
		Timber.pole(tool,PackedVector3Array([Vector3(0,-.45,0),Vector3(0,.5,0)+lean,Vector3(0,1.35,0)+lean*2.6+Vector3(lean.z,0,lean.x),Vector3(0,2.05,0)+lean*3]),.052,.030,700+k*11,9,.9)
		var m:=Mesher.finish(tool)
		var pts:PackedVector3Array=m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var a:Array=Kit.pole_attachment(lean,pose,k)
		var closest:=INF
		for v in pts:closest=minf(closest,(pose*v).distance_to(a[0]))
		_ok(closest>.018 and closest<float(a[1])+.006)
	var pairs:Array=[]
	for row in 8:
		var z:float=-20.0-row*12.5
		var x:float=Shape.cx(z)+(-1 if row%2==0 else 1)*(Shape.half_width(z)+9)
		var a:=Vector3(x,Shape.height(x,z)+1.06,z)
		var b:=Vector3(x+1.4,Shape.height(x+1.4,z+.11)+.98,z+.11)
		pairs.append([a,b,row])
		_ok(Kit.span_point(a,b,0.0,0.0,row).distance_to(a)<1e-6)
		_ok(Kit.span_point(a,b,1.0,0.0,row).distance_to(b)<1e-6)
		for i in 101:
			var p:=Kit.span_point(a,b,float(i)/100.0,1.0,row)
			var gap:float=p.y-Shape.height(p.x,p.z)
			_ok(gap>=.005 and gap<=.031)
	Kit.spans(w,pairs)
	_ok(w.get_child_count()>0 and int(w.get_child_count())%2==0)
	for child in w.get_children():
		_ok(child is MeshInstance3D)
		_audit(child)
	for dims in [[Vector3(0,1.02,3.80),1.071,3.7],[Vector3(0,.68,2.68),.693,2.6]]:
		var boat:=Node3D.new()
		w.add_child(boat)
		var cable:Array=Kit.motor_cable_path(dims[0],dims[1],dims[2])
		_ok(cable.size()==29)
		for k in range(1,cable.size()-1):
			var ca:Vector3=cable[k]-cable[k-1]
			var cb:Vector3=cable[k+1]-cable[k]
			var curvature:float=ca.cross(cb).length()
			if curvature>1e-9:
				_ok(ca.length()*cb.length()*(ca+cb).length()/(2.0*curvature)>.05)
		Kit.outboard(w,boat,dims[0],dims[1],dims[2])
		_ok(boat.get_child_count()==4)
		for child in boat.get_children():
			_audit(child)
			var box:AABB=child.mesh.get_aabb()
			# No misplaced gearcase at boat origin: all new motor pieces are
			# above/beside the physical transom and its tipped motor assembly.
			_ok(box.position.z>float(dims[2])-.48)
			_ok(box.end.z<float(dims[2])+1.35)
		Kit.gear(w,boat)
		_ok(boat.get_child_count()==7)
		for i in range(4,7):_audit(boat.get_child(i))
	print("TIDAL_NET_MOTOR checks=",checks," failures=",failures," triangles=",triangles," reverse_normals=",reversals," degenerate=",degenerate)
	w.free()
	quit(1 if failures>0 or reversals>0 or degenerate>0 else 0)
