extends Node2D
class_name WaterSplashEffect

## 찌 입수 시 파문/물방울 효과. Node2D 커스텀 draw, gl_compatibility 호환.

var _playing := false
var _elapsed := 0.0
var _duration := 0.6
var _strength := 1.0
var _center := Vector2.ZERO

## ripple data
var _max_radius := 24.0
var _max_alpha := 0.8
var _ripple_width := 2.0

## droplet data
var _droplets: Array[Dictionary] = []


func play_at(world_pos: Vector2, strength: float = 1.0) -> void:
	_center = world_pos
	_strength = clampf(strength, 0.3, 1.5)
	_elapsed = 0.0
	_duration = lerpf(0.35, 0.6, strength)
	_max_radius = lerpf(12.0, 36.0, strength)
	_max_alpha = lerpf(0.5, 0.9, strength)
	_ripple_width = lerpf(1.5, 3.0, strength)
	_playing = true

	# Generate droplets: 3~5 small dots spray upward
	_droplets = []
	var droplet_count := randi_range(3, 5)
	for i in droplet_count:
		_droplets.append({
			"offset": Vector2(
				randf_range(-12.0, 12.0) * strength,
				randf_range(-6.0, 0.0)
			),
			"target_offset": Vector2(
				randf_range(-18.0, 18.0) * strength,
				randf_range(-24.0, -8.0) * strength
			),
			"radius": randf_range(1.5, 4.0) * strength,
			"phase_offset": randf_range(0.0, 0.15),
		})
	set_process(true)


func clear() -> void:
	_playing = false
	_droplets = []
	queue_redraw()
	set_process(false)


func is_playing() -> bool:
	return _playing


func _process(delta: float) -> void:
	if not _playing:
		return
	_elapsed += delta
	if _elapsed >= _duration:
		clear()
		return
	queue_redraw()


func _draw() -> void:
	if not _playing:
		return

	var t := clampf(_elapsed / _duration, 0.0, 1.0)

	# Ripple rings: expanding circle that fades
	var ripple_radius: float = _max_radius * t
	var ripple_alpha: float = _max_alpha * (1.0 - t)
	for r in 2:
		var radius_offset: float = ripple_radius + r * _ripple_width * 0.5
		var alpha: float = ripple_alpha * (1.0 - r * 0.3)
		draw_arc(
			_center,
			radius_offset,
			0.0, TAU, 24,
			Color(1, 1, 1, alpha),
			_ripple_width * (1.0 - r * 0.2),
			true
		)

	# Droplets: small circles that move upward and fade
	for d in _droplets:
		var dt := clampf((t - d.phase_offset) / (1.0 - d.phase_offset), 0.0, 1.0)
		if dt <= 0.0 or dt >= 1.0:
			continue
		var pos: Vector2 = _center + d.offset.lerp(d.target_offset, dt * dt)
		var droplet_alpha: float = 1.0 - dt
		var droplet_radius: float = d.radius * (1.0 - dt * 0.5)
		draw_circle(pos, droplet_radius, Color(1, 1, 1, droplet_alpha * 0.7))
