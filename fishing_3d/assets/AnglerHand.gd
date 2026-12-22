extends Node3D
## One of the angler's hands: a rigged fingerless glove (CC0, sources in
## assets/photoreal/hands) and a jacket sleeve that turns at the wrist on its
## own, so the forearm always runs back to the elbow whatever the rod does.
##
## Hand space: the wrist is near the origin, the fingers run along -Z, the
## thumb is on +Y and the palm looks along -X for the right hand, +X for the
## left. The fingers are not posed by eye. grip() closes each one, joint by
## joint, until it touches the thing being held.

const GLOVE := 'res://assets/photoreal/hands/glove_%s.glb'
const CLOTH := 'res://assets/photoreal/hands/%s.webp'
const FINGERS := ['Index', 'Middle', 'Ring', 'Little']
const JOINTS := ['Proximal', 'Intermediate', 'Distal']
## How far each joint may close, in radians, and half a finger's thickness.
const REACH := [1.50, 1.75, 1.15]
const THUMB_REACH := [.75, .70, .95]
const FLESH := [.0098, .0088, .0078]
const WRIST := Vector3(0, 0, .004)
const SLEEVE_LONG := .50

var skeleton: Skeleton3D
var sleeve: MeshInstance3D
var _side := 'r'
var _arm: Skeleton3D

func setup(side: String) -> Node3D:
	_side = side
	var model: Node3D = (load(GLOVE % side) as PackedScene).instantiate()
	add_child(model)
	skeleton = model.find_children('*', 'Skeleton3D', true, false)[0]
	var glove: MeshInstance3D = model.find_children('*', 'MeshInstance3D', true, false)[0]
	glove.material_override = _finish('glove', 1.0)
	# Two bones: the cuff stays with the hand, the rest follows the forearm.
	_arm = Skeleton3D.new()
	_arm.add_bone('Cuff')
	_arm.add_bone('Forearm')
	_arm.position = WRIST
	add_child(_arm)
	sleeve = MeshInstance3D.new()
	sleeve.name = 'Sleeve'
	sleeve.mesh = _sleeve_mesh()
	sleeve.material_override = _finish('sleeve', .9)
	_arm.add_child(sleeve)
	var bind := Skin.new()
	bind.add_bind(0, Transform3D.IDENTITY)
	bind.add_bind(1, Transform3D.IDENTITY)
	sleeve.skin = bind
	sleeve.skeleton = NodePath('..')
	for part: MeshInstance3D in [glove, sleeve]:
		part.layers = 2
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return self

static func _finish(cloth: String, depth: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(CLOTH % (cloth + '_diff'))
	m.normal_enabled = true
	m.normal_texture = load(CLOTH % (cloth + '_nor'))
	m.normal_scale = depth
	var arm: Texture2D = load(CLOTH % (cloth + '_arm'))
	m.ao_enabled = true
	m.ao_texture = arm
	m.roughness_texture = arm
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.metallic_specular = .35
	return m

## Bend the sleeve at the wrist so that it runs to the elbow (parent space).
func reach_from(elbow: Vector3) -> void:
	var back := (transform.affine_inverse() * elbow - WRIST).normalized()
	_arm.set_bone_pose_rotation(1, Quaternion(Vector3.BACK, back))

func open() -> void:
	skeleton.reset_bone_poses()

func bend(bone: String, angle: float, spread := 0.0) -> void:
	var i := skeleton.find_bone('%s_%s' % [bone, _side.to_upper()])
	var close := angle if _side == 'r' else -angle
	skeleton.set_bone_pose_rotation(i, skeleton.get_bone_rest(i).basis.get_rotation_quaternion()
		* Quaternion(Vector3.RIGHT, spread) * Quaternion(Vector3.BACK, close))

func _joint(finger: String, part: String) -> Vector3:
	return skeleton.get_bone_global_pose(skeleton.find_bone('%s_%s_%s' % [finger, part, _side.to_upper()])).origin

func _tip(finger: String) -> Vector3:
	var pose := skeleton.get_bone_global_pose(skeleton.find_bone('%s_Tip_%s' % [finger, _side.to_upper()]))
	return pose.origin + pose.basis.y.normalized() * .016

## Close these fingers round a bar through `centre` along `axis` (hand space).
func grip(centre: Vector3, axis: Vector3, radius: float, fingers: Array = FINGERS, spread: Dictionary = {}, slack: Dictionary = {}) -> void:
	axis = axis.normalized()
	for finger: String in fingers:
		var parts := ['Metacarpal', 'Proximal', 'Distal'] if finger == 'Thumb' else JOINTS
		var limits := THUMB_REACH if finger == 'Thumb' else REACH
		for j in 3:
			var angle := 0.0
			var limit: float = limits[j] * float(slack.get(finger, 1.0))
			while angle < limit:
				bend('%s_%s' % [finger, parts[j]], angle + .03, float(spread.get(finger, 0.0)) if j == 0 else 0.0)
				var a := _joint(finger, parts[j])
				var b := _joint(finger, parts[j + 1]) if j < 2 else _tip(finger)
				var near := INF
				for k in range(3, 9):
					var p := a.lerp(b, k / 8.0) - centre
					near = minf(near, (p - axis * p.dot(axis)).length())
				if near < radius + FLESH[j]: break
				angle += .03
			bend('%s_%s' % [finger, parts[j]], angle, float(spread.get(finger, 0.0)) if j == 0 else 0.0)

## Bring the thumb down on something small held against the fingers.
func oppose(centre: Vector3, axis: Vector3, radius: float, lean := .25) -> void:
	axis = axis.normalized()
	var turn := 0.0
	while turn > -1.0:
		bend('Thumb_Metacarpal', lean, turn)
		bend('Thumb_Proximal', lean * .6)
		bend('Thumb_Distal', lean)
		var a := _joint('Thumb', 'Distal')
		var b := _tip('Thumb')
		var near := INF
		for k in 7:
			var p := a.lerp(b, k / 6.0) - centre
			near = minf(near, (p - axis * p.dot(axis)).length())
		if near < radius + FLESH[1]: return
		turn -= .03

## A worn jacket sleeve: a turned-back hem, then cloth that bunches at the
## wrist and hangs in broad folds towards the elbow. Runs along +Z.
func _sleeve_mesh() -> ArrayMesh:
	const ROUND := 40
	const LONG := 84
	var t := SurfaceTool.new()
	t.begin(Mesh.PRIMITIVE_TRIANGLES)
	_folds.seed = 7 if _side == 'r' else 19
	_folds.frequency = 1.0
	_folds.fractal_octaves = 2
	for i in LONG + 1:
		var u := float(i) / LONG
		for j in ROUND + 1:
			var a := TAU * j / ROUND
			t.set_uv(Vector2(a / TAU * 2.0, u * 4.0))
			var p := _cloth(u, a)
			var bent := smoothstep(.0, .085, p.z)
			t.set_bones(PackedInt32Array([0, 1, 0, 0]))
			t.set_weights(PackedFloat32Array([1.0 - bent, bent, 0, 0]))
			t.add_vertex(p)
	for i in LONG:
		for j in ROUND:
			var a := i * (ROUND + 1) + j
			for v: int in [a, a + ROUND + 2, a + 1, a, a + ROUND + 1, a + ROUND + 2]: t.add_index(v)
	t.generate_normals()
	t.generate_tangents()
	return t.commit()

var _folds := FastNoiseLite.new()

func _cloth(u: float, a: float) -> Vector3:
	# The first rows run from inside the cuff out and round its hem.
	const HEM := .036
	var z := (u - HEM) * SLEEVE_LONG - .006
	var wide := lerpf(.0355, .060, smoothstep(0.0, .30, z))
	if u < HEM:
		z = .014 * (1.0 - u / HEM) ** 2.0 - .006
		wide = lerpf(.029, .0355, sin(u / HEM * PI * .5))
	# Behind the stitched hem the cloth creases: long ridges that wander round
	# the arm on a slant, sharp on top, broad between, never whole rings.
	var loose := smoothstep(.022, .042, z) if u > HEM else 0.0
	var at := Vector3(cos(a) * .62, sin(a) * .62, z * 11.0 + .35 * sin(a + 1.0))
	var ridge := 1.0 - absf(_folds.get_noise_3dv(at * Vector3(1.1, 1.1, 1.5)) * 2.4)
	var swell := _folds.get_noise_3dv(at * .9 + Vector3(9, 3, 1))
	wide += loose * (maxf(ridge, -.2) * .0042 + swell * .009)
	if u > HEM * .8 and z < .020: wide += .0011
	elif u > HEM and z < .027: wide -= .0008
	# The arm is a little flat, and cloth hangs under it.
	return Vector3(cos(a) * wide, sin(a) * wide * .92 - loose * .010 * u * (1.0 - sin(a)), z)
