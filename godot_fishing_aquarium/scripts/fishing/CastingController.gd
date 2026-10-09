extends Node
class_name CastingController

## 캐스팅 연출 총괄 컨트롤러.
## 차징 → 파워계산 → 스윙 → 찌발사 → 입수 → 완료 시그널.

enum State { IDLE, CHARGING, CASTING_SEQUENCE }

signal charge_started(context: Dictionary)
signal power_changed(power: float)
signal charge_cancelled(reason: String)
signal cast_released(power: float, target_screen: Vector2, target_world: Vector2)
signal swing_started(power: float)
signal bobber_launched(power: float, from_world: Vector2, to_world: Vector2)
signal bobber_landed(power: float, water_world: Vector2, cast_distance: float)
signal cast_sequence_finished(result: Dictionary)

# ─── dependencies ───
var rod_visual: Node2D
var bobber_projectile: Node2D
var splash_effect: Node2D
var power_gauge

# ─── state ───
var state: int = State.IDLE
var charging := false
var casting_sequence_active := false
var charge_time := 0.0
var power_val := 0.0
var power_dir := 1.0

var current_context: Dictionary = {}
var player_world := Vector2.ZERO
var target_screen := Vector2.ZERO
var target_world := Vector2.ZERO
var cast_distance := 0.0
var screen_space_cast := false

# ─── timers ───
var _seq_timer: Timer       # sequence step timer
var _bo_timer: Timer         # bobber landing safety timeout (fallback)
var _seq_step := 0

# ─── constants ───
const MIN_RELEASE_POWER := 0.12
const CHARGE_SPEED := 0.95
const MIN_CAST_DISTANCE := 6.0
const BOBBER_LAUNCH_DELAY := 0.12
const POST_SPLASH_DELAY := 0.25
const BOBBER_TIMEOUT := 3.0


func _ready() -> void:
	_seq_timer = Timer.new()
	_seq_timer.name = "SeqTimer"
	_seq_timer.one_shot = true
	_seq_timer.timeout.connect(_on_seq_timeout)
	add_child(_seq_timer)

	_bo_timer = Timer.new()
	_bo_timer.name = "BobberTimeout"
	_bo_timer.one_shot = true
	_bo_timer.timeout.connect(_on_bobber_timeout)
	add_child(_bo_timer)


func setup(
	p_rod_visual: Node2D,
	p_bobber_projectile: Node2D,
	p_splash_effect: Node2D,
	p_power_gauge
) -> void:
	rod_visual = p_rod_visual
	bobber_projectile = p_bobber_projectile
	splash_effect = p_splash_effect
	power_gauge = p_power_gauge


func begin_charge(context: Dictionary, p_player_world: Vector2, screen_pos: Vector2) -> bool:
	if state != State.IDLE:
		return false
	state = State.CHARGING
	charging = true
	casting_sequence_active = false
	charge_time = 0.0
	power_val = 0.0
	power_dir = 1.0
	current_context = context
	player_world = p_player_world
	target_screen = screen_pos
	if power_gauge != null:
		power_gauge.show_for_charge(screen_pos)
	charge_started.emit(context)
	return true


func update_charge(delta: float) -> void:
	if state != State.CHARGING or not charging:
		return
	charge_time += delta
	power_val += power_dir * delta * CHARGE_SPEED
	if power_val >= 1.0:
		power_val = 1.0
		power_dir = -1.0
	elif power_val <= 0.0:
		power_val = 0.0
		power_dir = 1.0
	if power_gauge != null:
		power_gauge.set_power(power_val)
	power_changed.emit(power_val)


func release_charge(screen_pos: Vector2) -> void:
	if state != State.CHARGING or not charging:
		return
	charging = false
	target_screen = screen_pos
	power_val = clampf(power_val, 0.0, 1.0)
	if power_val < MIN_RELEASE_POWER:
		cancel_charge("power_too_low")
		return
	state = State.CASTING_SEQUENCE
	casting_sequence_active = true
	if power_gauge != null:
		power_gauge.hide_gauge()
	target_world = compute_target_world(current_context, screen_pos, power_val)
	cast_distance = compute_cast_distance(current_context, screen_pos, power_val)
	cast_released.emit(power_val, screen_pos, target_world)
	_start_cast_sequence()


func cancel_charge(reason: String = "") -> void:
	charging = false
	casting_sequence_active = false
	state = State.IDLE
	power_val = 0.0
	current_context = {}
	if power_gauge != null:
		power_gauge.hide_gauge()
	if bobber_projectile != null:
		if bobber_projectile.call("is_active"):
			bobber_projectile.call("reset")
		if bobber_projectile.is_connected("landed", _on_bobber_landed):
			bobber_projectile.disconnect("landed", _on_bobber_landed)
	if rod_visual != null:
		rod_visual.call("cancel_swing")
	if splash_effect != null and splash_effect.is_playing():
		splash_effect.clear()
	_seq_timer.stop()
	_bo_timer.stop()
	charge_cancelled.emit(reason)


func is_charging() -> bool:
	return charging

func is_casting_sequence_active() -> bool:
	return casting_sequence_active

func get_power() -> float:
	return power_val


func compute_cast_distance(context: Dictionary, _ts: Vector2, p_power: float) -> float:
	var max_dist := 50.0
	if context.has("dock"):
		var dock: Rect2 = context["dock"]
		max_dist = maxf(30.0, dock.size.x * 0.5)
	var eased := 1.0 - (1.0 - p_power) * (1.0 - p_power)
	return clampf(lerpf(MIN_CAST_DISTANCE, max_dist, eased), MIN_CAST_DISTANCE, max_dist)


func compute_target_world(context: Dictionary, _ts: Vector2, _pp: float) -> Vector2:
	if screen_space_cast:
		var viewport := get_viewport().get_visible_rect().size
		return Vector2(clampf(_ts.x, viewport.x * 0.18, viewport.x * 0.78), clampf(_ts.y, viewport.y * 0.45, viewport.y * 0.67))
	if context.has("pos"):
		return context["pos"] as Vector2
	if context.has("dock"):
		var dock: Rect2 = context["dock"]
		return dock.position + dock.size * Vector2(0.5, 0.0)
	return Vector2.ZERO


func _start_cast_sequence() -> void:
	_seq_step = 0
	# Position rod visual at player world position
	if rod_visual != null:
		rod_visual.position = player_world
		rod_visual.rotation_degrees = 45.0  # reset to start angle
		rod_visual.set_visible_for_cast(true)
		rod_visual.play_swing(power_val)
	swing_started.emit(power_val)
	# Schedule bobber launch
	_seq_timer.wait_time = BOBBER_LAUNCH_DELAY
	_seq_timer.start()


func _on_seq_timeout() -> void:
	if not casting_sequence_active:
		return
	match _seq_step:
		0:
			_launch_bobber()
		1:
			pass  # handled by landing
		99:
			_finish_sequence()


func _launch_bobber() -> void:
	var from_world: Vector2 = player_world
	if rod_visual != null and not screen_space_cast:
		var tip: Vector2 = rod_visual.get_tip_world_position()
		if tip != Vector2.ZERO:
			from_world = tip
	if bobber_projectile != null:
		bobber_projectile.call("launch", from_world, target_world, power_val)
		bobber_projectile.connect("landed", _on_bobber_landed)
		# Safety timeout: if bobber never lands, force completion
		_bo_timer.wait_time = BOBBER_TIMEOUT
		_bo_timer.start()
	else:
		# No bobber visual — skip to finish
		_finish_sequence_after_delay()
		return
	bobber_launched.emit(power_val, from_world, target_world)
	_seq_step = 1


func _on_bobber_timeout() -> void:
	# Bobber never landed — force finish
	if not casting_sequence_active:
		return
	if bobber_projectile != null:
		if bobber_projectile.is_connected("landed", _on_bobber_landed):
			bobber_projectile.disconnect("landed", _on_bobber_landed)
		bobber_projectile.call("reset")
	_finish_sequence_after_delay()


func _on_bobber_landed(water_world: Vector2) -> void:
	if not casting_sequence_active:
		return
	_bo_timer.stop()
	if bobber_projectile != null and bobber_projectile.is_connected("landed", _on_bobber_landed):
		bobber_projectile.disconnect("landed", _on_bobber_landed)
	bobber_landed.emit(power_val, water_world, cast_distance)
	if splash_effect != null:
		splash_effect.play_at(water_world, power_val)
	if rod_visual != null:
		rod_visual.visible = false
	# Finish after delay
	_seq_step = 99
	_seq_timer.wait_time = POST_SPLASH_DELAY
	_seq_timer.start()


func _finish_sequence_after_delay() -> void:
	# Skip to finish after short delay (used as bobber fallback)
	_seq_step = 99
	_seq_timer.wait_time = 0.15
	_seq_timer.start()


func _finish_sequence() -> void:
	casting_sequence_active = false
	state = State.IDLE
	var result := {
		"context": current_context,
		"power": power_val,
		"target_screen": target_screen,
		"target_world": target_world,
		"cast_distance": cast_distance,
	}
	cast_sequence_finished.emit(result)
