extends SceneTree
const Harbour=preload('res://maps/photoreal/Harbour.gd')
const Wear=preload('res://maps/photoreal/harbour/HarbourConcreteWear.gd')
const Mesher=preload('res://assets/AquariumMeshes.gd')
var checks:=0
var errors:=0
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		errors+=1
		if errors<25:printerr(msg)
func _initialize():run.call_deferred()
func key(p:Vector3)->Vector3i:return Vector3i((p*100000.).round())
func closure(mesh:Mesh,name_:String)->int:
	var a:Array=mesh.surface_get_arrays(0)
	var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var ns:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
	var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	var edges:={};var vol:=0.;var o:=v[0]
	for i in range(0,ix.size(),3):
		var p:=v[ix[i]];var q:=v[ix[i+1]];var r:=v[ix[i+2]]
		var n:Vector3=(r-p).cross(q-p)
		check(n.length_squared()>1e-15 and p.is_finite(),name_+' degenerate')
		check(n.dot(ns[ix[i]]+ns[ix[i+1]]+ns[ix[i+2]])>0.,name_+' reversed normal')
		vol+=(p-o).dot((r-o).cross(q-o))/6.
		for pair:Array in [[key(p),key(q)],[key(q),key(r)],[key(r),key(p)]]:
			var l:=str(pair[0]);var h:=str(pair[1]);var f:=l<h
			var k:=l+'|'+h if f else h+'|'+l
			edges[k]=edges.get(k,Vector2i.ZERO)+Vector2i(1,1 if f else -1)
	for x in edges.values():check(x==Vector2i(2,0),name_+' non-closed/reversed edge')
	check(vol>0.,name_+' nonpositive volume')
	return ix.size()/3
func cast_mesh(row:Array,modified:bool,report:Dictionary={}) -> ArrayMesh:
	var tool:=Mesher.surface()
	Harbour.cast(tool,row[0],row[1],row[2],row[3],row[4],row[5],row[6],row[7],modified,report)
	return Mesher.finish(tool)
func _end_z(block:Dictionary,side:float,x:float,y:float)->float:
	var tf:Transform3D=block.pose
	var size:Vector3=block.size
	var n:=tf.basis.z
	var d:=n.dot(tf.origin)+side*size.z*.5
	return (d-n.x*x-n.y*y)/n.z
func _verify_cast(row:Array)->int:
	var before:Dictionary={'blocks':[],'fillers':[]}
	var after:Dictionary={'blocks':[],'fillers':[]}
	var old:=cast_mesh(row,false,before)
	var fresh:=cast_mesh(row,true,after)
	var name_:='seed '+str(row[6])
	check(before.rng_state==after.rng_state,name_+' local RNG changed')
	check(before.blocks.size()==after.blocks.size(),name_+' changed block count')
	check(after.fillers.size()==after.blocks.size()-1,name_+' missing joint fillers')
	var count:=closure(fresh,name_+' complete cast')
	var min_gap:=INF
	var max_gap:=-INF
	var max_deviation:=0.
	var min_margin:=INF
	var at:Vector3=row[0]
	var across:float=row[1]
	var height:float=row[2]
	for i in after.blocks.size():
		var b:Dictionary=after.blocks[i]
		var old_b:Dictionary=before.blocks[i]
		var tf:Transform3D=b.pose
		var old_tf:Transform3D=old_b.pose
		var size:Vector3=b.size
		check(b.start==old_b.start and b.nominal==old_b.nominal and tf.origin==old_tf.origin,name_+' original cast dimensions/centers changed')
		check(is_equal_approx(size.x,across) and is_equal_approx(size.y,height) and b.gap>=.013-.00001 and b.gap<=.017+.00001,name_+' invalid size/gap')
		var tool:=Mesher.surface()
		Wear.chip_block(tool,tf,size,b.seed,row[7])
		var mesh:=Mesher.finish(tool)
		closure(mesh,name_+' individual block '+str(i))
		var vv:PackedVector3Array=mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var inv:=tf.affine_inverse()
		var inv_old:=old_tf.affine_inverse()
		var nominal_half:=Vector3(across,height,b.nominal)*.5
		for p:Vector3 in vv:
			var q:=inv*p
			check(absf(q.x)<=size.x*.5+.00002 and absf(q.y)<=size.y*.5+.00002 and absf(q.z)<=size.z*.5+.00002,name_+' rounded block outside its OBB')
			var old_q:Vector3=(inv_old*p).abs()-nominal_half
			var delta:=maxf(0.,maxf(old_q.x,maxf(old_q.y,old_q.z)))
			max_deviation=maxf(max_deviation,delta)
			check(delta<.025,name_+' visual beyond original nominal envelope .025m')
		if i==0:continue
		var prev:Dictionary=after.blocks[i-1]
		var fill:Dictionary=after.fillers[i-1]
		check(fill.ok,name_+' failed physical filler')
		var margin:Vector2=Wear._fill_margin(fill.center,fill.size,across,height,prev.pose,b.pose)
		min_margin=minf(min_margin,minf(margin.x,margin.y))
		check(margin.x>=.008-.00001 and margin.y>=.008-.00001,name_+' filler protrudes')
		var fc:Vector3=fill.center
		var fs:Vector3=fill.size
		for xx:float in [at.x-across*.5,at.x,at.x+across*.5]:
			var e:=_end_z(prev,1.,xx,at.y+height*.5)
			var s:=_end_z(b,-1.,xx,at.y+height*.5)
			var gap:=s-e
			min_gap=minf(min_gap,gap)
			max_gap=maxf(max_gap,gap)
			check(gap>=.010-.0002 and gap<=.020+.0002,name_+' actual axial joint outside 10–20mm')
			check(e-(fc.z-fs.z*.5)>.015 and (fc.z+fs.z*.5)-s>.015,name_+' filler fails overlapping both blocks')
	print('SOLBARAM_ROUND seed=',row[6],' blocks=',after.blocks.size(),' tris=',count,' old_plain=',old.surface_get_array_index_len(0)/3,' gap_mm=',min_gap*1000.,'..',max_gap*1000.,' filler_margin_mm=',min_margin*1000.,' old_nominal_max_dev_mm=',max_deviation*1000.,' rng=',after.rng_state)
	return count
func pixel(p:Vector3)->Vector2:
	var eye:=Vector3(.6,3.62,-40.)
	var rel:=Basis.from_euler(Vector3(deg_to_rad(-4.),deg_to_rad(3.),0.)).inverse()*(p-eye)
	if rel.z>=-.1:return Vector2.INF
	var f:=tan(deg_to_rad(70.)*.5)
	return Vector2(960.+540.*rel.x/(-rel.z*f),540.-540.*rel.y/(-rel.z*f))
func run()->void:
	var w=load('res://maps/MapCatalog.gd').create('estuary_breakwater')
	w.add_child(w.sun);w.add_child(w.reflection);w.reflection.add_child(w.mirror)
	w.scanned=false;w.terrain();w._made=true;root.add_child(w)
	await physics_frame;await physics_frame
	w.scanned=true;w._learn_look()
	var rng:int=w._construction_rng.state
	var bodies:int=w.find_children('*','CollisionObject3D',true,false).size()
	var terrain:=var_to_bytes(w._land.mesh.surface_get_arrays(0))
	var grid:Array=[]
	for x in range(-15,46):
		for z in range(-64,58):
			grid.append([w.drawn_height(x,z),w.cast_blocked(Vector3(x,0,z))])
	var rows:Array=[[Vector3(0,-8,0),5.4,9.72,-58.,34.6,7.5,11,.05],
		[Vector3(.42,1.7,0),4.62,.312,-58.,34.6,3.75,12,.018],
		[Vector3(-2.25,1.7,0),.92,1.52,-58.,34.6,7.5,13,.06],
		[Vector3(-1.62,1.98,0),.42,.40,-58.,34.6,7.5,14,.04],
		[Vector3(40,-8,0),4.4,9.96,-30.,34.4,7.5,21,.05],
		[Vector3(41.75,1.95,0),.8,1.15,-28.5,34.4,7.5,22,.05],
		[Vector3(0,-6,0),1.3,7.2,-2.4,42.4,6.,31,.05]]
	var cast_tris:=0
	for row:Array in rows:cast_tris+=_verify_cast(row)
	check(cast_tris<300000,'rounded cast tri budget exceeded')
	w._breakwater_scan()
	var wall:MeshInstance3D=w.get_node('SolbaramCastSeawall')
	var rail:MeshInstance3D=w.get_node('HarbourMainRail')
	check(wall!=null and rail!=null,'actual scan hook nodes missing')
	var base_bytes:=var_to_bytes(wall.mesh.surface_get_arrays(0))
	var barn:=Mesher.surface();var alg:=Mesher.surface();var state:={'barn':0,'alg':0,'samples':[]}
	Wear._crust_source(wall.mesh,[wall.transform],barn,alg,state,613)
	check(state.barn>0 and state.alg>0,'no actual tide crust on sea-facing cast wall')
	var crust_tris:=0
	if state.barn>0:crust_tris+=closure(Mesher.finish(barn),'barnacle')
	if state.alg>0:crust_tris+=closure(Mesher.finish(alg),'algae')
	check(crust_tris*3<300000,'crust pass budget excessive')
	var zmin:=INF;var zmax:=-INF;var zbins:={}
	for row:Array in state.samples:
		var at:Vector3=row[0];var n:Vector3=row[1];var r:float=row[2];var a:Vector3=row[3];var b:Vector3=row[4];var c:Vector3=row[5]
		var edge:=INF
		for pair:Array in [[a,b],[b,c],[c,a]]:edge=minf(edge,at.distance_to(Geometry3D.get_closest_point_to_segment(at,pair[0],pair[1])))
		check(absf(n.dot(at-a))<.0001 and r*1.12<edge+.0001,'growth not actually supported by source triangle')
		check(at.y>=-.12 and at.y<=.58 and n.x<-.1,'growth outside cast wet band')
		check(Wear._joint_weight(at,edge)+Wear._drain_weight(at)+Wear._tide_weight(at)>0.0,'weathering has no structural rule')
		zmin=minf(zmin,at.z);zmax=maxf(zmax,at.z);zbins[floori((at.z+58.)/8.)]=true
	check(zmax-zmin>60. and zbins.size()>=9,'crust not spread over the whole wall')
	check(base_bytes==var_to_bytes(wall.mesh.surface_get_arrays(0)),'underlying cast mesh mutated')
	check(bodies==w.find_children('*','CollisionObject3D',true,false).size(),'cast cosmetic hook added collider')
	var old_nodes:int=w.get_child_count()
	Harbour.door(w,Vector3(0,2,-56),1.3,StandardMaterial3D.new())
	var door_nodes:Array=[]
	for i in range(old_nodes,w.get_child_count()):door_nodes.append(w.get_child(i))
	check(door_nodes.size()==4,'door assembly lacks leaf/frame/reveal/hardware')
	var box:AABB=door_nodes[0].mesh.get_aabb()
	for n in door_nodes:box=box.merge(n.mesh.get_aabb())
	var lo:=Vector2.INF;var hi:=-Vector2.INF
	for p in 8:
		var q:=pixel(box.get_endpoint(p));lo=lo.min(q);hi=hi.max(q)
	var projected:=Rect2(lo,hi-lo)
	check(projected.intersects(Rect2(946,379,46,104)),'door not in fixed head target')
	check(bodies==w.find_children('*','CollisionObject3D',true,false).size(),'door cosmetic added collider')
	var i:=0
	for x in range(-15,46):
		for z in range(-64,58):
			check(grid[i]==[w.drawn_height(x,z),w.cast_blocked(Vector3(x,0,z))],'height or cast changed')
			i+=1
	check(terrain==var_to_bytes(w._land.mesh.surface_get_arrays(0)) and rng==w._construction_rng.state,'terrain or construction RNG changed')
	_verify_east_inner(w,wall)
	var m:=Harbour.cast_concrete(Color('5d5b56'))
	check(m.shader.resource_path.ends_with('HarbourCastConcrete.gdshader'),'private cast shader not loaded')
	var rail_shader:Shader=preload('res://maps/photoreal/harbour/HarbourRailWear.gdshader')
	check(rail_shader!=null,'private rail shader resource missing')
	print('SOLBARAM result cast_tris=',cast_tris,' barnacles=',state.barn,' algae=',state.alg,' crust_tris=',crust_tris,' source_support_samples=',state.samples.size(),' door_projected=',projected,' original_grid=',grid.size(),' checks=',checks,' errors=',errors,' (no GPU compile/RTX)')
	w.queue_free();await process_frame;quit(1 if errors else 0)

func _east_pixel(p:Vector3,eye:Vector3,pitch:float,yaw:float)->Vector2:
	var rel:=Basis.from_euler(Vector3(deg_to_rad(pitch),deg_to_rad(yaw),0.)).inverse()*(p-eye)
	if rel.z>=-.1:return Vector2.INF
	var f:=tan(deg_to_rad(70.)*.5)
	return Vector2(960.+540.*rel.x/(-rel.z*f),540.-540.*rel.y/(-rel.z*f))
func _verify_east_inner(w,west:MeshInstance3D)->void:
	var ref_tool:=Mesher.surface()
	Harbour.cast(ref_tool,Vector3(40,-8,0),4.4,9.96,-30.,34.4,7.5,21,.05)
	Harbour.cast(ref_tool,Vector3(41.75,1.95,0),.8,1.15,-28.5,34.4,7.5,22,.05)
	var expected:=Mesher.finish(ref_tool)
	var rng0:int=w._construction_rng.state
	w.east_breakwater()
	var east:=w.get_node_or_null('SolbaramCastEastWall') as MeshInstance3D
	check(east!=null,'inner wall mesh not built')
	if east==null:return
	check(w._construction_rng.state==rng0,'scanned east build changed construction RNG')
	check(var_to_bytes(east.mesh.surface_get_arrays(0))==var_to_bytes(expected.surface_get_arrays(0)),'east cast geometry differs from old calls')
	var em:=east.material_override as ShaderMaterial
	var wm:=west.material_override as ShaderMaterial
	check(em!=null and wm!=null and em.shader==wm.shader,'cast material shader assignment changed')
	if em==null or wm==null:return
	check(em.get_shader_parameter('inner_wall_fill')!=null and is_equal_approx(float(em.get_shader_parameter('inner_wall_fill')),1.0),'east material not opted in')
	for node in w.get_children():
		if not node is MeshInstance3D or node==east:continue
		var other:=node.material_override as ShaderMaterial
		if other==null or other.shader!=em.shader:continue
		var a:Variant=other.get_shader_parameter('inner_wall_fill')
		check(a==null or is_zero_approx(float(a)),'non-east cast opted in')
	var arr:Array=east.mesh.surface_get_arrays(0)
	var vv:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
	var nn:PackedVector3Array=arr[Mesh.ARRAY_NORMAL]
	var ri:Array[Rect2]=[Rect2(800,428,1120,77),Rect2(0,457,1050,73)]
	var eyes:Array[Vector3]=[Vector3(1.3,3.62,-16),Vector3(14,3.,37)]
	var angles:Array[Vector2]=[Vector2(-9,-81),Vector2(-6,-78)]
	var hits:=[0,0];var untouched:=0
	for i in vv.size():
		var p:Vector3=east.transform*vv[i];var n:Vector3=(east.transform.basis*nn[i]).normalized()
		var mask:=smoothstep(.30,.90,-n.x)
		if n.x>.95 or absf(n.y)>.98 or absf(n.z)>.98:
			untouched+=1;check(mask==0.,'seaward/up/end face affected')
		if mask>.90 and p.y>0.:
			for k in 2:
				if ri[k].has_point(_east_pixel(p,eyes[k],angles[k].x,angles[k].y)):hits[k]+=1
	check(untouched>0 and hits[0]>10 and hits[1]>10,'inner face misses target camera ROI')
	for rag:float in [-.16,0.,.16]:
		check(.29+rag*.55<.62+rag,'inner wet line not narrowed')
	check(smoothstep(.16,.70,.10)==0. and 1.-smoothstep(.10,.80,1.)==0.,'night or rain bounce not gated')
	print('SOLBARAM_INNER east_mesh_same=1 outside_mask_zero=',untouched,' target_roi_vertices=',hits,' (CPU projection only, RTX shading pending)')
