class_name ServerWorld
extends Node

const GameStateScript := preload("res://scripts/shared/GameState.gd")
const NetworkConfigScript := preload("res://scripts/net/NetworkConfig.gd")

var players: Dictionary = {} # peer_id -> Dictionary (GameState server defaults)
var tick_accum := 0.0
var snapshot_accum := 0.0

# Phase 4: DedicatedServer가 설정 — snapshot에 핫스팟 데이터 포함
var hotspot_data_provider: Callable = Callable()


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

# --- 스냅샷 브로드캐스트 ---

func _server_tick(delta: float) -> void:
	snapshot_accum += delta
	if snapshot_accum >= 1.0 / NetworkConfigScript.SNAPSHOT_RATE:
		snapshot_accum = 0.0
		_broadcast_snapshot()

func _broadcast_snapshot() -> void:
	var packed := {}
	for pid in players.keys():
		packed[str(pid)] = GameStateScript.server_to_wire(players[pid])
	# Phase 4: 핫스팟 데이터를 snapshot에 포함
	if hotspot_data_provider.is_valid():
		var hs := hotspot_data_provider.call()
		if not hs.is_empty():
			packed["_hotspots"] = hs
	rpc("receive_world_snapshot", packed)

# 서버 stub
@rpc("authority", "unreliable")
func receive_world_snapshot(_snapshot: Dictionary) -> void:
	pass
