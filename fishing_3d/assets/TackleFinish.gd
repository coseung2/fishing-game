extends RefCounted
## What the tackle is made of, by name: the models (tools/tackle/) carry only
## the names. Lacquer, polished and brushed metal, cork and rubber, each
## taking the sky and the sun in its own way.

const CORK := preload("res://maps/photoreal/Cork.gdshader")
const ROD := preload("res://maps/photoreal/RodFinish.gdshader")
const BRAID := preload("res://maps/photoreal/ReelBraid.gdshader")
## colour, metallic, roughness, clear coat, the coat's roughness.
const PLAIN := {
	"body": ["242d34", .70, .40, .55, .16],
	"metal": ["c6ccd0", 1.0, .23, 0.0, 0.0],
	"titan": ["8a959d", 1.0, .30, .3, .12],
	"gold": ["d0a55a", 1.0, .19, .4, .06],
	"steel": ["e2e6e8", 1.0, .09, 0.0, 0.0],
	"rubber": ["14171a", 0.0, .80, 0.0, 0.0],
	"ceramic": ["0b0c0e", .10, .12, 1.0, .03],
	"lacquer": ["ffffff", 0.0, .40, 1.0, .05],
}
static var _made := {}


static func of(id: String) -> Material:
	if _made.has(id): return _made[id]
	var one: Material
	if PLAIN.has(id):
		var look: Array = PLAIN[id]
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(look[0])
		m.metallic = look[1]
		# Dull rubber must not go grey in the sun.
		m.metallic_specular = .18 if id == "rubber" else .55
		m.roughness = look[2]
		if look[3] > 0.0:
			m.clearcoat_enabled = true
			m.clearcoat = look[3]
			m.clearcoat_roughness = look[4]
		one = m
	else:
		var s := ShaderMaterial.new()
		s.shader = {"cork": CORK, "braid": BRAID}.get(id, ROD)
		if id == "carbon": s.set_shader_parameter(&"along_z", true)
		elif id == "binding": s.set_shader_parameter(&"binding", true)
		one = s
	_made[id] = one
	return one


## Gives every surface of a model the finish its material is named for.
static func dress(model: Node) -> void:
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in part.mesh.get_surface_count():
			var named := part.mesh.surface_get_material(i)
			if named != null: part.set_surface_override_material(i, of(named.resource_name))
