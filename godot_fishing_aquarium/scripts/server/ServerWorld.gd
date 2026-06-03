class_name ServerWorld
extends Node

const GameStateScript := preload("res://scripts/shared/GameState.gd")
const NetworkConfigScript := preload("res://scripts/net/NetworkConfig.gd")

var players: Dictionary = {} # peer_id -> Dictionary (GameState server defaults)
var tick_accum := 0.0
var snapshot_accum := 0.0

# Phase 4: DedicatedServer가 설정 — snapshot에 핫스팟 데이터 포함
var hotspot_data_provider: Callable = Callable()

# Phase 6: HotspotManager 직접 참조 (Interest Area 계산용)
var hotspot_manager  # HotspotManager

# Phase 5: DedicatedServer가 설정 — 서버 권위 전투
var fight_manager  # ServerFightManager


func _process(delta: float) -> void:
	tick_accum += delta
	var step := 1.0 / NetworkConfigScript.SERVER_TICK_RATE
	while tick_accum >= step:
		tick_accum -= step
		_server_tick(step)

func spawn_player(peer_id: int) -> void:
	players[peer_id] = GameStateScript.server_defaults(peer_id)
	print("[WORLD] spawned player %s" % peer_id)
	rpc_id(peer_id, "world_ready", {"your_peer_id": peer_id, "region_key": "base"})

func despawn_player(peer_id: int) -> void:
	players.erase(peer_id)
	print("[WORLD] despawned player %s" % peer_id)

func get_player_state(peer_id: int) -> Dictionary:
	return players.get(peer_id, {})

# --- 입력 RPC ---

@rpc("any_peer", "unreliable")
func submit_input(command: Dictionary) -> void:
	var peer_id := multiplayer.get_remote_sender_id()
	if not players.has(peer_id):
		return
	var state: Dictionary = players[peer_id]
	var step := 1.0 / NetworkConfigScript.SERVER_TICK_RATE
	GameStateScript.server_apply_input(state, command, step)

	# Phase 5: 전투 입력 전달
	if fight_manager != null and command.has("fight"):
		fight_manager.apply_input(peer_id, command["fight"])

# --- 스냅샷 브로드캐스트 ---

func _server_tick(delta: float) -> void:
	# Phase 5: 서버 권위 전투 상태 업데이트
	if fight_manager != null:
		fight_manager.update_fights(delta)

	snapshot_accum += delta
	if snapshot_accum >= 1.0 / NetworkConfigScript.SNAPSHOT_RATE:
		snapshot_accum = 0.0
		_broadcast_snapshot()

func _broadcast_snapshot() -> void:
	var packed := {}
	var player_positions: Array = []
	for pid in players.keys():
		var st: Dictionary = players[pid]
		packed[str(pid)] = GameStateScript.server_to_wire(st)
		if st.has("pos") and st["pos"] is Vector2:
			player_positions.append(st["pos"])
	# Phase 4: 핫스팟 데이터를 snapshot에 포함
	if hotspot_data_provider.is_valid():
		var hs: Variant = hotspot_data_provider.call()
		if not hs.is_empty():
			packed["_hotspots"] = hs
	# Phase 6: Interest Area — 각 활성 hotspot의 zone 내 플레이어 수
	if hotspot_manager != null:
		var interest: Variant = hotspot_manager.get_interest_areas(player_positions)
		if not interest.is_empty():
			packed["_interest"] = interest
	# Phase 5: 전투 상태를 snapshot에 포함
	if fight_manager != null:
		var fight_data: Variant = fight_manager.get_snapshot_data()
		if not fight_data.is_empty():
			packed["_fight"] = fight_data
	rpc("receive_world_snapshot", packed)

# 서버 stub
@rpc("authority", "unreliable")
func receive_world_snapshot(_snapshot: Dictionary) -> void:
	pass
