extends SceneTree
const H=preload('res://maps/photoreal/Harbour.gd')
const D=preload('res://maps/photoreal/harbour/HarbourDockGear.gd')
const Marks=preload('res://maps/photoreal/harbour/HarbourQuayMarks.gd')
const Mesher=preload('res://assets/AquariumMeshes.gd')
var checks:=0
var failures:=0
func _initialize():run.call_deferred()
func ck(ok:bool,msg:String):
	checks+=1
	if not ok:
		failures+=1
		if failures<30:printerr(msg)
func verts(mesh:Mesh)->PackedVector3Array:return mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
func faces(mesh:Mesh)->Array:
	var a=mesh.surface_get_arrays(0);var p:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()
	var out:Array=[]
	if ix.is_empty():
		for i in range(0,p.size(),3):out.append([p[i],p[i+1],p[i+2]])
	else:
		for i in range(0,ix.size(),3):out.append([p[ix[i]],p[ix[i+1]],p[ix[i+2]]])
	return out
func key(v:Vector3)->String:return str(Vector3i((v*100000.).round()))
func closure(mesh:Mesh,label:String)->int:
	var edges:={};var volume:=0.;var count:=0
	for f:Array in faces(mesh):
		var a:Vector3=f[0];var b:Vector3=f[1];var c:Vector3=f[2]
		ck((c-a).cross(b-a).length_squared()>1e-15,label+' degenerate')
		volume-=a.dot(b.cross(c))/6.;count+=1
		for pair:Array in [[a,b],[b,c],[c,a]]:
			var x:=key(pair[0]);var y:=key(pair[1]);var k:=x+'|'+y if x<y else y+'|'+x
			edges[k]=edges.get(k,Vector2i.ZERO)+Vector2i(1,1 if x<y else -1)
	for e in edges.values():ck(e==Vector2i(2,0),label+' open or reversed edge')
	ck(volume>0.,label+' nonpositive volume')
	return count
func old_source(at:Vector3,seed_value:int)->Dictionary:
	var rng:=RandomNumberGenerator.new();rng.seed=seed_value
	var crates:Array=[];var colours:=['3d78a8','b9bcb8','c9a637','2f7f6a']
	for heap in rng.randi_range(2,4):
		var spot:=at+Vector3(rng.randf_range(-1.7,1.7),0.,rng.randf_range(-.8,.8))
		var colour:String=colours[rng.randi()%4];var turn:=rng.randf_range(-.3,.3)
		for k in rng.randi_range(2,7):
			var lie:=Transform3D(Basis(Vector3.UP,turn+rng.randfn(0.,.05)),spot+Vector3(rng.randfn(0.,.015),.02+k*.175,rng.randfn(0.,.015)))
			crates.append({'colour':colour,'pose':lie,'heap':heap,'level':k})
	var size:=Vector3(rng.randf_range(1.3,2.1),rng.randf_range(.35,.5),rng.randf_range(.9,1.3))
	var pos:=at+Vector3(rng.randf_range(1.6,2.6),.0,rng.randf_range(-.4,.6))
	for k in 14:
		rng.randf();rng.randf_range(.2,.75);rng.randf();rng.randf()
	var coil:=at+Vector3(-2.2,.03,rng.randf_range(-.3,.5))
	return {'crates':crates,'size':size,'pos':pos,'coil':coil,'rng':rng.state}
func project(p:Vector3)->Vector2:
	var rel:=Basis.from_euler(Vector3(deg_to_rad(-6.),deg_to_rad(-78.),0.)).inverse()*(p-Vector3(14,3,37))
	if rel.z>=-.1:return Vector2.INF
	return Vector2(960.+540.*rel.x/(-rel.z*tan(deg_to_rad(35.))),540.-540.*rel.y/(-rel.z*tan(deg_to_rad(35.))))
func ray_hit(fs:Array,o:Vector3,dir:Vector3)->bool:
	for f:Array in fs:
		if Geometry3D.ray_intersects_triangle(o,dir,f[0],f[1],f[2])!=null:return true
	return false
func run():
	var tris:=0
	for seed_value in [610,611,612,613,70,71,72,73,74,79]:
		var size:=Vector3(1.8,.45,1.2) if seed_value>600 else Vector3(1.25,.34,.9)
		var noise:=D.net_noise(seed_value+5)
		var m:=D.net_body(size,noise)
		tris+=closure(m,'net body')
		var tool:=Mesher.surface()
		var path:=D.slack_rope(Vector3.ZERO,.48,4.2,seed_value,.023)
		D.rope_mesh(tool,path,.023,8)
		var rope:=Mesher.finish(tool)
		tris+=closure(rope,'rope')
		ck(rope.get_aabb().position.y>=-.0001,'rope below floor')
		ck(path[0].distance_to(path[1])>.0001,'rope duplicate point')
		var lo:=INF
		var hi:=-INF
		for v in verts(rope):lo=minf(lo,v.y);hi=maxf(hi,v.y)
		print('R18 rope ',seed_value,' range ',lo,'..',hi)
	print('R18 exact helper checks ',checks,' errors ',failures,' tris ',tris)
	quit(1 if failures else 0)
