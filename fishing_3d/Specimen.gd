extends MeshInstance3D
## One fish, in the fight, on the catch card and in the aquarium.
## The catalog names a jointed Blender model, one unit long with the head at +X.
## Its size class sets colour, pattern, body depth and eye size, and the
## individual varies around that in build, markings and tone.
const Catalog := preload("res://scripts/data/SanbitCatchProfile.gd")
const SizeClass := preload("res://scripts/data/SizeClass.gd")
const Individual := preload("res://scripts/data/Individual.gd")
const Face := preload("res://scripts/fishing/FishFace.gd")
const FISH_LAYER := 2 # Keep out of the lake mirror (layer 1).
const HOOK := Vector3(.47, 0, 0) # Landing ties the line here.

var coating: ShaderMaterial
var size_class := SizeClass.ADULT
var _model: Node3D
var _player: AnimationPlayer
var _skeleton: Skeleton3D
var _lip := -1
var face: Face # Null for a model without a jaw.


func setup(i: int, cm := 0.0, appearance_seed := 0) -> void:
	layers = FISH_LAYER
	cast_shadow = SHADOW_CASTING_SETTING_OFF
	size_class = SizeClass.of(i, cm)
	var look := SizeClass.growth(i, cm) if appearance_seed > 0 else SizeClass.look(i, size_class)
	var model := Catalog.model_for(i)
	if size_class == SizeClass.YOUNG and Catalog.young_model_for(i) != "":
		model = Catalog.young_model_for(i)
	_mount_model("res://catch/models/" + model, look, Individual.of(i, cm, Catalog.vary_for(i), appearance_seed) if cm > 0. else {},
		1. if model == Catalog.young_model_for(i) else Catalog.stout_for(i))


## How the light falls on it among others: 1 looked at, -1 left in the shade.
func regard(amount: float) -> void:
	if _skeleton == null: return
	for part: MeshInstance3D in _skeleton.find_children("*", "MeshInstance3D", true, false):
		(part.material_override as ShaderMaterial).set_shader_parameter("regard", amount)


## Out of the tank, under the sun: it gives no light of its own.
func in_open_air() -> void:
	if _skeleton == null: return
	for part: MeshInstance3D in _skeleton.find_children("*", "MeshInstance3D", true, false):
		(part.material_override as ShaderMaterial).set_shader_parameter("open_air", 1.)


func motion(speed: float, strength: float) -> void:
	var cycle := &"Hover" if strength <= .05 else &"Swim"
	if _player == null or not _player.has_animation(cycle): return
	if _player.current_animation != cycle:
		_player.play(cycle, .12)
	_player.speed_scale = speed * _player.get_animation(cycle).length / TAU # speed: radians per second.


## calm in the water, in a fight, or held up in the air.
func feel(temper: StringName) -> void:
	if face != null: face.feel(temper)


func _process(dt: float) -> void:
	if face != null: face.live(dt)


## Let the two swimming clips loop without changing an imported Animation.
## PackedScene instances may share their library with the aquarium (on the main
## thread). Changing a shared clip signals every connected mixer to clear its
## track caches, even if that particular fish is not being shown.
static func _own_swimming_loops(player: AnimationPlayer) -> bool:
	# This is for the newly instantiated, off-tree player, before any playback.
	if player == null or player.is_inside_tree() or player.is_playing() or not player.has_animation_library(&""):
		return false
	var source := player.get_animation_library(&"")
	var cycles := [&"Swim", &"Hover"]
	var needs_copy := false
	for cycle: StringName in cycles:
		if not source.has_animation(cycle): return false
		if source.get_animation(cycle).loop_mode != Animation.LOOP_LINEAR:
			needs_copy = true
	if not needs_copy: return true

	# Build a new library before swapping it in. Only clips whose loop mode
	# differs are duplicated; other animations, names and metadata stay intact.
	var owned := AnimationLibrary.new()
	owned.resource_name = source.resource_name
	for key: StringName in source.get_meta_list():
		owned.set_meta(key, source.get_meta(key))
	for name_: StringName in source.get_animation_list():
		var clip := source.get_animation(name_)
		if name_ in cycles and clip.loop_mode != Animation.LOOP_LINEAR:
			clip = clip.duplicate(true) as Animation
			if clip == null: return false
			clip.loop_mode = Animation.LOOP_LINEAR
		if owned.add_animation(name_, clip) != OK: return false
	var autoplay := player.autoplay
	var assigned := player.assigned_animation
	player.remove_animation_library(&"")
	var swapped := player.add_animation_library(&"", owned) == OK
	if not swapped:
		player.add_animation_library(&"", source)
	player.autoplay = autoplay
	if not assigned.is_empty() and player.has_animation(assigned):
		player.assigned_animation = assigned
	return swapped


func _mount_model(path: String, look := {}, own := {}, stout := 1.) -> void:
	var scene := load(path + ".glb") as PackedScene
	if scene == null:
		push_error("Missing fish model: " + path)
		return
	_model = scene.instantiate()
	_skeleton = _model.find_child("Skeleton3D", true, false)
	_player = _model.find_child("AnimationPlayer", true, false)
	if _skeleton == null or not _own_swimming_loops(_player):
		push_error("Invalid swimming clips or skeleton: " + path)
		_model.free()
		_model = null
		_player = null
		_skeleton = null
		return
	_lip = _skeleton.find_bone("lip")
	var parts := {"Body": _skin(path, "body", 1., .62), "Eyes": _skin(path, "fins", 0., .3),
		"Fins": _skin(path, "fins", 0., .12, .75)}
	parts.Fins.set_shader_parameter("fin", 1.) # Light passes through on Forward+.
	parts.Eyes.set_shader_parameter("eye", 1.)
	for part: MeshInstance3D in _skeleton.find_children("*", "MeshInstance3D", true, false):
		var skin: ShaderMaterial = parts[String(part.name)]
		part.material_override = skin
		part.layers = FISH_LAYER
		part.cast_shadow = SHADOW_CASTING_SETTING_OFF
		for setting in ["light", "saturation", "contrast"]:
			skin.set_shader_parameter(setting, float(look.get(setting, 1.)) * float(own.get(setting, 1.)))
		var cast: Array = look.get("tint", [1., 1., 1.])
		var warmth: float = own.get("warmth", 0.)
		skin.set_shader_parameter("tint", Vector3(cast[0] * (1. + .045 * warmth), cast[1], cast[2] * (1. - .07 * warmth)))
		if part.name == "Fins" and look.has("fin_glow"):
			skin.set_shader_parameter("fin_glow", look.fin_glow)
		if part.name == "Body":
			skin.set_shader_parameter("bars", look.get("bars", 0.))
			skin.set_shader_parameter("bar_opacity", look.get("bar_opacity", 1.))
			skin.set_shader_parameter("mark_gain", look.get("mark_gain", 1.))
			skin.set_shader_parameter("spot_opacity", look.get("spot_opacity", 1.))
			# Forward+ sheen, scale relief and wet coat, where a species needs its own.
			for setting in ["iridescence", "scale_relief", "clearcoat", "scale_anisotropy", "scale_gloss_spread"]:
				if look.has(setting):
					skin.set_shader_parameter(setting, look[setting])
			for setting in ["pattern", "shift", "blotch", "freckle", "depth_of_mark"]:
				if own.has(setting):
					skin.set_shader_parameter(setting, own[setting])
	coating = parts.Body
	_model.scale.y = look.get("depth", 1.)
	for side in ["eye_L", "eye_R"]:
		_skeleton.set_bone_pose_scale(_skeleton.find_bone(side), Vector3.ONE * float(look.get("eye", 1.)) * float(own.get("eye", 1.)))
	if not own.is_empty() or stout != 1.:
		_build(own, stout)
	# Stagger the breaths of a school too, without consuming gameplay RNG.
	face = Face.of(_skeleton, float(get_instance_id() % 983) / 983.)
	set_process(face != null)
	_player.mixer_applied.connect(_pin_lip)
	add_child(_model)
	motion(5., .085)
	# Stagger a school of one species without consuming gameplay RNG.
	_player.seek(float(get_instance_id() % 997) / 997. * _player.current_animation_length, true)


## How much of a species' "stout" reaches the head and each joint after it: all
## of it at the middle, some at the head and none at the tail fin.
const STOUT := [.6, .95, 1., 1., .85, .5, .2, 0.]


func _build(own: Dictionary, stout := 1.) -> void:
	## Deepen or slim the body joint by joint. A joint passes its scale on, so
	## each one is set relative to the joint before it.
	var width: float = own.get("head", 1.)
	var depth: float = width * lerpf(1., stout, STOUT[0])
	_stretch("head", depth, width)
	for side in ["eye_L", "eye_R"]: # The eye stays round in a deepened head.
		var eye := _skeleton.find_bone(side)
		var round_again := _axes(side, 1. / lerpf(1., stout, STOUT[0]), 1.)
		_skeleton.set_bone_pose_scale(eye, _skeleton.get_bone_pose_scale(eye) * round_again)
	for i in 7:
		var deep: float = (own.depth[i] if own.has("depth") else 1.) * lerpf(1., stout, STOUT[i + 1])
		var wide: float = own.width[i] if own.has("width") else 1.
		_stretch("spine%d" % i, deep / depth, wide / width, own.get("tail_fin", 1.) if i == 6 else 1.)
		depth = deep
		width = wide
	if own.is_empty(): return
	for side in ["pectoral_L", "pectoral_R"]:
		if _skeleton.find_bone(side) >= 0:
			_skeleton.set_bone_pose_scale(_skeleton.find_bone(side), Vector3.ONE * float(own.pectoral))


func _stretch(bone: String, depth: float, width: float, length := 1.) -> void:
	_skeleton.set_bone_pose_scale(_skeleton.find_bone(bone), _axes(bone, depth, width, length))


## The same scale along the joint's own axes.
func _axes(bone: String, depth: float, width: float, length := 1.) -> Vector3:
	var rest := _skeleton.get_bone_global_rest(_skeleton.find_bone(bone)).basis
	var size := Vector3.ONE
	for axis in 3: # Joints lie along the body; find which of their axes is up.
		var direction := rest[axis].normalized()
		size[axis] = 1. + (depth - 1.) * absf(direction.y) + (width - 1.) * absf(direction.z) + (length - 1.) * absf(direction.x)
	return size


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
	if face != null: face.lay()
	# The swimming head sways; keep the mouth where the line is tied.
	var lip := _skeleton.get_bone_global_pose(_lip).origin
	_model.position = HOOK - _model.basis * (_skeleton.transform * lip)
