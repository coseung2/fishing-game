extends RefCounted
## Civil-works layer only on the original 44 x 8m apron, never the 2m breakwater.
## The deck/collision/terrain remain closed. A thin, real metal grate assembly
## sits flush above a visually dark recess (no unsupported physical hole).
const Fidelity=preload("res://maps/Fidelity.gd")
const Timber=preload("res://maps/photoreal/Timber.gd")
const Facade=preload("res://maps/photoreal/harbour/HarbourFacade.gd")
const DRAIN_X:=Vector4(7.8,14.8,24.8,33.8)
const DRAIN_Z:=35.30
const SIZE:=Vector2(.94,.42)
const OUTER_FRAME:=.034
const N_BARS:=14
const TOP_OFFSET:=.0026
const EDGE_HEIGHT:=.012
const BAR_WIDTH:=.028

static func _box(tool:SurfaceTool,p:Vector3,s:Vector3)->void:
	var b:=Timber.Held.new()
	b.arrays=Facade.unit(0).duplicate()
	b.arrays[Mesh.ARRAY_VERTEX]=Transform3D(Basis.from_scale(s),Vector3.ZERO)*(b.arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	tool.append_from(b,0,Transform3D(Basis(),p))

static func _piece(tool:SurfaceTool,p:Vector2,y:float,width:float,depth:float,top:float)->void:
	_box(tool,Vector3(p.x,y+top-EDGE_HEIGHT*.5,p.y),Vector3(width,EDGE_HEIGHT,depth))

static func add(apron:MeshInstance3D)->MeshInstance3D:
	assert(apron.mesh is BoxMesh)
	var b:BoxMesh=apron.mesh
	assert(b.size.is_equal_approx(Vector3(44.,.12,8.)))
	assert(apron.transform.basis.is_equal_approx(Basis.IDENTITY))
	assert(apron.position.is_equal_approx(Vector3(20.,1.24,38.)))
	var y:=b.size.y*.5
	var tool:=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 4:
		var center:=Vector2(DRAIN_X[i]-apron.position.x,DRAIN_Z-apron.position.z)
		var inside:=SIZE-Vector2.ONE*2.*OUTER_FRAME
		# Four closed frame members. Interior vertical bars stop against, not
		# through, their rails, and the two shared cross-ties are split per slot.
		for side:float in [-1.,1.]:
			_piece(tool,center+Vector2(0.,side*(SIZE.y-OUTER_FRAME)*.5),y,SIZE.x,OUTER_FRAME,TOP_OFFSET)
			_piece(tool,center+Vector2(side*(SIZE.x-OUTER_FRAME)*.5,0.),y,OUTER_FRAME,inside.y,TOP_OFFSET)
		var gap:=(inside.x-float(N_BARS)*BAR_WIDTH)/float(N_BARS+1)
		for j in N_BARS:
			var x:float=-inside.x*.5+gap+BAR_WIDTH*.5+float(j)*(BAR_WIDTH+gap)
			_piece(tool,center+Vector2(x,0.),y,BAR_WIDTH,inside.y,TOP_OFFSET)
		# Short cross ties provide lateral anti-wheel support without duplicate faces.
		for j in N_BARS+1:
			var x:float=-inside.x*.5+gap*.5+float(j)*(BAR_WIDTH+gap)
			for dz:float in [-.072,.072]:
				_piece(tool,center+Vector2(x,dz),y,gap,.018,TOP_OFFSET-.0004)
	tool.index()
	var m:=MeshInstance3D.new()
	m.mesh=tool.commit()
	m.name="QuayDrainGrates"
	var iron:=Fidelity.scan_material("rusty_metal_02",2.3,Color("6d716c"))
	if iron==null:
		iron=StandardMaterial3D.new()
		iron.albedo_color=Color("484a48")
	iron.metallic=.66
	iron.roughness=.76
	m.material_override=iron
	m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.gi_mode=GeometryInstance3D.GI_MODE_STATIC
	apron.add_child(m)
	var mat:ShaderMaterial=apron.material_override
	mat.set_shader_parameter("quay_civil_enabled",1.)
	mat.set_shader_parameter("quay_drain_x",DRAIN_X)
	mat.set_shader_parameter("quay_drain_z",DRAIN_Z)
	mat.set_meta("civil_layout",{"apron":Vector2(44.,8.),"world_surface_y":apron.position.y+y,"drain_x":DRAIN_X,"drain_z":DRAIN_Z,"drain_size":SIZE,"grate_top_offset":TOP_OFFSET})
	preload("res://maps/photoreal/harbour/HarbourQuayWork.gd").add(apron)
	return m
