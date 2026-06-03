extends Node2D
class_name BobberProjectile

## 찌 포물선 궤적. _process() 기반 수식 보간. 물리 엔진 불필요.

signal landed(world_pos: Vector2)

var _active := false
var _elapsed := 0.0
var _duration := 0.6

var _from_world := Vector2.ZERO
var _to_world := Vector2.ZERO
var _arc_height := 80.0

## bobber visual
var _bobber: ColorRect


func _ready() -> void:
	# Create a simple bobber visual
	_bobber = ColorRect.new()
	_bobber.name = "BobberVisual"
	_bobber.size = Vector2(6, 6)
	_bobber.color = Color(1, 1, 1, 0.9)
	_bobber.material = null  # no shader, gl_compat safe
	add_child(_bobber)
	visible = false


func launch(from_world: Vector2, to_world: Vector2, power: float, duration: float = -1.0) -> void:
	_from_world = from_world
	_to_world = to_world
	_arc_height = lerpf(40.0, 140.0, power)

	if duration > 0.0:
		_duration = duration
	else:
		_duration = lerpf(0.38, 0.82, power)

	_elapsed = 0.0
	_active = true
	visible = true
	position = _from_world
	set_process(true)


func reset() -> void:
	_active = false
	_elapsed = 0.0
	visible = false
	set_process(false)


func is_active() -> bool:
	return _active


func _process(delta: float) -> void:
	if not _active:
		return

	_elapsed += delta
	var t := clampf(_elapsed / _duration, 0.0, 1.0)

	# Arc position
	var linear_pos: Vector2 = _from_world.lerp(_to_world, t)
	var y_offset: float = -sin(t * PI) * _arc_height
	position = linear_pos + Vector2(0.0, y_offset)

	# Scale bobber for depth effect
	_bobber.scale = Vector2.ONE * (1.0 + t * 0.3)
	_bobber.color.a = 1.0 - t * 0.15

	if t >= 1.0:
		_active = false
		visible = false
		set_process(false)
		landed.emit(_to_world)


func _arc_position(from_world: Vector2, to_world: Vector2, t: float, arc_height: float) -> Vector2:
	var linear: Vector2 = from_world.lerp(to_world, t)
	var y_offset: float = -sin(t * PI) * arc_height
	return linear + Vector2(0.0, y_offset)
