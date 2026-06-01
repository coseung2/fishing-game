class_name WalkableMap
extends RefCounted

const EDGE_LEFT := 36.0
const EDGE_RIGHT := 36.0
const EDGE_TOP := 62.0
const EDGE_BOTTOM := 38.0
const SOUTH_BLOCK_Y := 700.0


func is_water(pos: Vector2) -> bool:
	var river := pos.x > 350.0 and pos.x < 530.0 and pos.y > 90.0 and pos.y < 650.0
	var lake := Vector2((pos.x - 1110.0) / 1.35, pos.y - 360.0).length() < 190.0
	var sea := pos.x > 1580.0 or (pos.x > 1360.0 and pos.y > 520.0)
	return river or lake or sea


func is_walkable(pos: Vector2, world_size: Vector2, spots: Array) -> bool:
	if pos.x < EDGE_LEFT or pos.x > world_size.x - EDGE_RIGHT or pos.y < EDGE_TOP or pos.y > world_size.y - EDGE_BOTTOM:
		return false
	if pos.y > SOUTH_BLOCK_Y:
		return false
	if is_water(pos):
		for spot in spots:
			if spot is Dictionary and spot.has("dock") and spot["dock"] is Rect2 and spot["dock"].has_point(pos):
				return true
		return false
	return true
