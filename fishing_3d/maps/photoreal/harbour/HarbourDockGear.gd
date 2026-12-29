extends RefCounted
const Bake=preload('res://maps/photoreal/harbour/HarbourBake.gd')
const Mesher=preload('res://assets/AquariumMeshes.gd')
const Timber=preload('res://maps/photoreal/Timber.gd')
const F=preload('res://maps/photoreal/harbour/HarbourFacade.gd')

static func finish(tint:Color,roughness:float,fibre:=0.,metallic:=0.)->ShaderMaterial:
	var m:=ShaderMaterial.new()
	m.shader=preload('res://maps/photoreal/harbour/HarbourGearSurface.gdshader')
	m.set_shader_parameter('pigment',tint);m.set_shader_parameter('rough_base',roughness)
	m.set_shader_parameter('fibre',fibre);m.set_shader_parameter('metallic_base',metallic)
	return m

## Closed pieces with genuine through-openings, no painted black holes.
static func crate(tool:SurfaceTool,lie:Transform3D)->void:
	F.box(tool,lie,Vector3(0,.012,0),Vector3(.60,.024,.40))
	for x:float in [-.275,.275]:
		for z:float in [-.175,.175]:F.box(tool,lie,Vector3(x,-.010,z),Vector3(.055,.020,.050))
	for side:float in [-1.,1.]:
		Timber.piece(tool,lie*Transform3D(Basis(),Vector3(0,.040,side*.195)),Vector3(.61,.036,.018),.003)
		Timber.piece(tool,lie*Transform3D(Basis(),Vector3(0,.164,side*.195)),Vector3(.64,.022,.030),.004)
		for i in 7:F.box(tool,lie,Vector3(-.27+i*.09,.102,side*.195),Vector3(.028,.104,.022))
		for x:float in [-.297,.297]:F.box(tool,lie,Vector3(x,.095,side*.195),Vector3(.032,.15,.030))
		F.box(tool,lie,Vector3(side*.300,.042,0),Vector3(.020,.04,.39))
		Timber.piece(tool,lie*Transform3D(Basis(),Vector3(side*.300,.165,0)),Vector3(.032,.022,.40),.004)
		for z:float in [-.142,.142]:F.box(tool,lie,Vector3(side*.300,.102,z),Vector3(.020,.104,.10))
		for y:float in [.077,.139]:F.box(tool,lie,Vector3(side*.300,y,0),Vector3(.023,.016,.18))

static func ice(tool:SurfaceTool,lie:Transform3D,seed_value:int)->void:
	var r:=RandomNumberGenerator.new();r.seed=seed_value
	for j in 18:
		var p:=Vector3(r.randf_range(-.23,.23),.045,r.randf_range(-.14,.14))
		var s:=Vector3(r.randf_range(.026,.062),r.randf_range(.026,.050),r.randf_range(.030,.058))
		F.box(tool,lie,p,s,Basis.from_euler(Vector3(r.randf_range(-.25,.25),r.randf()*TAU,r.randf_range(-.25,.25))))

static func net_noise(seed_value:int)->FastNoiseLite:
	var n:=FastNoiseLite.new();n.seed=seed_value;n.frequency=1.1
	return n

static func net_point(size:Vector3,noise:FastNoiseLite,a:float,u:float)->Vector3:
	var way:=Vector2.from_angle(a)
	var hem:=1.+.18*noise.get_noise_2dv(way*1.6)
	var ridge:=.10*cos(a*3.+u*2.1)+.08*sin(a*5.-u*3.7)
	# A slack heap with broad sagging lobes. Avoid radial knife-edge folds.
	var mound:=pow(maxf(0.,1.-u*u),.84)*(.67+.17*noise.get_noise_2dv(way*u*2.2+Vector2(9,3))+ridge*u)
	var sag:=.09*sin(a*4.+u*4.5)*sin(u*PI)
	mound=lerpf(.66,mound,smoothstep(0.,.17,u))
	return Vector3(way.x*u*hem*size.x*.5,maxf(.018,mound+sag)*size.y,way.y*u*hem*size.z*.5)

static func _net_normal(size:Vector3,noise:FastNoiseLite,p:Vector3)->Vector3:
	var q:=Vector2(p.x/maxf(.1,size.x*.5),p.z/maxf(.1,size.z*.5))
	if q.length()<.04:return Vector3.UP
	var a:=q.angle()
	var hem:=1.+.18*noise.get_noise_2dv(Vector2.from_angle(a)*1.6)
	var u:=clampf(q.length()/hem,.01,.995)
	var across:=net_point(size,noise,a+.009,u)-net_point(size,noise,a-.009,u)
	var along:=net_point(size,noise,a,minf(1.,u+.009))-net_point(size,noise,a,maxf(0.,u-.009))
	var n:=across.cross(along).normalized()
	if n.y<0.:n=-n
	return n if n.length_squared()>.8 else Vector3.UP

static func _net_tri(tool:SurfaceTool,size:Vector3,noise:FastNoiseLite,a:Vector3,b:Vector3,c:Vector3)->void:
	var normal:=(c-a).cross(b-a)
	if normal.length_squared()<1.e-14:return
	var ps:Array=[a,b,c] if normal.y>=0. else [a,c,b]
	for p:Vector3 in ps:Mesher._vert(tool,p,_net_normal(size,noise,p),Vector2(p.x,p.z))

static func net_material(colour:Color)->ShaderMaterial:
	var m:=ShaderMaterial.new()
	m.shader=preload('res://maps/photoreal/harbour/HarbourNetWeave.gdshader')
	m.set_shader_parameter('pigment',colour)
	return m

static func _surface_tri(tool:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,expect:Vector3)->void:
	var n:=(c-a).cross(b-a)
	if n.length_squared()<1.e-14:return
	if n.dot(expect)<0.:
		var tmp:=b;b=c;c=tmp;n=-n
	n=n.normalized()
	for p:Vector3 in [a,b,c]:Mesher._vert(tool,p,n,Vector2(p.x,p.z))

## Closed packed lower layers support visible individually modelled cords.
static func net_body(size:Vector3,noise:FastNoiseLite,place:Node=null)->ArrayMesh:
	return Bake.surface(place,'harbour_net_body',[size,noise.seed,noise.frequency],func()->SurfaceTool:return _net_tool(size,noise))

static func _net_tool(size:Vector3,noise:FastNoiseLite)->SurfaceTool:
	var tool:=Mesher.surface();var prev:=PackedVector3Array()
	for i in 64:prev.append(net_point(size,noise,TAU*i/64.,.0625))
	var center:=net_point(size,noise,0.,0.)
	for i in 64:_net_tri(tool,size,noise,center,prev[i],prev[(i+1)%64])
	for j in range(2,17):
		var row:=PackedVector3Array()
		for i in 64:row.append(net_point(size,noise,TAU*i/64.,j/16.))
		for i in 64:
			var q:=(i+1)%64
			_net_tri(tool,size,noise,prev[i],row[i],row[q])
			_net_tri(tool,size,noise,prev[i],row[q],prev[q])
		prev=row
	# The former plane ends were open. Bottom meets the deck, not floating.
	var bottom:=PackedVector3Array()
	for p in prev:bottom.append(Vector3(p.x,0.,p.z))
	for i in 64:
		var q:=(i+1)%64
		var outward:=Vector3(prev[i].x,0.,prev[i].z).normalized()
		_surface_tri(tool,prev[i],bottom[i],bottom[q],outward)
		_surface_tri(tool,prev[i],bottom[q],prev[q],outward)
		_surface_tri(tool,Vector3.ZERO,bottom[q],bottom[i],Vector3.DOWN)
	return tool

## Actual 5-sided thin tubes, following each exact curved surface sample.
static func _tube(tool:SurfaceTool,path:PackedVector3Array,r:float,sides:=5)->void:
	var rows:Array=[];var run:=0.
	for i in path.size():
		if i>0:run+=path[i].distance_to(path[i-1])
		var forward:=(path[mini(i+1,path.size()-1)]-path[maxi(i-1,0)]).normalized()
		var x:=forward.cross(Vector3.UP if absf(forward.y)<.93 else Vector3.BACK).normalized()
		var y:=forward.cross(x).normalized()
		var ring:Array=[]
		for k in sides:
			var a:=TAU*k/sides;var n:=x*cos(a)+y*sin(a)
			ring.append([path[i]+n*r,n,Vector2(a*r,run)])
		rows.append(ring)
	for j in rows.size()-1:
		for k in sides:
			var q:=(k+1)%sides
			var v:Array=[rows[j][k],rows[j+1][q],rows[j+1][k],rows[j][k],rows[j][q],rows[j+1][q]]
			for i in [0,3]:
				var a:Vector3=v[i][0];var b:Vector3=v[i+1][0];var c:Vector3=v[i+2][0]
				var normal:Vector3=v[i][1]+v[i+1][1]+v[i+2][1]
				var order:=[i,i+1,i+2] if (c-a).cross(b-a).dot(normal)>0. else [i,i+2,i+1]
				for k2 in order:Mesher._vert(tool,v[k2][0],v[k2][1],v[k2][2])
	for end:int in [0,rows.size()-1]:
		var toward:=(path[end]-path[1 if end==0 else end-1]).normalized()
		for k in sides:
			_surface_tri(tool,path[end],rows[end][k][0],rows[end][(k+1)%sides][0],toward)

static func add_twine(root:Node3D,size:Vector3,noise:FastNoiseLite,colour:Color, cords:=20, steps:=20, place:Node=null)->void:
	# Two genuine layers: coarse cutout strands over a lower packed layer.
	var under:=MeshInstance3D.new()
	under.name='NetPackedLayers'
	under.mesh=net_body(Vector3(size.x*.91,size.y*.60,size.z*.91),noise,place)
	under.material_override=finish(colour.darkened(.45),.95,1.)
	root.add_child(under)
	var twine:=MeshInstance3D.new()
	twine.mesh=Bake.surface(place,'harbour_net_twine',[size,noise.seed,noise.frequency,cords,steps],func()->SurfaceTool:return _twine_tool(size,noise,cords,steps))
	twine.material_override=finish(colour,.83,1.)
	twine.gi_mode=GeometryInstance3D.GI_MODE_STATIC
	twine.visibility_range_end=65.
	root.add_child(twine)
	twine.name='NetTwine';twine.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rope:=Mesher.surface();var hem:=PackedVector3Array()
	for j in 65:
		var p:=net_point(size,noise,TAU*j/64.,1.);p.y+=.014;hem.append(p)
	_tube(rope,hem,.014,7)
	Timber.put(root,rope,finish(colour.darkened(.15),.87,1.),Transform3D.IDENTITY,85.).name='NetHem'

static func _twine_tool(size:Vector3,noise:FastNoiseLite,cords:int,steps:int)->SurfaceTool:
	var tool:=Mesher.surface()
	for sign_value:float in [-1.,1.]:
		for j in cords:
			var path:=PackedVector3Array()
			for k in steps+1:
				var u:=lerpf(.08,1.,float(k)/steps)
				var a:=TAU*(j+(.5 if sign_value>0. else 0.))/float(cords)+sign_value*u*.95+.025*sin(u*TAU*2.+j*.71)
				var p:=net_point(size,noise,a,u)
				var n:=(net_point(size,noise,a+.012,u)-net_point(size,noise,a-.012,u)).cross(net_point(size,noise,a,minf(1.,u+.012))-net_point(size,noise,a,maxf(0.,u-.012))).normalized()
				if not n.is_finite() or n.length_squared()<.01:n=Vector3.UP
				p+=n*(.007+.0018*sin(j*.7+k*PI*.5+sign_value*PI*.5));p.y=maxf(p.y,.006);path.append(p)
			_tube(tool,path,.0052 if j%5==0 else .0038,5)
	return tool

## Float centre seated at actual draped net surface, not guessed mound height.
static func seat_float(size:Vector3,noise:FastNoiseLite,target:Vector2)->Vector3:
	return seat_from_samples(float_samples(size,noise),target)

## Each float on this heap searches exactly the same fixed lattice. Preserve
## enumeration order (including ties), but generate its noisy surface only once.
static func float_samples(size:Vector3,noise:FastNoiseLite)->PackedVector3Array:
	var samples:=PackedVector3Array()
	samples.resize(17*64)
	for u in 17:
		for a in 64:
			samples[u*64+a]=net_point(size,noise,TAU*a/64.,u/16.)
	return samples

static func seat_from_samples(samples:PackedVector3Array,target:Vector2)->Vector3:
	var near:=INF;var best:=Vector3.ZERO
	for p in samples:
		var d:=Vector2(p.x,p.z).distance_squared_to(target)
		if d<near:near=d;best=p
	return best

## Cart-local closed engineering shapes. They use actual metre-profile
## UVs, not painted tyre/rim holes or disconnected bent rods.
static func _cart_face(tool:SurfaceTool,a:Array,b:Array,c:Array)->void:
	var pa:Vector3=a[0];var pb:Vector3=b[0];var pc:Vector3=c[0]
	var want:Vector3=a[1]+b[1]+c[1]
	var order:Array=[a,b,c] if (pc-pa).cross(pb-pa).dot(want)>0. else [a,c,b]
	for v:Array in order:Mesher._vert(tool,v[0],v[1],v[2])

static func _cart_revolve(tool:SurfaceTool,profile:Array,segments:int,centre:=Vector3.ZERO,tread:=false)->void:
	var area:=0.
	var distance:=PackedFloat32Array([0.])
	for k in profile.size():
		var a:Vector2=profile[k];var b:Vector2=profile[(k+1)%profile.size()]
		area+=a.cross(b)
		distance.append(distance[k]+a.distance_to(b))
	var rows:Array=[]
	for i in segments+1:
		var theta:=TAU*(i%segments)/segments
		var way:=Vector3(0.,cos(theta),sin(theta))
		var row:Array=[]
		for k in profile.size()+1:
			var j:=k%profile.size();var a:Vector2=profile[j]
			var prev:Vector2=profile[posmod(j-1,profile.size())];var next:Vector2=profile[(j+1)%profile.size()]
			var tangent:Vector2=(next-prev).normalized()
			var pn:=Vector2(tangent.y,-tangent.x)*signf(area)
			var n:=(Vector3.RIGHT*pn.x+way*pn.y).normalized()
			var r:=a.y
			# Two staggered tread channels, physical recesses in rubber.
			# At least one shoulder stays at max radius at the deck contact.
			if tread and ((j in [5,6] and (i%segments)%4==2) or (j in [8,9] and (i%segments)%4==0)):
				r-=.0045
			row.append([centre+Vector3(a.x,r*way.y,r*way.z),n,Vector2(TAU*float(i)/segments*a.y,distance[k])])
		rows.append(row)
	for i in segments:
		for j in profile.size():
			_cart_face(tool,rows[i][j],rows[i+1][j],rows[i+1][j+1])
			_cart_face(tool,rows[i][j],rows[i+1][j+1],rows[i][j+1])

static func _cart_pipe(tool:SurfaceTool,path:PackedVector3Array,radius:float,plane_normal:Vector3,sides:=12)->void:
	var rings:Array=[]
	var run:=0.
	for i in path.size():
		if i>0:run+=path[i].distance_to(path[i-1])
		var f:=(path[mini(i+1,path.size()-1)]-path[maxi(i-1,0)]).normalized()
		var u:=(plane_normal-f*plane_normal.dot(f)).normalized()
		var v:=f.cross(u).normalized()
		var row:Array=[]
		for j in sides+1:
			var a:=TAU*(j%sides)/sides
			var n:=u*cos(a)+v*sin(a)
			row.append([path[i]+radius*n,n,Vector2(radius*TAU*j/sides,run)])
		rings.append(row)
	for i in path.size()-1:
		for j in sides:
			_cart_face(tool,rings[i][j],rings[i+1][j],rings[i+1][j+1])
			_cart_face(tool,rings[i][j],rings[i+1][j+1],rings[i][j+1])
	for end in [0,path.size()-1]:
		var n:=(path[end]-path[1 if end==0 else end-1]).normalized()
		for j in sides:
			var a:Vector3=rings[end][j][0];var b:Vector3=rings[end][j+1][0]
			_cart_face(tool,[path[end],n,Vector2(.5,.5)],[a,n,Vector2(a.x-path[end].x,a.y-path[end].y)],[b,n,Vector2(b.x-path[end].x,b.y-path[end].y)])

static func _cart_tyre()->ArrayMesh:
	var t:=Mesher.surface()
	_cart_revolve(t,[Vector2(-.038,.076),Vector2(-.038,.095),Vector2(-.044,.109),Vector2(-.045,.125),Vector2(-.038,.137),Vector2(-.025,.144),Vector2(-.011,.145),Vector2(0,.142),Vector2(.011,.145),Vector2(.025,.144),Vector2(.038,.137),Vector2(.045,.125),Vector2(.044,.109),Vector2(.038,.095),Vector2(.038,.076)],40,Vector3.ZERO,true)
	return Mesher.finish(t)

static func _cart_rim()->ArrayMesh:
	var t:=Mesher.surface()
	_cart_revolve(t,[Vector2(-.046,.018),Vector2(-.046,.043),Vector2(-.032,.052),Vector2(-.028,.070),Vector2(-.038,.078),Vector2(-.029,.084),Vector2(.029,.084),Vector2(.038,.078),Vector2(.028,.070),Vector2(.032,.052),Vector2(.046,.043),Vector2(.046,.018)],32)
	return Mesher.finish(t)

static func _cart_handle_path()->PackedVector3Array:
	var up:=Vector3(0.,.96,.28).normalized()
	var base:=Vector3(0.,.31,.405)
	var left:=PackedVector3Array()
	for j in 9:left.append(base+Vector3(-.27,0.,0.)+up*(.69*j/8.))
	for j in range(1,9):
		var a:=PI*.5*j/8.
		left.append(base+Vector3(-.15-.12*cos(a),0.,0.)+up*(.69+.12*sin(a)))
	var path:=left.duplicate()
	for x:float in [-.10,-.05,0.,.05,.10]:path.append(base+Vector3(x,0.,0.)+up*.81)
	for j in range(left.size()-1,-1,-1):
		var p:=left[j];p.x=-p.x;path.append(p)
	return path

static func _cart_handle()->ArrayMesh:
	var t:=Mesher.surface()
	var up:=Vector3(0.,.96,.28).normalized()
	_cart_pipe(t,_cart_handle_path(),.022,Vector3(0.,-up.z,up.y),12)
	return Mesher.finish(t)

static func _cart_mesh(parent:Node3D,name:String,mesh:Mesh,material:Material,at:=Vector3.ZERO)->MeshInstance3D:
	var n:=MeshInstance3D.new();n.name=name;n.mesh=mesh;n.material_override=material;n.position=at
	n.gi_mode=GeometryInstance3D.GI_MODE_STATIC
	parent.add_child(n)
	return n

static func cart(world,at:Vector3)->Node3D:
	var node:=Node3D.new();world.add_child(node);node.name='SolbaramIceCart';node.position=at;node.rotation.y=.12
	var steel:=Mesher.surface();var rubber:=Mesher.surface();var cooler:=Mesher.surface();var lid:=Mesher.surface()
	var frame_mat:=Timber.finish('rusty_metal_02',4.8,Color('74796d'),.68)
	frame_mat.metallic=.64;frame_mat.normal_scale=.75
	var rim_mat:=Timber.finish('rusty_metal_02',5.5,Color('777b75'),.61)
	rim_mat.metallic=.72;rim_mat.normal_scale=.65
	var tyre_mat:=finish(Color('282924'),.93)
	var stud_mat:=Timber.finish('rusty_metal_02',5.5,Color('9a978a'),.66)
	stud_mat.metallic=.64;stud_mat.normal_scale=.58
	var tyre_mesh:=_cart_tyre();var rim_mesh:=_cart_rim()
	for z:float in [-.29,.29]:
		F.rod(steel,Transform3D.IDENTITY,Vector3(-.445,.145,z),Vector3(.445,.145,z),.018,8)
		for x:float in [-.39,.39]:
			var suffix:='%d_%d'%[int(z>0.),int(x>0.)]
			var center:=Vector3(x,.145,z)
			_cart_mesh(node,'CartWheel_'+suffix,tyre_mesh,tyre_mat,center)
			_cart_mesh(node,'CartRim_'+suffix,rim_mesh,rim_mat,center)
			var studs:=Mesher.surface()
			var side:=signf(x)
			# Four real hexagonal lug heads on the outward dish; central
			# axle nut is an independent hex, not a painted circle.
			for j in 4:
				var a:=TAU*j/4.
				var p:=Vector3(side*.043,.035*cos(a),.035*sin(a))
				F.rod(studs,Transform3D.IDENTITY,p,p+Vector3(side*.008,0.,0.),.008,6)
			F.rod(studs,Transform3D.IDENTITY,Vector3(side*.039,0.,0.),Vector3(side*.055,0.,0.),.021,6)
			_cart_mesh(node,'CartStuds_'+suffix,Mesher.finish(studs),stud_mat,center)
			F.box(steel,Transform3D.IDENTITY,Vector3(x*.78,.224,z),Vector3(.045,.15,.080))
			# Real bearing saddle and its pair of bracket fasteners.
			F.box(steel,Transform3D.IDENTITY,Vector3(x*.78,.171,z),Vector3(.060,.043,.060))
			for zz:float in [-.023,.023]:
				F.rod(steel,Transform3D.IDENTITY,Vector3(x*.78,.258,z+zz),Vector3(x*.78,.267,z+zz),.009,6)
	for x:float in [-.34,.34]:F.box(steel,Transform3D.IDENTITY,Vector3(x,.29,0),Vector3(.045,.06,.86))
	for z:float in [-.39,.39]:F.box(steel,Transform3D.IDENTITY,Vector3(0,.29,z),Vector3(.74,.06,.045))
	for i in 5:F.box(steel,Transform3D.IDENTITY,Vector3(-.28+i*.14,.32,0),Vector3(.132,.04,.80))
	_cart_mesh(node,'CartContinuousHandle',_cart_handle(),frame_mat)
	var top:=Vector3(0.,.31,.405)+Vector3(0.,.96,.28).normalized()*.81
	_cart_pipe(rubber,PackedVector3Array([top+Vector3(-.145,0.,0.),top+Vector3(.145,0.,0.)]),.029,Vector3.UP,14)
	Timber.piece(cooler,Transform3D(Basis(),Vector3(0,.485,-.095)),Vector3(.60,.29,.43),.025)
	Timber.piece(lid,Transform3D(Basis(),Vector3(0,.6475,-.095)),Vector3(.63,.035,.46),.015)
	for x:float in [-.312,.312]:F.box(rubber,Transform3D.IDENTITY,Vector3(x,.54,-.095),Vector3(.025,.055,.16))
	for x:float in [-.205,.205]:
		# Physical back hinge and front latch, no alteration of cooler pose.
		F.rod(steel,Transform3D.IDENTITY,Vector3(x-.025,.638,-.327),Vector3(x+.025,.638,-.327),.008,8)
		F.box(steel,Transform3D.IDENTITY,Vector3(x,.619,.132),Vector3(.032,.035,.013))
	F.rod(rubber,Transform3D.IDENTITY,Vector3(.30,.405,-.05),Vector3(.327,.405,-.05),.025,12)
	Timber.put(node,steel,frame_mat).name='CartFrame'
	Timber.put(node,rubber,finish(Color('2b2c27'),.88)).name='CartGrip'
	Timber.put(node,cooler,finish(Color('d1d3c9'),.61)).name='CartCooler'
	Timber.put(node,lid,finish(Color('9caab0'),.55)).name='CartCoolerLid'
	var grease_at:=Vector3(20.34,1.30,38.15)
	var can:MeshInstance3D=world.draw_mesh(world,world.lathe([Vector2(0,0),Vector2(.065,0),Vector2(.07,.015),Vector2(.07,.145),Vector2(.058,.165),Vector2(.026,.175),Vector2(.026,.21),Vector2(0,.21)],20,null),grease_at,finish(Color('80633a'),.63,0.,.20))
	can.name='SolbaramGreaseCan'
	node.set_meta('grease_anchor',grease_at)
	return node

## Rope wrapped round the actual hall support, then a small grounded coil.
static func post_coil(world,post:Vector3)->MeshInstance3D:
	var path:=PackedVector3Array()
	# Existing actual .24m hall column; knot stays on its surface.
	for k in 49:
		var f:=float(k)/48.;var a:=f*TAU*1.5
		path.append(Vector3(post.x+cos(a)*.248,lerpf(1.414,1.308,f),post.z+sin(a)*.248))
	var center:=Vector3(post.x-.52,1.308,post.z)
	# Loose flattened asymmetrical loops, with continuous end from the post.
	for k in range(1,97):
		var f:=float(k)/96.;var a:=-f*TAU*1.65
		var r:=lerpf(.272,.078,f)*(1.+.21*sin(a*2.1)*sin(f*PI)+.10*sin(a*3.)*sin(f*PI))
		var wz:=r*sin(a)*(.61+.15*cos(a*1.8))
		var wx:=r*cos(a)-.035*sin(f*PI)
		path.append(center+Vector3(wx,.016*pow(sin(f*PI),2.),wz))
	# Short grounded free end, away from the shaft; no detached rings.
	var last:=path[-1]
	var tangent:=(last-path[-2])*Vector3(1.,0.,1.)
	tangent=tangent.normalized()
	for k in range(1,13):
		var f:=k/12.
		var lead:=last+tangent*f*.14+Vector3(tangent.z,0.,-tangent.x)*sin(f*PI)*.035
		lead.y=lerpf(last.y,1.308,f)
		path.append(lead)
	var tool:=Mesher.surface();_tube(tool,path,.008,8)
	var o:=Timber.put(world,tool,finish(Color('817450'),.88,1.),Transform3D.IDENTITY,45.)
	o.name='QuayHallPostCoil';o.set_meta('rope_path',path);o.set_meta('ground_y',1.30)
	return o

## Slack rope is laid in flattened, offset loops on the work deck.
## Ends are continuous and the lowest swept tube touches the deck.
static func slack_rope(at:Vector3, radius:float, length_turns:float, seed_value:int, thick:float)->PackedVector3Array:
	var path:=PackedVector3Array()
	var phase:=float(posmod(seed_value,17))*.37
	for k in 145:
		var u:=float(k)/144.
		var a:=u*TAU*length_turns+phase
		var r:=radius*(1.-.36*u)*(.89+.07*sin(a*2.+phase)+.04*cos(a*3.-u*7.))
		var wander:=Vector2(.12*sin(u*TAU*1.7+phase),.09*cos(u*TAU*2.3))
		var q:=Vector2(cos(a),sin(a))*r+radius*wander
		var y:=thick+u*thick*5.+thick*.2*sin(a*2.)*u
		path.append(at+Vector3(q.x,y,q.y*lerpf(.73,1.,.5+.5*cos(phase))))
	# Free end from the outer loop lies on the same support plane.
	var first:=path[0]-at
	var lead:=Vector2(path[0].x-path[1].x,path[0].z-path[1].z).normalized()
	var side:=lead.orthogonal()
	for i in range(6,0,-1):
		var t:=float(i)/6.
		var q:=Vector2(first.x,first.z)+lead*t*radius*.76+side*(1.-cos(t*PI))*.5*radius*.11
		path.insert(0,at+Vector3(q.x,thick,q.y))
	return path

## Consistent oriented sweep: the up frame cannot flip between close turns.
static func rope_mesh(tool:SurfaceTool,path:PackedVector3Array,radius:float,sides:int)->void:
	var rings:Array=[]
	var run:=0.
	for i in path.size():
		if i>0:run+=path[i].distance_to(path[i-1])
		var f:=(path[mini(i+1,path.size()-1)]-path[maxi(i-1,0)]).normalized()
		var u:=(Vector3.UP-f*Vector3.UP.dot(f)).normalized()
		var v:=f.cross(u).normalized()
		var ring:Array=[]
		for k in sides:
			var a:=TAU*k/sides
			var n:=u*cos(a)+v*sin(a)
			ring.append([path[i]+n*radius,n,Vector2(a*radius,run)])
		rings.append(ring)
	for i in rings.size()-1:
		for j in sides:
			var q:=(j+1)%sides
			for a:Array in [rings[i][j],rings[i+1][j],rings[i+1][q],rings[i][j],rings[i+1][q],rings[i][q]]:
				Mesher._vert(tool,a[0],a[1],a[2])
	for end:int in [0,path.size()-1]:
		var norm:=(path[end]-path[1 if end==0 else end-1]).normalized()
		for j in sides:
			var q:=(j+1)%sides
			var a:Vector3=rings[end][j][0]
			var b:Vector3=rings[end][q][0]
			Mesher._vert(tool,path[end],norm,Vector2.ZERO)
			Mesher._vert(tool,a if end==0 else b,norm,Vector2.ZERO)
			Mesher._vert(tool,b if end==0 else a,norm,Vector2.ZERO)
