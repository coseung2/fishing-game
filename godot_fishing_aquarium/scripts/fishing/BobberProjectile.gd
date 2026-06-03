extends Node2D
class_name BobberProjectile

## 찌 포물선 궤적. Verlet 물리 기반 (LurePhysicsModel).
## Node 의존성 없이 순수 모델로 계산 → 서버 호환 가능.

signal landed(world_pos: Vector2)

const LurePhysicsModelScript := preload("res://scripts/fishing/LurePhysicsModel.gd")

var _active := false
var _elapsed := 0.0
var _max_age := 2.2

var _from_world := Vector2.ZERO
var _to_world := Vector2.ZERO
var _physics_state: Dictionary = {}
var _emitted_landed := false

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
	_physics_state = LurePhysicsModelScript.initial_state(from_world, to_world, power, {
		"fixed_delta": 1.0 / 60.0,
		"water_y": to_world.y,
	})

	if duration > 0.0:
		_max_age = duration
	else:
		_max_age = lerpf(1.5, 2.5, power)

	_elapsed = 0.0
	_emitted_landed = false
	_active = true
	visible = true
	position = from_world
	set_process(true)


func reset() -> void:
	_active = false
	_emitted_landed = false
	_elapsed = 0.0
	_physics_state = {}
	visible = false
	set_process(false)


func is_active() -> bool:
	return _active


func _process(delta: float) -> void:
	if not _active:
		return

	_elapsed += delta
	var step_delta := minf(delta, 1.0 / 30.0)  # cap to prevent tunneling
	_physics_state = LurePhysicsModelScript.step(_physics_state, step_delta)
	position = _physics_state.get("pos", position)

	# Visual: scale grows slightly, alpha fades over flight
	var t := clampf(_elapsed / _max_age, 0.0, 1.0)
	_bobber.scale = Vector2.ONE * (1.0 + t * 0.3)
	_bobber.color.a = 1.0 - t * 0.15

	if LurePhysicsModelScript.is_landed(_physics_state) and not _emitted_landed:
		_emitted_landed = true
		_active = false
		visible = false
		set_process(false)
		var landed_pos: Variant = _physics_state.get("landed_pos", null)
		landed.emit(landed_pos if landed_pos is Vector2 else _to_world)
