extends RefCounted
## Ribeirinho wharf. All detailed meshes are offline; this helper creates no
## geometry at frame time. Original seed consumption/collision/float contract
## is deliberate, including the legacy thatch's random stream positions.
const DIR := 'res://assets/photoreal/amazon_blackwater/props/'
const SCANS := 'res://assets/photoreal/'
const FINISH := preload('res://assets/photoreal/amazon_blackwater/props/RiverFinish.gdshader')
const PALM := preload('res://assets/photoreal/amazon_blackwater/props/PalmFibre.gdshader')
const WEAVE := preload('res://assets/photoreal/amazon_blackwater/props/Loom.gdshader')
const PANE := preload('res://assets/photoreal/amazon_blackwater/props/PilotPane.gdshader')
# scan, colour, coating, normal contribution, roughness floor, metal, water contact, repetitions/m
const KEYS := ['coating','normal_relief','rough_floor','metallic_mix','water_stain','repeat_m']
const FINISHES := {
	# One board, one piece of wood: a scan of a whole floor put a seam across
	# every board each hand's breadth, and the wharf read as roof shingles.
	'deck':['rough_wood','8f7a60',.38,.84,.50,0.,.24,Vector2(.62,.42)],
	'hewn':['rough_wood','776854',.31,.84,.48,0.,1.,Vector2(.76,.50)],
	'dark':['rough_wood','4e5140',.48,.72,.43,0.,.88,Vector2(.71,.67)],
	'teal':['wood_peeling_paint_weathered','69978c',.77,.59,.41,0.,0.,Vector2(.63,.54)],
	'ochre':['wood_peeling_paint_weathered','b08c4f',.82,.62,.44,0.,0.,Vector2(.65,.60)],
	'oxide':['wood_peeling_paint_weathered','905749',.81,.59,.46,0.,0.,Vector2(.63,.58)],
	'hull':['rough_wood','5a5746',.43,.72,.38,0.,1.,Vector2(.79,.49)],
	'white':['wood_peeling_paint_weathered','dfdccc',.89,.42,.29,0.,.85,Vector2(.68,.56)],
	'blue':['wood_peeling_paint_weathered','405c7a',.91,.53,.34,0.,.96,Vector2(.69,.63)],
	'iron':['rusty_metal_02','5f605c',.56,.63,.23,.68,.68,Vector2(1.1,.96)]}
var _meshes: Dictionary={}
var _finishes: Dictionary={}

func _finish(slot:String)->Material:
	if _finishes.has(slot): return _finishes[slot]
	var mat:=ShaderMaterial.new()
	mat.resource_name='Negro_'+slot
	if slot=='glass':
		mat.shader=PANE
	elif slot=='hammock' or slot=='rope':
		mat.shader=WEAVE
		mat.set_shader_parameter('cord',slot=='rope')
	elif slot=='palm' or slot=='palm_old':
		mat.shader=PALM
		mat.set_shader_parameter('sun_dried',Color('a3966d') if slot=='palm' else Color('827956'))
		mat.set_shader_parameter('inner_fibre',Color('706d50') if slot=='palm' else Color('67624b'))
	else:
		assert(FINISHES.has(slot),'Missing Rio Negro material: '+slot)
		var d:Array=FINISHES[slot]
		mat.shader=FINISH
		var path:=SCANS+str(d[0])
		mat.set_shader_parameter('albedo_scan',load(path+'_diff.webp'))
		mat.set_shader_parameter('normal_scan',load(path+'_nor.webp'))
		mat.set_shader_parameter('arm_scan',load(path+'_arm.webp'))
		mat.set_shader_parameter('pigment',Color.from_string(d[1],Color.WHITE))
		for i in KEYS.size():mat.set_shader_parameter(KEYS[i],d[i+2])
		mat.set_shader_parameter('grain_across',d[0]=='wood_peeling_paint_weathered')
	_finishes[slot]=mat
	return mat

func mesh(kind:String)->ArrayMesh:
	if _meshes.has(kind):return _meshes[kind]
	# Read afresh, ours to dress: a copy of the loaded mesh is read back from
	# the renderer, which a build on a thread has to wait for.
	var out:=ResourceLoader.load(DIR+kind+'.obj','',ResourceLoader.CACHE_MODE_IGNORE) as ArrayMesh
	assert(out!=null and out.get_surface_count()>0, 'Missing Rio Negro model: '+kind)
	for i in out.get_surface_count():
		var name:String=out.surface_get_name(i).trim_prefix('negro_')
		if not FINISHES.has(name) and not name in ['glass','palm','palm_old','rope','hammock']:
			var im:=out.surface_get_material(i)
			if im: name=im.resource_name.trim_prefix('negro_')
		out.surface_set_material(i,_finish(name))
	_meshes[kind]=out
	return out

func place(w:Node3D,kind:String,at:Vector3,yaw:=0.) -> MeshInstance3D:
	var n:=MeshInstance3D.new()
	n.mesh=mesh(kind)
	n.name='Negro_'+kind
	n.position=at
	n.rotation.y=yaw
	w.add_child(n)
	return n

func _wood(w, xf:Transform3D, dims:Vector3) -> void:
	var b:StaticBody3D=w.solid_at(xf,dims)
	b.set_meta(&'footstep_surface',&'wood')

func _warm(w,slot:int) -> void:
	if not w.scanned: w.material(w.PLANKS[slot])

func _thatch_draws(w,width:float) -> void:
	# Consume the same samplers, not a guessed number of PCG words: range
	# takes different draws from randf in the pinned 4.6.1 implementation.
	for _side in 2:
		var i:=0.0
		while i<width:
			w._build_randf()
			w._build_randf_range(.3,.55)
			i+=.09

func _deck_prop(w,id:String,at:Vector3,span:float,yaw:=0.) -> Node3D:
	var pivot:Node3D=w.scenery(id,at,span,yaw)
	pivot.name='Negro_'+id
	# scenery() has already centred the scan by its true AABB bottom; its
	# terrain-settle step is inappropriate on an elevated wooden deck.
	pivot.position.y=at.y
	pivot.set_meta(&'amazon_prop_deck_span',at.y)
	return pivot

func _leg(w,x:float,z:float,top:float,foot_radius:float,index:int) -> void:
	# Every structural pile reaches the actual bed across its whole footprint.
	# Raft logs remain buoyant floats; guide piles on the outer edges and the
	# gangway/house piles go into the substrate. Never create collision here.
	var bed:float=minf(w.height(x,z),w.drawn_height(x,z))
	for i in 8:
		var a:=TAU*i/8.
		var xx:=x+cos(a)*foot_radius
		var zz:=z+sin(a)*foot_radius
		bed=minf(bed,minf(w.height(xx,zz),w.drawn_height(xx,zz)))
	bed-=.18
	var n:=place(w,'piling',Vector3(x,bed,z),index*.79)
	n.name='Negro_BedPile_'+str(index)
	n.scale=Vector3(foot_radius/.14,maxf(.05,top-bed),foot_radius/.14*.97)
	n.set_meta(&'embed_y',bed)
	n.set_meta(&'bearing_y',top)

func dock(w) -> void:
	var dy:float=w.DOCK_Y
	var dz:float=w.DOCK_Z
	_warm(w,0)
	place(w,'landing',Vector3(0,dy,dz))
	_warm(w,6)
	_wood(w,Transform3D(Basis(),Vector3(0,dy-.06,dz)),Vector3(7.2,.12,9.2))
	for x:float in [-3.3,3.3]:
		for z:float in [dz+1.2,dz+4.3]:
			w.solid(Vector3(x,dy+1.2,z),Vector3(.16,2.4,.16))
			_warm(w,5)
	_thatch_draws(w,7.6)
	var landing:=Vector3.ZERO
	var lean:=0.
	for i in 8:
		var t:float=(i+.5)/8
		var z:=lerpf(dz+4.6,w.HOUSE_Z-2.,t)
		# Each tread runs from edge to edge of its neighbours: laid at one rake
		# they stood a hand's breadth over each other, and nobody got up them.
		var span:float=(w.HOUSE_Z-2.-dz-4.6)/8
		var low:=lerpf(dy,w.FLOOR_Y,smoothstep(.15,1.,i/8.))
		var high:=lerpf(dy,w.FLOOR_Y,smoothstep(.15,1.,(i+1)/8.))
		var y:=(low+high)*.5
		var length:=Vector2(span,high-low).length()
		var xf:=Transform3D(Basis(Vector3.RIGHT,-atan2(high-low,span)),Vector3(0,y-.05,z))
		_warm(w,i%3)
		_wood(w,xf,Vector3(1.4,.1,length+.02))
		var n:=place(w,'ramp_tread',xf.origin)
		n.name='Negro_Ramp_'+str(i)
		# Steps to the sand leave from the tread whose drop suits them best.
		var drop:float=y-w.drawn_height(-STEPS_RUN-.7,z)
		if absf(drop-STEPS_RISE)<absf(landing.y-STEPS_RISE):
			landing=Vector3(z,drop,y)
			lean=(high-low)/span
		n.transform=xf.scaled_local(Vector3(1,1,length/span))
		if i%2==0:
			for x:float in [-.62,.62]:
				_warm(w,5)
				_leg(w,x,z,y-.105,.083,2*i+int(x>0.))
	_bank_steps(w,landing.x,landing.y,landing.z,lean)
	# One driven guide pile on each side at the rear; the forward fishing
	# lane and the access ramp remain open.
	_leg(w,-3.51,dz+3.65,dy+.52,.109,50)
	_leg(w,3.51,dz+3.58,dy+.57,.113,51)
	_deck_prop(w,'metal_jerrycan',Vector3(2.5,dy,dz+3.6),.45,.3)
	_deck_prop(w,'plastic_crate_01',Vector3(-2.6,dy,dz+3.2),.6,.2)
	_deck_prop(w,'wooden_bucket_01',Vector3(-2.2,dy,dz+2.),.42)
	_deck_prop(w,'folding_wooden_stool',Vector3(-.5,dy,dz-1.6),.55,.4)
	w.prop('tackle_box',Vector3(1.2,dy,dz-2.6),.3)
	for i in [4,6,1]:_warm(w,i)
	var craft:=place(w,'canoa',Vector3(5.4,0,dz),.05)
	w.float_on_water(craft,.5)
	var tether:=Painter.new()
	tether.name='Negro_CanoePainter'
	tether.fit(craft,Vector3(3.51,dy+.39,dz+3.58),mesh('rope_link'))
	w.add_child(tether)

## The way down to the bank and, above all, back up: the gangway stands higher
## over the sand than an angler can jump, and who stepped off it was stranded.
const STEPS_RISE:=1.45
const STEPS_RUN:=2.23
func _bank_steps(w,z:float,drop:float,top:float,lean:float) -> void:
	var n:=place(w,'bank_steps',Vector3(-.70,top,z))
	n.scale=Vector3(STEPS_RUN/2.03,drop/STEPS_RISE,1.)
	# One slope to walk on, up over the tread's edge, which leans with the
	# gangway, and down on to it again: a bare edge there stops the foot.
	var points:=PackedVector3Array()
	for side:float in [-.475,.475]:
		for p:Vector2 in [Vector2(-STEPS_RUN,-drop),Vector2(0,lean*side+.03),Vector2(.45,lean*side-.02)]:
			points.append(Vector3(p.x,p.y,side))
			points.append(Vector3(p.x,p.y-.12,side))
	var slope:=ConvexPolygonShape3D.new()
	slope.points=points
	var shape:=CollisionShape3D.new()
	shape.shape=slope
	var body:=StaticBody3D.new()
	body.name='Negro_BankStepsSlope'
	body.set_meta(&'footstep_surface',&'wood')
	body.position=Vector3(-.70,top,z)
	body.add_child(shape)
	w.add_child(body)

func palafita(w) -> void:
	var y:float=w.FLOOR_Y
	var z0:float=w.HOUSE_Z
	var ground:float=w.height(0,z0)
	place(w,'palafita',Vector3(0,y,z0))
	_warm(w,5)
	var i:=0
	for x:float in [-4.,-1.4,1.4,4.]:
		for z:float in [z0-2.,z0+1.5,z0+5.]:
			w.solid(Vector3(x,(ground+y)*.5-.4,z),Vector3(.28,y-ground+1,.28))
			_leg(w,x,z,y-.25,.14+.006*sin(i*2.31),90+i)
			i+=1
	_warm(w,2)
	_wood(w,Transform3D(Basis(),Vector3(0,y-.07,z0+1.6)),Vector3(9.2,.14,7.6))
	w.solid_at(Transform3D(Basis(),Vector3(0,y+1.3,z0+3.2)),Vector3(8.,2.6,4.2))
	_warm(w,4)
	w.solid(Vector3(-2.8,y+.5,z0-2.1),Vector3(3.4,1,.12))
	w.solid(Vector3(2.8,y+.5,z0-2.1),Vector3(3.4,1,.12))
	_thatch_draws(w,9.8)
	_deck_prop(w,'plastic_monobloc_chair_01',Vector3(2.4,y,z0-.6),.8,2.7)
	_deck_prop(w,'pot_enamel_01',Vector3(3.6,y,z0+.4),.35)
	var lamp:=OmniLight3D.new()
	lamp.light_color=Color('ffc27a')
	lamp.light_energy=.5
	lamp.omni_range=5.
	lamp.position=Vector3(0,y+2.3,z0)
	w.add_child(lamp)

func riverboat(w) -> void:
	var parent:=place(w,'recreio',Vector3(-46,0,4),PI*.5+.06)
	var anchor:=preload("res://assets/Props.gd").label_anchor(parent)
	w.later(func():
		var plate:=Label3D.new()
		plate.text='N/M BOTO ROSA'
		plate.font_size=72
		plate.pixel_size=.0028
		plate.modulate=Color('2d5fa8')
		plate.outline_size=0
		# Existing fictional name on the wheelhouse's flat starboard fascia.
		# Its world-scale face is x=1.6235; leave 3.5 mm to avoid Z fighting.
		plate.position=Vector3(1.627,5.715,-3.17)
		plate.rotation.y=PI*.5
		preload("res://assets/Props.gd").attach_label(parent,plate,anchor)
	)
	w.float_on_water(parent,.12)
	w.emitter('res://maps/audio/engine.ogg',Vector3.ZERO,6,-16.,60.,parent)


class Painter extends MultiMeshInstance3D:
	## A stationary post and a buoyant canoe have different frames. Keep the
	## rope's two ends attached at modest frequency; do not animate the wharf.
	const PARTS:=12
	var craft:Node3D
	var post:Vector3
	var acc:=0.
	var last_eye:=Vector3.INF
	func fit(boat:Node3D,at:Vector3,unit_mesh:Mesh) -> void:
		craft=boat
		post=at
		multimesh=MultiMesh.new()
		multimesh.transform_format=MultiMesh.TRANSFORM_3D
		multimesh.mesh=unit_mesh
		multimesh.instance_count=PARTS
		visibility_range_end=72.
		visibility_range_end_margin=5.
		cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_sync()
	func _process(dt:float)->void:
		acc+=dt
		if acc<.1:return
		acc=fmod(acc,.1)
		if is_instance_valid(craft):_sync()
	func _sync()->void:
		var eye:=craft.transform*Vector3(0,.245,2.44)
		if last_eye.is_finite() and last_eye.distance_squared_to(eye)<.000004:return
		last_eye=eye
		var a:=post
		for i in PARTS:
			var t:=float(i+1)/PARTS
			var b:=post.lerp(eye,t)-Vector3.UP*.20*4.*t*(1.-t)
			var dy:=b-a
			var axis:=dy.normalized()
			var u:=Vector3.UP.cross(axis)
			if u.length_squared()<.001:u=Vector3.RIGHT.cross(axis)
			u=u.normalized()
			multimesh.set_instance_transform(i,Transform3D(Basis(u,dy,u.cross(axis).normalized()),(a+b)*.5))
			a=b
