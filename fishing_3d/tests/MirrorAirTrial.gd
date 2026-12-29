extends "res://tools/CheckedTree.gd"
## CI: (?m)^MIRROR_AIR_TRIAL: [1-9]\d* checks, 0 failures$
## The picture in the water has the place's own air, brought up to it as the
## hour changes, without what is never seen in rippled water.

const MirrorAir := preload("res://maps/MirrorAir.gd")
var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	printerr("MIRROR_AIR_FAIL: ", what)


func run() -> void:
	var place := Node3D.new()
	root.add_child(place)
	var world := WorldEnvironment.new()
	var air := Environment.new()
	air.background_mode = Environment.BG_SKY
	air.sky = Sky.new()
	air.ssao_enabled = true
	air.ssil_enabled = true
	air.glow_enabled = true
	air.fog_enabled = true
	air.fog_density = .004
	world.environment = air
	place.add_child(world)
	var eye := Camera3D.new()
	place.add_child(eye)
	var kept: Node = MirrorAir.give(place, eye)
	var seen: Environment = eye.environment
	check(kept != null and seen != null and seen != air, "the mirror has air of its own")
	check(not seen.ssao_enabled and not seen.ssil_enabled and not seen.glow_enabled, "without the costly shading")
	check(air.ssao_enabled and air.ssil_enabled and air.glow_enabled, "which the place itself keeps")
	check(seen.sky == air.sky and seen.fog_enabled and is_equal_approx(seen.fog_density, .004), "and otherwise the same sky and haze")
	air.fog_density = .02
	air.ambient_light_energy = .37
	air.background_energy_multiplier = .5
	air.tonemap_exposure = 1.7
	air.sky = Sky.new()
	air.ssao_enabled = false
	air.ssao_enabled = true
	for i in MirrorAir.EVERY + 1: await process_frame
	check(is_equal_approx(seen.fog_density, .02) and is_equal_approx(seen.ambient_light_energy, .37) and is_equal_approx(seen.background_energy_multiplier, .5) and is_equal_approx(seen.tonemap_exposure, 1.7) and seen.sky == air.sky, "the hour's changes reach it")
	check(not seen.ssao_enabled, "and never the shading")
	var bare := Node3D.new()
	check(MirrorAir.give(bare, eye) == null and eye.environment == seen, "a place without air changes nothing")
	bare.free()
	air.fog_density = .05
	eye.environment = Environment.new()
	kept.bring_up()
	check(is_equal_approx(seen.fog_density, .02), "카메라가 교체한 환경은 갱신하지 않는다")
	eye.environment = seen
	world.environment = Environment.new()
	kept.bring_up()
	check(is_equal_approx(seen.fog_density, .02), "이전 장소의 안개가 따라오지 않는다")
	world.environment = air
	world.queue_free()
	kept.bring_up()
	check(is_equal_approx(seen.fog_density, .02), "삭제 대기 중인 환경 동기화를 멈춘다")
	await process_frame
	kept.bring_up()
	check(is_equal_approx(seen.fog_density, .02), "장소 환경이 사라져도 안전하다")
	var next_world := WorldEnvironment.new()
	next_world.environment = air
	place.add_child(next_world)
	var next_air := MirrorAir.give(place, eye)
	var next_seen := eye.environment
	place.queue_free()
	air.fog_density = .08
	next_air.bring_up()
	check(is_equal_approx(next_seen.fog_density, .05), "삭제 대기 중인 장소 동기화를 멈춘다")
	await process_frame
	print("MIRROR_AIR_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
