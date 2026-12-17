extends MeshInstance3D
## One fish, in the fight, on the catch card and in the aquarium.
## The catalog names a jointed Blender model, one unit long with the head at +X.
## Its size class sets colour, pattern, body depth and eye size.
const Catalog := preload("res://scripts/data/SanbitCatchProfile.gd")
const SizeClass := preload("res://scripts/data/SizeClass.gd")
const FISH_LAYER := 2 # Keep out of the lake mirror (layer 1).
const HOOK := Vector3(.47, 0, 0) # Landing ties the line here.

static var skins := {}
var coating: ShaderMaterial
var size_class := SizeClass.ADULT
var _model: Node3D
var _player: AnimationPlayer
var _skeleton: Skeleton3D
var _lip := -1


func setup(i: int, cm := 0.0) -> void:
	layers = FISH_LAYER
	cast_shadow = SHADOW_CASTING_SETTING_OFF
	size_class = SizeClass.of(i, cm)
	var model := Catalog.model_for(i)
	if size_class == SizeClass.YOUNG and Catalog.young_model_for(i) != "":
		model = Catalog.young_model_for(i)
	_mount_model("res://catch/models/" + model, SizeClass.look(i, size_class))


func motion(speed: float, strength: float) -> void:
	var cycle := &"Hover" if strength <= .05 else &"Swim"
	if _player.current_animation != cycle:
		_player.play(cycle, .12)
	_player.speed_scale = speed * _player.get_animation(cycle).length / TAU # speed: radians per second.


func _mount_model(path: String, look := {}) -> void:
	var scene := load(path + ".glb") as PackedScene
	if scene == null:
		push_error("Missing fish model: " + path)
		return
	_model = scene.instantiate()
	_skeleton = _model.find_child("Skeleton3D", true, false)
	_player = _model.find_child("AnimationPlayer", true, false)
	_lip = _skeleton.find_bone("lip")
	for cycle in [&"Swim", &"Hover"]:
		_player.get_animation(cycle).loop_mode = Animation.LOOP_LINEAR
	var key := path + str(look)
	if not skins.has(key):
		skins[key] = {"Body": _skin(path, "body", 1., .62), "Eyes": _skin(path, "fins", 0., .3),
			"Fins": _skin(path, "fins", 0., .12, .75)}
	for part: MeshInstance3D in _skeleton.find_children("*", "MeshInstance3D", true, false):
		part.material_override = skins[key][String(part.name)]
		part.layers = FISH_LAYER
		part.cast_shadow = SHADOW_CASTING_SETTING_OFF
		for setting in ["light", "saturation", "contrast", "tint", "bars"]:
			if look.has(setting) and (setting != "bars" or part.name == "Body"):
				var value = look[setting]
				part.material_override.set_shader_parameter(setting, Vector3(value[0], value[1], value[2]) if value is Array else value)
	coating = skins[key].Body
	_model.scale.y = look.get("depth", 1.)
	for side in ["eye_L", "eye_R"]:
		_skeleton.set_bone_pose_scale(_skeleton.find_bone(side), Vector3.ONE * float(look.get("eye", 1.)))
	_player.mixer_applied.connect(_pin_lip)
	add_child(_model)
	motion(5., .085)
	# Stagger a school of one species without consuming gameplay RNG.
	_player.seek(float(get_instance_id() % 997) / 997. * _player.current_animation_length, true)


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
