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
## Wrist to elbow and elbow to shoulder, in metres.
const FOREARM := .27
const UPPER_ARM := .29
const SLEEVE_LONG := .66

var skeleton: Skeleton3D
var sleeve: MeshInstance3D
var _side := 'r'
var _arm: Skeleton3D
## Last elbow, from the wrist in hand space.
var elbow := Vector3.ZERO

func setup(side: String) -> Node3D:
	_side = side
	var model: Node3D = (load(GLOVE % side) as PackedScene).instantiate()
	add_child(model)
	skeleton = model.find_children('*', 'Skeleton3D', true, false)[0]
	var glove: MeshInstance3D = model.find_children('*', 'MeshInstance3D', true, false)[0]
	glove.material_override = _finish('glove', 1.0)
	# Three bones: the cuff stays with the hand, then forearm and upper arm.
	_arm = Skeleton3D.new()
	_arm.add_bone('Cuff')
	_arm.add_bone('Forearm')
	_arm.add_bone('UpperArm')
	_arm.position = WRIST
	add_child(_arm)
	sleeve = MeshInstance3D.new()
	sleeve.name = 'Sleeve'
	sleeve.mesh = _sleeve_mesh()
	sleeve.material_override = _finish('sleeve', 1.3)
	_arm.add_child(sleeve)
	var bind := Skin.new()
	bind.add_bind(0, Transform3D.IDENTITY)
	bind.add_bind(1, Transform3D.IDENTITY)
	bind.add_bind(2, Transform3D(Basis.IDENTITY, Vector3(0, 0, -FOREARM)))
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
	if cloth == 'glove':
		# A little light comes through the fingers, not the wool. Not real
		# subsurface scattering: one such material makes Godot prepare every
		# other one twice (tests/FirstStartTrial.gd).
		m.backlight_enabled = true
		m.backlight = Color(.10, .045, .03)
		m.backlight_texture = load(CLOTH % 'glove_skin')
	if cloth == 'sleeve':
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.albedo_color = Color(1.12, 1.12, 1.12)
	# Nap: loose fibres catch the light at the edge.
	m.rim_enabled = true
	m.rim = .22 if cloth == 'sleeve' else .05
	m.rim_tint = .8
	return m

## Hang the arm between this hand's wrist and the shoulder (parent space). The
## elbow goes where both bones reach, on the side of `pole`.
func reach_from(shoulder: Vector3, pole: Vector3) -> void:
	var into := transform.affine_inverse()
	var far := into * shoulder - WRIST
	var bend_to := into.basis * pole
	var span := maxf(far.length(), .05)
	# A stretch past the bones' length is taken up by the sleeve, not a gap.
	var give := maxf(1.0, span / ((FOREARM + UPPER_ARM) * .995))
	var a := FOREARM * give
	var b := UPPER_ARM * give
	var along := far / span
	var side := (bend_to - along * bend_to.dot(along)).normalized()
	var run := clampf((a * a - b * b + span * span) / (2.0 * span), -a, a)
	elbow = along * run + side * sqrt(maxf(a * a - run * run, 0.0))
	_arm.set_bone_pose_rotation(1, _aim(elbow, side))
	_arm.set_bone_pose_position(2, elbow)
	_arm.set_bone_pose_rotation(2, _aim(far - elbow, side))

## +Z along the bone, without the cloth spinning round it as the arm swings.
static func _aim(way: Vector3, _side: Vector3) -> Quaternion:
	return Quaternion(Vector3.BACK, way.normalized())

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
	const ROUND := 56
	const LONG := 150
	var t := SurfaceTool.new()
	t.begin(Mesh.PRIMITIVE_TRIANGLES)
	_folds.seed = 7 if _side == 'r' else 19
	_folds.frequency = 1.0
	_folds.fractal_octaves = 2
	for i in LONG + 1:
		var u := float(i) / LONG
		for j in ROUND + 1:
			var a := TAU * j / ROUND
			t.set_uv(Vector2(float(j) / ROUND, u))
			var p := _cloth(u, a)
			t.set_color(Color(_shade, _shade * lerpf(1.0, .97, 1.0 - _shade), _shade * lerpf(1.0, .92, 1.0 - _shade)))
			var bent := smoothstep(.0, .085, p.z)
			var upper := smoothstep(FOREARM - .055, FOREARM + .055, p.z)
			t.set_bones(PackedInt32Array([0, 1, 2, 0]))
			t.set_weights(PackedFloat32Array([1.0 - bent, bent * (1.0 - upper), bent * upper, 0]))
			t.add_vertex(p)
	for i in LONG:
		for j in ROUND:
			var a := i * (ROUND + 1) + j
			for v: int in [a, a + ROUND + 2, a + 1, a, a + ROUND + 1, a + ROUND + 2]: t.add_index(v)
	t.generate_normals()
	t.generate_tangents()
	return t.commit()

var _folds := FastNoiseLite.new()
## Set by _cloth: creases keep their dirt and shade, ridges are rubbed pale.
var _shade := 1.0

func _cloth(u: float, a: float) -> Vector3:
	# The first rows run from inside the cuff out and round its hem.
	const HEM := .0273
	var z := (u - HEM) * SLEEVE_LONG - .006
	var wide := lerpf(.0335, .058, smoothstep(0.0, .30, z))
	# Cloth stands off a bent elbow.
	wide += .009 * exp(-pow((z - FOREARM) / .06, 2.0))
	if u < HEM:
		z = .014 * (1.0 - u / HEM) ** 2.0 - .006
		wide = lerpf(.0275, .0335, sin(u / HEM * PI * .5))
	# Behind the stitched hem the cloth creases: long ridges that wander round
	# the arm on a slant, sharp on top, broad between, never whole rings.
	var loose := smoothstep(.022, .042, z) if u > HEM else 0.0
	var at := Vector3(cos(a) * .62, sin(a) * .62, z * 11.0 + .35 * sin(a + 1.0))
	var ridge := 1.0 - absf(_folds.get_noise_3dv(at * Vector3(1.1, 1.1, 1.5)) * 2.4)
	var swell := _folds.get_noise_3dv(at * .9 + Vector3(9, 3, 1))
	# Finer creases gather where the arm bends, at the wrist and the elbow.
	var gather := exp(-pow((z - .055) / .035, 2.0)) + exp(-pow((z - FOREARM) / .05, 2.0))
	var crease := 1.0 - absf(_folds.get_noise_3dv(at * Vector3(1.5, 1.5, 3.4) + Vector3(4, 8, 2)) * 3.2)
	wide += loose * (maxf(ridge, -.2) * .0042 + swell * .009 + maxf(crease, -.2) * (.0008 + .0022 * gather))
	var height := maxf(ridge, -.2) * .65 + maxf(crease, -.2) * .35
	_shade = lerpf(.92, lerpf(.70, 1.0, smoothstep(-.10, .60, height)), loose)
	if u < HEM: _shade = lerpf(.25, .92, u / HEM)
	if u > HEM * .8 and z < .020: wide += .0011
	elif u > HEM and z < .027: wide -= .0008
	# The arm is a little flat, and cloth hangs under it.
	# The rod's butt lies along the inside of the wrist: the cloth is pressed
	# flat there, and the whole cuff sits a little to the back of the hand.
	var press := 1.0 - smoothstep(.07, .24, z)
	var inner := cos(a) * (-1.0 if _side == 'r' else 1.0)
	var across := cos(a) * wide * (1.0 - .46 * press * smoothstep(-.1, .7, inner)) + (.006 * press if _side == 'r' else -.006 * press)
	return Vector3(across, sin(a) * wide * .92 - loose * .008 * minf(u * 1.6, 1.0) * (1.0 - sin(a)), z)
