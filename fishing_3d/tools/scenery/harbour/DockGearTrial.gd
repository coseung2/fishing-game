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
	var tool:=Mesher.surface();D.crate(tool,Transform3D.IDENTITY);var crate:=Mesher.finish(tool)
	var cf:=faces(crate)
	ck(not ray_hit(cf,Vector3(.045,.105,.6),Vector3(0,0,-1)),'long vent not open')
	ck(ray_hit(cf,Vector3(0,.105,.6),Vector3(0,0,-1)),'rib not solid')
	ck(not ray_hit(cf,Vector3(.6,.108,0),Vector3(-1,0,0)),'end handle not open')
	ck(absf(crate.get_aabb().position.y+.02)<.001,'crate feet not reach original floor')
	var w=load('res://maps/MapCatalog.gd').create('estuary_breakwater')
	w.add_child(w.sun);w.add_child(w.reflection);w.reflection.add_child(w.mirror)
	w.scanned=false;w.terrain();w._made=true;root.add_child(w)
	await physics_frame;await physics_frame
	w.process_mode=Node.PROCESS_MODE_DISABLED;w.scanned=true;w._learn_look()
	var rng:int=w._construction_rng.state;var motion:int=w.motion_rng.state
	var land:=var_to_bytes(w._land.mesh.surface_get_arrays(0))
	var grids:Array=[]
	for x in range(-15,46):
		for z in range(-64,58):grids.append([w.drawn_height(x,z),w.cast_blocked(Vector3(x,0,z))])
	var old_cols:int=w.find_children('*','CollisionObject3D',true,false).size()
	w.quay()
	ck(w._construction_rng.state==rng,'quay private construction RNG changed')
	var expected_motion:=RandomNumberGenerator.new();expected_motion.state=motion
	for i in 6:expected_motion.randf()
	if w.audible:expected_motion.randf()
	ck(w.motion_rng.state==expected_motion.state,'quay motion RNG differs original 5 float+1 sail')
	ck(w.find_children('*','CollisionObject3D',true,false).size()-old_cols==10,'quay old hall collision count changed')
	var apron:MeshInstance3D=w.get_node('SolbaramQuayApron')
	ck(apron.mesh is BoxMesh and apron.position.is_equal_approx(Vector3(20.,1.24,38.)) and apron.mesh.size.is_equal_approx(Vector3(44.,.12,8.)),'original apron mesh/pose')
	var count:=0;var floats:=0;var net_tris:=0;var boxes_tris:=0;var projected:=0
	var float_vertex_gap:=0.;var float_mesh_gap:=-INF
	for i in 4:
		var seed_value:=610+i
		var net:MeshInstance3D=w.get_node('DockNetHeap_'+str(seed_value))
		var at:=Vector3([7.0,12.4,24.6,32.8][i],1.30,w.ROOT_Z+2.6+.5*(i%2))
		var ex:=old_source(at,seed_value)
		ck(net.position.is_equal_approx(ex.pos) and net.get_meta('source_net_size')==ex.size,'net original pose/size')
		ck(net.get_meta('source_crates')==ex.crates,'original crate stack poses/colours')
		ck(net.get_meta('source_rng_final')==ex.rng and net.get_meta('source_coil')==ex.coil,'local source RNG/coils differ')
		count+=ex.crates.size()
		var net_surface:=verts(net.mesh)
		var float_nodes:MeshInstance3D=w.get_node('DockNetFloats_'+str(seed_value))
		var float_faces:=faces(float_nodes.mesh)
		net_tris+=closure(net.mesh,'net body')
		for child:MeshInstance3D in net.get_children():
			var ft:=faces(child.mesh);net_tris+=ft.size()
			for f:Array in ft:
				var a:Vector3=f[0];var b:Vector3=f[1];var c:Vector3=f[2]
				ck((c-a).cross(b-a).length_squared()>1e-15,'twine degenerate')
		for row:Dictionary in net.get_meta('float_contacts'):
			floats+=1
			var best:=INF
			for v:Vector3 in net_surface:best=minf(best,(net.position+v).distance_to(row.point))
			float_vertex_gap=maxf(float_vertex_gap,best)
			ck(best<.00001,'float not seated on rendered net mesh vertex')
			var low:=INF
			for f:Array in float_faces:
				# Actual float surface, vertical ray through the exact carrier
				# contact. Lower surface must touch or nest into the twine.
				var h=Geometry3D.ray_intersects_triangle(row.point-Vector3.UP*.10,Vector3.UP,f[0],f[1],f[2])
				if h!=null:low=minf(low,h.y-row.point.y)
			float_mesh_gap=maxf(float_mesh_gap,low)
			ck(is_finite(low) and low<=.006 and low>=-.08,'actual float surface not attached')
			ck(row.a.distance_to(row.b)>.12 and row.a.distance_to(row.b)<.18,'float length')
			ck((row.a+row.b).distance_to((row.point+Vector3.UP*.043)*2.)<.001,'float centre not physically embedded')
		for c in ex.crates:
			if Rect2(200,560,1300,520).has_point(project(c.pose.origin)):projected+=1
		for node in w.get_children():
			if node is MeshInstance3D and String(node.name).begins_with('DockFishBoxes_%d_'%seed_value):boxes_tris+=faces(node.mesh).size()
	var cart:Node3D=w.get_node('SolbaramIceCart');var grease:Node3D=w.get_node('SolbaramGreaseCan')
	var anchor:=Vector2(grease.position.x,grease.position.z)
	var wheels:=0;var lowest:=INF;var cart_tris:=0
	var minx:=INF;var maxx:=-INF;var minz:=INF;var maxz:=-INF
	for child in cart.get_children():
		if not child is MeshInstance3D:continue
		cart_tris+=faces(child.mesh).size()
		var wheel:=String(child.name).begins_with('CartWheel_')
		if wheel:wheels+=1
		for p:Vector3 in verts(child.mesh):
			var v:Vector3=cart.transform*(child.transform*p)
			if wheel:lowest=minf(lowest,v.y)
			minx=minf(minx,v.x);maxx=maxf(maxx,v.x);minz=minf(minz,v.z);maxz=maxf(maxz,v.z)
			ck(v.y>=1.299,'cart element below floor')
	ck(wheels==4 and absf(lowest-1.30)<.002,'cart actual wheel floor contact')
	ck(minx>17.4+.25 and maxx<21.6-.25,'cart intersects original hall columns')
	ck(minz>34. and maxz<42.,'cart outside physical apron')
	ck(Rect2(200,560,1300,520).has_point(project(cart.position)) and Rect2(200,560,1300,520).has_point(project(grease.position)),'cart/grease outside ROI')
	var img:Image=Marks.raster(anchor).image;var other:Image=Marks.raster(anchor).image
	ck(img.get_data()==other.get_data(),'marks nondeterministic')
	var affected:=0;var oil:=0;var wet:=0;var dry:=0;var farthest:=0.
	var raw:=img.get_data()
	for y in img.get_height():
		for x in img.get_width():
			var j:=(y*img.get_width()+x)*3
			if raw[j]+raw[j+1]+raw[j+2]>0:affected+=1
			if raw[j]>0:wet+=1
			if raw[j+2]>0:dry+=1
			if raw[j+1]>0:
				oil+=1
				var p:=Marks.ORIGIN+(Vector2(x,y)+Vector2.ONE*.5)*Marks.CELL
				farthest=maxf(farthest,p.distance_to(anchor))
	ck(affected>0 and float(affected)/(img.get_width()*img.get_height())<.04,'marks density invalid')
	ck(wet>0 and oil>0 and dry>0 and farthest<.55,'oil outside service anchor/missing channel')
	var records:Array=apron.material_override.get_meta('mark_records')
	var foot:=0;var foot_roi:=0
	for r:Array in records:
		if r[1] in [0,3]:
			foot+=1
			if Rect2(200,560,1300,520).has_point(project(Vector3(r[0].x,1.30,r[0].y))):foot_roi+=1
	ck(foot==18 and foot_roi==18 and records.size()==26,'footprint projection/count invalid')
	for x in range(-15,46):
		for z in range(-64,58):ck(grids[(x+15)*122+(z+64)]==[w.drawn_height(x,z),w.cast_blocked(Vector3(x,0,z))],'height/cast changed')
	ck(land==var_to_bytes(w._land.mesh.surface_get_arrays(0)),'terrain bytes changed')
	print('DOCK crates=',count,' floats=',floats,' boxes_tris=',boxes_tris,' net_tris=',net_tris,' cart_tris=',cart_tris,' crate projected=',projected,' float_vertex_gap=',float_vertex_gap,' float_mesh_gap=',float_mesh_gap,' cart floor=',lowest,' bbox=',[minx,maxx,minz,maxz])
	print('MARKS coverage=',float(affected)/(img.get_width()*img.get_height()),' wet=',wet,' oil=',oil,' dry=',dry,' max oil distance=',farthest,' footprint=',foot,' ROI=',foot_roi,' oil pixels coord=',project(grease.position))
	print('DockGearTrial checks=',checks,' errors=',failures,' (actual mesh geometry/analytic raster; RTX unverified)')
	w.queue_free();await process_frame;quit(1 if failures else 0)
