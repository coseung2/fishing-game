class_name LurePhysicsModel
extends RefCounted

## Velocity-Verlet 루어/찌 모델. 프레임 간격과 무관하게 같은 궤적을 따른다.
## Node 의존성 없음 → 클라/서버 공용. 단독 deterministic.
##
## 공중: 무항력 완전 포물선 (예측 가능)
## 착수: 속도 감쇠 → 임계값 이하 → landed 판정

const GRAVITY := Vector2(0.0, 980.0)
const WATER_DRAG := 0.5
const LAND_SPEED_THRESHOLD := 30.0  # px/s 이하 → landed


static func initial_state(from_world: Vector2, to_world: Vector2, power: float, opts: Dictionary = {}) -> Dictionary:
	## 초기 위치와 실제 초당 속도. prev_pos는 궤적 시각화를 위해 유지한다.
	var vel := _launch_velocity(from_world, to_world, power)
	var dt := float(opts.get("fixed_delta", 1.0 / 60.0))
	return {
		"pos": from_world,
		"prev_pos": from_world - vel * dt,
		"velocity": vel,
		"target": to_world,
		"landed": false,
		"landed_pos": Vector2.ZERO,
		"age": 0.0,
		"water_y": float(opts.get("water_y", to_world.y)),
		"in_water": false,
	}


static func step(state: Dictionary, delta: float, opts: Dictionary = {}) -> Dictionary:
	## Verlet 1스텝 진행. state를 직접 변경 (copy 불필요 — 호출자가 clone).
	var pos: Vector2 = state["pos"]
	var vel: Vector2 = state["velocity"]

	# ── 다음 위치 계산 ──
	var next_pos: Vector2
	if state["in_water"]:
		# 물속: 점성 감쇠
		var decay := pow(WATER_DRAG, delta * 60.0)
		next_pos = pos + vel * ((1.0 - decay) / (-log(WATER_DRAG) * 60.0))
		vel *= decay
	else:
		# 공중: 무항력 완전 포물선
		next_pos = pos + vel * delta + GRAVITY * (0.5 * delta * delta)
		vel += GRAVITY * delta

	# ── 착수 감지 (공중 → 물 전환) ──
	if not state["in_water"] and next_pos.y >= state["water_y"]:
		state["in_water"] = true
		next_pos.y = state["water_y"]
		vel *= 0.3  # 착수 충격 감쇠
		vel.y = 0.0

	# ── 상태 갱신 ──
	state["prev_pos"] = pos
	state["pos"] = next_pos
	state["velocity"] = vel
	state["age"] += delta

	# ── Landed 판정 ──
	if state["in_water"]:
		# velocity는 px/s 단위다.
		if vel.length() <= LAND_SPEED_THRESHOLD:
			state["landed"] = true
			state["landed_pos"] = next_pos

	# 타임아웃 fallback
	var max_age := float(opts.get("max_age", 3.0))
	if state["age"] >= max_age:
		state["landed"] = true
		state["landed_pos"] = next_pos

	return state


static func is_landed(state: Dictionary) -> bool:
	return bool(state.get("landed", false))


static func _launch_velocity(from: Vector2, to: Vector2, power: float) -> Vector2:
	## 초기 속도 계산. power(0~1)에 따라 포물선 높이/거리 조절.
	var dx := to.x - from.x
	var flight_time := lerpf(0.38, 1.1, power)
	var vx := dx / flight_time if flight_time > 0.0 else 0.0
	var vy := (to.y - from.y - 0.5 * GRAVITY.y * flight_time * flight_time) / flight_time
	return Vector2(vx, vy)
