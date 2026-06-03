class_name FightVectorPacker
extends RefCounted

## Vector2 직렬화 유틸.
## Godot native RPC에서는 Vector2가 직접 전송되지만,
## JSON/HTTP (Supabase REST 등)에서는 {x, y} dict로 풀어야 함.

static func pack_vec2(v: Vector2) -> Dictionary:
	return {"x": v.x, "y": v.y}


static func unpack_vec2(d: Variant, fallback: Vector2 = Vector2.ZERO) -> Vector2:
	if d is Vector2:
		return d
	if d is Dictionary:
		return Vector2(float(d.get("x", fallback.x)), float(d.get("y", fallback.y)))
	return fallback


static func pack_fight_vector_snapshot(state: Dictionary) -> Dictionary:
	## 전투 state dict의 모든 Vector2 값을 {x,y}로 재귀 변환.
	## 네트워크 전송 전에 호출.
	var packed := {}
	for key in state.keys():
		var val = state[key]
		if val is Vector2:
			packed[key] = {"x": val.x, "y": val.y}
		else:
			packed[key] = val
	return packed


static func unpack_fight_vector_snapshot(packed: Dictionary) -> Dictionary:
	## {x,y} dict를 Vector2로 복원.
	var state := {}
	for key in packed.keys():
		var val = packed[key]
		if val is Dictionary and val.has("x") and val.has("y"):
			state[key] = Vector2(float(val.x), float(val.y))
		else:
			state[key] = val
	return state
