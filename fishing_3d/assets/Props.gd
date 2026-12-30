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
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,rounded_arrays(size,r,steps))
	return part(parent,mesh,pos,mat,rot)

## The arrays of rounded()'s box, for a place that keeps them.
static func rounded_arrays(size,r,steps=6)->Array:
	var arrays:Array=preload('res://maps/PlainShapes.gd').box(size,steps)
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
	return st.commit_to_arrays()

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

# Remember the sibling immediately before the label was planned. On handoff,
# put labels after that sibling and any earlier labels planned at the same spot.
# This keeps original scene order even if the builder has added more meshes.
static func label_anchor(parent:Node) -> Node:
	return parent.get_child(-1) if parent.get_child_count()>0 else null

static func attach_label(parent,label,anchor) -> void:
	assert(OS.get_thread_caller_id()==OS.get_main_thread_id())
	# Deferred parents/siblings are Nodes, not retained Resources. A discarded
	# parent cannot adopt the freshly made label; free it instead.
	if typeof(label)!=TYPE_OBJECT or not is_instance_valid(label) or not label is Label3D:
		return
	if label.is_queued_for_deletion() or label.get_parent()!=null:
		return
	if typeof(parent)!=TYPE_OBJECT or not is_instance_valid(parent) or not parent is Node or parent.is_queued_for_deletion():
		label.free()
		return
	# A literal null means the label was the first child. A stale sibling
	# (including a freed object) is different: append rather than disturb
	# existing child order or use an index belonging to another parent.
	var index:int=parent.get_child_count()
	if typeof(anchor)==TYPE_NIL:
		index=0
	elif typeof(anchor)==TYPE_OBJECT and is_instance_valid(anchor) and anchor is Node and not anchor.is_queued_for_deletion() and anchor.get_parent()==parent:
		index=anchor.get_index()+1
	while index<parent.get_child_count() and parent.get_child(index) is Label3D:
		index+=1
	parent.add_child(label)
	parent.move_child(label,index)

## `px` is the letters' height in fours of a millimetre. They are drawn from
## glyphs four times that fine, and without Label3D's own black rim of twelve
## pixels, which filled the counters of anything this small.
static func lettering(parent,pos,lines,px,hex,metres=1.4,place=null) -> void:
	var anchor:=label_anchor(parent)
	var put:=func():
		var l=Label3D.new()
		l.text=lines
		# A sign painter's stroke; the hand-written font alone is too thin to read from the path.
		l.font=preload('res://maps/PlaceFont.gd').warning_bold()
		l.font_size=px*4
		l.pixel_size=.001
		l.outline_size=0
		l.modulate=Color(hex)
		l.width=metres/.001
		l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		l.position=pos
		attach_label(parent,l,anchor)
	if place!=null:
		place.later(put)
	elif OS.get_thread_caller_id()==OS.get_main_thread_id():
		# The stand-alone prop gallery has no MapBase.
		put.call()
	else:
		push_error('Props.lettering requires a place on the builder thread')

static func sign_info(place=null):
	var n=Node3D.new()
	var wood=finish('6b5236',.85)
	var paint=finish('efe8d2',.75)
	var iron=finish('3d3128',.6,.45)
	# The posts stand behind the board, which carries one painted face: bare wood
	# between three painted planks cut the words like two more posts.
	for x in [-.62,.62]: box(n,Vector3(x,.95,-.106),Vector3(.11,1.9,.11),wood)
	# Three board planks with joints and staggered battens on the back.
	for k in 3:
		var x=-.52+k*.52
		var plank=box(n,Vector3(x,1.38,0),Vector3(.505,.98,.045),wood)
		plank.rotation.z=(k-1)*.006
	box(n,Vector3(0,1.38,.025),Vector3(1.47,.86,.008),paint)
	for y in [1.06,1.7]:
		box(n,Vector3(0,y,-.036),Vector3(1.58,.07,.03),wood)
		for x in [-.52,0,.52]: tube(n,Vector3(x,y,-.058),.024,.012,.012,iron,Vector3(PI/2,0,0))
	for x in [-.4,.4]:
		tube(n,Vector3(x,1.88,.02),.03,.011,.011,iron,Vector3(PI/2,0,0))
	box(n,Vector3(0,1.9,-.04),Vector3(1.76,.07,.3),wood)
	lettering(n,Vector3(0,1.6,.03),'산빛 저수지',54,'1d2a26',1.4,place)
	lettering(n,Vector3(0,1.24,.03),'수심 위험, 수영 금지\n배수구 근처 낚시 금지',28,'3a3a34',1.4,place)
	return n

static func sign_warning(place=null):
	var n=Node3D.new()
	# The post stands behind the plate, not through it.
	tube(n,Vector3(0,1.1,-.045),2.2,.03,.03,finish('9aa3a6',.45,.6))
	box(n,Vector3(0,1.72,0),Vector3(.5,.64,.03),finish('f2c21b',.4))
	box(n,Vector3(0,1.72,.017),Vector3(.44,.58,.004),finish('1c1c1a',.5))
	box(n,Vector3(0,1.72,.02),Vector3(.4,.54,.004),finish('f2c21b',.4))
	lettering(n,Vector3(0,1.86,.026),'위험',40,'141410',.4,place)
	lettering(n,Vector3(0,1.6,.026),'물가에\n접근 금지',24,'141410',.4,place)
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

## A folding camp chair: two bent side tubes crossed at a rivet, feet joined by
## runners, padded arms, and canvas that sags between the tubes it is sewn round.
static func fold_chair():
	var n=Node3D.new()
	var steel=finish('2b2d2e',.4,.6)
	var cloth=finish('1f3557',.92)
	for x in [-.25,.25]:
		# From the front foot back and up to the top of the backrest.
		bar(n,_bend([Vector3(x,.012,-.25),Vector3(x,.43,.15),Vector3(x,.60,.235),Vector3(x,.90,.335)]),.0115,steel,12)
		# From the back foot forward, up to the front of the arm.
		bar(n,_bend([Vector3(x*1.05,.012,.27),Vector3(x*1.05,.43,-.19),Vector3(x*1.05,.60,-.235),Vector3(x*1.05,.655,-.20)]),.0115,steel,12)
		bar(n,_bend([Vector3(x*1.05,.655,-.21),Vector3(x*1.05,.668,-.02),Vector3(x*1.03,.665,.245)]),.0105,steel,12)
		bar(n,_bend([Vector3(x*1.05,.660,-.20),Vector3(x*1.05,.676,-.05),Vector3(x*1.05,.674,.10)]),.0195,cloth,14)
		tube(n,Vector3(x*1.025,.228,-.02),.045,.009,.009,steel,Vector3(0,0,PI/2))
	for foot in [Vector3(0,.016,-.25),Vector3(0,.016,.27)]: bar(n,[foot-Vector3(.265,0,0),foot+Vector3(.265,0,0)],.0115,steel,12)
	for at in [Vector3(0,.43,.15),Vector3(0,.43,-.19)]: bar(n,[at-Vector3(.255,0,0),at+Vector3(.255,0,0)],.0115,steel,12)
	# Seat: down in the middle under years of sitting; back: out behind.
	canvas(n,func(u,v): return Vector3(lerpf(-.243,.243,u),.446-.045*4.0*u*(1.0-u)*(1.0-.5*absf(v*2.0-1.0))-.012*sin(PI*v),lerpf(-.205,.165,v)),cloth)
	canvas(n,func(u,v): return Vector3(lerpf(-.252,.252,u),lerpf(.55,.885,v),lerpf(.212,.330,v)+.034*4.0*u*(1.0-u)*(.6+.4*sin(PI*v))),cloth)
	# The hems, sewn round the tubes.
	for x in [-.25,.25]: bar(n,[Vector3(x,.60,.235),Vector3(x,.885,.330)],.0155,cloth,12)
	for z in [-.19,.15]: bar(n,[Vector3(-.235,.432,z),Vector3(.235,.432,z)],.0155,cloth,12)
	return n

## Points eased round the corners of a bent tube.
static func _bend(points:Array)->Array:
	var out=[points[0]]
	for i in range(1,points.size()-1):
		var a:Vector3=points[i].move_toward(points[i-1],minf(.05,points[i].distance_to(points[i-1])*.45))
		var b:Vector3=points[i].move_toward(points[i+1],minf(.05,points[i].distance_to(points[i+1])*.45))
		for k in 7: out.append(a.lerp(points[i],k/6.0).lerp(points[i].lerp(b,k/6.0),k/6.0))
	out.append(points[-1])
	return out

## A sheet of cloth over at(u,v), u and v from 0 to 1, seen from both sides.
static func canvas(parent,at:Callable,mat):
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in 2:
		st.set_smooth_group(side)
		for i in 14:
			for j in 10:
				for q in ([[0,0],[1,1],[1,0],[0,0],[0,1],[1,1]] if side==0 else [[0,0],[1,0],[1,1],[0,0],[1,1],[0,1]]):
					var u=(i+q[0])/14.0
					var v=(j+q[1])/10.0
					st.set_uv(Vector2(u,v))
					st.add_vertex(at.call(u,v)-Vector3(0,.0025*side,-.0025*side))
	st.generate_normals()
	st.index()
	return part(parent,st.commit(),Vector3.ZERO,mat)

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

static func catalog(place=null):
	return [
		{'id':'sign_info','name':'저수지 안내판','zone':'진입로','make':sign_info.bind(place)},
		{'id':'sign_warning','name':'물가 주의판','zone':'댐 수문','make':sign_warning.bind(place)},
		{'id':'dam_gate','name':'콘크리트 수문','zone':'댐 수문','make':dam_gate},
		{'id':'railing','name':'녹슨 철 난간','zone':'댐 수문','make':railing},
		{'id':'guardrail','name':'도로 가드레일','zone':'진입로','make':guardrail},
		{'id':'concrete_steps','name':'콘크리트 계단','zone':'댐 수문','make':concrete_steps},
		{'id':'drain_pipe','name':'배수관과 머리벽','zone':'댐 수문','make':drain_pipe},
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
