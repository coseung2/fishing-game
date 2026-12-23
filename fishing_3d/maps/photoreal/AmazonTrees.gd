extends RefCounted
## Rio Negro stand. Placement/RNG comes entirely from AmazonBlackwater.forest;
## no additional collision, no camera-driven world changes, no runtime generation
## of tree meshes. Only the 7 ground-conforming kapok buttresses follow local terrain.
const DIR := 'res://assets/photoreal/amazon_blackwater/trees/'
const FINISH := preload('res://assets/photoreal/amazon_blackwater/trees/IgapoTree.gdshader')
const HERO_WET := [Vector2(30.665,16.506),Vector2(28.214,19.895)]
const HERO_PALM := [Vector2(20.344,32.175),Vector2(20.878,31.096)]
const HERO_BANK := Vector2(-22.105,39.57)
const OFF := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
const SHADE := GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
const SHARED := 1 # Mirrored water and play camera see the SAME grove, no duplicate proxy in main.
const EYE := 4
const NEAR_TILES := 8.0
const FAR_TILES := 13.0
const WIND_PAD := .21
static var _raw:Dictionary = {}

static func _is_hero(pos:Vector3,ps:Array)->bool:
	for at:Vector2 in ps:
		if at.distance_squared_to(Vector2(pos.x,pos.z))<.02:return true
	return false

static func _mat(world,id:String,leaf:bool,band:Vector4,shadow:bool)->ShaderMaterial:
	var k:=2 if id.begins_with('kapok') else 3 if id.begins_with('acai') else 1 if id.begins_with('igapo') else 0
	var path:=('res://assets/photoreal/jolcham_oak_bark_01' if k<2 else DIR+('kapok_bark' if k==2 else 'palm_bark'))
	var m:=ShaderMaterial.new();m.shader=FINISH;m.set_shader_parameter('bands',band)
	m.set_shader_parameter('bark_kind',k);m.set_shader_parameter('solid_shadow',shadow)
	m.set_shader_parameter('tissue',1 if leaf else 2 if id=='acai_stem' else 3 if id=='acai_frond' else 0)
	m.set_shader_parameter('tree_height',29.0 if k==2 else 11.0)
	m.set_shader_parameter('base_map',load(DIR+'cuticle_diff.webp' if leaf else path+'_diff.webp'))
	m.set_shader_parameter('normal_map',load(DIR+'cuticle_nra.webp' if leaf else path+'_nor.webp'))
	m.set_shader_parameter('arm_map',load(path+'_arm.webp'))
	return world.windy(m)

static func _levels(id:String)->Array:
	if not _raw.has(id):
		var pak:=load(DIR+id+'.glb') as PackedScene
		assert(pak!=null,'Missing Rio Negro botanical mesh: '+id)
		if not pak:return []
		var n:=pak.instantiate();var out:=[]
		for l in 4:
			var node:=n.find_child('l'+str(l),true,false) as MeshInstance3D
			assert(node!=null and node.mesh is ArrayMesh, 'Missing botanical LOD '+id+str(l))
			if not node or not node.mesh is ArrayMesh:n.free();return []
			out.append(node.mesh)
		n.free();_raw[id]=out
	return _raw[id]

static func _finish(world,src:ArrayMesh,id:String,band:Vector4,shadow:bool)->ArrayMesh:
	var m:=src.duplicate(false) as ArrayMesh
	for i in m.get_surface_count():
		var mat:=m.surface_get_material(i)
		var leaf:=mat!=null and mat.resource_name.to_lower().begins_with('foliage')
		m.surface_set_material(i,_mat(world,id,leaf,band,shadow))
	return m

static func _bins(poses:Array,tile:float)->Dictionary:
	var bins:={}
	for i in poses.size():
		var p:Transform3D=poses[i]
		var loc:=p.origin
		var b:=Vector2i(i,0) if tile<=0.0 else Vector2i(floori(loc.x/tile),floori(loc.z/tile))
		if not bins.has(b):bins[b]=[]
		bins[b].append(p)
	return bins

static func _submit(world,lab:String,mesh:ArrayMesh,poses:Array,tile:float,band:Vector4,shadow:bool)->void:
	if poses.is_empty():return
	var base:=mesh.get_aabb();var bins:=_bins(poses,tile)
	# Normal game nodes never supply an observer. Offline headless uses a dummy
	# RenderingServer with no readable GPU instance buffer; expose precisely
	# the matrix handed to set_instance_transform(), rather than a fake GPU readback.
	var probe:Callable=world.get_meta(&'amazon_pose_submit_observer',Callable())
	for key:Vector2i in bins:
		var ps:Array=bins[key];var box:AABB=ps[0]*base
		for i in range(1,ps.size()):
			var xf:Transform3D=ps[i]
			box=box.merge(xf*base)
		box=box.grow(.34 if lab.begins_with('acai_frond') else WIND_PAD);var c:=box.get_center();var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_custom_data=true;mm.mesh=mesh;mm.instance_count=ps.size()
		mm.custom_aabb=AABB(box.position-c,box.size);var pad:=0.
		for k in ps.size():
			var t:Transform3D=ps[k]
			var xf:=Transform3D(t.basis,t.origin-c)
			mm.set_instance_transform(k,xf);pad=maxf(pad,t.origin.distance_to(c))
			if probe.is_valid():probe.call(lab,c,xf)
			var tone:=fposmod(sin(t.origin.x*6.18+t.origin.z*1.33)*4537.1,1.0)
			mm.set_instance_custom_data(k,Color(tone,0,0,1))
		var n:=MultiMeshInstance3D.new()
		n.name='AmazonTree_%s_%d_%d'%[lab,key.x,key.y];n.set_meta(&'amazon_tree_pass',lab)
		n.position=c;n.multimesh=mm;n.custom_aabb=mm.custom_aabb;n.layers=EYE if shadow else SHARED
		n.cast_shadow=SHADE if shadow else OFF
		if band.x>=0.:n.visibility_range_begin=maxf(0.,band.x-band.y-pad-.04)
		if band.z>=0.:n.visibility_range_end=band.z+band.w+pad+.04
		world.add_child(n)

static func _emit(world,id:String,heroes:Array,bulk:Array,finish_override:='')->void:
	if heroes.is_empty() and bulk.is_empty():return
	var rr:=_levels(id)
	if rr.size()!=4:return
	var finish_id:String=id if finish_override.is_empty() else finish_override
	var specbands:=[Vector4(-1,1,14,1.5),Vector4(14,1.5,29,2.5),Vector4(29,2.5,58,4),Vector4(58,4,-1,1)]
	for l in 4:
		if heroes.is_empty():break
		var band:Vector4=specbands[l]
		_submit(world,id+'_hero_l'+str(l),_finish(world,rr[l],finish_id,band,false),heroes,0.,band,false)
	if not bulk.is_empty():
		# Populated optical volumes, not root count, bound proximity; use tiny
		# bins and never send L0/L1 for thousands of trees near a single camera.
		var edge:=26. if id=='acai_frond' else 24. if id=='igapo_compound' else 30.
		for l in [2,3]:
			var near:bool=l==2
			var band:=Vector4(-1,1,edge,2.2) if near else Vector4(edge,2.2,-1,1)
			_submit(world,id+'_grove_l'+str(l),_finish(world,rr[l],finish_id,band,false),bulk,NEAR_TILES if near else FAR_TILES,band,false)
	var shadeband:=Vector4(-1,1,72,2)
	var all:=heroes.duplicate();all.append_array(bulk)
	_submit(world,id+'_shade',_finish(world,rr[3],finish_id,Vector4(-1,1,-1,1),true),all,13.,shadeband,true)

static func _sized(t:Transform3D,unit:float)->Transform3D:return Transform3D(t.basis*(1./unit),t.origin)
static func _slot(h:Array,b:Array,chosen:bool,t:Transform3D)->void:
	if chosen:h.append(t)
	else:b.append(t)
static func _near_key(p:Vector3)->Vector2i:return Vector2i(roundi(p.x*1000.),roundi(p.z*1000.))
static func _span(a:Vector3,b:Vector3,r:float,model_height:=1.,x_hint:=Vector3.RIGHT)->Transform3D:
	var up:Vector3=(b-a).normalized()
	var hint:Vector3=x_hint if absf(x_hint.normalized().dot(up))<.94 else Vector3.BACK
	var right:Vector3=(hint-hint.dot(up)*up).normalized()
	# Positive determinant. Diameters remain independent of the desired stem length.
	return Transform3D(Basis(right*r,up*a.distance_to(b)/model_height,right.cross(up).normalized()*r),a)

static func forest(world,ordinary:Array,tall:Array)->void:
	var coincident:={}
	for t:Transform3D in tall:coincident[_near_key(t.origin)]=true
	var hs:=[];var bs:=[];var hc:=[];var bc:=[]
	for t:Transform3D in ordinary:
		var tr:=_sized(t,15.0);var hero:=_is_hero(t.origin,[HERO_BANK])
		_slot(hc,bc,hero,tr)
		if not coincident.has(_near_key(t.origin)):_slot(hs,bs,hero,tr)
	for t:Transform3D in tall:
		var tr:=_sized(t,15.0);var hero:=_is_hero(t.origin,[HERO_BANK])
		_slot(hc,bc,hero,tr);_slot(hs,bs,hero,tr)
	_emit(world,'mata_stem',hs,bs);_emit(world,'mata_crown',hc,bc)

static func wet(world,trunks:Array,drowned:Array)->void:
	assert(drowned.size()==trunks.size()*2)
	var ht:=[];var bt:=[];var h:=[[],[]];var b:=[[],[]];var hl:=[];var bl:=[]
	for i in trunks.size():
		var t:Transform3D=trunks[i];var hero:=_is_hero(t.origin,HERO_WET)
		_slot(ht,bt,hero,t)
		var which:=0 if i%4!=1 else 1
		for k in 2:
			var c:Transform3D=drowned[2*i+k]
			_slot(h[which],b[which],hero,_sized(c,6.))
			var from:=t*(Vector3(.13*sin((7.35+k*.43)*.56),7.35+k*.43,.18*sin((7.35+k*.43)*.38)))
			if from.distance_to(c.origin)>.06:_slot(hl,bl,hero,_span(from,c.origin,1.12 if k==0 else .87))
	_emit(world,'igapo_stem',ht,bt);_emit(world,'igapo_single',h[0],b[0]);_emit(world,'igapo_compound',h[1],b[1]);_emit(world,'support',hl,bl,'igapo_stem')

static func palms(world,trunks:Array,fronds:Array)->void:
	var ht:=[];var bt:=[];var hf:=[];var bf:=[];var pos:=0
	for t:Transform3D in trunks:
		assert(pos<fronds.size(),'Each original açaí has a leaf attachment')
		var crown:Vector3=fronds[pos].origin
		# Source centre stores p+lean*(0,tall*.5,0); original actual p is
		# 2*centre-crown, not the clipped endpoint of a world-scaled cylinder.
		var foot:=2.*t.origin-crown;var hero:=_is_hero(foot,HERO_PALM)
		var tr:=_span(foot,crown,1.,10.,t.basis.x);_slot(ht,bt,hero,tr)
		assert((tr*(Vector3.UP*10.)).distance_to(crown)<.0001)
		var cnt:=0
		while pos<fronds.size() and fronds[pos].origin.is_equal_approx(crown):
			_slot(hf,bf,hero,fronds[pos]);pos+=1;cnt+=1
		assert(cnt>=8 and cnt<=11)
	assert(pos==fronds.size())
	_emit(world,'acai_stem',ht,bt);_emit(world,'acai_frond',hf,bf)

static func _face(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,out:Vector3)->void:
	var correct:bool=(c-a).cross(b-a).dot(out)>0.
	for p:Vector3 in [a,b if correct else c,c if correct else b]:
		st.set_uv(Vector2((p.x*.72+p.z*.41),-p.y*.72))
		st.set_color(Color(.88,.91,.84));st.add_vertex(p)

static func _buttress_mesh(world,at:Vector3,y:float,desc:Array,lv:int)->ArrayMesh:
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES);st.set_smooth_group(0)
	var intervals:int=[18,12,8,5][lv]
	for root:Vector3 in desc:
		var dir:=Vector3(sin(root.x),0,cos(root.x));var across:=Vector3(dir.z,0,-dir.x)
		var prior:PackedVector3Array
		for i in intervals+1:
			var t:=float(i)/intervals
			var p:=dir*lerpf(.72,root.y,t)+across*(sin(t*PI)*root.y*.16)
			var land:float=world.drawn_height(at.x+p.x,at.z+p.z)-.31
			land=lerpf(y-.18,land,smoothstep(0.,.34,t));var peak:=maxf(.033,y+root.z*pow(1.-t,2.)-land)
			var foot:=lerpf(.94,.092,t)*(1.+.069*sin(t*TAU*1.3+root.x));var w:=across*foot
			var base:=p+Vector3.UP*(land-y)
			var ring:=PackedVector3Array([base-w,base+Vector3.UP*.30*peak-w*.38,base+Vector3.UP*peak,base+Vector3.UP*.275*peak+w*.34,base+w])
			if i:
				for j in 5:
					var k:=(j+1)%5;var e:=((prior[k]-prior[j])+(ring[k]-ring[j]))*.5
					var outward:=Vector3.UP*e.dot(across)-across*e.y
					_face(st,prior[j],ring[j],prior[k],outward);_face(st,prior[k],ring[j],ring[k],outward)
			if i==0 or i==intervals:
				var outward:=-dir if i==0 else dir
				for ids:Vector3i in [Vector3i(0,1,4),Vector3i(1,3,4),Vector3i(1,2,3)]:_face(st,ring[ids.x],ring[ids.y],ring[ids.z],outward)
			prior=ring
	st.index();st.generate_normals();st.generate_tangents()
	return st.commit()

static func kapok(world,at:Vector3,y:float,roots:Array,limbs:Array)->void:
	var foot:=Vector3(at.x,y,at.z)
	var tips:=PackedVector3Array()
	for desc:Vector3 in roots:
		var x:=at.x+sin(desc.x)*desc.y
		var z:=at.z+cos(desc.x)*desc.y
		tips.append(Vector3(x,world.drawn_height(x,z),z))
	world.set_meta(&'amazon_kapok_root_tips',tips)
	_emit(world,'kapok_stem',[Transform3D(Basis(),foot)],[])
	var cc:=[];var links:=[]
	for i in limbs.size():
		var t:Transform3D=limbs[i];cc.append(_sized(t,12.))
		var h:=27.+1.35*(i%3)
		var start:=foot+Vector3(.10*sin(h*.13),h,.13*sin(h*.14))
		if start.distance_to(t.origin)>.10:links.append(_span(start,t.origin,2.15))
	_emit(world,'kapok_crown',cc,[]);_emit(world,'support',links,[],'kapok_stem')
	var bands:=[Vector4(-1,1,14,1.5),Vector4(14,1.5,29,2.5),Vector4(29,2.5,58,4),Vector4(58,4,-1,1)]
	for l in 4:
		var mesh:=_buttress_mesh(world,at,y,roots,l);var band:Vector4=bands[l]
		mesh.surface_set_material(0,_mat(world,'kapok_stem',false,band,false))
		_submit(world,'kapok_fins_hero_l'+str(l),mesh,[Transform3D(Basis(),foot)],0.,band,false)
		if l==3:
			var sh:=mesh.duplicate(false) as ArrayMesh;sh.surface_set_material(0,_mat(world,'kapok_stem',false,Vector4(-1,1,-1,1),true))
			_submit(world,'kapok_fins_shade',sh,[Transform3D(Basis(),foot)],0.,Vector4(-1,1,72,2),true)
