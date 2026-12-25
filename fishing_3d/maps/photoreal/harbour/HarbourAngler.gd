extends RefCounted
## What anglers leave standing along a breakwater, modelled in Blender
## (tools/blender/angler_kit.py) and dressed here with the boats' paint shader.
const MODEL:='res://assets/photoreal/angler/angler_kit.glb'
const WEAR:='res://assets/photoreal/angler/angler_kit_wear.webp'
const FINISH:={
	'shell':{'paint':'a3a59d','gloss':.42,'dirt':1.0,'chip':.35,'under':'77756a'},
	'lid':{'paint':'2a5a86','gloss':.40,'dirt':.9,'chip':.7,'under':'7f97a6'},
	'seal':{'paint':'17191a','gloss':.74,'chip':0.0,'dirt':.4},
	'scoop':{'paint':'8d2a1c','gloss':.45,'chip':0.0,'dirt':.8},
	'eva':{'paint':'22272b','gloss':.70,'chip':.8,'under':'565a5a','dirt':.8},
	'bait':{'paint':'6d4432','gloss':.58,'chip':0.0,'dirt':.7},
	'web':{'paint':'22252a','gloss':.86,'chip':0.0,'dirt':.6},
	'stick':{'paint':'1c1f21','gloss':.40,'chip':0.0,'dirt':.3},
	'cloth':{'paint':'1b2024','gloss':.93,'chip':.5,'under':'5d625f','dirt':1.0},
	'steel':{'paint':'9ea3a5','gloss':.40,'metal':.80,'chip':0.0,'dirt':.5,'rust':.30},
	'canvas':{'paint':'2f4334','gloss':.90,'chip':.6,'under':'6f7c66','dirt':1.0},
	'flask':{'paint':'21493c','gloss':.34,'chip':.8,'under':'9aa09e','dirt':.5},
	'towel':{'paint':'a49a83','gloss':.95,'chip':0.0,'dirt':1.0},
}
static var _parts:={}
static func ready()->bool:return ResourceLoader.exists(MODEL) and ResourceLoader.exists(WEAR)
static func _load()->void:
	if not _parts.is_empty():return
	var scene:Node=load(MODEL).instantiate()
	for m:MeshInstance3D in scene.find_children('*','MeshInstance3D',true,false):_parts[String(m.name)]=m.mesh
	scene.free()
static func _finish(id:String,seed_value:float,tint:Dictionary)->ShaderMaterial:
	var m:=ShaderMaterial.new()
	m.shader=preload('res://maps/photoreal/harbour/HarbourSkiff.gdshader')
	m.set_shader_parameter('wear_map',load(WEAR))
	m.set_shader_parameter('seed',seed_value)
	var stains:Dictionary=preload('res://maps/Fidelity.gd').scan('concrete_wall_006')
	if not stains.is_empty(): m.set_shader_parameter('stains',stains.albedo)
	var look:Dictionary=FINISH[id].duplicate()
	if tint.has(id): look.paint=tint[id]
	for key:String in look:m.set_shader_parameter(key,Color(look[key]) if look[key] is String else look[key])
	return m
## One piece ('ice_box', 'bait_box', 'rod_case', 'stool', 'flask', 'towel'),
## its foot at `at`; `tint` gives some finish a colour of its own.
static func put(world:Node3D,id:String,at:Vector3,yaw:float,seed_value:float,tint:={})->MeshInstance3D:
	_load()
	if not _parts.has(id):
		push_error('HarbourAngler: no piece "%s"'%id)
		return null
	var o:=MeshInstance3D.new()
	o.name='Angler_%s'%id
	o.mesh=_parts[id]
	o.transform=Transform3D(Basis(Vector3.UP,yaw),at)
	o.visibility_range_end=90.0
	for k in o.mesh.get_surface_count():
		var had:=o.mesh.surface_get_material(k)
		var kind:String=had.resource_name if had!=null else ''
		if FINISH.has(kind):o.set_surface_override_material(k,_finish(kind,seed_value,tint))
		else:push_error('HarbourAngler: no finish for "%s"'%kind)
	world.add_child(o)
	return o
