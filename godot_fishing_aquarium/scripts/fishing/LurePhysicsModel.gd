class_name LurePhysicsModel
extends RefCounted

## Verlet 적분 기반 루어/찌 발사체 물리 모델.
## Node 의존성 없음 → 클라/서버 공용. 단독 deterministic.
##
## 공중: 무항력 완전 포물선 (예측 가능)
## 착수: 속도 감쇠 → 임계값 이하 → landed 판정

const GRAVITY := Vector2(0.0, 980.0)
const WATER_DRAG := 0.5
const LAND_SPEED_THRESHOLD := 30.0  # px/s 이하 → landed


static func initial_state(from_world: Vector2, to_world: Vector2, power: float, opts: Dictionary = {}) -> Dictionary:
	## 초기 상태 생성. Verlet은 pos + prev_pos 쌍으로 velocity를 암시.
	var vel := _launch_velocity(from_world, to_world, power)
	var dt := float(opts.get("fixed_delta", 1.0 / 60.0))
	return {
		"pos": from_world,
		"prev_pos": from_world - vel * dt,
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
	var prev: Vector2 = state["prev_pos"]
	var vel := pos - prev          # velocity * delta (암시적 속도 × 시간)

	# ── 다음 위치 계산 ──
	var next_pos: Vector2
	if state["in_water"]:
		# 물속: 점성 감쇠
		next_pos = pos + vel * WATER_DRAG
	else:
		# 공중: 무항력 완전 포물선
		next_pos = pos + vel + GRAVITY * (delta * delta)

	# ── 착수 감지 (공중 → 물 전환) ──
	if not state["in_water"] and next_pos.y >= state["water_y"]:
		state["in_water"] = true
		next_pos.y = state["water_y"]
		vel *= 0.3  # 착수 충격 감쇠

	# ── 상태 갱신 ──
	state["prev_pos"] = pos
	state["pos"] = next_pos
	state["age"] += delta

	# ── Landed 판정 ──
	if state["in_water"]:
		# 실제 속도 = vel / delta; 비교는 vel.length() vs threshold * delta
		if vel.length() <= LAND_SPEED_THRESHOLD * delta:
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
	var vy := -lerpf(186.0, 540.0, power)  # 음수 = 위쪽
	return Vector2(vx, vy)
