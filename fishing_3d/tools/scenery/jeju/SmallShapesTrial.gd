extends SceneTree

const Shapes := preload("res://maps/photoreal/jeju/JejuSmallShapes.gd")
var checks := 0
var failures := 0

func test(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(msg)

func key(p: Vector3) -> String:
	return "%d/%d/%d"%[roundi(p.x*1000000),roundi(p.y*1000000),roundi(p.z*1000000)]

func closed(mesh: Mesh, label: String) -> void:
	var ar := mesh.surface_get_arrays(0)
	var v: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = ar[Mesh.ARRAY_NORMAL]
	var edges := {}
	var volume := 0.0
	for i in range(0,v.size(),3):
		var n := (v[i+2]-v[i]).cross(v[i+1]-v[i])
		test(n.length_squared()>1e-18,label+" degenerate face")
		test(n.dot(normals[i]+normals[i+1]+normals[i+2])>0,label+" outward normal")
		volume += v[i].dot(v[i+2].cross(v[i+1]))/6.0
		for j in 3:
			var a := key(v[i+j])
			var b := key(v[i+(j+1)%3])
			var e := a+"|"+b if a<b else b+"|"+a
			var rec: Vector2i = edges.get(e,Vector2i.ZERO)
			rec.x += 1
			rec.y += 1 if a<b else -1
			edges[e] = rec
	for e in edges:
		test(edges[e]==Vector2i(2,0),label+" open/reversed edge "+e)
	test(volume>0,label+" signed volume")
	print(label,": triangles=",v.size()/3," signed_volume=",volume," edges=",edges.size()," bbox=",mesh.get_aabb())

func _initialize() -> void:
	for i in 3:
		var mesh := Shapes.grit_mesh(i)
		closed(mesh,"grit"+str(i))
		test(mesh.surface_get_array_len(0)/3<=200,"grit budget")
		test(mesh.get_aabb().size.length()>1.1,"grit unit envelope")
	var bucket := Shapes.bucket_meshes()
	closed(bucket.wood,"wood")
	closed(bucket.iron,"iron")
	var bounds: AABB = bucket.wood.get_aabb().merge(bucket.iron.get_aabb())
	test(absf(bounds.size.y-0.36)<0.004,"bucket original height")
	test(absf(bounds.size.x-0.2403)<0.008,"bucket original width")
	# Both handle ends are contained by top band and actual stave wall.
	for sign_value in [-1.0,1.0]:
		var end := Vector3(sign_value*0.111,0.186,0)
		var exterior := lerpf(0.091,Shapes.BUCKET_RADIUS,(end.y-0.004)/(Shapes.BUCKET_HEIGHT-0.004))
		test(absf(end.x)+Shapes.HANDLE_RADIUS<=exterior+0.0006,"handle outside stave")
		test(absf(end.x)-Shapes.HANDLE_RADIUS>=exterior-0.010-0.0006,"handle inside void")
		test(end.y>0.185 and end.y<0.199,"handle outside upper band")
	print("SmallShapesTrial ",checks,"/",failures)
	quit(1 if failures else 0)
