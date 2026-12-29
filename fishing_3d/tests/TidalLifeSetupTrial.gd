extends "res://tools/CheckedTree.gd"
## CI: (?m)^Tidal life setup: [1-9]\d* checks, 0 failures$
## The bird mesh is shared only within one setup; flock animation and material
## ownership remain separate. The shortened audio loops must reproduce every
## sample of the previous scan, on the same platform/engine.
const Life := preload("res://maps/TidalLife.gd")
const Shape := preload("res://maps/photoreal/TidalShape.gd")
const Baked := preload("res://maps/Baked.gd")
const RATE := Life.RATE
var checks := 0
var failures := 0

class WorldFixture extends Node3D:
	var audible := false
	func unseen(mm: MultiMesh) -> void:
		preload("res://maps/MapBase.gd").unseen(mm)

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("TIDAL_LIFE_FAIL: ", why)

func run() -> void:
	var parts := Baked.read("tidal_flat")
	if not parts.has("runnels_0") or not parts.has("rills_0"):
		printerr("TIDAL_LIFE_FAIL: fixture requires the baked tidal runnels and rills")
		quit(1)
		return
	Shape.lay(parts["runnels_0"])
	Shape.lay_rills(parts["rills_0"])
	parts.clear()
	var world := WorldFixture.new()
	var a := Life.new()
	var b := Life.new()
	for life in [a, b]:
		life.world = world
		life.rng.seed = 90210
		life._set_birds()
	check(a._parties.size() == 7 and b._parties.size() == 7, "party count")
	check(a.rng.state == b.rng.state, "repeatable private RNG")
	var meshes := {}
	var instances := {}
	var materials := {}
	var bird_count := 0
	for i in a._parties.size():
		var p: Dictionary = a._parties[i]
		var q: Dictionary = b._parties[i]
		bird_count += p.birds.size()
		check(var_to_bytes(p.birds) == var_to_bytes(q.birds), "repeatable bird states %d" % i)
		for pose: String in ["ground", "air"]:
			var mm: MultiMesh = p[pose]
			var key: String = p.kind + pose
			var fresh := Life._bird(p.kind, pose == "air")
			check(var_to_bytes(mm.mesh.surface_get_arrays(0)) == var_to_bytes(fresh.surface_get_arrays(0)), "exact authored arrays %s" % key)
			check(mm.mesh.get_aabb() == fresh.get_aabb(), "exact mesh AABB %s" % key)
			check(mm.instance_count == p.birds.size() and mm.use_custom_data, "flock size/custom data %s" % key)
			check(mm != q[pose] and mm.mesh != q[pose].mesh, "fresh across setups %s" % key)
			if meshes.has(key):
				check(mm.mesh == meshes[key], "same pose/species mesh %s" % key)
			else:
				meshes[key] = mm.mesh
			instances[mm.get_instance_id()] = true
	for n in a.get_children():
		if n is MultiMeshInstance3D:
			var sm: ShaderMaterial = n.material_override
			materials[sm.get_instance_id()] = true
			check(n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON and n.layers == 1, "shadow/layer")
			check(sm.shader.resource_path.ends_with("TidalBird.gdshader"), "shader")
	check(meshes.size() == 6 and instances.size() == 14 and materials.size() == 14, "six independent body poses, fourteen separate mutable owners")
	check(bird_count == 54, "54 birds")
	# Feeding/flight update must not reach the other setup.
	var untouched := var_to_bytes(b._parties[0].birds)
	a._seen = a._parties[0].at
	a._clock = 2.0
	a._keep_birds(.10)
	check(a._parties[0].up > 0.0, "first party starts flight")
	check(var_to_bytes(b._parties[0].birds) == untouched and b._parties[0].up == 0.0, "independent flight state")
	meshes.clear()
	a.free()
	b.free()
	world.free()
	for item in [["curlew", _curlew(), Life._curlew()], ["dunlin", _dunlin(), Life._dunlin()], ["tick", _tick(), Life._tick()]]:
		var old: AudioStreamWAV = item[1]
		var audio: AudioStreamWAV = item[2]
		check(old.data == audio.data, "every PCM byte: %s" % item[0])
		check(old.format == audio.format and old.mix_rate == audio.mix_rate and old.stereo == audio.stereo and old.loop_mode == audio.loop_mode and old.loop_begin == audio.loop_begin and old.loop_end == audio.loop_end and old.get_length() == audio.get_length(), "audio metadata: %s" % item[0])
		print("PCM ", item[0], " bytes=", audio.data.size(), " sha=", _sha(audio.data))
	print("Tidal life setup: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _sha(data: PackedByteArray) -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(data)
	return h.finish().hex_encode()

# Reference sample scan before the optimization. Kept in the trial rather
# than retaining a slow production path or platform-dependent golden PCM.
static func _sound(seconds: float, wave: Callable) -> AudioStreamWAV:
	var data := PackedByteArray()
	var count := int(seconds * RATE)
	data.resize(count * 2)
	for i in count: data.encode_s16(i * 2, int(clampf(wave.call(i / float(RATE)), -1.0, 1.0) * 30000.0))
	var out := AudioStreamWAV.new()
	out.format = AudioStreamWAV.FORMAT_16_BITS
	out.mix_rate = RATE
	out.data = data
	return out


## "Cur-lee": two low notes and three that rise and break.
static func _curlew() -> AudioStreamWAV:
	var notes := [[0.0, .30, 1150.0, 1350.0], [.42, .30, 1180.0, 1420.0], [.86, .42, 1250.0, 2150.0], [1.36, .42, 1300.0, 2250.0], [1.86, .46, 1320.0, 2180.0]]
	var turn := [0.0]
	return _sound(2.5, func(t: float) -> float:
		var out := 0.0
		for n: Array in notes:
			var u: float = (t - n[0]) / n[1]
			if u < 0.0 or u > 1.0: continue
			var f := lerpf(n[2], n[3], u * u) * (1.0 + .012 * sin(TAU * 27.0 * t))
			turn[0] += TAU * f / RATE
			var loud := pow(sin(PI * u), .6)
			out += (sin(turn[0]) + .16 * sin(turn[0] * 2.0) + .05 * sin(turn[0] * 3.0)) * loud * .55
		return out)


## A rough falling trill.
static func _dunlin() -> AudioStreamWAV:
	var turn := [0.0]
	return _sound(.62, func(t: float) -> float:
		var u := t / .62
		turn[0] += TAU * lerpf(3350.0, 2500.0, u) * (1.0 + .05 * sin(TAU * 46.0 * t)) / RATE
		return sin(turn[0]) * (.45 + .55 * maxf(0.0, sin(TAU * 46.0 * t))) * pow(sin(PI * u), .7) * .4)


## Bubbles letting go in wet mud, a few at a time, each a short rising blip.
static func _tick() -> AudioStreamWAV:
	var r := RandomNumberGenerator.new()
	r.seed = 77
	var pops := []
	for i in 13: pops.append([r.randf_range(0.0, 1.3), r.randf_range(700.0, 2100.0), r.randf_range(.10, .5), r.randf_range(90.0, 220.0)])
	return _sound(1.5, func(t: float) -> float:
		var out := 0.0
		for p: Array in pops:
			var s: float = t - p[0]
			if s < 0.0 or s > .06: continue
			out += sin(TAU * p[1] * s * (1.0 + 9.0 * s)) * exp(-s * p[3]) * p[2]
		return out)


