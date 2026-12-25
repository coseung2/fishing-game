extends SceneTree
const Harbour=preload('res://maps/photoreal/Harbour.gd')
const Tetra=preload('res://maps/photoreal/harbour/HarbourTetra.gd')
var checks:=0
var errors:=0
func _initialize():run.call_deferred()
func ck(ok:bool,msg:String):
	checks+=1
	if not ok:
		errors+=1
		if errors<30:printerr(msg)
func faces(mesh:Mesh)->Array:
	var a:Array=mesh.surface_get_arrays(0);var p:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	var out:Array=[]
	if ix.is_empty():
		for i in range(0,p.size(),3):out.append([p[i],p[i+1],p[i+2]])
	else:
		for i in range(0,ix.size(),3):out.append([p[ix[i]],p[ix[i+1]],p[ix[i+2]]])
	return out
func key(p:Vector3)->String:return str(Vector3i((p*100000.).round()))
func topology(mesh:Mesh,label:String,wanted:int)->Dictionary:
	var e:={};var graph:={};var volumes:={};var count:=0
	for f:Array in faces(mesh):
		var a:Vector3=f[0];var b:Vector3=f[1];var c:Vector3=f[2];var normal:=(c-a).cross(b-a)
		ck(a.is_finite() and b.is_finite() and c.is_finite() and normal.length_squared()>1e-15,label+' degenerate')
		var aa:=key(a);var bb:=key(b);var cc:=key(c)
		for pair:Array in [[aa,bb],[bb,cc],[cc,aa]]:
			var x:String=pair[0];var y:String=pair[1]
			var k:=x+'|'+y if x<y else y+'|'+x
			e[k]=e.get(k,Vector2i.ZERO)+Vector2i(1,1 if x<y else -1)
			if not graph.has(x):graph[x]=[]
			if not graph.has(y):graph[y]=[]
			graph[x].append(y);graph[y].append(x)
		volumes[aa]=volumes.get(aa,0.)-a.dot(b.cross(c))/6.
		count+=1
	for v in e.values():ck(v==Vector2i(2,0),label+' edge not closed')
	var seen:={};var shells:=0;var total:=0.
	for x in graph:
		if seen.has(x):continue
		var queue:Array=[x];var volume:=0.
		while not queue.is_empty():
			var v=queue.pop_back()
			if seen.has(v):continue
			seen[v]=true;volume+=volumes.get(v,0.)
			for y in graph[v]:
				if not seen.has(y):queue.append(y)
		ck(volume>0.,label+' shell nonpositive volume')
		shells+=1;total+=volume
	ck(shells==wanted,label+' unexpected connected shells')
	return {'tris':count,'shells':shells,'volume':total}


func digest(x:Variant)->String:
	var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256);h.update(var_to_bytes(x));return h.finish().hex_encode()
func expected_poses(w)->Array:
	var west:=Harbour.armour(-w.ROOT_Z+7.,-w.HEAD_Z+3.,func(a:float)->Array:return [Vector3(-3.6,0.,-a),Vector3(-1,0,0)],[[.35,1.05],[2.7,.10],[5.,-1.35],[7.1,-3.]],1.62,41)
	west.append_array(Harbour.armour(0.,13.5,func(a:float)->Array:
		var t:=a/13.5*PI*1.12-PI*.62;var out:=Vector3(sin(t),0,-cos(t))
		return [Vector3(0,0,w.HEAD_Z-1.6)+out*Vector3(3.4,0,2.6),out],[[.35,1.05],[2.7,.10],[5.,-1.35],[7.1,-3.]],1.62,42))
	var east:=Harbour.armour(-w.ROOT_Z+2.,34.,func(a:float)->Array:return [Vector3(w.EAST_X+3.4,0,-a),Vector3(1,0,0)],[[.3,1.0],[2.2,.3],[4.1,-1.1],[5.8,-2.6]],1.5,43)
	east.append_array(Harbour.armour(0.,10.,func(a:float)->Array:
		var t:=a/10.*PI*1.1-PI*.5;var out:=Vector3(sin(t),0,-cos(t))
		return [Vector3(w.EAST_X,0,-32.)+out*Vector3(3.,0,2.4),out],[[.3,.9],[2.2,-.3],[4.,-1.8]],1.5,44))
	return [west,east]
func ratios(mesh:Mesh,seed_value:int)->Array:
	var arr:=mesh.surface_get_arrays(0);var v:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
	var result:Array=[]
	for l in 4:
		var axis:Vector3=Tetra.DIRECTIONS[l].normalized()
		var shortness:=.91+.09*(.5+.5*sin(seed_value*1.7+l*.91))
		var end:=.36+(1.155-.36)*shortness
		var bevel:=.36+(1.105-.36)*shortness
		var cap_r:=0.;var bevel_r:=0.
		for p:Vector3 in v:
			var z:=p.dot(axis);var r:float=(p-axis*z).length()
			if absf(z-end)<.003:cap_r=maxf(cap_r,r)
			if absf(z-bevel)<.003:bevel_r=maxf(bevel_r,r)
		var ell:=end*1178./908.
		result.append([2.*cap_r/ell,2.*bevel_r/ell])
	return result
func sample(mesh:Mesh)->PackedVector3Array:
	var v:PackedVector3Array=mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var seen:Dictionary={};var out:=PackedVector3Array()
	for p:Vector3 in v:
		var k:=key(p)
		if seen.has(k):continue
		seen[k]=true
		out.append(p)
	return out
# Actual vertex proximity. Spatial hash world points, not camera.
# Vertex distance bounds the surface gap above; not a support solver.
func contacts(units:Array,w)->Dictionary:
	const CELL:=.34
	var bins:Dictionary={};var near:Dictionary={};var grounded:Dictionary={};var support:Dictionary={}
	for i in units.size():
		var unit:Dictionary=units[i]
		var pv:PackedVector3Array=unit.points
		for j in range(0,pv.size(),2):
			var p:Vector3=unit.pose*pv[j]
			if p.y<w.drawn_height(p.x,p.z)+.06:grounded[i]=true
			var cell:=Vector3i((p/CELL).floor())
			for dx in range(-1,2):
				for dy in range(-1,2):
					for dz in range(-1,2):
						for item:Array in bins.get(cell+Vector3i(dx,dy,dz),[]):
							var other:int=item[0]
							if other==i:continue
							var q:Vector3=item[1]
							var dist:=p.distance_to(q)
							if dist>CELL:continue
							var pair:=Vector2i(other,i)
							near[pair]=minf(near.get(pair,INF),dist)
							if dist<=.20:
								if p.y>=q.y:support[i]=true
								else:support[other]=true
			if not bins.has(cell):bins[cell]=[]
			bins[cell].append([i,p])
	var touching:=0;var close:=0;var closeunits:Dictionary={}
	for pair:Vector2i in near:
		var d:float=near[pair]
		if d<=.20:touching+=1;closeunits[pair.x]=true;closeunits[pair.y]=true
		if d<=.34:close+=1
	var unsupported:=0
	for i in units.size():
		if not support.has(i) and not grounded.has(i):unsupported+=1
	var crossed:=0
	for pair:Vector2i in near:
		var a:Dictionary=units[pair.x];var b:Dictionary=units[pair.y]
		if _penetrates(a,b) or _penetrates(b,a):crossed+=1
	return {'pairs_le_20cm':touching,'pairs_le_34cm':close,'units_contact_le_20cm':closeunits.size(),'ground_supported':grounded.size(),'sample_support_unknown':unsupported,'sample_overlap_pairs':crossed}
func _penetrates(a:Dictionary,b:Dictionary)->bool:
	var inv:Transform3D=b.pose.affine_inverse()
	var box:AABB=b.box
	var points:PackedVector3Array=a.points
	for i in range(2,points.size(),maxi(1,points.size()/24)):
		var p:Vector3=inv*(a.pose*points[i])
		if not box.grow(-.002).has_point(p):continue
		var direction:=Vector3(.831,.364,.420).normalized()
		var hit:Array[float]=[]
		for f:Array in b.faces:
			var q=Geometry3D.ray_intersects_triangle(p,direction,f[0],f[1],f[2])
			if q!=null:
				var d:float=(q-p).dot(direction)
				if d>.002:hit.append(d)
		hit.sort();var count:=0;var prev:=-INF
		for d:float in hit:
			if d-prev>.00001:count+=1;prev=d
		if count%2==1:return true
	return false
func run()->void:
	var args:=OS.get_cmdline_user_args();var mode:=args[0] if args.size()>0 else 'candidate'
	var w=load('res://maps/MapCatalog.gd').create('estuary_breakwater')
	w.add_child(w.sun);w.add_child(w.reflection);w.reflection.add_child(w.mirror)
	w.scanned=true;w._learn_look();w._made=true;w.enable_private_construction_rng();w._seed_construction(31337)
	preload('res://assets/Props.gd').bind_place(w)
	# Exact height interpolation, no unrelated terrain mesh or beach build.
	w.noise.seed=9003;w.noise.frequency=.05;w._ground_step=1.3;w._ground_half=149.5
	root.add_child(w);await physics_frame;w.process_mode=Node.PROCESS_MODE_DISABLED
	var expected:=expected_poses(w)
	var grid:Array=[]
	for x in range(-15,46):
		for z in range(-64,58):grid.append([w.height(x,z),w.drawn_height(x,z),w.cast_blocked(Vector3(x,0,z))])
	w.breakwater()
	var rs:int=w._construction_rng.state;var ms:int=w.motion_rng.state
	var col:int=w.find_children('*','CollisionObject3D',true,false).size()
	w.tetrapods()
	ck(rs==w._construction_rng.state and ms==w.motion_rng.state and col==w.find_children('*','CollisionObject3D',true,false).size(),'west game state changed')
	w.lighthouse(Vector3(0,w.DECK,w.HEAD_Z),Color('c8352d'));w.east_breakwater()
	var groups:Array=[];var count:=0;var tris:=0;var caps:Array[float]=[];var bevels:Array[float]=[]
	for k in 4:
		var label:='HarbourTetraWest_'+str(k) if k<3 else 'HarbourTetraEast'
		var target:Array=expected[1] if k==3 else []
		if k<3:
			for j in range(k,expected[0].size(),3):target.append(expected[0][j])
		var seen:Dictionary={}
		for node in w.get_children():
			if not node is MultiMeshInstance3D or node.get_meta('source_base','')!=label:continue
			var mm:MultiMesh=node.multimesh
			var v:int=node.get_meta('tetra_variant')
			var t:=topology(mm.mesh,str(node.name),1)
			var f:=faces(mm.mesh);var pts:=sample(mm.mesh)
			var rat:=ratios(mm.mesh,60+k)
			for r:Array in rat:
				caps.append(r[0]);bevels.append(r[1])
				if mode!='baseline':ck(r[0]>=.22 and r[0]<=.31 and r[1]>=.30 and r[1]<=.42,'manufacturer bevel ratio')
			var source:Array=node.get_meta('source_poses');var ids:Array=node.get_meta('source_indices')
			for i in source.size():
				var id:int=ids[i];var pose:Transform3D=source[i]
				ck(id>=0 and id<target.size() and not seen.has(id) and pose.is_equal_approx(target[id]),'original interlock pose/scale changed')
				seen[id]=true
				groups.append({'label':label,'id':id,'pose':pose,'faces':f,'points':pts,'box':mm.mesh.get_aabb()})
			count+=source.size();tris+=source.size()*int(t.tris)
			print('TETRA_MOLD ',label,' v=',v,' count=',source.size(),' topo=',t,' cap/bevel=',rat)
		ck(seen.size()==target.size(),'source count')
	ck(count==307 and tris<=440000,'actual instance/budget')
	groups.sort_custom(func(a,b):return a.label<b.label if a.label!=b.label else a.id<b.id)
	var poses:Array=groups.map(func(one:Dictionary):return [one.label,one.id,one.pose])
	var colliders:Array=[]
	for n in w.find_children('*','CollisionShape3D',true,false):colliders.append([str(n.name),n.global_transform,n.shape.get_class()])
	var state:={'poses':digest(poses),'colliders':digest(colliders),'grid':digest(grid),'rng':str(w._construction_rng.state),'motion':str(w.motion_rng.state)}
	var stats:=contacts(groups,w)
	caps.sort();bevels.sort()
	print('TETRA_STATE ',state)
	print('TETRA_CONTACT ',stats)
	print('TETRA_DIMENSION cap=',[caps[0],caps[-1]],' bevel=',[bevels[0],bevels[-1]],' nominal east/west sizes (existing)',[1.5,1.62])
	if mode=='baseline':
		var f:=FileAccess.open(args[1],FileAccess.WRITE)
		f.store_string(JSON.stringify({'state':state,'stats':stats}))
	else:
		var old:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(args[1]))
		for k in state:ck(state[k]==old.state[k],'baseline game invariant '+k)
		ck(stats.pairs_le_20cm>=old.stats.pairs_le_20cm*.90,'contact regression')
		ck(stats.sample_support_unknown<=old.stats.sample_support_unknown+3,'support regression')
	print('TETRA_MOLD_TRIAL checks=',checks,' errors=',errors,' units=',count,' tris=',tris,' (CPU geometry only, RTX unverified)')
	preload('res://assets/Props.gd').release()
	w.queue_free();await process_frame;quit(1 if errors else 0)
