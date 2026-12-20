extends RefCounted
## Fishing-spot props that are not in the scanned library, built from primitives and scanned surfaces.
const DIR='res://assets/materials/'
static var cache={}
static var materials={}
## Photoreal tier only: the world whose look's "paint"/"surface" scans replace
## the flat finishes while its props are built (null on the web).
static var world=null

static func surface(id):
	if world!=null: return world.surface(id,.5,Color.WHITE)
	if not cache.has(id):
		var m=StandardMaterial3D.new()
		m.albedo_texture=load(DIR+id+'_diff.webp')
		m.normal_enabled=true
		m.normal_texture=load(DIR+id+'_nor.webp')
		m.roughness_texture=load(DIR+id+'_rough.webp')
		m.uv1_triplanar=true
		m.uv1_world_triplanar=true
		m.uv1_scale=Vector3.ONE*.5
		cache[id]=m
	return cache[id]

static func finish(hex,rough=.6,metal=0.0):
	if world!=null: return world.paint(hex,rough,metal)
	var key='%s%.2f%.2f'%[hex,rough,metal]
	if not materials.has(key):
		var m=StandardMaterial3D.new()
		m.albedo_color=Color(hex)
		m.roughness=rough
		m.metallic=metal
		materials[key]=m
	return materials[key]

static func part(parent,geo,pos,mat,rot=Vector3.ZERO):
	var o=MeshInstance3D.new()
	o.mesh=geo
	o.position=pos
	o.rotation=rot
	o.material_override=mat
	parent.add_child(o)
	return o

static func box(parent,pos,size,mat,rot=Vector3.ZERO):
	var g=BoxMesh.new()
	g.size=size
	return part(parent,g,pos,mat,rot)

static func tube(parent,pos,height,top,bottom,mat,rot=Vector3.ZERO):
	var g=CylinderMesh.new()
	g.height=height
	g.top_radius=top
	g.bottom_radius=bottom
	g.radial_segments=24
	return part(parent,g,pos,mat,rot)

## A turned shape: profile is a list of Vector2(radius, height) from the
## bottom centre outward and up, then back down the inside; smooth normals.
## Used for moulded buckets, basins and floats with real rims and ribs.
static func lathe(parent,pos,profile,mat,sides=32,rot=Vector3.ZERO):
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	for i in profile.size()-1:
		var a:Vector2=profile[i]
		var b:Vector2=profile[i+1]
		for s in sides:
			var t0=TAU*s/sides
			var t1=TAU*(s+1)/sides
			var p00=Vector3(cos(t0)*a.x,a.y,sin(t0)*a.x)
			var p01=Vector3(cos(t1)*a.x,a.y,sin(t1)*a.x)
			var p10=Vector3(cos(t0)*b.x,b.y,sin(t0)*b.x)
			var p11=Vector3(cos(t1)*b.x,b.y,sin(t1)*b.x)
			# Clockwise seen from outside, Godot's front face.
			for p in [p00,p11,p10,p00,p01,p11]: st.add_vertex(p)
	st.generate_normals()
	return part(parent,st.commit(),pos,mat,rot)

## A box with rounded edges and corners of radius r: a subdivided box whose
## vertices are pushed out onto the rounded shell, so moulded plastic cases
## catch light along their edges instead of reading as sharp blocks.
static func rounded(parent,pos,size,r,mat,rot=Vector3.ZERO,steps=6):
	var src=BoxMesh.new()
	src.size=size
	src.subdivide_width=steps
	src.subdivide_height=steps
	src.subdivide_depth=steps
	var arrays=src.get_mesh_arrays()
	var verts:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var norms:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
	var half=size*.5
	var inner=Vector3(maxf(half.x-r,0),maxf(half.y-r,0),maxf(half.z-r,0))
	for i in verts.size():
		var v=verts[i]
		var core=v.clamp(-inner,inner)
		var out=v-core
		if out.length()>.00001:
			verts[i]=core+out.normalized()*r
			norms[i]=out.normalized()
	arrays[Mesh.ARRAY_VERTEX]=verts
	arrays[Mesh.ARRAY_NORMAL]=norms
	# Rebuild tangents for the moved normals, so normal-mapped paint holds.
	var st=SurfaceTool.new()
	st.create_from_arrays(arrays)
	st.generate_tangents()
	return part(parent,st.commit(),pos,mat,rot)

## A round bar swept along points (handles, wire bails), radius r.
static func bar(parent,points,r,mat,sides=10):
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var rings=[]
	for i in points.size():
		var p:Vector3=points[i]
		var ahead:Vector3=(points[mini(i+1,points.size()-1)]-points[maxi(i-1,0)]).normalized()
		var side:Vector3=ahead.cross(Vector3.UP)
		if side.length()<.01: side=ahead.cross(Vector3.RIGHT)
		side=side.normalized()
		var up:Vector3=side.cross(ahead).normalized()
		var ring_pts=[]
		for s in sides:
			var t=TAU*s/sides
			ring_pts.append(p+(side*cos(t)+up*sin(t))*r)
		rings.append(ring_pts)
	for i in rings.size()-1:
		for s in sides:
			var n=(s+1)%sides
			# Clockwise seen from outside, Godot's front face (as in lathe()).
			for q in [rings[i][s],rings[i+1][n],rings[i+1][s],rings[i][s],rings[i][n],rings[i+1][n]]: st.add_vertex(q)
	st.generate_normals()
	return part(parent,st.commit(),Vector3.ZERO,mat)

## Points along a half circle in the plane of `along` and up, centred at c.
static func arc(c,along,radius,count=14):
	var out=[]
	for i in count+1:
		var t=PI*i/count
		out.append(c+along*cos(t)*radius+Vector3.UP*sin(t)*radius)
	return out

static func ring(parent,pos,outer,inner,mat,rot=Vector3.ZERO):
	var g=TorusMesh.new()
	g.outer_radius=outer
	g.inner_radius=inner
	g.rings=40
	g.ring_segments=8
	return part(parent,g,pos,mat,rot)

static func mesh_lines(parent,segments,hex,alpha):
	var g=ImmediateMesh.new()
	g.surface_begin(Mesh.PRIMITIVE_LINES)
	for pair in segments:
		g.surface_add_vertex(pair[0])
		g.surface_add_vertex(pair[1])
	g.surface_end()
	var m=StandardMaterial3D.new()
	m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color=Color(hex,alpha)
	m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	return part(parent,g,Vector3.ZERO,m)

static func lettering(parent,pos,lines,px,hex,metres=1.4):
	var l=Label3D.new()
	l.text=lines
	l.font=preload('res://Gowun.ttf')
	l.font_size=px
	l.pixel_size=.004
	l.modulate=Color(hex)
	l.width=metres/.004
	l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	l.position=pos
	parent.add_child(l)
	return l

static func sign_info():
	var n=Node3D.new()
	var wood=finish('6b5236',.85)
	for x in [-.62,.62]: box(n,Vector3(x,.95,0),Vector3(.1,1.9,.1),wood)
	box(n,Vector3(0,1.38,0),Vector3(1.62,.98,.05),wood)
	box(n,Vector3(0,1.38,.032),Vector3(1.5,.86,.012),finish('efe8d2',.75))
	box(n,Vector3(0,1.9,.07),Vector3(1.76,.08,.2),wood)
	lettering(n,Vector3(0,1.6,.042),'산빛 저수지',54,'1d2a26')
	lettering(n,Vector3(0,1.24,.042),'수심 위험 · 수영 금지\n배수구 근처 낚시 금지',28,'3a3a34')
	return n

static func sign_warning():
	var n=Node3D.new()
	tube(n,Vector3(0,1.1,0),2.2,.03,.03,finish('9aa3a6',.45,.6))
	box(n,Vector3(0,1.72,0),Vector3(.5,.64,.03),finish('f2c21b',.4))
	box(n,Vector3(0,1.72,.017),Vector3(.44,.58,.004),finish('1c1c1a',.5))
	box(n,Vector3(0,1.72,.02),Vector3(.4,.54,.004),finish('f2c21b',.4))
	lettering(n,Vector3(0,1.86,.026),'위험',40,'141410',.4)
	lettering(n,Vector3(0,1.6,.026),'물가에\n접근 금지',28,'141410',.4)
	return n

static func dam_gate():
	var n=Node3D.new()
	var concrete=surface('concrete_wall_004')
	var steel=surface('rusty_metal_03')
	var dark=finish('3d3128',.6,.5)
	for x in [-1.35,1.35]: box(n,Vector3(x,1.75,-.2),Vector3(.7,3.5,1.3),concrete)
	box(n,Vector3(0,3.75,-.2),Vector3(3.4,.6,1.3),concrete)
	box(n,Vector3(0,1.35,-.2),Vector3(2.0,2.7,.12),steel)
	for i in 4: box(n,Vector3(0,.35+i*.66,-.115),Vector3(1.96,.12,.08),dark)
	for x in [-.85,.85]:
		for i in 5: tube(n,Vector3(x,.3+i*.5,-.11),.06,.035,.035,dark,Vector3(PI/2,0,0))
	tube(n,Vector3(0,2.75,-.1),.6,.03,.03,dark,Vector3(PI/2,0,0))
	ring(n,Vector3(0,2.75,.22),.34,.3,finish('2f4a3c',.5,.4),Vector3(PI/2,0,0))
	for i in 4: box(n,Vector3(0,2.75,.22),Vector3(.62,.025,.02),finish('2f4a3c',.5,.4),Vector3(0,0,i*PI/4))
	tube(n,Vector3(0,2.75,.22),.07,.05,.05,dark,Vector3(PI/2,0,0))
	return n

static func railing():
	var n=Node3D.new()
	var steel=finish('5f4a3b',.78,.25)
	for x in [-1,0,1]: tube(n,Vector3(x,.525,0),1.05,.028,.028,steel)
	for y in [1.05,.55]: tube(n,Vector3(0,y,0),2,.024,.024,steel,Vector3(0,0,PI/2))
	return n

static func guardrail():
	var n=Node3D.new()
	var steel=finish('b9c0c2',.35,.8)
	for x in [-2,0,2]: box(n,Vector3(x,.36,0),Vector3(.1,.72,.08),steel)
	box(n,Vector3(0,.68,0),Vector3(4,.3,.035),steel)
	for y in [.78,.58]: box(n,Vector3(0,y,.035),Vector3(4,.07,.07),steel)
	return n

static func keep_net():
	var n=Node3D.new()
	var rod=finish('3c4a44',.5,.4)
	var a=.56
	var segments=[]
	for x in [-a,a]:
		for z in [-a,a]:
			tube(n,Vector3(x,0,z),2.4,.014,.014,rod)
	for y in [1.12]:
		for z in [-a,a]: tube(n,Vector3(0,y,z),a*2,.012,.012,rod,Vector3(0,0,PI/2))
		for x in [-a,a]: tube(n,Vector3(x,y,0),a*2,.012,.012,rod,Vector3(PI/2,0,0))
	for i in 9:
		var t=-a+i*a/4
		for x in [-a,a]: segments.append([Vector3(x,1.1,t),Vector3(x,-.95,t)])
		for z in [-a,a]: segments.append([Vector3(t,1.1,z),Vector3(t,-.95,z)])
		segments.append([Vector3(-a,-.95,t),Vector3(a,-.95,t)])
		segments.append([Vector3(t,-.95,-a),Vector3(t,-.95,a)])
	for i in 7:
		var y=1.0-i*.325
		segments.append([Vector3(-a,y,-a),Vector3(a,y,-a)])
		segments.append([Vector3(-a,y,a),Vector3(a,y,a)])
		segments.append([Vector3(-a,y,-a),Vector3(-a,y,a)])
		segments.append([Vector3(a,y,-a),Vector3(a,y,a)])
	mesh_lines(n,segments,'1d3b2c',.8)
	return n

static func rod_pod():
	var n=Node3D.new()
	var steel=finish('2b2d2e',.4,.6)
	var rubber=finish('c8462e',.7)
	tube(n,Vector3(0,.03,0),.92,.013,.013,steel,Vector3(0,0,PI/2))
	for x in [-.4,.4]:
		for sign_dir in [-1,1]:
			tube(n,Vector3(x,.22,sign_dir*.11),.5,.009,.009,steel,Vector3(sign_dir*.48,0,0))
			tube(n,Vector3(x,.43,sign_dir*.22),.05,.014,.014,rubber)
	return n

## Moulded two-tone case: a rounded base, a rounded lid on a rear hinge
## rod, two snap latches and a folding carry handle on two posts.
static func tackle_box():
	var n=Node3D.new()
	var shell=finish('e7e2d0',.42)
	var green=finish('2f6b4a',.42)
	var metal=finish('a7a497',.35,.6)
	rounded(n,Vector3(0,.09,0),Vector3(.44,.18,.26),.018,shell)
	rounded(n,Vector3(0,.215,0),Vector3(.45,.07,.27),.02,green)
	# A raised panel moulded into the lid.
	rounded(n,Vector3(0,.252,0),Vector3(.36,.012,.19),.006,green)
	tube(n,Vector3(0,.178,-.136),.4,.006,.006,metal,Vector3(0,0,PI/2))
	for x in [-.14,.14]:
		rounded(n,Vector3(x,.185,.136),Vector3(.045,.06,.014),.006,metal)
		rounded(n,Vector3(x,.2,.143),Vector3(.03,.014,.01),.004,shell)
	for x in [-.075,.075]: rounded(n,Vector3(x,.268,0),Vector3(.024,.022,.034),.008,green)
	bar(n,[Vector3(-.075,.27,0),Vector3(-.07,.31,0),Vector3(-.045,.33,0),Vector3(.045,.33,0),Vector3(.07,.31,0),Vector3(.075,.27,0)],.009,shell)
	return n

## Picnic cool box: rounded insulated body, lighter rounded lid, a swing
## handle across the lid on side pivots and a drain plug at the front foot.
static func ice_box():
	var n=Node3D.new()
	var body=finish('eef1ec',.72)
	var lid=finish('a9cfe0',.6)
	var grip=finish('8a6a45',.9)
	rounded(n,Vector3(0,.15,0),Vector3(.58,.3,.36),.035,body)
	rounded(n,Vector3(0,.332,0),Vector3(.6,.065,.38),.028,lid)
	rounded(n,Vector3(0,.302,0),Vector3(.585,.012,.365),.005,lid)
	for x in [-.3,.3]: rounded(n,Vector3(x,.34,0),Vector3(.02,.05,.05),.008,lid)
	# The handle folded down over the lid, as it is carried flat.
	var fold=[]
	for p in arc(Vector3.ZERO,Vector3.RIGHT,.31,18): fold.append(Vector3(p.x,.355+p.y*.16,0))
	bar(n,fold,.012,grip)
	tube(n,Vector3(.2,.04,.183),.02,.016,.016,finish('2b2d2e',.5,.5),Vector3(PI/2,0,0))
	return n

## Moulded basin with a rolled lip and a ribbed foot.
static func basin():
	var n=Node3D.new()
	var red=finish('c8322b',.32)
	lathe(n,Vector3.ZERO,[
		Vector2(0,.0),Vector2(.2,.0),Vector2(.212,.012),Vector2(.205,.02),
		Vector2(.32,.158),Vector2(.336,.166),Vector2(.344,.176),Vector2(.336,.184),Vector2(.322,.178),
		Vector2(.306,.16),Vector2(.198,.024),Vector2(0,.024)],red,40)
	return n

## Pail with a rolled rim, two moulded ribs, side lugs and a wire bail
## with a plastic grip, the bail lying over to one side as when set down.
static func bucket():
	var n=Node3D.new()
	var blue=finish('2456a8',.34)
	var wire=finish('8f9497',.35,.7)
	lathe(n,Vector3.ZERO,[
		Vector2(0,.0),Vector2(.125,.0),Vector2(.132,.008),Vector2(.128,.016),
		Vector2(.142,.1),Vector2(.148,.104),Vector2(.146,.11),
		Vector2(.158,.2),Vector2(.164,.204),Vector2(.162,.21),
		Vector2(.17,.31),Vector2(.182,.316),Vector2(.184,.328),Vector2(.174,.334),Vector2(.164,.326),
		Vector2(.158,.3),Vector2(.122,.02),Vector2(0,.02)],blue,36)
	for x in [-.17,.17]: rounded(n,Vector3(x,.295,0),Vector3(.022,.04,.03),.008,blue)
	var bail=[]
	for p in arc(Vector3.ZERO,Vector3.RIGHT,.172,16):
		var lean=Basis(Vector3.RIGHT,-1.05)*p
		bail.append(Vector3(0,.3,0)+lean)
	bar(n,bail,.0045,wire)
	var top=Vector3(0,.3,0)+Basis(Vector3.RIGHT,-1.05)*Vector3(0,.172,0)
	tube(n,top,.09,.011,.011,finish('2b2d2e',.6),Vector3(0,0,PI/2))
	return n

static func fold_chair():
	var n=Node3D.new()
	var steel=finish('2b2d2e',.4,.6)
	var cloth=finish('1f3557',.92)
	for x in [-.2,.2]:
		for z in [-.18,.18]: tube(n,Vector3(x,.23,z),.46,.012,.012,steel)
		tube(n,Vector3(x,.53,0),.2,.012,.012,steel)
		tube(n,Vector3(x,.6,0),.4,.012,.012,steel,Vector3(PI/2,0,0))
		tube(n,Vector3(x,.7,.2),.5,.012,.012,steel,Vector3(-.16,0,0))
	tube(n,Vector3(0,.72,.24),.42,.012,.012,steel,Vector3(0,0,PI/2))
	box(n,Vector3(0,.46,0),Vector3(.42,.02,.38),cloth)
	box(n,Vector3(0,.72,.225),Vector3(.42,.4,.02),cloth,Vector3(-.16,0,0))
	return n

## Marker float: a rounded red hull with a white band, a mast and a small
## top mark.
static func buoy():
	var n=Node3D.new()
	lathe(n,Vector3.ZERO,[Vector2(0,.0),Vector2(.06,.004),Vector2(.085,.03),Vector2(.092,.07),
		Vector2(.092,.105)],finish('d8362a',.4),28)
	lathe(n,Vector3.ZERO,[Vector2(.092,.105),Vector2(.093,.155)],finish('f2efe6',.4),28)
	lathe(n,Vector3.ZERO,[Vector2(.092,.155),Vector2(.09,.2),Vector2(.07,.225),Vector2(.02,.235),Vector2(0,.236)],finish('d8362a',.4),28)
	tube(n,Vector3(0,.37,0),.28,.011,.013,finish('2b2d2e',.5,.5))
	lathe(n,Vector3(0,.5,0),[Vector2(0,0),Vector2(.035,0),Vector2(0,.06)],finish('d8362a',.4),16)
	return n

## Floating leaves: round pads with the notch to the stem, edges turned up
## a little and a raised centre, in a loose cluster.
static func lily_pads():
	var n=Node3D.new()
	var leaf=finish('2f6b33',.46)
	var rng=RandomNumberGenerator.new()
	rng.seed=41
	for i in 9:
		var r=.11+rng.randf()*.09
		var st=SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_smooth_group(0)
		var gap=.32
		var steps=20
		var centre=Vector3(0,.006,0)
		for s in steps:
			var a0=gap*.5+(TAU-gap)*s/steps
			var a1=gap*.5+(TAU-gap)*(s+1)/steps
			var e0=Vector3(cos(a0)*r,.004+.006*r*10.0*.1,sin(a0)*r)
			var e1=Vector3(cos(a1)*r,.004+.006*r*10.0*.1,sin(a1)*r)
			var m0=Vector3(cos(a0)*r*.6,.003,sin(a0)*r*.6)
			var m1=Vector3(cos(a1)*r*.6,.003,sin(a1)*r*.6)
			for q in [centre,m0,m1, m0,e1,m1, m0,e0,e1]: st.add_vertex(q)
		st.generate_normals()
		part(n,st.commit(),Vector3(rng.randf_range(-.6,.6),0,rng.randf_range(-.6,.6)),leaf,Vector3(0,rng.randf()*TAU,0))
	return n

static func concrete_steps():
	var n=Node3D.new()
	var concrete=surface('concrete_floor_worn_001')
	for i in 6: box(n,Vector3(0,(i+1)*.08,-.15-.3*i),Vector3(1.6,(i+1)*.16,.3),concrete)
	return n

static func drain_pipe():
	var n=Node3D.new()
	tube(n,Vector3(0,.3,0),1.8,.62,.62,surface('concrete_wall_004'),Vector3(PI/2,0,0))
	tube(n,Vector3(0,.3,.905),.004,.5,.5,finish('101416',.9),Vector3(PI/2,0,0))
	box(n,Vector3(0,.65,-1.05),Vector3(2,1.3,.3),surface('concrete_wall_004'))
	return n

static func catalog():
	return [
		{'id':'sign_info','name':'저수지 안내판','zone':'진입로','make':sign_info},
		{'id':'sign_warning','name':'물가 주의판','zone':'댐·수문','make':sign_warning},
		{'id':'dam_gate','name':'콘크리트 수문','zone':'댐·수문','make':dam_gate},
		{'id':'railing','name':'녹슨 철 난간','zone':'댐·수문','make':railing},
		{'id':'guardrail','name':'도로 가드레일','zone':'진입로','make':guardrail},
		{'id':'concrete_steps','name':'콘크리트 계단','zone':'댐·수문','make':concrete_steps},
		{'id':'drain_pipe','name':'배수관과 머리벽','zone':'댐·수문','make':drain_pipe},
		{'id':'keep_net','name':'살림망','zone':'낚시터','make':keep_net},
		{'id':'rod_pod','name':'낚싯대 받침대','zone':'낚시터','make':rod_pod},
		{'id':'fold_chair','name':'접이식 낚시의자','zone':'낚시터','make':fold_chair},
		{'id':'tackle_box','name':'낚시용품 상자','zone':'낚시터','make':tackle_box},
		{'id':'ice_box','name':'아이스박스','zone':'낚시터','make':ice_box},
		{'id':'basin','name':'빨간 대야','zone':'낚시터','make':basin},
		{'id':'bucket','name':'파란 양동이','zone':'낚시터','make':bucket},
		{'id':'buoy','name':'금지구역 부표','zone':'저수지','make':buoy},
		{'id':'lily_pads','name':'연잎','zone':'저수지','make':lily_pads},
	]
