class_name ServerFightManager
extends Node
##
# ServerFightManager — 서버 권한 낚시 전투 관리
#
# Phase 5: FightModel.update_fight_state()를 서버 틱마다 실행
# Phase 8b: Vector 상태 (rod_pos/lure_pos/fish_pos) 추가
##

const FightModelScript := preload("res://scripts/fishing/FightModel.gd")

var fights: Dictionary = {}  # peer_id -> fight_state Dictionary
var _model  # FightModelScript instance, created once in _ready


func _ready() -> void:
	_model = FightModelScript.new()


# 새 낚시 시작 (클라이언트가 캐스트했을 때 서버가 호출)
func start_fight(peer_id: int, fish_data: Dictionary, tackle_data: Dictionary) -> void:
	var state := {
		"fish": fish_data,
		"bottom_depth": tackle_data.get("bottom_depth", 3.0),
		"bait_depth": tackle_data.get("float_depth_m", 1.2),
		"distance": 120.0,
		"tension": 42.0,
		"stamina": 100.0,
		"slack": 0.0,
		"fish_side": 0.0,
		"fish_depth": 1.5,
		"rod_aim": 0.0,
		"rod_pitch": 0.0,
		"reeling": false,
		"reel_burst": 0.0,
		"time": 0.0,
		"impact": 0.0,
		"strike_window": 0.0,
		"line_strength": tackle_data.get("line_strength", 104.0),
		"line_control": tackle_data.get("line_control", 1.0),
		"hook_hold": tackle_data.get("hook_hold", 1.0),
		"rod_tier": tackle_data.get("rod_tier", 1),
		# Phase 8b: Vector state
		"rod_pos": Vector2.ZERO,
		"lure_pos": Vector2(tackle_data.get("distance", 120.0), -tackle_data.get("float_depth_m", 1.2)),
		"fish_pos": Vector2(tackle_data.get("distance", 120.0), -1.5),
		"line_vector": Vector2.ZERO,
		"tension_vector": Vector2.ZERO,
		"slack_length": 8.0,
	}
	fights[peer_id] = state
	print("[FIGHT] started for peer %s, fish=%s" % [peer_id, fish_data.get("name", "?")])


# 전투 종료 (잡기/놓침)
func end_fight(peer_id: int) -> Dictionary:
	var state: Dictionary = fights.get(peer_id, {})
	fights.erase(peer_id)
	return state


# 플레이어 입력 적용 (클라이언트에서 RPC로 수신)
func apply_input(peer_id: int, input: Dictionary) -> void:
	var state: Dictionary = fights.get(peer_id, {})
	if state.is_empty():
		return
	state["rod_aim"] = float(input.get("rod_aim", state.get("rod_aim", 0.0)))
	state["rod_pitch"] = float(input.get("rod_pitch", state.get("rod_pitch", 0.0)))
	state["reeling"] = bool(input.get("reeling", false))
	state["reel_burst"] = float(input.get("reel_burst", state.get("reel_burst", 0.0)))
	if input.has("strike") and bool(input["strike"]):
		state["strike"] = true


# 서버 틱마다 모든 전투 업데이트
func update_fights(delta: float) -> void:
	# 완료된 전투 정리 (1회 broadcast 후 제거)
	var done := PackedInt32Array()
	for pid in fights.keys():
		if fights[pid].get("_done", false):
			done.append(pid)
	for pid in done:
		fights.erase(pid)

	for pid in fights.keys():
		var state: Dictionary = fights[pid]
		var input := {
			"rod_aim": state.get("rod_aim", 0.0),
			"rod_pitch": state.get("rod_pitch", 0.0),
			"reeling": state.get("reeling", false),
			"reel_burst": state.get("reel_burst", 0.0),
			"strike": state.get("strike", false),
			"time": state.get("time", 0.0),
		}
		var data := {
			"rod_tier": state.get("rod_tier", 1),
			"line_strength": state.get("line_strength", 104.0),
			"line_control": state.get("line_control", 1.0),
			"hook_hold": state.get("hook_hold", 1.0),
			"float_depth": state.get("bait_depth", 1.2),
		}
		state["time"] = float(state.get("time", 0.0)) + delta
		state = _model.update_fight_state(state, input, data, delta)
		# strike는 1회성 — 처리 후 false
		state["strike"] = false

		# 결과 확인
		var result := String(state.get("result", ""))
		if result != "":
			print("[FIGHT] peer %d result: %s" % [pid, result])
			state["_result"] = result
			state["_done"] = true

		fights[pid] = state


# snapshot broadcast에 포함시킬 fight state 반환
func get_snapshot_data() -> Dictionary:
	if fights.is_empty():
		return {}
	var packed := {}
	for pid in fights.keys():
		var s: Dictionary = fights[pid]
		# HUD 표시에 필요한 최소 fight state만 전송
		packed[str(pid)] = {
			"active": true,
			"tension": s.get("tension", 0.0),
			"distance": s.get("distance", 0.0),
			"stamina": s.get("stamina", 0.0),
			"slack": s.get("slack", 0.0),
			"fish_side": s.get("fish_side", 0.0),
			"fish_depth": s.get("fish_depth", 0.0),
			"bottom_depth": s.get("bottom_depth", 3.0),
			"impact": s.get("impact", 0.0),
			"strike_window": s.get("strike_window", 0.0),
			"line_strength": s.get("line_strength", 104.0),
			"rod_tier": s.get("rod_tier", 1),
			"result": s.get("result", ""),
			"done": s.get("_done", false),
			"fish": s.get("fish", {}),
			# Phase 8b: Vector fields (클라이언트 렌더링용)
			"rod_pos": s.get("rod_pos", Vector2.ZERO),
			"lure_pos": s.get("lure_pos", Vector2.ZERO),
			"fish_pos": s.get("fish_pos", Vector2.ZERO),
			"line_vector": s.get("line_vector", Vector2.ZERO),
			"tension_vector": s.get("tension_vector", Vector2.ZERO),
		}
	return packed
