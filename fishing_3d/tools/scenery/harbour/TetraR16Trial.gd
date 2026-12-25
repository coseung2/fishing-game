extends SceneTree
const T=preload('res://maps/photoreal/harbour/HarbourTetra.gd')
const H=preload('res://maps/photoreal/Harbour.gd')
var checks:=0;var errors:=0
func _initialize():run.call_deferred()
func ck(ok:bool,msg:String):
	checks+=1
	if not ok:
		errors+=1
		if errors<30:printerr(msg)
func faces(mesh:Mesh)->Array:
	var a:Array=mesh.surface_get_arrays(0);var p:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	var out:Array=[]
	for i in range(0,ix.size(),3):out.append([p[ix[i]],p[ix[i+1]],p[ix[i+2]]])
	return out
func topology(fs:Array,label:String)->float:
	var edges:={};var graph:={};var volume:=0.
	for f:Array in fs:
		var a:Vector3=f[0];var b:Vector3=f[1];var c:Vector3=f[2]
		ck(a.is_finite() and b.is_finite() and c.is_finite() and (c-a).cross(b-a).length_squared()>1e-12,label+' degenerate')
		volume-=a.dot(b.cross(c))/6.
		for pair:Array in [[a,b],[b,c],[c,a]]:
			var x:=str(Vector3i((pair[0]*100000.).round()));var y:=str(Vector3i((pair[1]*100000.).round()));var k:=x+'|'+y if x<y else y+'|'+x
			edges[k]=edges.get(k,Vector2i.ZERO)+Vector2i(1,1 if x<y else -1)
			if not graph.has(x):graph[x]=[]
			if not graph.has(y):graph[y]=[]
			graph[x].append(y);graph[y].append(x)
	for edge:Vector2i in edges.values():ck(edge==Vector2i(2,0),label+' open/reversed edge')
	var seen:={};var queue:Array=[graph.keys()[0]]
	while not queue.is_empty():
		var q=queue.pop_back()
		if seen.has(q):continue
		seen[q]=true;queue.append_array(graph[q])
	ck(seen.size()==graph.size() and volume>0.,label+' disconnected/nonpositive')
	return volume
func source_poses()->Dictionary:
	var west:=H.armour(-34.+7.,56.+3.,func(a:float)->Array:return [Vector3(-3.6,0,-a),Vector3(-1,0,0)],[[.35,1.05],[2.7,.1],[5.,-1.35],[7.1,-3.]],1.62,41)
	west.append_array(H.armour(0.,13.5,func(a:float)->Array:
		var t:=a/13.5*PI*1.12-PI*.62;var out:=Vector3(sin(t),0,-cos(t));return [Vector3(0,0,-57.6)+out*Vector3(3.4,0,2.6),out],[[.35,1.05],[2.7,.1],[5.,-1.35],[7.1,-3.]],1.62,42))
	var east:=H.armour(-34.+2.,34.,func(a:float)->Array:return [Vector3(43.4,0,-a),Vector3(1,0,0)],[[.3,1.0],[2.2,.3],[4.1,-1.1],[5.8,-2.6]],1.5,43)
	east.append_array(H.armour(0.,10.,func(a:float)->Array:
		var t:=a/10.*PI*1.1-PI*.5;var out:=Vector3(sin(t),0,-cos(t));return [Vector3(40,0,-32.)+out*Vector3(3.,0,2.4),out],[[.3,.9],[2.2,-.3],[4.,-1.8]],1.5,44))
	var d:Dictionary={}
	for k in 3:
		var a:Array=[]
		for i in range(k,west.size(),3):a.append(west[i])
		d['HarbourTetraWest_'+str(k)]=a
	d['HarbourTetraEast']=east;return d
func collect(parent:Node3D,expected:Dictionary)->Array:
	var out:Array=[];var seen:Dictionary={}
	for node:MultiMeshInstance3D in parent.get_children():
		var base:String=node.get_meta('source_base');var poses:Array=node.get_meta('source_poses');var ids:Array=node.get_meta('source_indices');var data:Array=node.get_meta('source_custom');var variant:int=node.get_meta('tetra_variant')
		if not seen.has(base):seen[base]={}
		ck(poses.size()==node.multimesh.instance_count and data.size()==poses.size() and ids.size()==poses.size() and node.multimesh.use_custom_data,'batch count')
		ck(node.layers==1 and node.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_ON,'mirror/shadow role changed')
		var fs:=faces(node.multimesh.mesh)
		for i in poses.size():
			var key:int=ids[i];var pose:Transform3D=poses[i];var style:Color=data[i]
			ck(not seen[base].has(key) and pose.is_equal_approx(expected[base][key]),'pose duplicate/changed')
			seen[base][key]=true
			ck(style.r>=0. and style.r<=1. and style.g>=0. and style.g<=1. and style.b>=0. and style.b<=1. and style.a==1.,'invalid custom data')
			if DisplayServer.get_name()!='headless':
				ck(node.multimesh.get_instance_transform(i).is_equal_approx(pose),'actual MM transform changed')
				ck(node.multimesh.get_instance_custom_data(i).is_equal_approx(style),'actual custom data changed')
			out.append({'id':base+':'+str(key),'pose':pose,'faces':fs,'variant':variant,'style':style})
	for b in expected:ck(seen[b].size()==expected[b].size(),'missing source pose')
	return out
func build_batches(parent:Node3D,expected:Dictionary):
	for k in 3:T.batch_variants(parent,expected['HarbourTetraWest_'+str(k)],Color(['77756d','686962','858179'][k]),60+k,'HarbourTetraWest_'+str(k))
	T.batch_variants(parent,expected['HarbourTetraEast'],Color('777670'),63,'HarbourTetraEast')
func ray(x:float,y:float,b:Basis)->Vector3:
	var f:=tan(deg_to_rad(35.));return (b*Vector3((x-960.)*f/540.,(540.-y)*f/540.,-1.)).normalized()
func trace(groups:Array,eye:Vector3,direction:Vector3,mirror:bool=false)->Dictionary:
	var best:=INF;var result:={}
	for g:Dictionary in groups:
		var pose:Transform3D=g.pose;var delta:Vector3=pose.origin-eye;var dist:float=direction.dot(delta)
		if dist<0. or (delta-direction*dist).length()>3.:continue
		var inv:Transform3D=pose.affine_inverse();var o:Vector3=inv*eye;var q:Vector3=(inv.basis*direction).normalized()
		for i in g.faces.size():
			var f:Array=g.faces[i];var h=Geometry3D.ray_intersects_triangle(o,q,f[0],f[1],f[2])
			if h==null:continue
			var p:Vector3=pose*h
			if mirror and p.y<0.:continue
			var depth:float=eye.distance_to(p)
			if depth<best:
				best=depth;result={'id':g.id,'dist':depth,'y':p.y,'tri':i,'v':g.variant}
	return result
func roi_report(groups:Array,label:String):
	var eye:=Vector3(-2.2,4.5,-22);var view:=Basis.from_euler(Vector3(deg_to_rad(-34.),deg_to_rad(52.),0.));var direct:={};var reflection:={};var wet:=0;var dry:=0;var cap:=0;var core:=0
	for y in range(312,350,5):
		for x in range(1228,1295,5):
			var dir:=ray(x,y,view);var hit:=trace(groups,eye,dir)
			if not hit.is_empty():
				direct[hit.id]=direct.get(hit.id,0)+1
				if hit.y<0.:wet+=1
				else:dry+=1
				if hit.tri<84:core+=1
				elif hit.v==0 and (hit.tri-84)%220>=200:cap+=1
			if dir.y>=-.0001:continue
			var dw:float=-eye.y/dir.y
			if not hit.is_empty() and float(hit.dist)<dw-.01:continue
			var r:=trace(groups,eye+dir*dw+Vector3.UP*.002,dir.bounce(Vector3.UP),true)
			if not r.is_empty():reflection[r.id]=reflection.get(r.id,0)+1
	print('END ROI ',label,' direct IDs=',direct,' wet=',wet,' dry=',dry,' core=',core,' healthy cap hits=',cap,' planar reflection IDs=',reflection)
func run():
	var args:=OS.get_cmdline_user_args()
	if args.is_empty():quit(2);return
	var old:=GDScript.new();old.source_code=FileAccess.get_file_as_string(args[0])
	if old.reload()!=OK:quit(2);return
	var old_meshes:=[]
	for seed in range(60,64):
		var original:Mesh=old.call('mesh',seed);old_meshes.append(faces(original));var original_faces:Array=old_meshes[-1]
		ck(faces(T.mesh(seed,0))==original_faces,'healthy positions differ from actual original geometry')
		for v in 4:
			var m:=T.mesh(seed,v);var fs:=faces(m);var count:int=[964,982,982,1000][v]
			ck(fs.size()==count,'triangle budget');var volume:=topology(fs,'%d_%d'%[seed,v]);ck(var_to_bytes(m.surface_get_arrays(0))==var_to_bytes(T.mesh(seed,v).surface_get_arrays(0)),'determinism')
			ck(fs.slice(0,84)==original_faces.slice(0,84),'core changed')
			var p:PackedVector3Array=m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			for l in T.DIRECTIONS.size():
				var shortness:=.91+.09*(.5+.5*sin(seed*1.7+l*.91));var tip:Vector3=T.DIRECTIONS[l].normalized()*(.36+(1.155-.36)*shortness)
				var best:=INF
				for q:Vector3 in p:best=minf(best,q.distance_to(tip))
				ck(best<.00001,'axis tip changed')
			print('TETRA ',seed,' variant=',v,' tris=',count,' volume=',volume)
	var expected:=source_poses();var a:=Node3D.new();var b:=Node3D.new();root.add_child(a);root.add_child(b);build_batches(a,expected);build_batches(b,expected)
	var ga:=collect(a,expected);var gb:=collect(b,expected);var source:Array=[];var sum:=0
	ck(ga.size()==307 and ga.size()==gb.size(),'original total')
	for i in ga.size():
		var row:Dictionary=ga[i];ck(row.id==gb[i].id and row.variant==gb[i].variant and row.style==gb[i].style,'deterministic regroup/style')
		sum+=row.faces.size();var k:int=3 if row.id.begins_with('HarbourTetraEast') else int(row.id.get_slice(':',0).right(1))
		source.append({'id':row.id,'pose':row.pose,'faces':old_meshes[k],'variant':0})
	ck(sum<=307000 and a.get_child_count()<=16,'frame geometry budget')
	roi_report(source,'original');roi_report(ga,'candidate')
	print('TetraR16Trial checks=',checks,' errors=',errors,' total tris=',sum,' batches=',a.get_child_count(),' (Godot geometry; RTX unverified)')
	a.free();b.free();quit(1 if errors else 0)
