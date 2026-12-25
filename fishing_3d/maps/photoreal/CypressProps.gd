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

func _weather(node:MeshInstance3D, base_y:float, eave_y:float) -> void:
	for s in node.mesh.get_surface_count():
		var mat:=node.mesh.surface_get_material(s) as ShaderMaterial
		if mat==null or mat.shader!=FINISH or mat.resource_name!='Bayou_siding': continue
		var dup:=mat.duplicate() as ShaderMaterial
		dup.set_shader_parameter('weather',1.0)
		dup.set_shader_parameter('weather_base',base_y)
		dup.set_shader_parameter('weather_eave',eave_y)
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
	_on(w,'lifebuoy',Vector3(4.18,d+1.6,2.4),.75,PI*.5)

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
		var sign:=Label3D.new()
		sign.name='BaitAndTackle_'+str(part[0]).replace(' ','')
		sign.text=part[0]
		sign.font_size=88
		sign.pixel_size=.0032
		sign.modulate=Color('eadfc7')
		sign.outline_size=0
		sign.position=base+Vector3(float(part[1]),d+2.55+float(part[2]),-1.574)
		sign.rotation.y=PI
		w.add_child(sign)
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
		# One short line laid in a figure eight round the cleat bar, its end
		# draping onto the deck boards instead of a donut ring.
		var hitch:=MeshInstance3D.new()
		hitch.name='Caddo_MooringHitch'
		hitch.mesh=_hitch_mesh()
		hitch.material_override=rope_mat
		hitch.position=bollard
		hitch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(hitch)
		_sync()
	static func _hitch_mesh() -> ArrayMesh:
		# A real tube following two crossed turns around the cleat bar (axis Z)
		# and a short tail that drops to the deck and curls over it.
		var pts:Array=[]; var n1:=44
		for i in n1+1:
			var t:=float(i)/n1
			var a:=TAU*2.0*t
			var z:=.064*sin(a)
			var rad:=.052+.007*cos(a*2.0)
			pts.append(Vector3(cos(a)*rad,sin(a)*rad,z))
		var lastp:Vector3=pts[pts.size()-1]
		# Drop beside the cleat, then lay the tail flat across the boards.
		var touch:=Vector3(-.045,-.0955,-.015)
		for i in range(1,8):
			var t:=float(i)/7.0
			var p:=lastp.lerp(touch,t)
			p.x-=.012*sin(t*PI)
			pts.append(p)
		for i in range(1,20):
			var t:=float(i)/19.0
			var p:=Vector3(-.045,-.0955,-.015).lerp(Vector3(-.235,-.0965,-.050),t)
			p.z+=.030*sin(t*PI*1.2)+.007*sin(t*TAU*2.0)
			p.y=-.0955
			pts.append(p)
		var st:=SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_smooth_group(0)
		var sides:=7; var tube:=.0115
		for pass_i in 2:
			for i in pts.size():
				var p1:Vector3=pts[maxi(0,i-1)]
				var p2:Vector3=pts[mini(pts.size()-1,i+1)]
				var tang:Vector3=(p2-p1).normalized()
				var ref:=Vector3(0,0,1) if absf(tang.z)<.86 else Vector3(0,1,0)
				var b1:=tang.cross(ref).normalized()
				var b2:=tang.cross(b1).normalized()
				var ctr:Vector3=pts[i]
				for j in sides:
					var t:=TAU*float(j)/sides
					var n:Vector3=(b1*cos(t)+b2*sin(t)).normalized()
					if pass_i==1: n=-n
					st.set_normal(n)
					st.set_uv(Vector2(float(i)/pts.size(),float(j)/sides))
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
	static func _knot_mesh(major:=.026,tube:=.011,step:=.006) -> ArrayMesh:
		var st:=SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_smooth_group(0)
		var loops:=[[Basis.IDENTITY,0.], [Basis.from_euler(Vector3(1.1,.5,.3)),step]]
		for lp in loops:
			var b:Basis=lp[0]
			var off:Vector3=Vector3(0,float(lp[1]),0)
			var rings:=10
			var sides:=6
			for i in rings:
				var a:=TAU*i/rings
				for j in sides:
					var t:=TAU*j/sides
					var rad:=major+tube*cos(t)
					var p:=Vector3(cos(a)*rad,tube*sin(t),sin(a)*rad)
					var n:=Vector3(cos(a)*cos(t),sin(t),sin(a)*cos(t))
					st.set_normal((b*n).normalized())
					st.set_uv(Vector2(float(i)/rings,float(j)/sides))
					st.add_vertex(b*p+off)
			for i in rings:
				for j in sides:
					var a:=i*sides+j
					var c:=((i+1)%rings)*sides+j
					var d:=((i+1)%rings)*sides+(j+1)%sides
					var e:=i*sides+(j+1)%sides
					st.add_index(a);st.add_index(c);st.add_index(d)
					st.add_index(a);st.add_index(d);st.add_index(e)
		var m:=st.commit()
		# Rope material is single-sided; duplicate the winding so the knot is solid all round.
		var st2:=SurfaceTool.new()
		st2.begin(Mesh.PRIMITIVE_TRIANGLES)
		st2.set_smooth_group(0)
		for lp in loops:
			var b:Basis=lp[0]
			var off:Vector3=Vector3(0,float(lp[1]),0)
			var rings:=10
			var sides:=6
			for i in rings:
				var a:=TAU*i/rings
				for j in sides:
					var t:=TAU*j/sides
					var rad:=major+tube*cos(t)
					var p:=Vector3(cos(a)*rad,tube*sin(t),sin(a)*rad)
					var n:=Vector3(cos(a)*cos(t),sin(t),sin(a)*cos(t))
					st2.set_normal((b*(-n)).normalized())
					st2.set_uv(Vector2(float(i)/rings,float(j)/sides))
					st2.add_vertex(b*p+off)
			for i in rings:
				for j in sides:
					var a:=i*sides+j
					var c:=((i+1)%rings)*sides+j
					var d:=((i+1)%rings)*sides+(j+1)%sides
					var e:=i*sides+(j+1)%sides
					st2.add_index(a);st2.add_index(d);st2.add_index(c)
					st2.add_index(a);st2.add_index(e);st2.add_index(d)
		var m2:=st2.commit()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,m2.surface_get_arrays(0))
		return m
	func _process(dt: float) -> void:
		_acc+=dt
		if _acc >= .1:
			_acc=fmod(_acc,.1)
			if is_instance_valid(boat): _sync()
	func _sync() -> void:
		var eye:=boat.transform*Vector3(0,.235,-2.106)
		if last_eye.is_finite() and last_eye.distance_squared_to(eye)<.000016: return
		last_eye=eye
		var last:=bollard
		for i in N:
			var t:=float(i+1)/N
			var p:=bollard.lerp(eye,t)-Vector3.UP*(.22*4.*t*(1.-t))
			var dy:=p-last
			var axis:=dy.normalized()
			var mx:=axis.cross(Vector3.FORWARD)
			if mx.length_squared()<.001: mx=axis.cross(Vector3.UP)
			mx=mx.normalized()
			var zz:=mx.cross(axis).normalized()
			multimesh.set_instance_transform(i,Transform3D(Basis(mx,dy,zz),.5*(p+last)))
			last=p
