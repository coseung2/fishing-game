extends RefCounted
## Casimbu-only rendering. Caller retains the original MapBase.boat() root,
## pose, construction/material draws, floating record, cast and obstacles.
## Only its legacy render children are replaced in scanned mode.
const DIR := 'res://assets/photoreal/casimbu/canoe/'
const PH := 'res://assets/photoreal/'
const FINISH := preload('res://assets/photoreal/casimbu/canoe/CanoeWood.gdshader')
const FABRIC := preload('res://maps/photoreal/CasimbuFabric.gdshader')
const EYE := Vector3(0,.405,-2.49)
const POST := Vector3(14.945,.705,7.605) # existing bank wrap on post
const MODES := {'hull':0,'interior':1,'rim':2,'thwart':3,'paddle':4,'stake':5,'eye':6}

static func _finish(slot:String,trim:Color,bank:bool)->ShaderMaterial:
	assert(MODES.has(slot),'unknown dugout slot '+slot)
	var mode: int=MODES[slot]
	var scan := PH+('rusty_metal_02' if mode==6 else 'rough_wood')
	var m:=ShaderMaterial.new()
	m.resource_name='CasimbuCanoe_'+slot
	m.shader=FINISH
	m.set_shader_parameter('grain',load(scan+'_diff.webp'))
	m.set_shader_parameter('grain_normal',load(scan+'_nor.webp'))
	m.set_shader_parameter('arm',load(scan+'_arm.webp'))
	m.set_shader_parameter('part_kind',mode)
	m.set_shader_parameter('trim',trim)
	m.set_shader_parameter('beached',bank)
	return m

static func _rope_finish()->ShaderMaterial:
	var m:=ShaderMaterial.new()
	m.resource_name='CasimbuCanoe_Painter'
	m.shader=FABRIC
	m.set_shader_parameter('base_color',Color('81745c'))
	m.set_shader_parameter('second_color',Color('6b6255'))
	m.set_shader_parameter('frequency',160.0)
	return m

static func _slot(mesh:ArrayMesh,i:int)->String:
	var name:=mesh.surface_get_name(i).trim_prefix('casimbu_')
	if not MODES.has(name):
		var material:=mesh.surface_get_material(i)
		if material!=null: name=material.resource_name.trim_prefix('casimbu_')
	return name

static func _install(parent:Node3D,kind:String,trim:Color,bank:bool)->MeshInstance3D:
	var mesh:=load(DIR+kind+'.obj') as ArrayMesh
	assert(mesh!=null and mesh.get_surface_count()>0,'missing baked Casimbu canoe '+kind)
	var node:=MeshInstance3D.new()
	node.name='Casimbu_'+kind
	node.mesh=mesh
	node.layers=1
	for i in mesh.get_surface_count():node.set_surface_override_material(i,_finish(_slot(mesh,i),trim,bank))
	parent.add_child(node)
	return node

static func replace(map:Node3D,boat:Node3D,bank:bool,trim_hex:String)->Node3D:
	# The exact shared boat helper installs three visual children (hull,
	# flat deck, cylindrical paddle). Keeping the call preserves its existing
	# material cache and private construction RNG draws; nothing else removed.
	assert(boat.get_child_count()==3,'unexpected legacy canoe child count')
	for old in boat.get_children():
		assert(old is MeshInstance3D,'never remove physical or gameplay nodes')
		boat.remove_child(old)
		old.free()
	var visual:=Node3D.new()
	visual.name='CasimbuDugoutVisual'
	boat.add_child(visual)
	_install(visual,'dugout',Color.html(trim_hex),bank)
	if bank:fit_bank(map,boat,visual)
	return visual

# Actual terrain level in map-local coordinates. Construction is off tree;
# do not use viewport, global_transform or global random generators.
static func _height(map:Node3D,pos:Vector3)->float:
	return float(map.drawn_height(pos.x,pos.z)) if map.has_method('drawn_height') else float(map.height(pos.x,pos.z))

static func _foot_vertices(visual:Node3D)->PackedVector3Array:
	var node:=visual.get_node('Casimbu_dugout') as MeshInstance3D
	var mesh:=node.mesh as ArrayMesh
	var result:=PackedVector3Array()
	for i in mesh.get_surface_count():
		if _slot(mesh,i)!='hull':continue
		var arr:=mesh.surface_get_arrays(i)
		var vertices:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
		for v in vertices:
			if v.y<-.035:result.append(v)
	return result

static func fit_bank(map:Node3D,boat:Node3D,visual:Node3D)->void:
	# Settle only the rendering child to the real drawn bank. Root yaw, pitch,
	# roll and origin (the game contract), and all future mounted parts remain.
	var yaw_basis:=Basis(Vector3.UP,boat.rotation.y)
	var xp:=boat.position+yaw_basis*Vector3(.28,0,0)
	var xm:=boat.position+yaw_basis*Vector3(-.28,0,0)
	var zp:=boat.position+yaw_basis*Vector3(0,0,1.10)
	var zm:=boat.position+yaw_basis*Vector3(0,0,-1.10)
	var sx:=clampf((_height(map,xp)-_height(map,xm))/.56,-.18,.18)
	var sz:=clampf((_height(map,zp)-_height(map,zm))/2.20,-.18,.18)
	var xa:=Vector3(yaw_basis.x.x,sx,yaw_basis.x.z).normalized()
	var za:=Vector3(yaw_basis.z.x,sz,yaw_basis.z.z).normalized()
	var up:=za.cross(xa).normalized()
	za=xa.cross(up).normalized()
	visual.basis=boat.basis.inverse()*Basis(xa,up,za)
	visual.position=Vector3.ZERO
	var settle:float=-INF
	# Kept: reading the hull's mesh waits for the renderer.
	var feet:PackedVector3Array=map.keep('canoe_feet',_foot_vertices.bind(visual)) if map.has_method('keep') else _foot_vertices(visual)
	for v in feet:
		var p:=boat.transform*visual.transform*v
		settle=maxf(settle,_height(map,p)-p.y)
	assert(is_finite(settle),'dugout missing actual contact vertices')
	# Slightly bed the minimum keel point in sand, not a large burial or hover.
	visual.position=boat.basis.inverse()*Vector3(0.,settle-.005,0.)

static func contact_report(map:Node3D,boat:Node3D,visual:Node3D)->Dictionary:
	var min_gap:float=INF
	var near_min_z:float=INF
	var near_max_z:float=-INF
	var near:int=0
	for v in _foot_vertices(visual):
		var p:=boat.transform*visual.transform*v
		var gap:=p.y-_height(map,p)
		min_gap=minf(min_gap,gap)
		if absf(gap)<.025:
			near+=1
			near_min_z=minf(near_min_z,v.z)
			near_max_z=maxf(near_max_z,v.z)
	return {'min_gap':min_gap,'near':near,'support_span':near_max_z-near_min_z if near>0 else 0.}

static func moor(map:Node3D,boat:Node3D,visual:Node3D)->Node3D:
	var line:=Painter.new()
	line.fit(boat,visual,POST,false,_rope_finish())
	map.add_child(line)
	line.sync(true)
	return line

static func anchor_bank(map:Node3D,boat:Node3D,visual:Node3D)->Node3D:
	var start:=boat.transform*visual.transform*EYE
	var root:=start+Vector3(-.84,0.,-.42)
	root.y=_height(map,root)
	var stake:=_install(map,'mooring_stake',Color.WHITE,true)
	stake.position=root
	var line:=Painter.new()
	line.fit(boat,visual,root+Vector3(.025,.18,.012),true,_rope_finish())
	map.add_child(line)
	line.sync(true)
	return line

class Painter extends MultiMeshInstance3D:
	const LINKS := 14
	const ROPE_MESH := 'res://assets/photoreal/casimbu/canoe/rope_link.obj'
	var boat_node:Node3D
	var visual_node:Node3D
	var anchor:=Vector3.ZERO
	var last_eye:=Vector3.INF
	var link_transforms:Array[Transform3D]=[]
	var elapsed:=0.
	var fixed:=false
	func fit(boat:Node3D,visual:Node3D,at:Vector3,stationary:bool,mat:Material)->void:
		name='CasimbuBankPainter' if stationary else 'CasimbuFloatingPainter'
		boat_node=boat
		visual_node=visual
		anchor=at
		fixed=stationary
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=load(ROPE_MESH) as Mesh
		mm.instance_count=LINKS
		multimesh=mm
		layers=1
		material_override=mat
		link_transforms.resize(LINKS)
	func _ready()->void:
		set_process(not fixed)
	func _process(dt:float)->void:
		if fixed:return
		elapsed+=dt
		if elapsed>=.1:
			elapsed=0.
			sync(false)
	func point(t:float,start:Vector3)->Vector3:
		var sag:=.07 if fixed else .16
		return start.lerp(anchor,t)-Vector3.UP*(4.*sag*t*(1.-t))
	func sync(force:bool=false)->void:
		if not is_instance_valid(boat_node) or not is_instance_valid(visual_node):return
		var start:=boat_node.transform*visual_node.transform*Vector3(0,.405,-2.49)
		if not force and start.distance_to(last_eye)<.003:return
		last_eye=start
		for i in LINKS:
			var a:=point(float(i)/LINKS,start)
			var b:=point(float(i+1)/LINKS,start)
			var axis:=b-a
			var y:=axis.normalized()
			var x:=y.cross(Vector3.UP).normalized()
			if x.length_squared()<.1:x=y.cross(Vector3.RIGHT).normalized()
			var z:=x.cross(y).normalized()
			var link:=Transform3D(Basis(x,y*axis.length(),z),(a+b)*.5)
			link_transforms[i]=link
			multimesh.set_instance_transform(i,link)
