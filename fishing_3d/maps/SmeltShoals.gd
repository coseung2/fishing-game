extends "res://maps/LakeLife.gd"
## The smelt under Fuji as they are seen: each shoal of Smelt is a cloud of
## small silver fish close under the surface, which dimples over them where
## they feed. That patch of fretted water is what an angler on the promenade
## looks for, and from the jetty the fish themselves can be made out.
## It only shows where they are; nothing here touches a bite.
##
## The fish, the rings and their shaders are LakeLife's; none of its other
## animals or sounds are set up here.

const GameClock := preload("res://scripts/fishing/GameClock.gd")
const COUNT := 240
## A grown smelt (m), and how far a shoal spreads round its middle.
const LONG := .115
const HALF := 1.55
## From how deep to how shallow they lie (m).
const DEEP := Vector2(-1.05, -.16)
## Rings over one shoal in a second, by the part of the day.
const DIMPLES := {"dawn": 15.0, "day": 12.0, "dusk": 15.0, "night": 7.0}
## Room for the rings of all the shoals at once.
const RINGS := 96
const TINT := Vector3(.62, .68, .70)
const WATER := Vector3(.014, .040, .058)

var schools


static func of(place, of_schools) -> Node3D:
	var made := new()
	made.name = "SmeltShoals"
	made.world = place
	made.schools = of_schools
	return made


func _ready() -> void:
	rng.seed = 3776
	_set_rings()
	_ring_mm.instance_count = RINGS
	world.unseen(_ring_mm)
	_rings.resize(RINGS)
	_rings.fill(-99.0)
	var near := _fish("fry", "l0", "bingeo", TINT, .10, .16)
	var far := _fish("fry", "l1", "bingeo", TINT, .10, .16)
	for mesh: ArrayMesh in [near, far]:
		for i in mesh.get_surface_count():
			(mesh.surface_get_material(i) as ShaderMaterial).set_shader_parameter("water", WATER)
			(mesh.surface_get_material(i) as ShaderMaterial).set_shader_parameter("haze", .85)
	for k in schools.smelt.SHOALS: _cloud([near, far], k)


func _cloud(meshes: Array, k: int) -> void:
	var nodes := meshes.map(func(mesh: Mesh) -> Node: return _many(mesh, COUNT, 5.0))
	for i in COUNT:
		var a := rng.randf() * TAU
		var r := HALF * pow(rng.randf(), .60)
		# Thickest close under the surface, and thinning out below.
		var low := lerpf(DEEP.y, DEEP.x, pow(rng.randf(), 1.5))
		var slot := Transform3D(Basis.from_scale(Vector3.ONE * LONG * rng.randf_range(.75, 1.2)), Vector3(cos(a) * r * 1.35, low, sin(a) * r))
		var own := Color(rng.randf(), rng.randf(), .10 + .10 * rng.randf(), rng.randf())
		for node in nodes:
			node.multimesh.set_instance_transform(i, slot)
			node.multimesh.set_instance_custom_data(i, own)
	nodes[0].visibility_range_end = 8.0
	# Overlap the two cuts a little so the shoal does not pop as it is approached.
	nodes[1].visibility_range_begin = 6.0
	nodes[1].visibility_range_end = 60.0
	_shoals.append({"nodes": nodes, "k": k, "at": Vector3.INF, "yaw": rng.randf() * TAU, "beat": rng.randf() * 9.0, "seed": rng.randf() * TAU, "next": 0.0})


## The middle of a shoal now: where Smelt has it, wandering a little about that.
func middle(k: int) -> Vector3:
	var at: Vector2 = schools.smelt.at(k, schools.minute)
	var turn := _clock * .16 + k * 2.1
	return Vector3(at.x + .7 * cos(turn), 0.0, at.y + .7 * sin(turn))


func _process(dt: float) -> void:
	if schools.smelt == null: return
	dt = minf(dt, .1)
	_clock += dt
	var cam := get_viewport().get_camera_3d()
	if cam != null: _seen = cam.global_position
	_fade_rings()
	for s: Dictionary in _shoals:
		var at := middle(s.k)
		if not at.is_finite(): continue
		var went: Vector3 = Vector3.ZERO if s.at == Vector3.INF else at - s.at
		s.at = at
		var pace := went.length() / maxf(dt, .001)
		if pace > .02: s.yaw += wrapf(atan2(-went.z, went.x) - s.yaw, -PI, PI) * minf(1.0, dt * 1.6)
		s.beat += dt * (10.0 + minf(pace, 2.0) * 12.0)
		# Drawn out in a line while they cross, close together while they feed.
		var loose := 1.0 + .16 * sin(_clock * .37 + s.seed)
		for node in s.nodes:
			node.transform = Transform3D(Basis(Vector3.UP, s.yaw), at)
			node.set_instance_shader_parameter("centre", at)
			node.set_instance_shader_parameter("beat", fposmod(s.beat, TAU * 100.0))
			node.set_instance_shader_parameter("spread", loose)
			node.set_instance_shader_parameter("curve", 0.0)
			node.set_instance_shader_parameter("fear", 0.0)
		s.next -= dt
		if s.next > 0.0: continue
		s.next = rng.randf_range(.4, 1.6) / float(DIMPLES[GameClock.period_at(schools.minute)])
		var a := rng.randf() * TAU
		var r := HALF * 1.15 * sqrt(rng.randf())
		_ring(at + Vector3(cos(a) * r * 1.35, 0.0, sin(a) * r), rng.randf_range(.30, .80), 1.5, rng.randf_range(1.1, 2.1))
