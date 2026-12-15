extends MeshInstance3D

# Save IDs belong to Lake, not to the order of files in the art pack.
# Each profile records total length in metres and the head-weighted lip
# vertex in bind space. These GLBs are +X forward, +Y up. Do not use the
# origin, height or barbel span as the fish's centre or scale.
const RIGS := {
	1: {
		"path": "res://assets/fish/common-carp.glb",
		"metres": 0.42,
		"lip": Vector3(0.16597557, -0.00723255, 0),
	},
	2: {
		"path": "res://assets/fish/amur-catfish.glb",
		"metres": 0.48,
		"lip": Vector3(0.22367625, -0.01521189, 0),
	},
	4: {
		"path": "res://assets/fish/rainbow-trout.glb",
		"metres": 0.36,
		"lip": Vector3(0.14351465, -0.00298230, 0),
	},
}
const HOOK := Vector3(0.47, 0, 0) # Landing.follow and lift use this local point.
const FISH_LAYER := 2 # Keep out of the lake mirror (layer 1).
const SWIM := &"Swim"
const HOVER := &"Hover"

# For a rig, this root's inherited mesh is null: the visible surface
# and its bounds belong to the skinned child. Legacy profiles use mesh.
static var geometry := {}
var coating: ShaderMaterial
var _rig: Node3D
var _player: AnimationPlayer
var _skeleton: Skeleton3D
var _head: int
var _lip_in_head: Vector3


func setup(i: int) -> void:
	if _rig != null:
		_rig.free()
		_rig = null
		_player = null
		_skeleton = null
	mesh = null
	material_override = null
	coating = null
	layers = FISH_LAYER
	cast_shadow = SHADOW_CASTING_SETTING_OFF

	if RIGS.has(i):
		if _mount_rig(RIGS[i]):
			return
		push_warning("Fish %d rig unavailable; using the original catch model." % i)
	_mount_profile(i)


func motion(speed: float, strength: float) -> void:
	if _player != null:
		# Legacy speed is radians/second. Match its period, not the
		# source clip's FPS. Only the player, never shared clips, is edited.
		var cycle := HOVER if strength <= 0.05 else SWIM
		if _player.current_animation != cycle:
			_player.play(cycle, 0.12)
		_player.speed_scale = speed * _player.get_animation(cycle).length / TAU
	elif coating != null:
		coating.set_shader_parameter("rate", speed)
		coating.set_shader_parameter("beat", strength)


func _mount_rig(profile: Dictionary) -> bool:
	if not ResourceLoader.exists(profile.path, "PackedScene"):
		return false
	var source := load(profile.path) as PackedScene
	if source == null or not source.can_instantiate():
		return false
	var model := source.instantiate()
	if model == null:
		return false
	var skeleton := model.get_node_or_null(^"Skeleton3D") as Skeleton3D
	var player := model.get_node_or_null(^"AnimationPlayer") as AnimationPlayer
	if not (model is Node3D and skeleton != null and player != null
			and skeleton.find_bone("head") >= 0
			and player.has_animation(SWIM) and player.has_animation(HOVER)
			and player.get_animation(SWIM).loop_mode == Animation.LOOP_LINEAR
			and player.get_animation(HOVER).loop_mode == Animation.LOOP_LINEAR):
		model.free()
		return false

	var has_skin := false
	for part: GeometryInstance3D in model.find_children("*", "GeometryInstance3D", true, false):
		part.layers = FISH_LAYER
		part.cast_shadow = SHADOW_CASTING_SETTING_OFF
		if part is MeshInstance3D and part.mesh != null and part.skin != null:
			has_skin = true
	if not has_skin:
		model.free()
		return false

	_rig = model
	_skeleton = skeleton
	_player = player
	_head = skeleton.find_bone("head")
	_lip_in_head = skeleton.get_bone_global_rest(_head).affine_inverse() * profile.lip
	# Outer scale remains controlled by Landing and Lake.stock.
	_rig.scale = Vector3.ONE / profile.metres
	_player.mixer_applied.connect(_pin_lip)
	add_child(_rig)
	motion(5.0, 0.085)
	# Stagger a school of the same species without consuming gameplay RNG.
	var phase := float(get_instance_id() % 997) / 997.0
	_player.seek(phase * _player.current_animation_length, true)
	return true


func _pin_lip() -> void:
	var point := _skeleton.get_bone_global_pose(_head) * _lip_in_head
	_rig.position = HOOK - _rig.basis * point


# Slots 0 and 3 have no exact v3 match. Keep their legacy geometry and
# shader, also used when a rig cannot be loaded on the target platform.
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
