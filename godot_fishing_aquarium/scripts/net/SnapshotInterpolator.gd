class_name SnapshotInterpolator
extends RefCounted

const GameStateScript := preload("res://scripts/shared/GameState.gd")

var remote_players: Dictionary = {} # peer_id -> {from, to, state, t}

func apply_snapshot(snapshot: Dictionary) -> void:
	for key in snapshot.keys():
		var data: Dictionary = snapshot[key]
		var player := GameStateScript.remote_player_from_snapshot(int(key), data)
		var peer_id: int = player.get("peer_id", 0)
		var current: Dictionary = remote_players.get(peer_id, {})
		remote_players[peer_id] = {
			"from": current.get("to", player.get("pos", Vector2.ZERO)),
			"to": player.get("pos", Vector2.ZERO),
			"state": player,
			"t": 0.0,
		}

func update(delta: float) -> void:
	var rate := 10.0
	for peer_key in remote_players.keys():
		var item: Dictionary = remote_players[peer_key]
		item["t"] = min(1.0, float(item.get("t", 0.0)) + delta * rate)

func get_render_pos(peer_id: int) -> Vector2:
	var item: Dictionary = remote_players.get(peer_id, {})
	if item.is_empty():
		return Vector2.ZERO
	var from_val: Variant = item.get("from", Vector2.ZERO)
	var to_val: Variant = item.get("to", Vector2.ZERO)
	var t_val: float = float(item.get("t", 1.0))
	return Vector2(from_val).lerp(Vector2(to_val), t_val)

func get_all_players() -> Dictionary:
	return remote_players.duplicate()
