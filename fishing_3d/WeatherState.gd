extends RefCounted
## Pure and deterministic. No clocks, random state, resources, input, or persistence.
const Presets := preload("res://WeatherPresets.gd")
const BLEND_SECONDS := 3.0
const MAX_STEP_SECONDS := 0.10

var _target: int = Presets.Id.CLEAR
var _weights := Presets.CLEAR_WEIGHTS
var _start := Presets.CLEAR_WEIGHTS
var _goal := Presets.CLEAR_WEIGHTS
var _elapsed := BLEND_SECONDS

func target() -> int:
	return _target

func weights() -> Vector3:
	return _weights

func cycle() -> int:
	select((_target + 1) % Presets.COUNT)
	return _target

func select(id: int) -> bool:
	if id < 0 or id >= Presets.COUNT or id == _target:
		return false
	_start = _weights
	_target = id
	_goal = Presets.goal(id)
	_elapsed = BLEND_SECONDS if _start == _goal else 0.0
	return true

func reset() -> void:
	_target = Presets.Id.CLEAR
	_weights = Presets.CLEAR_WEIGHTS
	_start = _weights
	_goal = _weights
	_elapsed = BLEND_SECONDS

func advance(delta: float) -> bool:
	if _elapsed >= BLEND_SECONDS or not is_finite(delta) or delta <= 0.0:
		return false
	var previous := _weights
	# A long suspended browser frame must not abruptly complete a transition.
	_elapsed = minf(BLEND_SECONDS, _elapsed + minf(delta, MAX_STEP_SECONDS))
	if _elapsed >= BLEND_SECONDS - 0.000001:
		_elapsed = BLEND_SECONDS
		_weights = _goal  # Exact, not "nearly clear."
	else:
		var t := _elapsed / BLEND_SECONDS
		_weights = _start.lerp(_goal, t * t * (3.0 - 2.0 * t))
	return _weights != previous
