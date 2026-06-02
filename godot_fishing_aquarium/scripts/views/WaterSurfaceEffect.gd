extends Node2D
class_name WaterSurfaceEffect

@export var target_fps_threshold := 30
@export var max_arcs_per_frame := 400
@export var max_seed_ratio := 0.3

var _tile_size: int = 32
var _anim_time := 0.0
var wave_speed := 2.0
var _frame_skip := false
var _water_cells: Array[Dictionary] = []
var _ripple_seeds: Array[Dictionary] = []


func set_map_data(data: Dictionary) -> void:
	_tile_size = max(int(data.get("tile_size", 32)), 1)
	_water_cells.clear()
	_ripple_seeds.clear()
	var dl: Array = data.get("depth_layer", [])
	for y in range(dl.size()):
		var row: Array = dl[y]
		if not row is Array:
			continue
		for x in range(row.size()):
			var val = row[x]
			if typeof(val) != TYPE_FLOAT and typeof(val) != TYPE_INT:
				continue
			if float(val) < 0.0:
				continue
			_water_cells.append({"x": x, "y": y, "depth": float(val)})
	var seed_count := mini(_water_cells.size() * max_seed_ratio, max_arcs_per_frame)
	for i in range(seed_count):
		var ci: int = i % max(_water_cells.size(), 1)
		_ripple_seeds.append({
			"cell_idx": ci,
			"phase_offset": randf() * TAU,
			"ox": randf() * _tile_size * 0.6 - _tile_size * 0.3,
			"oy": randf() * _tile_size * 0.6 - _tile_size * 0.3,
		})
	_anim_time = 0.0


func _process(delta: float) -> void:
	var fps: float = Performance.get_monitor(Performance.TIME_FPS)
	if fps < target_fps_threshold:
		_frame_skip = not _frame_skip
		if _frame_skip:
			return
	_anim_time = fmod(_anim_time + delta, 3600.0)
	queue_redraw()


func _draw() -> void:
	if _water_cells.is_empty() or _ripple_seeds.is_empty():
		return
	var ts := float(_tile_size)
	var t := _anim_time
	var drawn := 0
	for seed in _ripple_seeds:
		if drawn >= max_arcs_per_frame:
			break
		var cell: Dictionary = _water_cells[seed.cell_idx]
		var cx := float(cell.x) * ts + ts * 0.5
		var cy := float(cell.y) * ts + ts * 0.5
		var phase: float = seed.phase_offset + t * wave_speed
		var radius: float = 2.0 + sin(phase) * 1.5
		var depth_alpha: float = clamp(1.0 - float(cell.depth) / 8.0, 0.2, 1.0)
		var alpha: float = (0.08 + sin(phase) * 0.04) * depth_alpha
		draw_arc(
			Vector2(cx + cos(phase) * seed.ox, cy + sin(phase) * seed.oy),
			radius, 0, TAU, 8, Color(1, 1, 1, alpha), 0.8
		)
		drawn += 1
