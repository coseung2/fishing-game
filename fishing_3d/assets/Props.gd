extends RefCounted
## Fishing-spot props that are not in the scanned library, built from primitives and scanned surfaces.
const DIR='res://assets/materials/'
static var cache={}
static var materials={}
## Photoreal tier only: the world whose look's "paint"/"surface" scans replace
## the flat finishes while its props are built (null on the web).
static var world=null
const Fidelity=preload('res://maps/Fidelity.gd')
## Photoreal tier: the shared 2K scans for flat wood and metal the common
## props are made of (see finish). Used where the place's look.paint does not
## already name the hex; keys match MapBase._look_paint's spec keys. Kept here
## so every place shares the same material for the same finish (materials).
const SCANS={
	'6b5236':{'scan':'weathered_brown_planks','scale':.55,'tint':.2,'rough':.85},
	'efe8d2':{'scan':'wood_peeling_paint_weathered','scale':.7,'detail_only':true,'rough':.75},
	'8a6a45':{'scan':'weathered_brown_planks','scale':1.0,'tint':.26,'rough':.8},
	'9aa3a6':{'scan':'rust_coarse_01','scale':1.6,'detail_only':true,'rough':.45,'metal':.6},
	'f2c21b':{'scan':'rust_coarse_01','scale':1.5,'detail_only':true,'rough':.45,'metal':0.0},
	'1c1c1a':{'scan':'rust_coarse_01','scale':1.2,'detail_only':true,'rough':.5,'metal':0.0},
	'3d3128':{'scan':'rust_coarse_01','scale':.8,'detail_only':true,'rough':.62,'metal':.2},
	'2f4a3c':{'scan':'rust_coarse_01','scale':1.4,'detail_only':true,'rough':.5,'metal':.5},
	'5f4a3b':{'scan':'rust_coarse_01','scale':1.1,'tint':.42,'rough':.85,'metal':.25},
	'b9c0c2':{'scan':'rust_coarse_01','scale':1.2,'detail_only':true,'rough':.45,'metal':.75},
	'3c4a44':{'scan':'rust_coarse_01','scale':1.8,'detail_only':true,'rough':.5,'metal':.4},
	'2b2d2e':{'scan':'rust_coarse_01','scale':1.5,'detail_only':true,'rough':.42,'metal':.65},
	'a7a497':{'scan':'rust_coarse_01','scale':1.4,'detail_only':true,'rough':.5,'metal':.5},
	'8f9497':{'scan':'rust_coarse_01','scale':1.6,'detail_only':true,'rough':.4,'metal':.65},
}

## Photoreal tier: bind world for the props this place builds, and merge the
## place's own scan specs (wood/metal/concrete its look.paint lacks) into
## look.paint. A key the look already names is kept; the web tier keeps its
## flat materials because look is empty and scanned is false there.
static func bind_place(place, specs:Dictionary={}):
	world=null
	if place==null or not place.scanned: return
	if place.look.get('paint') is Dictionary:
		for hex in specs:
			if not place.look.paint.has(hex): place.look.paint[hex]=specs[hex]
	elif not specs.is_empty():
		place.look['paint']=specs.duplicate()
	world=place

static func release():
	world=null

## A shared scan material for a flat wood or metal finish, or null.
static func _scan(hex:String,rough:float,metal:float)->StandardMaterial3D:
	var spec=SCANS.get(hex)
	if spec==null: return null
	var key='scan:'+hex
	if not materials.has(key):
		var m:=Fidelity.scan_material(spec.scan,spec.get('scale',.6),Color.WHITE)
		if m==null: return null
		var base:=Color(hex)
		if spec.get('detail_only',false):
			m.albedo_texture=null
			m.albedo_color=base
		else:
			m.albedo_color=Color.WHITE.lerp(base,spec.get('tint',.5))
		if spec.has('rough'):
			m.roughness_texture=null
			m.roughness=spec.rough
		elif spec.get('detail_only',false):
			m.roughness_texture=null
			m.roughness=rough
		if spec.has('metal'): m.metallic=spec.metal
		elif metal>0.0: m.metallic=metal
		materials[key]=m
	return materials[key]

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
	if world!=null:
		var named=world.look.get('paint')
		if named is Dictionary and named.has(hex): return world.paint(hex,rough,metal)
		var scanned=_scan(hex,rough,metal)
		if scanned!=null: return scanned
		return world.paint(hex,rough,metal)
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
	var paint=finish('efe8d2',.75)
	var iron=finish('3d3128',.6,.45)
	for x in [-.62,.62]: box(n,Vector3(x,.95,0),Vector3(.11,1.9,.11),wood)
	# Three board planks with joints and staggered battens on the back.
	for k in 3:
		var x=-.52+k*.52
		var plank=box(n,Vector3(x,1.38,.0+k*.004),Vector3(.505,.98,.045),wood)
		plank.rotation.z=(k-1)*.006
		box(n,Vector3(x,1.38,.024),Vector3(.45,.86,.008),paint)
	for y in [1.06,1.7]:
		box(n,Vector3(0,y,-.036),Vector3(1.58,.07,.03),wood)
		for x in [-.52,0,.52]: tube(n,Vector3(x,y,-.058),.024,.012,.012,iron,Vector3(PI/2,0,0))
	for x in [-.4,.4]:
		tube(n,Vector3(x,1.88,.02),.03,.011,.011,iron,Vector3(PI/2,0,0))
	box(n,Vector3(0,1.9,.052),Vector3(1.76,.07,.2),wood)
	lettering(n,Vector3(0,1.6,.03),'산빛 저수지',54,'1d2a26')
	lettering(n,Vector3(0,1.24,.03),'수심 위험 · 수영 금지\n배수구 근처 낚시 금지',28,'3a3a34')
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

## Corrugated W-beam rolled from one steel strip, not flat bars.
static func _w_beam(parent,mat):
	var profile=[Vector2(.008,.54),Vector2(.052,.578),Vector2(.052,.628),Vector2(.012,.65),
		Vector2(.012,.70),Vector2(.052,.722),Vector2(.052,.772),Vector2(.008,.81)]
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [1.0,-1.0]:
		for i in profile.size()-1:
			var a:Vector2=profile[i]
			var b:Vector2=profile[i+1]
			var n2:Vector2=Vector2(b.y-a.y,a.x-b.x).normalized()*side
			var off=0.0 if side>0 else -.012
			var normal=Vector3(0,n2.y,n2.x*side)
			var pts=[Vector3(-2.0,a.y,a.x+off),Vector3(2.0,a.y,a.x+off),Vector3(2.0,b.y,b.x+off),Vector3(-2.0,b.y,b.x+off)]
			for idx in ([0,1,2,2,3,0] if side>0 else [0,2,1,0,3,2]):
				st.set_normal(normal); st.add_vertex(pts[idx])
	# Top and bottom lip closes the fold.
	for y_side in [[profile[0],-.02],[profile[profile.size()-1],.02]]:
		var p0:Vector2=y_side[0]
		for idx in [0,1,2,2,3,0]:
			st.set_normal(Vector3(0,y_side[1],0)); st.add_vertex([Vector3(-2,p0.y,p0.x),Vector3(2,p0.y,p0.x),Vector3(2,p0.y,p0.x-.012),Vector3(-2,p0.y,p0.x-.012)][idx])
	st.index()
	var mesh=st.commit()
	var node=MeshInstance3D.new()
	node.mesh=mesh
	node.material_override=mat
	parent.add_child(node)
	return node

static func guardrail():
	var n=Node3D.new()
	var steel=finish('b9c0c2',.35,.8)
	for x in [-2,0,2]:
		tube(n,Vector3(x,.4,0),.8,.042,.048,steel)
		tube(n,Vector3(x,.8,0),.028,.05,.042,steel)
	_w_beam(n,steel)
	for x in [-2,0,2]:
		for y in [.60,.74]: tube(n,Vector3(x,y,.02),.03,.018,.018,steel,Vector3(PI/2,0,0))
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
			ring(n,Vector3(x,.455,sign_dir*.226),.040,.033,rubber)
	return n

static func tackle_box():
	var n=Node3D.new()
	var shell=finish('e7e2d0',.42)
	var green=finish('2f6b4a',.42)
	box(n,Vector3(0,.09,0),Vector3(.44,.18,.26),shell)
	box(n,Vector3(0,.215,0),Vector3(.44,.07,.26),green)
	box(n,Vector3(0,.265,0),Vector3(.45,.03,.27),green)
	for x in [-.05,.05]: tube(n,Vector3(x,.3,0),.03,.007,.007,shell)
	tube(n,Vector3(0,.325,0),.12,.009,.009,shell,Vector3(0,0,PI/2))
	for x in [-.14,.14]: box(n,Vector3(x,.2,.135),Vector3(.04,.05,.012),finish('a7a497',.4,.5))
	return n

static func ice_box():
	var n=Node3D.new()
	box(n,Vector3(0,.15,0),Vector3(.58,.3,.36),finish('eef1ec',.72))
	box(n,Vector3(0,.33,0),Vector3(.6,.06,.38),finish('a9cfe0',.6))
	for x in [-.24,.24]: tube(n,Vector3(x,.39,0),.03,.012,.012,finish('8a6a45',.9))
	tube(n,Vector3(0,.42,0),.5,.012,.012,finish('8a6a45',.9),Vector3(0,0,PI/2))
	return n

static func basin():
	var n=Node3D.new()
	var red=finish('c8322b',.32)
	tube(n,Vector3(0,.085,0),.17,.33,.21,red)
	ring(n,Vector3(0,.172,0),.34,.31,red)
	tube(n,Vector3(0,.15,0),.004,.3,.3,finish('6e1a17',.4))
	return n

static func bucket():
	var n=Node3D.new()
	var blue=finish('2456a8',.34)
	tube(n,Vector3(0,.16,0),.32,.17,.13,blue)
	ring(n,Vector3(0,.322,0),.18,.16,blue)
	tube(n,Vector3(0,.37,0),.34,.008,.008,finish('8f9497',.35,.7),Vector3(0,0,PI/2))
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

static func buoy():
	var n=Node3D.new()
	tube(n,Vector3(0,.11,0),.22,.09,.09,finish('d8362a',.4))
	tube(n,Vector3(0,.13,0),.05,.092,.092,finish('f2efe6',.4))
	tube(n,Vector3(0,.36,0),.3,.012,.012,finish('2b2d2e',.5,.5))
	return n

static func lily_pads():
	var n=Node3D.new()
	var leaf=finish('2f6b33',.46)
	var rng=RandomNumberGenerator.new()
	rng.seed=41
	for i in 9:
		var r=.11+rng.randf()*.09
		tube(n,Vector3(rng.randf_range(-.6,.6),.004,rng.randf_range(-.6,.6)),.005,r,r,leaf)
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
