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
	'deck':['weathered_brown_planks','877560',.62,.62,.58,0.,.3,0.,Vector2(1.,1.),.15,.55],
	'pile':['rough_wood','756650',.30,.92,.57,0.,1.,0.,Vector2(.80,.42),0.,.35],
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
	group.multimesh=piles
	w.add_child(group)
	place(w,'catwalk',Vector3(0,deck,0))
	_floor(w,Vector3(0,deck-.06,17.5),Vector3(2.4,.12,37))
	_warm(w,4)
	w.solid(Vector3(-1.2,deck+.5,21),Vector3(.12,1,30))
	w.solid(Vector3(1.2,deck+.5,21),Vector3(.12,1,30))
	# Existing detailed moulded tackle and scans; no duplicate substitutes.
	w.prop('tackle_box',Vector3(-.9,deck,-.4),.4)
	_on(w,'folding_wooden_stool',Vector3(-.4,deck,-.9),.55,.8)
	_on(w,'metal_jerrycan',Vector3(3.6,deck,-1.5),.45,.2)

func boathouse(w) -> void:
	var d: float = w.DECK
	_warm(w,7)
	place(w,'landing',Vector3(0,d,0))
	_floor(w,Vector3(0,d-.06,1.5),Vector3(9,.12,9))
	_warm(w,5)
	place(w,'boathouse',Vector3(0,d,0))
	for x in [-4.3,4.3]:
		for z in [1.2,3.6,6.]: w.solid(Vector3(x,d+1.5,z),Vector3(.2,3,.2))
	var jon := place(w,'jon',Vector3(6.2,.21,1.2),.08)
	w.float_on_water(jon,.7)
	var line := Painter.new()
	line.fit(jon,Vector3(4.38,d+.095,-.6),mesh('painter_link'))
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
	place(w,'bait_shop',base+Vector3(0,d,0))
	_warm(w,5)
	for x in [-3.6,3.6]:
		for z in [-2.8,2.8]: w.solid(base+Vector3(x,y+.5,z),Vector3(.22,1.2,.22))
	w.solid_at(Transform3D(Basis(),base+Vector3(0,d+1.5,.8)),Vector3(7.4,3,4.6))
	_warm(w,2)
	_floor(w,base+Vector3(0,d,-.4),Vector3(7.6,.14,7))
	_warm(w,4)
	var sign:=Label3D.new()
	sign.name='BaitAndTackle'
	sign.text='BAIT & TACKLE'
	sign.font_size=96
	sign.pixel_size=.006
	sign.modulate=Color('eadfc7')
	sign.outline_size=0
	sign.position=base+Vector3(0,d+2.55,-1.574)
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
	func fit(node: Node3D, anchor: Vector3, link: Mesh) -> void:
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
		_sync()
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
