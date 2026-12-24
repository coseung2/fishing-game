extends SceneTree
const Harbour=preload('res://maps/photoreal/Harbour.gd')
const Tetra=preload('res://maps/photoreal/harbour/HarbourTetra.gd')
const Timber=preload('res://maps/photoreal/Timber.gd')
const Map=preload('res://maps/EstuaryBreakwater.gd')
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

func expected_beach(w)->Array:
	# Verbatim original random draw protocol, run before new beach then reset
	# the private RNG state. _woods/_beach_grass do not consume this stream.
	for i in 1300:
		var x:float=w._build_randf_range(-148,-8);var z:float=w._build_randf_range(44,148)
		if z-w.zs(x)<11:continue
		w._build_randf_range(7,13);w._build_randf()
	for i in 2400:
		var x:float=w._build_randf_range(-20,148);var z:float=w._build_randf_range(74,148)
		if absf(x-54)<10 and z<118:continue
		w._build_randf();w._build_randf_range(8,14)
	for i in 2600:
		w._build_randf_range(-115,-8);w._build_randf_range(5,14);w._build_randf();w._build_randf();w._build_randf_range(.25,.6)
	var result:Array=[]
	for i in 10:
		var x:float=w._build_randf_range(-100,-14);var off:float=w._build_randf_range(1,6);var wide:float=w._build_randf_range(1.5,3.5);var turned:float=w._build_randf()*TAU
		result.append(Vector4(x,off,wide,turned))
	for i in 900:
		w._build_randf_range(36,110);w._build_randf_range(-.3,1.8);w._build_randf();w._build_randf();w._build_randf_range(.6,1.4)
	return result

func basis(pitch:float,yaw:float)->Basis:return Basis.from_euler(Vector3(deg_to_rad(pitch),deg_to_rad(yaw),0.))
func pixel(p:Vector3,eye:Vector3,view:Basis)->Vector2:
	var q:=view.inverse()*(p-eye)
	if q.z>=-.1:return Vector2.INF
	return Vector2(960.+540.*q.x/(-q.z*tan(deg_to_rad(35.))),540.-540.*q.y/(-q.z*tan(deg_to_rad(35.))))
func ray(x:float,y:float,view:Basis)->Vector3:
	var f:=tan(deg_to_rad(35.))
	return (view*Vector3((x-960.)*f/540.,(540.-y)*f/540.,-1.)).normalized()
func hit_report(groups:Array,eye:Vector3,view:Basis,roi:Rect2,step:int)->Dictionary:
	var hits=0;var wet=0;var dry=0;var cap=0;var core=0;var seen:={}
	for y in range(int(roi.position.y),int(roi.end.y),step):
		for x in range(int(roi.position.x),int(roi.end.x),step):
			var direction:=ray(x,y,view)
			var best:=INF;var result:={}
			for g:Dictionary in groups:
				var pos:Vector3=g.pose.origin
				var d:=pos-eye
				var forward:=direction.dot(d)
				if forward<0. or (d-direction*forward).length()>3.0:continue
				var inv:Transform3D=g.pose.affine_inverse()
				var o:=inv*eye;var q:Vector3=(inv.basis*direction).normalized()
				for i in g.faces.size():
					var f:Array=g.faces[i]
					var h=Geometry3D.ray_intersects_triangle(o,q,f[0],f[1],f[2])
					if h==null:continue
					var world_h:Vector3=g.pose*h
					var dist:=eye.distance_to(world_h)
					if dist<best:
						best=dist;result={'id':g.id,'y':world_h.y,'tri':i,'variant':g.get('variant',0)}
			if result.is_empty():continue
			hits+=1;seen[result.id]=true
			if result.y<0.:wet+=1
			else:dry+=1
			if result.tri<84:core+=1
			elif result.variant==0 and (result.tri-84)%220>=200:cap+=1
	return {'hits':hits,'wet':wet,'dry':dry,'units':seen.size(),'core':core,'caps':cap}

func run():
	var w=load('res://maps/MapCatalog.gd').create('estuary_breakwater')
	w.add_child(w.sun);w.add_child(w.reflection);w.reflection.add_child(w.mirror)
	w.scanned=true;w._learn_look();w._made=true;w.enable_private_construction_rng();w._seed_construction(31337)
	preload('res://assets/Props.gd').bind_place(w)
	w.terrain();root.add_child(w)
	await physics_frame;await physics_frame
	w.process_mode=Node.PROCESS_MODE_DISABLED
	var land:=var_to_bytes(w._land.mesh.surface_get_arrays(0))
	var grid:Array=[]
	for x in range(-15,46):
		for z in range(-64,58):grid.append([w.drawn_height(x,z),w.cast_blocked(Vector3(x,0,z))])
	w.breakwater()
	var rs:int=w._construction_rng.state;var ms:int=w.motion_rng.state
	var cols:int=w.find_children('*','CollisionObject3D',true,false).size()
	w.tetrapods()
	ck(rs==w._construction_rng.state and ms==w.motion_rng.state and cols==w.find_children('*','CollisionObject3D',true,false).size(),'west tetra changed game state')
	w.lighthouse(Vector3(0,w.DECK,w.HEAD_Z),Color('c8352d'));w.east_breakwater();w.quay();w.village()
	var before_rng:int=w._construction_rng.state;var before_motion:int=w.motion_rng.state
	var before_colliders:int=w.find_children('*','CollisionObject3D',true,false).size()
	var expected:=expected_beach(w);var end_rng:int=w._construction_rng.state;w._construction_rng.state=before_rng
	w.beach()
	print('BEACH_STATE expected_rng=',end_rng,' actual_rng=',w._construction_rng.state,' motion before=',before_motion,' after=',w.motion_rng.state,' colliders before=',before_colliders,' after=',w.find_children('*','CollisionObject3D',true,false).size())
	ck(w._construction_rng.state==end_rng,'beach private placement RNG changed')
	# _woods is unchanged and creates tree colliders by design; compare its
	# standalone actual delta and motion stream to the beach postcondition.
	var old=load('res://maps/MapCatalog.gd').create('estuary_breakwater')
	old.add_child(old.sun);old.add_child(old.reflection);old.reflection.add_child(old.mirror)
	old.scanned=true;old._learn_look();old._made=true;old.enable_private_construction_rng();old._seed_construction(31337)
	old.terrain()
	old._construction_rng.state=before_rng;old.motion_rng.state=before_motion
	var old_cols:int=old.find_children('*','CollisionObject3D',true,false).size()
	old._woods()
	ck(w.motion_rng.state==old.motion_rng.state,'beach motion stream differs from unchanged woods')
	ck(w.find_children('*','CollisionObject3D',true,false).size()-before_colliders==old.find_children('*','CollisionObject3D',true,false).size()-old_cols,'beach new collision outside unchanged woods')
	old.free()
	var west:=Harbour.armour(-w.ROOT_Z+7.,-w.HEAD_Z+3.,func(a:float)->Array:return [Vector3(-3.6,0.,-a),Vector3(-1,0,0)],[[.35,1.05],[2.7,.10],[5.,-1.35],[7.1,-3.]],1.62,41)
	west.append_array(Harbour.armour(0.,13.5,func(a:float)->Array:
		var t:=a/13.5*PI*1.12-PI*.62;var out:=Vector3(sin(t),0,-cos(t))
		return [Vector3(0,0,w.HEAD_Z-1.6)+out*Vector3(3.4,0,2.6),out],[[.35,1.05],[2.7,.10],[5.,-1.35],[7.1,-3.]],1.62,42))
	var east:=Harbour.armour(-w.ROOT_Z+2.,34.,func(a:float)->Array:return [Vector3(w.EAST_X+3.4,0,-a),Vector3(1,0,0)],[[.3,1.0],[2.2,.3],[4.1,-1.1],[5.8,-2.6]],1.5,43)
	east.append_array(Harbour.armour(0.,10.,func(a:float)->Array:
		var t:=a/10.*PI*1.1-PI*.5;var out:=Vector3(sin(t),0,-cos(t))
		return [Vector3(w.EAST_X,0,-32.)+out*Vector3(3.,0,2.4),out],[[.3,.9],[2.2,-.3],[4.,-1.8]],1.5,44))
	var groups:Array=[];var total:=0;var tetra_tris:=0
	for k in 4:
		var base:='HarbourTetraWest_'+str(k) if k<3 else 'HarbourTetraEast'
		var target:Array=east if k==3 else []
		if k<3:
			for j in range(k,west.size(),3):target.append(west[j])
		var seen:={}
		for node in w.get_children():
			if not node is MultiMeshInstance3D or node.get_meta('source_base','')!=base:continue
			var mm:MultiMesh=node.multimesh
			var v:int=node.get_meta('tetra_variant')
			var topo:=topology(mm.mesh,str(node.name),1)
			ck(topo.tris==[964,982,982,1000][v],'tetra variant budget not exact')
			var f:=faces(mm.mesh)
			var source:Array=node.get_meta('source_poses');var ids:Array=node.get_meta('source_indices')
			var styles:Array=node.get_meta('source_custom')
			ck(source.size()==mm.instance_count and ids.size()==mm.instance_count and styles.size()==mm.instance_count and mm.use_custom_data,'variant source metadata count')
			for j in mm.instance_count:
				var original:int=ids[j]
				var pose:Transform3D=source[j]
				ck(not seen.has(original) and original>=0 and original<target.size(),'tetra source index duplicate/out of range')
				seen[original]=true
				ck(pose.is_equal_approx(target[original]),'tetra source transform changed')
				if DisplayServer.get_name()!='headless':ck(mm.get_instance_transform(j).is_equal_approx(pose),'GPU instance transform differs')
				groups.append({'id':str(k)+'_'+str(original),'pose':pose,'faces':f,'variant':v})
			total+=mm.instance_count
			tetra_tris+=mm.instance_count*topo.tris
			print('TETRA_GROUP ',k,' variant=',v,' units=',mm.instance_count,' topo=',topo)
		ck(seen.size()==target.size(),'tetra source count changed')
	ck(total==307 and tetra_tris<=307000,'tetra total count/budget')
	var rock_tris:=0;var rock_shells:=0;var projected:=0;var projected_meshes:=0;var supports:=0
	var bview:=basis(-3.,96.);var sizes:Array[float]=[];var bands:={};var rock_groups:Array=[];var wet:=0;var group_ids:={}
	for node in w.get_children():
		if not node is MeshInstance3D or not String(node.name).begins_with('SolbaramBeachBoulder_'):continue
		var group:int=node.get_meta('beach_group')
		ck(group>=0 and group<expected.size() and (node.get_meta('source_anchor') as Vector4).is_equal_approx(expected[group]),'original anchor changed')
		ck(node.find_children('*','CollisionObject3D',true,false).is_empty(),'beach rock added collider')
		group_ids[group]=true
		var t:=topology(node.mesh,String(node.name),1);rock_tris+=t.tris;rock_shells+=t.shells
		var box:AABB=node.mesh.get_aabb()
		var span:=maxf(box.size.x,box.size.z);sizes.append(span)
		ck(span>=.27 and span<=2.5,'actual boulder horizontal size out of range '+str(span))
		var d:float=w.zs(node.position.x)-node.position.z
		bands[floori(d)]=true
		ck(d>.35,'rock on accessible dry land')
		var hit:=false;var buried:=0;var crosses:bool=box.position.y+node.position.y<0. and box.end.y+node.position.y>0.
		if crosses:wet+=1
		for v:Vector3 in node.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var wp:Vector3=node.transform*v
			ck(wp.y<=.4801,'crown too tall')
			if wp.y<=w.drawn_height(wp.x,wp.z)-.050:buried+=1;supports+=1
			if Rect2(1080,515,550,90).has_point(pixel(wp,Vector3(-14,2.6,43),bview)):
				hit=true;projected+=1
		ck(buried>10,'actual buried base missing')
		if hit:projected_meshes+=1
		rock_groups.append({'id':String(node.name),'pose':node.transform,'faces':faces(node.mesh)})
	ck(rock_shells>=25 and group_ids.size()>=8 and supports>90 and projected_meshes>0 and bands.size()>=3,'beach actual support/ROI/scatter missing')
	sizes.sort()
	print('BEACH_BOUNDS actual sizes=',[sizes[0],sizes[-1]],' groups=',group_ids.size(),' cross shore bands=',bands.keys(),' wet-crossing rocks=',wet)
	print('BEACH_ROI ',hit_report(rock_groups,Vector3(-14,2.6,43),bview,Rect2(1080,515,550,90),8))
	for x in range(-15,46):
		for z in range(-64,58):ck(grid[(x+15)*122+(z+64)]==[w.drawn_height(x,z),w.cast_blocked(Vector3(x,0,z))],'terrain/cast changed')
	ck(land==var_to_bytes(w._land.mesh.surface_get_arrays(0)),'terrain bytes changed')
	print('BEACH meshes=',rock_groups.size(),' tris=',rock_tris,' shells=',rock_shells,' embedded vertices=',supports,' ROI meshes=',projected_meshes,' vertices=',projected,' RNG=',end_rng)
	print('SEA_ROI ',hit_report(groups,Vector3(-.6,3.62,-16),basis(-16.,62.),Rect2(0,520,800,370),40))
	print('END_ROI ',hit_report(groups,Vector3(-2.2,4.5,-22),basis(-34.,52.),Rect2(1228,312,67,38),5))
	print('TetraStrataTrial checks=',checks,' errors=',errors,' tetra units=',total,' total tetra tris=',tetra_tris,' beach tris=',rock_tris,' colliders=',before_colliders,' (geometry and ray projection only; RTX unverified)')
	w.queue_free();await process_frame;quit(1 if errors else 0)
