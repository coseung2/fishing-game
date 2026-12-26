extends RefCounted
## One static leaf for the TidalFlat map, with three purpose-authored geometry
## tiers. The same bounds on every group prevent a seal from switching before
## its retainer. New Node3Ds carry no collision, game logic, physics or RNG.
const MODEL:=preload('res://assets/photoreal/tidal_sluice/leaf.glb')
const FINISH:=preload('res://maps/photoreal/TidalLeafFinish.gdshader')
const DIFF:=preload('res://assets/photoreal/rusty_metal_02_diff.webp')
const NORM:=preload('res://assets/photoreal/rusty_metal_02_nor.webp')
const ARM:=preload('res://assets/photoreal/rusty_metal_02_arm.webp')
const GATE_BOUNDS:=AABB(Vector3(-2.76,1.09,25.32),Vector3(5.52,2.51,.48))
const STEPS:=[0.0,18.0,42.0,0.0]
const ROLES:=['Paint','Metal','Rubber']
const NEAR_NAMES:=['RibbedLeaf','GuideBoltsAndShaft','Gasket']

static func place(root:Node3D) -> void:
	var source:=MODEL.instantiate()
	var far_set:=Node3D.new()
	far_set.name='GateDistanceTiers'
	root.add_child(far_set)
	for role in ROLES.size():
		var mat:=ShaderMaterial.new()
		mat.shader=FINISH
		mat.set_shader_parameter('finish',role)
		mat.set_shader_parameter('scan',DIFF)
		mat.set_shader_parameter('scan_normal',NORM)
		mat.set_shader_parameter('scan_arm',ARM)
		for tier in 3:
			var authored:MeshInstance3D=source.find_child(ROLES[role]+str(tier),true,false)
			assert(authored!=null and authored.mesh!=null,'Missing authored sluice mesh')
			var item:=MeshInstance3D.new()
			item.name=NEAR_NAMES[role] if tier==0 else ROLES[role]+str(tier)
			item.mesh=authored.mesh
			item.custom_aabb=GATE_BOUNDS
			item.material_override=mat
			item.gi_mode=GeometryInstance3D.GI_MODE_STATIC
			item.visibility_range_begin=STEPS[tier]
			item.visibility_range_end=STEPS[tier+1]
			item.visibility_range_begin_margin=.45 if tier>0 else 0.
			item.visibility_range_end_margin=.45 if tier<2 else 0.
			(root if tier==0 else far_set).add_child(item)
	source.free()

