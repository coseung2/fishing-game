extends MeshInstance3D
## One fish, in the fight, on the catch card and in the aquarium.
## A catalog row with a "model" uses that jointed Blender fish. The others use
## the side-profile mesh catch/fish<ID>. Both are one unit long, head at +X.
const Catalog := preload("res://scripts/data/SanbitCatchProfile.gd")
const FISH_LAYER := 2 # Keep out of the lake mirror (layer 1).
const HOOK := Vector3(.47, 0, 0) # Landing ties the line here.

static var geometry := {}
static var skins := {}
var coating: ShaderMaterial
var _model: Node3D
var _player: AnimationPlayer
var _skeleton: Skeleton3D
var _lip := -1


func setup(i: int) -> void:
	layers = FISH_LAYER
	cast_shadow = SHADOW_CASTING_SETTING_OFF
	var model := Catalog.model_for(i)
	if model != "" and _mount_model("res://catch/models/" + model):
		return
	_mount_profile(i)


func motion(speed: float, strength: float) -> void:
	if _player != null:
		var cycle := &"Hover" if strength <= .05 else &"Swim"
		if _player.current_animation != cycle:
			_player.play(cycle, .12)
		# speed is radians per second in the profile shader.
		_player.speed_scale = speed * _player.get_animation(cycle).length / TAU
	else:
		coating.set_shader_parameter("rate", speed)
		coating.set_shader_parameter("beat", strength)


func _mount_model(path: String) -> bool:
	var scene := load(path + ".glb") as PackedScene
	if scene == null:
		push_error("Missing fish model: " + path)
		return false
	_model = scene.instantiate()
	_skeleton = _model.find_child("Skeleton3D", true, false)
	_player = _model.find_child("AnimationPlayer", true, false)
	_lip = _skeleton.find_bone("lip")
	for cycle in [&"Swim", &"Hover"]:
		_player.get_animation(cycle).loop_mode = Animation.LOOP_LINEAR
	if not skins.has(path):
		skins[path] = {"Body": _skin(path, "body", 1., .62), "Eyes": _skin(path, "fins", 0., .3),
			"Fins": _skin(path, "fins", 0., .12, .75)}
	for part: MeshInstance3D in _skeleton.find_children("*", "MeshInstance3D", true, false):
		part.material_override = skins[path][String(part.name)]
		part.layers = FISH_LAYER
		part.cast_shadow = SHADOW_CASTING_SETTING_OFF
	coating = skins[path].Body
	_player.mixer_applied.connect(_pin_lip)
	add_child(_model)
	motion(5., .085)
	# Stagger a school of one species without consuming gameplay RNG.
	_player.seek(float(get_instance_id() % 997) / 997. * _player.current_animation_length, true)
	return true


func _skin(path: String, part: String, relief: float, gloss: float, roughness := .31) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://Skin.gdshader")
	material.set_shader_parameter("skin_tex", load(path + "_" + part + ".webp"))
	material.set_shader_parameter("relief_tex", load(path + "_normal.webp"))
	material.set_shader_parameter("relief", relief)
	material.set_shader_parameter("gloss", gloss)
	material.set_shader_parameter("roughness", roughness)
	return material


func _pin_lip() -> void:
	# The swimming head sways; keep the mouth where the line is tied.
	var lip := _skeleton.get_bone_global_pose(_lip).origin
	_model.position = HOOK - _model.basis * (_skeleton.transform * lip)


func _mount_profile(i: int) -> void:
	if not geometry.has(i):
		var file := FileAccess.open("res://catch/fish%d.bin" % i, FileAccess.READ)
		if file == null:
			push_error("Missing catch geometry for fish %d" % i)
			return
		var buffers := []
		for k in 3:
			buffers.append(file.get_buffer(file.get_32()))
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = buffers[0].to_vector3_array()
		arrays[Mesh.ARRAY_TEX_UV] = buffers[1].to_vector2_array()
		arrays[Mesh.ARRAY_INDEX] = buffers[2].to_int32_array()
		var st := SurfaceTool.new()
		var raw := ArrayMesh.new()
		raw.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		st.create_from(raw, 0)
		st.generate_normals()
		geometry[i] = st.commit()
	mesh = geometry[i]
	coating = ShaderMaterial.new()
	coating.shader = preload("res://Scales.gdshader")
	coating.set_shader_parameter("skin_tex", load("res://catch/fish%d.webp" % i))
	material_override = coating
