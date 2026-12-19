extends Node3D
## Photoreal tier: water thrown up where something breaks the surface (a fish
## leaving or re-entering the water, a jump, the float landing). Three parts,
## as a real splash has them:
##   - droplets: small, lit, glinting in the sun and stretched along their
##     flight, thrown up and falling back under gravity;
##   - a puff of fine spray that drifts and thins (soft particles, so it fades
##     where it meets the water and the bank instead of showing as a disc);
##   - a foam patch on the surface that spreads as a ring and breaks up.
## MapBase.splash_burst() builds one per place and calls burst(). The web
## never loads this (maps/photoreal is left out of the web exports).

const POOL := 8 # A thrashing fish throws several small splashes a second.
const FOAM := "res://maps/photoreal/SplashFoam.gdshader"
const PUFF := preload("res://maps/RockKit.gd")
const FOAM_LIFE := 2.6

var _drops: Array[GPUParticles3D] = []
var _mists: Array[GPUParticles3D] = []
var _foams: Array[MeshInstance3D] = []
var _ages: PackedFloat32Array = []
var _next := 0


func _init() -> void:
	var dot := PUFF.puff()
	for i in POOL:
		var drops := _emitter(_drop_process(), _drop_pass(dot), 64, .95)
		# Each drop faces the camera and stretches along its flight.
		drops.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
		_drops.append(drops)
		_mists.append(_emitter(_mist_process(), _mist_pass(dot), 14, 1.6))
		var foam := MeshInstance3D.new()
		var quad := PlaneMesh.new()
		quad.size = Vector2(1, 1)
		foam.mesh = quad
		var look := ShaderMaterial.new()
		look.shader = load(FOAM)
		look.set_shader_parameter("seed", float(i) * 7.31)
		foam.material_override = look
		foam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		foam.layers = 2 # Out of the water's mirror, like the fish.
		foam.visible = false
		add_child(foam)
		_foams.append(foam)
		_ages.append(FOAM_LIFE)


## Throw up water at `at`: on the surface, or above it for water shaken off a
## fish in the air (then no foam). force 1 is a fish landing back; share
## (0..1) thins the droplets for small splashes like the float.
func burst(at: Vector3, force := 1.0, share := 1.0) -> void:
	var i := _next
	_next = (_next + 1) % POOL
	var surface := Vector3(at.x, 0.0, at.z)
	var on_water := at.y < .3
	for emitter: GPUParticles3D in [_drops[i], _mists[i]]:
		emitter.position = surface if on_water else at
		var mat := emitter.process_material as ParticleProcessMaterial
		mat.initial_velocity_min = (1.3 if emitter == _drops[i] else .25) * force
		mat.initial_velocity_max = (3.1 if emitter == _drops[i] else .7) * force
		mat.emission_sphere_radius = .06 + .1 * force
		emitter.amount_ratio = clampf(share, .1, 1.0)
		emitter.restart()
	if not on_water:
		return
	var foam := _foams[i]
	foam.position = surface + Vector3(0, .03, 0)
	foam.scale = Vector3.ONE * (.9 + 1.6 * force)
	foam.visible = true
	_ages[i] = 0.0


func _process(delta: float) -> void:
	for i in POOL:
		if _ages[i] >= FOAM_LIFE:
			continue
		_ages[i] += delta
		var look := _foams[i].material_override as ShaderMaterial
		look.set_shader_parameter("age", _ages[i] / FOAM_LIFE)
		if _ages[i] >= FOAM_LIFE:
			_foams[i].visible = false


func _emitter(process: ParticleProcessMaterial, pass_mesh: Mesh, amount: int, life: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = .92
	p.randomness = .4
	p.emitting = false
	p.local_coords = false
	p.layers = 2
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-3, -1, -3), Vector3(6, 5, 6))
	p.process_material = process
	p.draw_pass_1 = pass_mesh
	add_child(p)
	return p


func _drop_process() -> ParticleProcessMaterial:
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = .12
	m.direction = Vector3(0, 1, 0)
	m.spread = 38.0
	m.gravity = Vector3(0, -9.8, 0)
	m.damping_min = .2
	m.damping_max = .6
	m.scale_min = .5
	m.scale_max = 1.5
	# Drops stretch with speed and shrink as they break up.
	var shrink := Curve.new()
	shrink.add_point(Vector2(0, 1))
	shrink.add_point(Vector2(1, .45))
	var curve := CurveTexture.new()
	curve.curve = shrink
	m.scale_curve = curve
	return m


func _drop_pass(dot: Texture2D) -> QuadMesh:
	var quad := QuadMesh.new()
	quad.size = Vector2(.012, .045)
	var look := StandardMaterial3D.new()
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.albedo_texture = dot
	look.albedo_color = Color(.86, .93, .95, .8)
	look.roughness = .05
	look.metallic_specular = .9
	look.vertex_color_use_as_albedo = true
	quad.material = look
	return quad


func _mist_process() -> ParticleProcessMaterial:
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = .12
	m.direction = Vector3(0, 1, 0)
	m.spread = 60.0
	m.gravity = Vector3(0, -.6, 0)
	m.damping_min = 1.5
	m.damping_max = 2.5
	m.scale_min = .25
	m.scale_max = .55
	var grow := Curve.new()
	grow.add_point(Vector2(0, .4))
	grow.add_point(Vector2(1, 1.3))
	var curve := CurveTexture.new()
	curve.curve = grow
	m.scale_curve = curve
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, .32))
	fade.set_color(1, Color(1, 1, 1, 0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	m.color_ramp = ramp
	return m


func _mist_pass(dot: Texture2D) -> QuadMesh:
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	var look := StandardMaterial3D.new()
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.albedo_texture = dot
	look.albedo_color = Color(.92, .95, .96)
	look.roughness = 1.0
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	look.vertex_color_use_as_albedo = true
	look.proximity_fade_enabled = true
	look.proximity_fade_distance = .4
	quad.material = look
	return quad
