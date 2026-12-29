extends RefCounted
## Original Caddo-inspired waterfront. One kit per visit; all large assemblies
## are offline, render-only ArrayMeshes in metres, with no per-frame mesh builds.
## Caller: kit.pier(world), kit.boathouse(world), kit.bait_shop(world), in this order.
const DIR := 'res://assets/photoreal/cypress/props/'
const SCANS := 'res://assets/photoreal/'
const FINISH := preload('res://assets/photoreal/cypress/props/MarinaFinish.gdshader')
const JON_FINISH := preload('res://assets/photoreal/cypress/props/JonFinish.gdshader')
const GLASS := preload('res://assets/photoreal/cypress/props/MarinaPane.gdshader')
const SCREEN := preload('res://assets/photoreal/cypress/props/WovenScreen.gdshader')
# scan, tint, coverage, normal gain, roughness floor, metal, capillarity, emission, UV/metre, board tone, damp stains
# (1, 1 on boards: the model already lays each on one plank of the scan)
const MATERIAL_KEYS := ['coverage','relief','rough_floor','metal','wicks','ember','repeat_m','planks','stains']
const SURFACES := {
	'deck':['weathered_brown_planks','857664',.62,.62,.60,0.,.3,0.,Vector2(1.,1.),.24,.68],
	'pile':['rough_wood','756650',.30,.92,.57,0.,1.,0.,Vector2(.80,.42),0.,.45],
	'siding':['weathered_brown_planks','cbc8ab',.72,.61,.54,0.,0.,0.,Vector2(1.,1.),0.,0.],
	'trim':['weathered_brown_planks','52604e',.83,.48,.46,0.,0.,0.,Vector2(1.,1.),0.,0.],
	'roof':['worn_corrugated_iron','657c69',.54,.28,.37,.62,0.,0.,Vector2(1.,1.),0.,0.],
	'galvanised':['green_metal_rust','a4aaa5',.90,.27,.27,.78,.65,0.,Vector2(.86,.90),0.,0.],
	'iron':['green_metal_rust','434841',.77,.42,.44,.57,.55,0.,Vector2(1.65,1.29),0.,0.],
	'rope':['weathered_brown_planks','baa37a',.93,.21,.67,0.,.56,0.,Vector2(1.32,3.2),0.,0.],
	'filament':['green_metal_rust','ffc47c',.98,.06,.31,.26,0.,2.25,Vector2(1.,1.),0.,0.],
	'enamel':['green_metal_rust','6d786e',.86,.28,.35,.43,.3,0.,Vector2(.87,.91),0.,0.],
	'signwood':['weathered_brown_planks','783f31',.88,.54,.55,0.,0.,0.,Vector2(1.,1.),0.,0.]}
var _meshes: Dictionary = {}
var _finishes: Dictionary = {}

func _material(slot: String) -> Material:
	if _finishes.has(slot): return _finishes[slot]
	var m := ShaderMaterial.new()
	m.resource_name = 'Bayou_' + slot
	if slot == 'glass' or slot == 'bulb':
		m.shader = GLASS
		if slot == 'bulb':
			m.set_shader_parameter('cast_colour', Color('ffe8c7'))
			m.set_shader_parameter('frosting',.32)
	elif slot == 'mesh':
		m.shader = SCREEN
	else:
		assert(SURFACES.has(slot), 'Unknown Caddo material '+slot)
		var d: Array = SURFACES[slot]
		var scan := SCANS+str(d[0])
		m.shader = FINISH
		m.set_shader_parameter('albedo_scan',load(scan+'_diff.webp'))
		m.set_shader_parameter('normal_scan',load(scan+'_nor.webp'))
		m.set_shader_parameter('arm_scan',load(scan+'_arm.webp'))
		m.set_shader_parameter('paint',Color.from_string(d[1],Color.WHITE))
		for i in MATERIAL_KEYS.size():
			m.set_shader_parameter(MATERIAL_KEYS[i],d[i+2])
	_finishes[slot] = m
	return m

## Jon rendering only: no re-use of the boathouse's painted green metal
## material, no material or mesh cache mutation on another assembly.
func _jon_material(slot: String) -> ShaderMaterial:
	var key := 'jon:'+slot
	if _finishes.has(key): return _finishes[key]
	var levels := {'galvanised':0,'iron':1,'enamel':2,'jon_cowl':3,'jon_rubber':4}
	assert(levels.has(slot),'Unknown jon finish '+slot)
	var mode: int = levels[slot]
	var scan := SCANS+('rusty_metal_02' if mode==0 else 'green_metal_rust')
	var m := ShaderMaterial.new()
	m.resource_name='CaddoJon_'+slot
	m.shader=JON_FINISH
	m.set_shader_parameter('finish_kind',mode)
	m.set_shader_parameter('albedo_scan',load(scan+'_diff.webp'))
	m.set_shader_parameter('normal_scan',load(scan+'_nor.webp'))
	m.set_shader_parameter('arm_scan',load(scan+'_arm.webp'))
	m.set_shader_parameter('wear_scan',load(SCANS+'rusty_metal_02_diff.webp'))
	_finishes[key]=m
	return m

## The bulbs' wires after dark: `lit` 0 by day, 1 at night.
func glow(lit: float) -> void:
	(_material('filament') as ShaderMaterial).set_shader_parameter('ember',SURFACES.filament[7]*(1.+5.*lit))
	for m: ShaderMaterial in _weather_mats:
		if is_instance_valid(m): m.set_shader_parameter('quiet_night',lit)

func mesh(kind: String) -> ArrayMesh:
	if _meshes.has(kind): return _meshes[kind]
	var original := load(DIR+kind+'.obj') as ArrayMesh
	assert(original != null and original.get_surface_count()>0, 'Missing original waterfront model: '+kind)
	# Do not mutate a cached Godot resource loaded by another map instance.
	var out := original.duplicate(false) as ArrayMesh
	for s in out.get_surface_count():
		var name: String = out.surface_get_name(s).trim_prefix('cypress_')
		if not SURFACES.has(name) and not name in ['glass','bulb','mesh']:
			var imported := original.surface_get_material(s)
			if imported: name=imported.resource_name.trim_prefix('cypress_')
		out.surface_set_material(s, _jon_material(name) if kind=='jon' else _material(name))
	_meshes[kind] = out
	return out

func place(w: Node3D, kind: String, at: Vector3, yaw := 0.0) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = 'Caddo_'+kind
	node.mesh = mesh(kind)
	node.position = at
	node.rotation.y = yaw
	w.add_child(node)
	return node

## In the stock plain tier, material(PLANKS[i]) consumes one draw on first
## use. Keep that order even though real meshes have their own scan materials.
func _warm(w, i: int) -> void:
	if not w.scanned: w.material(w.PLANKS[i])

func _floor(w, centre: Vector3, size: Vector3) -> void:
	var body: StaticBody3D = w.solid_at(Transform3D(Basis(),centre),size)
	body.set_meta(&'footstep_surface',&'wood')

## scenery() normally sinks scans to raw ground. A stool belongs on the
## wood, not the lake bed. Keep original XY-plane plan positions and rotations.
func _lifebuoy(w, at: Vector3) -> Node3D:
	var root:=Node3D.new()
	root.name='Caddo_lifebuoy'
	root.position=at
	root.rotation.y=PI*.5
	var node:=MeshInstance3D.new()
	node.name='mesh'
	var m:=_lifebuoy_mesh()
	var red:ShaderMaterial=(_material('enamel') as ShaderMaterial).duplicate() as ShaderMaterial
	red.resource_name='Bayou_lifebuoy_red'
	red.set_shader_parameter('paint',Color(.86,.18,.06))
	red.set_shader_parameter('coverage',1.0)
	red.set_shader_parameter('metal',0.0)
	red.set_shader_parameter('rough_floor',.56)
	red.set_shader_parameter('stains',.38)
	var white:ShaderMaterial=(_material('enamel') as ShaderMaterial).duplicate() as ShaderMaterial
	white.resource_name='Bayou_lifebuoy_white'
	white.set_shader_parameter('paint',Color(1.,.98,.94))
	white.set_shader_parameter('coverage',1.0)
	white.set_shader_parameter('metal',0.0)
	white.set_shader_parameter('rough_floor',.52)
	white.set_shader_parameter('stains',.30)
	var rope:=_material('rope')
	m.surface_set_material(0,red)
	m.surface_set_material(1,white)
	for i in range(2,m.get_surface_count()): m.surface_set_material(i,rope)
	node.mesh=m
	node.layers=2
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(node)
	w.add_child(root)
	return root

func _on(w, id: String, at: Vector3, span: float, yaw: float) -> Node3D:
	var n: Node3D = w.scenery(id,at,span,yaw)
	n.name='Caddo_'+id
	n.position.y=at.y
	return n

func _bounds_in(w, n: Node3D) -> AABB:
	var bounds:=AABB()
	var first:=true
	for child:MeshInstance3D in n.find_children('*','MeshInstance3D',true,false):
		var b:AABB=w.within(child,w)*child.get_aabb()
		bounds=b if first else bounds.merge(b)
		first=false
	assert(not first)
	return bounds

func pier(w) -> void:
	var deck: float = w.DECK
	_warm(w,2)
	var poses := []
	var z := 34.0
	while z > -1:
		for x in [-1.1,1.1]:
			# Under the boathouse the heads are cut off below its floor.
			poses.append(Transform3D(Basis(Vector3.FORWARD,w._build_randf_range(-.03,.03)),Vector3(x,deck-(1.3 if z>8.3 else 1.78),z)))
		z -= 2.4
	_warm(w,5)
	var piles := MultiMesh.new()
	piles.transform_format=MultiMesh.TRANSFORM_3D
	piles.mesh=mesh('pile')
	piles.instance_count=poses.size()
	for i in poses.size(): piles.set_instance_transform(i,poses[i])
	var group:=MultiMeshInstance3D.new()
	group.name='Caddo_pier_piles'
	group.layers=2
	group.multimesh=piles
	w.add_child(group)
	var catwalk:=place(w,'catwalk',Vector3(0,deck,0))
	catwalk.layers=2
	_floor(w,Vector3(0,deck-.06,17.5),Vector3(2.4,.12,37))
	_warm(w,4)
	w.solid(Vector3(-1.2,deck+.5,21),Vector3(.12,1,30))
	w.solid(Vector3(1.2,deck+.5,21),Vector3(.12,1,30))
	# Existing detailed moulded tackle and scans; no duplicate substitutes.
	w.prop('tackle_box',Vector3(-.9,deck,-.4),.4)
	_on(w,'folding_wooden_stool',Vector3(-.4,deck,-.9),.55,.8)
	_on(w,'metal_jerrycan',Vector3(3.6,deck,-1.5),.45,.2)

func _shelter(node:MeshInstance3D, floor_y:float) -> void:
	for s in node.mesh.get_surface_count():
		var mat:=node.mesh.surface_get_material(s) as ShaderMaterial
		if mat==null: continue
		var dup:=mat.duplicate() as ShaderMaterial
		dup.set_shader_parameter('shelter',1.0)
		dup.set_shader_parameter('floor_y',floor_y)
		node.set_surface_override_material(s,dup)

var _weather_mats:Array[ShaderMaterial]=[]
func _weather(node:MeshInstance3D, base_y:float, eave_y:float) -> void:
	for s in node.mesh.get_surface_count():
		var mat:=node.mesh.surface_get_material(s) as ShaderMaterial
		if mat==null or mat.shader!=FINISH: continue
		var dup:=mat.duplicate() as ShaderMaterial
		if mat.resource_name=='Bayou_siding':
			dup.set_shader_parameter('weather',1.0)
			dup.set_shader_parameter('weather_base',base_y)
			dup.set_shader_parameter('weather_eave',eave_y)
			dup.set_shader_parameter('weather_center',Vector3(node.position.x,node.position.z+.8,0.))
			dup.set_shader_parameter('weather_half',Vector2(3.71,2.32))
		# Nails and iron trim go matte at night; the white vertical dashes also
		# need the siding's board-end normals flattened (see MarineFinish).
		dup.set_shader_parameter('quiet_night',0.0)
		_weather_mats.append(dup)
		node.set_surface_override_material(s,dup)

func boathouse(w) -> void:
	var d: float = w.DECK
	_warm(w,7)
	var landing:=place(w,'landing',Vector3(0,d,0))
	landing.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	landing.layers=2
	_shelter(landing,d)
	_floor(w,Vector3(0,d-.06,1.5),Vector3(9,.12,9))
	_warm(w,5)
	var house:=place(w,'boathouse',Vector3(0,d,0))
	house.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	house.layers=2
	_shelter(house,d)
	for x in [-4.3,4.3]:
		for z in [1.2,3.6,6.]: w.solid(Vector3(x,d+1.5,z),Vector3(.2,3,.2))
	var jon := place(w,'jon',Vector3(6.2,.21,1.2),.08)
	w.float_on_water(jon,.7)
	var line := Painter.new()
	line.fit(jon,Vector3(4.38,d+.095,-.6),mesh('painter_link'),_material('rope'))
	w.add_child(line)
	var jacket:=_on(w,'life_jacket',Vector3(-3.6,d,4.8),.6,.4)
	var crate:=_on(w,'wooden_crate_01',Vector3(-3.4,d,4.9),.7,.1)
	jacket.rotate_object_local(Vector3.RIGHT,-PI*.5)
	var bounds:=_bounds_in(w,jacket)
	var centre:=bounds.get_center()
	jacket.position+=Vector3(-3.6-centre.x,_bounds_in(w,crate).end.y-bounds.position.y,4.8-centre.z)
	_lifebuoy(w,Vector3(4.178,d+1.675,2.4))

func bait_shop(w) -> void:
	var base:=Vector3(11,0,43)
	var y:float = w.height(base.x,base.z)
	var d:=y+1.0
	var shop:=place(w,'bait_shop',base+Vector3(0,d,0))
	_weather(shop,d+.10,d+2.90)
	_warm(w,5)
	for x in [-3.6,3.6]:
		for z in [-2.8,2.8]: w.solid(base+Vector3(x,y+.5,z),Vector3(.22,1.2,.22))
	w.solid_at(Transform3D(Basis(),base+Vector3(0,d+1.5,.8)),Vector3(7.4,3,4.6))
	_warm(w,2)
	_floor(w,base+Vector3(0,d,-.4),Vector3(7.6,.14,7))
	_warm(w,4)
	# Two short boards either side of the porch corner post that crosses the
	# sign from the shoreline view, so every letter stays readable.
	for part in [['BAIT &',-2.36,0.10],['TACKLE',-2.36,-0.12]]:
		var anchor:=preload("res://assets/Props.gd").label_anchor(w)
		var text:String=part[0]
		var at:=base+Vector3(float(part[1]),d+2.55+float(part[2]),-1.574)
		w.later(func():
			var sign:=Label3D.new()
			sign.name='BaitAndTackle_'+text.replace(' ','')
			sign.text=text
			sign.font_size=88
			sign.pixel_size=.0032
			sign.modulate=Color('eadfc7')
			sign.outline_size=0
			sign.position=at
			sign.rotation.y=PI
			preload("res://assets/Props.gd").attach_label(w,sign,anchor)
		)
	_warm(w,3)
	for i in 4:
		_floor(w,base+Vector3(0,y+.12+i*.25,-4.1-(3-i)*.32),Vector3(1.6,.1,.34))
	w.prop('ice_box',base+Vector3(-2.6,d+.07,-3.),.3)
	_on(w,'plastic_monobloc_chair_01',base+Vector3(2.4,d+.07,-3.),.8,2.6)
	w.scenery('metal_trash_can',base+Vector3(4.6,y,-3.4),.9)
	w.scenery('street_lamp_01',Vector3(2.6,w.height(2.6,37.5),37.5),4.6,PI,120)

class Painter extends MultiMeshInstance3D:
	## Real cleat to bow eye. Update only 10 existing segment transforms at
	## 10 Hz, not fresh vertices/materials. Map build may run outside a tree.
	const N := 10
	## The line's radius, and where it comes to the cleat from the boat.
	const ROPE := .008
	const LEAD := Vector3(.037,-.050,-.012)
	var boat: Node3D
	var bollard: Vector3
	var _acc := 0.0
	var last_eye := Vector3.INF
	func fit(node: Node3D, anchor: Vector3, link: Mesh, rope_mat: Material) -> void:
		name='Caddo_Mooring'
		boat=node
		bollard=anchor
		multimesh=MultiMesh.new()
		multimesh.transform_format=MultiMesh.TRANSFORM_3D
		multimesh.mesh=link
		multimesh.instance_count=N
		visibility_range_end=75.
		visibility_range_end_margin=6.
		cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var hitch:=MeshInstance3D.new()
		hitch.name='Caddo_MooringHitch'
		hitch.mesh=_hitch_mesh()
		hitch.material_override=rope_mat
		hitch.position=bollard
		hitch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(hitch)
		_sync()
	static func _smooth_path(ctrl:Array, step:=.012) -> Array:
		var out:Array=[]
		for i in ctrl.size()-1:
			var p0:Vector3=ctrl[maxi(0,i-1)]; var p1:Vector3=ctrl[i]
			var p2:Vector3=ctrl[i+1]; var p3:Vector3=ctrl[mini(ctrl.size()-1,i+2)]
			var seg:float=p1.distance_to(p2)
			var n:=maxi(2,int(ceil(seg/step)))
			for k in n+(1 if i==ctrl.size()-2 else 0):
				var t:=float(k)/float(n)
				var q:=0.5*((2.*p1)+(-p0+p2)*t+(2.*p0-5.*p1+4.*p2-p3)*t*t+(-p0+3.*p1-3.*p2+p3)*t*t*t)
				out.append(q)
		return out
	static func _hitch_centerline() -> Array:
		# A cleat hitch as it is tied: the boat's line leads to the near side, takes
		# a turn round both stems under the horns, crosses the bar, goes under the
		# far horn, back across, under the near horn, and a last crossing tucked
		# beside the first. The end lies slack on the deck, away from the water.
		return _smooth_path([
			LEAD,Vector3(.0295,-.052,.039),Vector3(.0235,-.053,.0755),Vector3(0.,-.053,.086),Vector3(-.0235,-.053,.0755),
			Vector3(-.0285,-.053,.039),Vector3(-.0285,-.053,-.039),Vector3(-.0235,-.053,-.0755),Vector3(0.,-.053,-.086),Vector3(.024,-.052,-.0755),
			Vector3(.041,-.036,-.050),Vector3(.040,-.004,-.024),Vector3(.024,.023,-.006),Vector3(0.,.029,.010),Vector3(-.024,.023,.026),
			Vector3(-.041,-.004,.048),Vector3(-.034,-.028,.092),Vector3(0.,-.038,.122),Vector3(.034,-.028,.096),Vector3(.041,-.004,.058),
			Vector3(.025,.028,.036),Vector3(0.,.045,.010),Vector3(-.025,.028,-.018),Vector3(-.041,-.004,-.046),Vector3(-.034,-.028,-.094),
			Vector3(0.,-.038,-.122),Vector3(.034,-.028,-.102),Vector3(.041,-.004,-.068),Vector3(.026,.026,-.044),Vector3(.004,.042,-.029),
			Vector3(-.020,.0515,-.012),Vector3(-.042,.032,.004),Vector3(-.054,-.020,.014),Vector3(-.066,-.066,.026),Vector3(-.092,-.086,.038),
			Vector3(-.160,-.087,.070),Vector3(-.235,-.087,.082),Vector3(-.310,-.087,.062),Vector3(-.370,-.087,.014),Vector3(-.398,-.087,-.050)],.010)
	static func _hitch_mesh() -> ArrayMesh:
		# One continuous line, as thick as the one that runs to the boat.
		var pts:Array=_hitch_centerline()
		var st:=SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_smooth_group(0)
		var sides:=8; var tube:=ROPE
		var arc:=0.0
		for i in range(1,pts.size()): arc+=(pts[i] as Vector3).distance_to(pts[i-1])
		var acc:=0.0
		for pass_i in 2:
			for i in pts.size():
				var p1:Vector3=pts[maxi(0,i-1)]
				var p2:Vector3=pts[mini(pts.size()-1,i+1)]
				var tang:Vector3=(p2-p1).normalized()
				var ref:=Vector3(0,0,1) if absf(tang.z)<.86 else Vector3(0,1,0)
				var b1:=tang.cross(ref).normalized()
				var b2:=tang.cross(b1).normalized()
				var ctr:Vector3=pts[i]
				if i>0: acc+=(pts[i] as Vector3).distance_to(pts[i-1])
				for j in sides:
					var t:=TAU*float(j)/sides
					var n:Vector3=(b1*cos(t)+b2*sin(t)).normalized()
					if pass_i==1: n=-n
					st.set_normal(n)
					st.set_uv(Vector2(acc/.034,float(j)/sides))
					st.add_vertex(ctr+(b1*cos(t)+b2*sin(t))*tube)
			for i in pts.size()-1:
				for j in sides:
					var a:=i*sides+j
					var c:=(i+1)*sides+j
					var d:=(i+1)*sides+(j+1)%sides
					var e:=i*sides+(j+1)%sides
					if pass_i==0:
						st.add_index(a);st.add_index(c);st.add_index(d)
						st.add_index(a);st.add_index(d);st.add_index(e)
					else:
						st.add_index(a);st.add_index(d);st.add_index(c)
						st.add_index(a);st.add_index(e);st.add_index(d)
		return st.commit()
	func _process(dt: float) -> void:
		_acc+=dt
		if _acc >= .1:
			_acc=fmod(_acc,.1)
			if is_instance_valid(boat): _sync()
	func _sync() -> void:
		var eye:=boat.transform*Vector3(0,.235,-2.106)
		if last_eye.is_finite() and last_eye.distance_squared_to(eye)<.000016: return
		last_eye=eye
		var thin:=ROPE/.0147 # the link is modelled 29 mm thick
		var last:=bollard+LEAD
		for i in N:
			var t:=float(i+1)/N
			var p:=(bollard+LEAD).lerp(eye,t)-Vector3.UP*(.16*4.*t*(1.-t))
			var dy:=p-last
			var axis:=dy.normalized()
			var mx:=axis.cross(Vector3.FORWARD)
			if mx.length_squared()<.001: mx=axis.cross(Vector3.UP)
			mx=mx.normalized()
			var zz:=mx.cross(axis).normalized()
			multimesh.set_instance_transform(i,Transform3D(Basis(mx*thin,dy,zz*thin),.5*(p+last)))
			last=p


static func _torus_arrays(a0:float,a1:float,steps:int,major:float,tube:float,double_wind:=true)->Array:
	var st:=SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); st.set_smooth_group(0)
	for i in steps+1:
		var a:=lerpf(a0,a1,float(i)/float(steps))
		var u:=Vector3(cos(a),sin(a),0.)
		for j in 13:
			var b:=TAU*float(j)/12.
			var n:=(u*cos(b)+Vector3(0.,0.,1.)*sin(b)).normalized()
			st.set_normal(n); st.set_uv(Vector2(a/TAU,float(j)/12.))
			st.add_vertex(u*major+n*tube)
	for i in steps:
		for j in 12:
			var v:=i*13+j; var w:=(i+1)*13+j; var x:=(i+1)*13+j+1; var y:=i*13+j+1
			st.add_index(v);st.add_index(w);st.add_index(x);st.add_index(v);st.add_index(x);st.add_index(y)
			if double_wind:
				st.add_index(v);st.add_index(x);st.add_index(w);st.add_index(v);st.add_index(y);st.add_index(x)
	return st.commit_to_arrays()
static func _rope_arrays(pts:Array,closed:bool,radius:float=.0065,sides:int=6)->Array:
	var st:=SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); st.set_smooth_group(0)
	var n:=pts.size(); var run:=[0.]
	for i in range(1,n): run.append(run[i-1]+(pts[i] as Vector3).distance_to(pts[i-1]))
	for pass_i in 2:
		for i in n:
			var p1:Vector3=pts[(i-1+n)%n] if closed else pts[maxi(0,i-1)]
			var p2:Vector3=pts[(i+1)%n] if closed else pts[mini(n-1,i+1)]
			var tang:Vector3=(p2-p1).normalized()
			var ref:=Vector3(0,0,1) if absf(tang.z)<.86 else Vector3(0,1,0)
			var b1:=tang.cross(ref).normalized(); var b2:=tang.cross(b1).normalized()
			for j in sides:
				var t:=TAU*float(j)/sides
				var nn:Vector3=(b1*cos(t)+b2*sin(t)).normalized()
				if pass_i==1: nn=-nn
				st.set_normal(nn); st.set_uv(Vector2(run[i]/.034,float(j)/sides))
				st.add_vertex(pts[i]+(b1*cos(t)+b2*sin(t))*radius)
		for i in (n if closed else n-1):
			var ni:=(i+1)%n
			for j in sides:
				var a:=i*sides+j; var c:=ni*sides+j
				var d:=ni*sides+(j+1)%sides; var e:=i*sides+(j+1)%sides
				if pass_i==0:
					st.add_index(a);st.add_index(c);st.add_index(d);st.add_index(a);st.add_index(d);st.add_index(e)
				else:
					st.add_index(a);st.add_index(d);st.add_index(c);st.add_index(a);st.add_index(e);st.add_index(d)
	return st.commit_to_arrays()
static func _lifebuoy_mesh()->ArrayMesh:
	# Circular-section torus, four crisp white bands, and a thin line tied at
	# four points sagging between them.
	var R:=.31; var r:=.055
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,_torus_arrays(0.,TAU,48,R,r,true))
	var bst:=SurfaceTool.new(); bst.begin(Mesh.PRIMITIVE_TRIANGLES); bst.set_smooth_group(0)
	var base_v:=0
	for c in [PI*.25,PI*.75,PI*1.25,PI*1.75]:
		for i in 5:
			var a:=lerpf(c-.19,c+.19,float(i)/4.)
			var u:=Vector3(cos(a),sin(a),0.)
			for j in 13:
				var bb:=TAU*float(j)/12.
				var n:=(u*cos(bb)+Vector3(0.,0.,1.)*sin(bb)).normalized()
				bst.set_normal(n); bst.set_uv(Vector2(a/TAU,float(j)/12.))
				bst.add_vertex(u*R+n*(r+.010))
		for i in 4:
			for j in 12:
				var v:=base_v+i*13+j; var w:=base_v+(i+1)*13+j; var x:=base_v+(i+1)*13+j+1; var y:=base_v+i*13+j+1
				bst.add_index(v);bst.add_index(w);bst.add_index(x);bst.add_index(v);bst.add_index(x);bst.add_index(y)
				bst.add_index(v);bst.add_index(x);bst.add_index(w);bst.add_index(v);bst.add_index(y);bst.add_index(x)
		base_v+=5*13
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,bst.commit_to_arrays())
	# The grab line is lashed over the four bands and hangs slack between them:
	# out along the sides, down below the ring, and against the tube on top.
	var rope_pts:Array=[]
	for q in 4:
		for i in 18:
			var t:=float(i)/18.
			var a:=PI*.25+PI*.5*(float(q)+t)
			var out:=Vector3(cos(a),sin(a),0.)
			var slack:=pow(sin(t*PI),1.3)
			var p:=out*(R+r+.0145+.013*slack)+Vector3(0.,-.050*slack,.020*slack)
			var ring_at:=Vector3(p.x,p.y,0.).normalized()*R
			var off:=p-ring_at
			if off.length()<r+.0062: p=ring_at+off.normalized()*(r+.0062)
			rope_pts.append(p)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,_rope_arrays(rope_pts,true,.0055,8))
	# A becket round the top, dropped over the iron hook in the rail: the hook
	# stands out 6 cm, too little for the ring's own 11 cm to sit on.
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,_rope_arrays([
		Vector3(0.,.4255,.042),Vector3(.013,.421,.042),Vector3(.0190,.407,.041),Vector3(.0175,.390,.028),Vector3(.009,.376,.008),
		Vector3(0.,.3715,.0),Vector3(-.009,.376,.008),Vector3(-.0175,.390,.028),Vector3(-.0190,.407,.041),Vector3(-.013,.421,.042)],true,.0065,6))
	return mesh