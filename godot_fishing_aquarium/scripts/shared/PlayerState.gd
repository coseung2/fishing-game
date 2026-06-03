class_name PlayerState
extends RefCounted

static func make(peer_id: int) -> Dictionary:
	return {
		"peer_id": peer_id,
		"display_name": "Angler_%d" % peer_id,
		"region_key": "base",
		"pos": Vector2(260.0, 420.0),
		"move_dir": Vector2.DOWN,
		"is_moving": false,
		"phase": "idle",
		"updated_at_ms": 0,
	}

static func to_wire(state: Dictionary) -> Dictionary:
	return {
		"peer_id": int(state.get("peer_id", 0)),
		"display_name": String(state.get("display_name", "")),
		"region_key": String(state.get("region_key", "base")),
		"pos": _vec2_to_arr(state.get("pos", Vector2.ZERO)),
		"move_dir": _vec2_to_arr(state.get("move_dir", Vector2.DOWN)),
		"is_moving": bool(state.get("is_moving", false)),
		"phase": String(state.get("phase", "idle")),
		"updated_at_ms": int(state.get("updated_at_ms", 0)),
	}

static func from_wire(data: Dictionary) -> Dictionary:
	return {
		"peer_id": int(data.get("peer_id", 0)),
		"display_name": String(data.get("display_name", "")),
		"region_key": String(data.get("region_key", "base")),
		"pos": _arr_to_vec2(data.get("pos", [0, 0])),
		"move_dir": _arr_to_vec2(data.get("move_dir", [0, 1])),
		"is_moving": bool(data.get("is_moving", false)),
		"phase": String(data.get("phase", "idle")),
		"updated_at_ms": int(data.get("updated_at_ms", 0)),
	}

static func _vec2_to_arr(v: Variant) -> Array:
	if v is Vector2:
		return [v.x, v.y]
	return [0.0, 0.0]

static func _arr_to_vec2(v: Variant) -> Vector2:
	if v is Array and v.size() >= 2:
		return Vector2(float(v[0]), float(v[1]))
	return Vector2.ZERO
