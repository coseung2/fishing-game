class_name AquariumSwimAI
extends RefCounted
##
# AquariumSwimAI — 수족관 내 물고기 수영 AI.
# 패턴: linear(직선+랜덤목표), circle(원형), zigzag(지그재그), school(다른 물고기 추종)
# AquariumFish3D가 매 _process에서 step() 호출.
##

const AquariumDataRef := preload("res://scripts/data/AquariumData.gd")

enum Pattern { LINEAR, CIRCLE, ZIGZAG, SCHOOL }

const PATTERN_WEIGHTS := {
	Pattern.LINEAR: 0.5,
	Pattern.CIRCLE: 0.2,
	Pattern.ZIGZAG: 0.15,
	Pattern.SCHOOL: 0.15,
}

var pattern: int = Pattern.LINEAR
var speed: float = 0.4            # m/s
var bounds_min: Vector3 = Vector3.ZERO
var bounds_max: Vector3 = Vector3.ZERO

# linear state
var _target: Vector3 = Vector3.ZERO
var _replan_accum: float = 0.0
var _replan_interval: float = 4.0

# circle state
var _center: Vector3 = Vector3.ZERO
var _radius: float = 1.0
var _angle: float = 0.0
var _angular_speed: float = 0.8   # rad/s

# zigzag state
var _zig_axis_x: float = 0.0
var _zig_amp: float = 0.2
var _zig_freq: float = 1.5
var _zig_progress: float = 0.0
var _zig_start: Vector3 = Vector3.ZERO
var _zig_end: Vector3 = Vector3.ZERO

# school state
var _leader_pos: Vector3 = Vector3.ZERO
var _school_offset: Vector3 = Vector3.ZERO

# school lookup
var _leader_provider: Callable = Callable()
var _rng: RandomNumberGenerator = null


func _init() -> void:
	_rng = RandomNumberGenerator.new()
	_rng.randomize()


func set_bounds(mn: Vector3, mx: Vector3) -> void:
	bounds_min = mn
	bounds_max = mx


func set_leader_provider(fn: Callable) -> void:
	_leader_provider = fn


func pick_pattern(weights: Dictionary = {}) -> void:
	var w: Dictionary = weights if not weights.is_empty() else PATTERN_WEIGHTS
	var total: float = 0.0
	for k in w.keys():
		total += float(w[k])
	var roll: float = _rng.randf() * total
	var acc: float = 0.0
	for k in w.keys():
		acc += float(w[k])
		if roll <= acc:
			pattern = int(k)
			_init_pattern()
			return
	pattern = Pattern.LINEAR
	_init_pattern()


func _init_pattern() -> void:
	match pattern:
		Pattern.LINEAR:
			_pick_new_linear_target()
			_replan_accum = 0.0
			_replan_interval = _rng.randf_range(2.5, 5.0)
		Pattern.CIRCLE:
			_center = _random_in_bounds()
			_radius = _rng.randf_range(0.3, 0.9)
			_angle = _rng.randf() * TAU
			_angular_speed = _rng.randf_range(0.4, 1.2) * (1.0 if _rng.randf() > 0.5 else -1.0)
		Pattern.ZIGZAG:
			_zig_start = _random_in_bounds()
			_zig_end = _random_in_bounds()
			_zig_amp = _rng.randf_range(0.15, 0.35)
			_zig_freq = _rng.randf_range(1.0, 2.5)
			_zig_progress = 0.0
			_zig_axis_x = atan2(_zig_end.z - _zig_start.z, _zig_end.x - _zig_start.x)
		Pattern.SCHOOL:
			if _leader_provider.is_valid():
				var leader: Node3D = _leader_provider.call()
				if leader != null:
					_leader_pos = leader.global_position
			_school_offset = Vector3(
				_rng.randf_range(-0.5, 0.5),
				_rng.randf_range(-0.2, 0.2),
				_rng.randf_range(-0.5, 0.5)
			)


func step(current_pos: Vector3, delta: float) -> Dictionary:
	# returns: { "pos": Vector3, "flip_h": bool, "still_in_bounds": bool }
	match pattern:
		Pattern.LINEAR:
			return _step_linear(current_pos, delta)
		Pattern.CIRCLE:
			return _step_circle(current_pos, delta)
		Pattern.ZIGZAG:
			return _step_zigzag(current_pos, delta)
		Pattern.SCHOOL:
			return _step_school(current_pos, delta)
	_:
		return {"pos": current_pos, "flip_h": false, "still_in_bounds": true}


func _step_linear(current_pos: Vector3, delta: float) -> Dictionary:
	_replan_accum += delta
	var to_target: Vector3 = _target - current_pos
	var dist: float = to_target.length()
	if dist < 0.05 or _replan_accum > _replan_interval:
		_pick_new_linear_target()
		to_target = _target - current_pos
		dist = to_target.length()
		_replan_accum = 0.0
	_replan_accum = 0.0 if dist < 0.05 else _replan_accum
	var dir: Vector3 = to_target / max(dist, 0.001)
	var step_len: float = minf(speed * delta, dist)
	var new_pos: Vector3 = current_pos + dir * step_len
	var flip: bool = dir.x < 0.0
	return {"pos": new_pos, "flip_h": flip, "still_in_bounds": true}


func _step_circle(current_pos: Vector3, delta: float) -> Dictionary:
	_angle += _angular_speed * delta
	var desired: Vector3 = _center + Vector3(cos(_angle) * _radius,
		0.0, sin(_angle) * _radius)
	# 부드러운 추종
	var to_desired: Vector3 = desired - current_pos
	var step_len: float = minf(speed * delta, to_desired.length())
	var dir: Vector3 = to_desired.normalized() if to_desired.length() > 0.001 else Vector3.ZERO
	var new_pos: Vector3 = current_pos + dir * step_len
	var flip: bool = dir.x < 0.0
	return {"pos": new_pos, "flip_h": flip, "still_in_bounds": true}


func _step_zigzag(current_pos: Vector3, delta: float) -> Dictionary:
	_zig_progress += speed * delta / max(bounds_max.distance_to(bounds_min), 0.5)
	if _zig_progress >= 1.0:
		_init_pattern()
		return {"pos": current_pos, "flip_h": false, "still_in_bounds": true}
	var base: Vector3 = _zig_start.lerp(_zig_end, _zig_progress)
	var lateral: Vector3 = Vector3(cos(_zig_axis_x + PI * 0.5), 0.0, sin(_zig_axis_x + PI * 0.5))
	var offset: Vector3 = lateral * sin(_zig_progress * _zig_freq * TAU) * _zig_amp
	var new_pos: Vector3 = base + offset
	var dir_to_end: Vector3 = (_zig_end - _zig_start).normalized()
	var flip: bool = dir_to_end.x < 0.0
	return {"pos": new_pos, "flip_h": flip, "still_in_bounds": true}


func _step_school(current_pos: Vector3, delta: float) -> Dictionary:
	if _leader_provider.is_valid():
		var leader: Node3D = _leader_provider.call()
		if leader != null and is_instance_valid(leader):
			_leader_pos = leader.global_position
	var desired: Vector3 = _leader_pos + _school_offset
	var to_desired: Vector3 = desired - current_pos
	var step_len: float = minf(speed * delta, to_desired.length())
	var dir: Vector3 = to_desired.normalized() if to_desired.length() > 0.001 else Vector3.ZERO
	var new_pos: Vector3 = current_pos + dir * step_len
	var flip: bool = dir.x < 0.0
	return {"pos": new_pos, "flip_h": flip, "still_in_bounds": true}


func _pick_new_linear_target() -> void:
	_target = _random_in_bounds()


func _random_in_bounds() -> Vector3:
	var x: float = _rng.randf_range(bounds_min.x + 0.1, bounds_max.x - 0.1)
	var y: float = _rng.randf_range(bounds_min.y + 0.1, bounds_max.y - 0.1)
	var z: float = _rng.randf_range(bounds_min.z + 0.1, bounds_max.z - 0.1)
	return Vector3(x, y, z)


func randomize_pattern_with(weights: Dictionary) -> void:
	pick_pattern(weights)
