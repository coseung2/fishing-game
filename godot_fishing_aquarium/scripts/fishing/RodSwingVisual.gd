extends Node2D
class_name RodSwingVisual

## 낚싯대 스윙 Tween 애니메이션. Line2D로 임시 시각화.
## 오른쪽에서 왼쪽으로 휘두르는 모션 + 파워 기반 각도/속도.

signal swing_finished

var _tween: Tween

## swing angle keyframes (degrees from horizontal)
const ANGLE_START := 45.0      # 준비
const ANGLE_WINDUP := 58.0     # 더 뒤로
const ANGLE_IMPACT := -42.0    # 앞으로 휘두름
const ANGLE_FOLLOW := -58.0    # follow-through
const ANGLE_RECOVER := 8.0     # 복귀

## time keyframes (seconds) — base timing for power=0.5
const TIME_WINDUP := 0.08
const TIME_IMPACT := 0.18
const TIME_FOLLOW := 0.28
const TIME_RECOVER := 0.42

var _line: Line2D
var _rod_length := 60.0


func _ready() -> void:
	_line = Line2D.new()
	_line.name = "RodLine"
	_line.width = 3.0
	_line.default_color = Color("#5d3924")
	_line.add_point(Vector2.ZERO)
	_line.add_point(Vector2(_rod_length, 0.0))
	add_child(_line)
	visible = false


func setup_from_player(player_world: Vector2, facing_dir: Vector2) -> void:
	position = player_world
	scale.x = signf(facing_dir.x) if facing_dir.x != 0.0 else 1.0
	reset_pose()


func reset_pose() -> void:
	rotation_degrees = ANGLE_START
	_line.points[1] = Vector2(_rod_length, 0.0)


func play_swing(power: float) -> Tween:
	if _tween and _tween.is_valid():
		_tween.kill()

	var speed_factor := lerpf(0.6, 1.4, power)
	visible = true

	_tween = create_tween()

	# Phase 1: windup (pull back)
	_tween.tween_property(self, "rotation_degrees", ANGLE_WINDUP, TIME_WINDUP / speed_factor)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	# Phase 2: swing forward (fast)
	_tween.tween_property(self, "rotation_degrees", ANGLE_IMPACT, TIME_IMPACT / speed_factor)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)

	# Phase 3: follow-through
	_tween.tween_property(self, "rotation_degrees", ANGLE_FOLLOW, TIME_FOLLOW / speed_factor)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	# Phase 4: recover
	_tween.tween_property(self, "rotation_degrees", ANGLE_RECOVER, TIME_RECOVER / speed_factor)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	_tween.finished.connect(_on_swing_finished)

	return _tween


func get_tip_world_position() -> Vector2:
	var tip_offset := Vector2(_rod_length, 0.0).rotated(rotation)
	return position + tip_offset * scale.x


func set_visible_for_cast(active: bool) -> void:
	visible = active


func cancel_swing() -> void:
	## Kill any running swing tween and reset.
	if _tween and _tween.is_valid():
		_tween.kill()
	visible = false
	set_process(false)
	rotation_degrees = ANGLE_RECOVER


func _on_swing_finished() -> void:
	swing_finished.emit()
