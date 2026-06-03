extends Node2D
class_name WaterSurfaceEffect

## Phase 3: 물 시스템 보강 (foam 라인 + 하이라이트 + 잔잔한 ripple).
## - depth_layer의 water 셀 + layers[ground].cells의 land/grass 셀을 사용해
##   foam edge (물가 1타일 두께 거품), highlight (사선 반사광), subtle ripple (수평 잔물결)을 합성.
## - 셰이더 없음, gl_compatibility 호환, _draw() CPU draw.
## - 30fps throttle, viewport culling.

@export var target_fps_threshold := 30
@export var max_arcs_per_frame := 400
@export var max_seed_ratio := 0.3
@export var highlight_ratio := 20   # % of water cells
@export var ripple_ratio := 32      # % of water cells
@export var foam_alpha_base := 0.52
@export var foam_alpha_wave := 0.12
@export var foam_width := 1.4

var _tile_size: int = 32
var _anim_time := 0.0
var wave_speed := 2.0
var _frame_skip := false
var _water_cells: Array[Dictionary] = []
var _ripple_seeds: Array[Dictionary] = []

# Phase 3: 캐시
var _water_set: Dictionary = {}        # key "x,y" -> true
var _map_width: int = 0
var _map_height: int = 0
var _foam_edges: Array = []            # [{x, y, side: "top|bottom|left|right", seed: int}]
var _highlight_cells: Array = []       # [{x, y, seed: int}]
var _ripple_cells: Array = []          # [{x, y, seed: int}]
var _last_redraw_ms: int = 0

# === Phase 9: Bubble particles ===
var _bubble_particles: Array = []
const MAX_BUBBLES := 40
const BUBBLE_SPAWN_RATE := 0.15
var _bubble_spawn_timer := 0.0
var _bubble_deterministic_seeds: Array = []
var _sparkles: Array = []  # [{pos: Vector2, t: float, lifetime: float}]


# === Public API ===

func set_map_data(data: Dictionary) -> void:
	_tile_size = max(int(data.get("tile_size", 32)), 1)
	_map_width = int(data.get("width", 0))
	_map_height = int(data.get("height", 0))
	_water_cells.clear()
	_ripple_seeds.clear()
	_foam_edges.clear()
	_highlight_cells.clear()
	_ripple_cells.clear()
	_water_set.clear()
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
			_water_set["%d,%d" % [x, y]] = true
	# 기존 arc ripple 시드
	var seed_count := mini(_water_cells.size() * max_seed_ratio, max_arcs_per_frame)
	for i in range(seed_count):
		var ci: int = i % max(_water_cells.size(), 1)
		_ripple_seeds.append({
			"cell_idx": ci,
			"phase_offset": randf() * TAU,
			"ox": randf() * _tile_size * 0.6 - _tile_size * 0.3,
			"oy": randf() * _tile_size * 0.6 - _tile_size * 0.3,
		})
	# Phase 3: foam edges (land adjacency)
	_rebuild_foam_edges()
	# Phase 3: highlight + ripple cells (deterministic)
	_rebuild_highlight_and_ripple_cells()
	# Phase 9: Bubble particles init
	_init_bubbles()
	_anim_time = 0.0


# === Phase 3 캐시 빌드 ===

func _rebuild_foam_edges() -> void:
	# 4방향 이웃이 water 셀이 아니거나 맵 밖이면 foam edge
	var ts := _tile_size
	var fcolor := Color(0xE0 / 255.0, 0xFA / 255.0, 0xF4 / 255.0, foam_alpha_base)
	for cell in _water_cells:
		var x: int = int(cell.x)
		var y: int = int(cell.y)
		# top
		if y <= 0 or not _water_set.has("%d,%d" % [x, y - 1]):
			_foam_edges.append({"x": x, "y": y, "side": "top", "seed": _hash_cell(x, y) ^ 0x11})
		# bottom
		if y >= _map_height - 1 or not _water_set.has("%d,%d" % [x, y + 1]):
			_foam_edges.append({"x": x, "y": y, "side": "bottom", "seed": _hash_cell(x, y) ^ 0x22})
		# left
		if x <= 0 or not _water_set.has("%d,%d" % [x - 1, y]):
			_foam_edges.append({"x": x, "y": y, "side": "left", "seed": _hash_cell(x, y) ^ 0x33})
		# right
		if x >= _map_width - 1 or not _water_set.has("%d,%d" % [x + 1, y]):
			_foam_edges.append({"x": x, "y": y, "side": "right", "seed": _hash_cell(x, y) ^ 0x44})


func _rebuild_highlight_and_ripple_cells() -> void:
	for cell in _water_cells:
		var x: int = int(cell.x)
		var y: int = int(cell.y)
		var h: int = _hash_cell(x, y)
		if h % 100 < highlight_ratio:
			_highlight_cells.append({"x": x, "y": y, "seed": h})
		if h % 100 < ripple_ratio:
			_ripple_cells.append({"x": x, "y": y, "seed": h ^ 0x55})


func _hash_cell(x: int, y: int) -> int:
	var h: int = (x * 73856093) ^ (y * 19349663)
	return abs(h)


# === Frame loop ===

func _process(delta: float) -> void:
	var fps: float = Performance.get_monitor(Performance.TIME_FPS)
	if fps < target_fps_threshold:
		_frame_skip = not _frame_skip
		if _frame_skip:
			return
	_anim_time = fmod(_anim_time + delta, 3600.0)
	# Phase 9: Update particle systems
	_update_bubble_particles(delta)
	_update_sparkles(delta)
	queue_redraw()


# === Draw ===

func _draw() -> void:
	if _water_cells.is_empty():
		return
	_draw_foam()
	_draw_highlights()
	_draw_subtle_ripples()
	_draw_arc_ripples()
	# Phase 9: Particle draws
	_draw_bubbles()
	_draw_sparkles()


func _visible_rect() -> Rect2:
	var camera := get_viewport().get_camera_2d() if get_viewport() else null
	if camera == null:
		return Rect2(Vector2.ZERO, Vector2(_map_width * _tile_size, _map_height * _tile_size))
	var viewport_rect := get_viewport_rect()
	var center: Vector2 = camera.global_position
	var size: Vector2 = viewport_rect.size / camera.zoom
	return Rect2(center - size * 0.5, size).grow(_tile_size * 2)


func _is_cell_visible(cell: Vector2i) -> bool:
	var vis := _visible_rect()
	var cell_rect := Rect2(
		Vector2(cell.x * _tile_size, cell.y * _tile_size),
		Vector2(_tile_size, _tile_size)
	)
	return vis.intersects(cell_rect)


func _draw_foam() -> void:
	if _foam_edges.is_empty():
		return
	var color := Color(0xE0 / 255.0, 0xFA / 255.0, 0xF4 / 255.0, foam_alpha_base)
	var t := _anim_time
	for edge in _foam_edges:
		var cell := Vector2i(int(edge.x), int(edge.y))
		if not _is_cell_visible(cell):
			continue
		var side: String = edge.side
		var seed: int = edge.seed
		var base := Vector2(cell.x * _tile_size, cell.y * _tile_size)
		# segment 별 wobble: 시간 따라 살짝 떨림
		var seg_count := 3
		for i in range(seg_count):
			var skip := sin(float(seed) * 0.41 + float(i) * 2.1 + t * 0.6)
			if skip < -0.55:
				continue
			var p0r := float(i) / float(seg_count)
			var p1r := float(i + 1) / float(seg_count)
			var a := Vector2.ZERO
			var b := Vector2.ZERO
			var normal := Vector2.ZERO
			match side:
				"top":
					a = base + Vector2(2.0, 2.0)
					b = base + Vector2(_tile_size - 2.0, 2.0)
					normal = Vector2(0, -1)
				"bottom":
					a = base + Vector2(2.0, _tile_size - 3.0)
					b = base + Vector2(_tile_size - 2.0, _tile_size - 3.0)
					normal = Vector2(0, 1)
				"left":
					a = base + Vector2(2.0, 2.0)
					b = base + Vector2(2.0, _tile_size - 2.0)
					normal = Vector2(-1, 0)
				"right":
					a = base + Vector2(_tile_size - 3.0, 2.0)
					b = base + Vector2(_tile_size - 3.0, _tile_size - 2.0)
					normal = Vector2(1, 0)
			var wob0 := sin(t * 1.7 + float(seed) * 0.13 + float(i)) * 0.9
			var wob1 := sin(t * 1.7 + float(seed) * 0.13 + float(i + 1)) * 0.9
			var p0 := a.lerp(b, p0r) + normal * wob0
			var p1 := a.lerp(b, p1r) + normal * wob1
			draw_line(p0, p1, color, foam_width)


func _draw_highlights() -> void:
	if _highlight_cells.is_empty():
		return
	var t := _anim_time
	for entry in _highlight_cells:
		var cell := Vector2i(int(entry.x), int(entry.y))
		if not _is_cell_visible(cell):
			continue
		var seed: int = entry.seed
		var base := Vector2(cell.x * _tile_size, cell.y * _tile_size)
		var phase := t * 0.55 + float(seed) * 0.031
		var k: float = sin(phase) * 0.5 + 0.5
		var alpha: float = lerpf(0.10, 0.32, k)
		var color := Color(1.0, 1.0, 1.0, alpha)
		var ox: float = 5.0 + float(seed % 9)
		var oy: float = 6.0 + float((seed / 11) % 10)
		var drift := Vector2(
			sin(t * 0.28 + float(seed) * 0.07) * 1.5,
			cos(t * 0.21 + float(seed) * 0.05) * 0.8
		)
		var length: float = 7.0 + float(seed % 7)
		var slope: float = 3.0 + float(seed % 3)
		var p0 := base + Vector2(ox, oy) + drift
		var p1 := p0 + Vector2(length, slope)
		draw_line(p0, p1, color, 1.0)


func _draw_subtle_ripples() -> void:
	if _ripple_cells.is_empty():
		return
	var t := _anim_time
	for entry in _ripple_cells:
		var cell := Vector2i(int(entry.x), int(entry.y))
		if not _is_cell_visible(cell):
			continue
		var seed: int = entry.seed
		var base := Vector2(cell.x * _tile_size, cell.y * _tile_size)
		var phase := t * 0.75 + float(seed) * 0.021
		var wave: float = sin(phase)
		var alpha: float = 0.08 + (wave * 0.5 + 0.5) * 0.10
		var color := Color(1.0, 1.0, 1.0, alpha)
		var ox: float = 3.0 + float(seed % 18)
		var oy: float = 10.0 + float((seed / 17) % 13)
		var drift_x: float = sin(t * 0.33 + float(seed) * 0.09) * 2.0
		var length: float = 4.0 + float(seed % 8)
		var p0 := base + Vector2(ox + drift_x, oy)
		var p1 := p0 + Vector2(length, 0)
		draw_line(p0, p1, color, 1.0)


# 기존 arc ripple (호환성 유지)
func _draw_arc_ripples() -> void:
	if _ripple_seeds.is_empty():
		return
	var ts := float(_tile_size)
	var t := _anim_time
	var drawn := 0
	# Phase 4: viewport culling — cell 중심점이 카메라 영역 내일 때만 그리기
	var vis := _visible_rect()
	for seed in _ripple_seeds:
		if drawn >= max_arcs_per_frame:
			break
		var cell: Dictionary = _water_cells[seed.cell_idx]
		var cx := float(cell.x) * ts + ts * 0.5
		var cy := float(cell.y) * ts + ts * 0.5
		if not vis.has_point(Vector2(cx, cy)):
			continue
		var phase: float = seed.phase_offset + t * wave_speed
		var radius: float = 2.0 + sin(phase) * 1.5
		var depth_alpha: float = clamp(1.0 - float(cell.depth) / 8.0, 0.2, 1.0)
		var alpha: float = (0.08 + sin(phase) * 0.04) * depth_alpha
		draw_arc(
			Vector2(cx + cos(phase) * seed.ox, cy + sin(phase) * seed.oy),
			radius, 0, TAU, 8, Color(1, 1, 1, alpha), 0.8
		)
		drawn += 1


# ============================================================
# Phase 9: Bubble particles & Sparkle effects
# ============================================================

func _init_bubbles() -> void:
	if _water_cells.is_empty():
		return
	_bubble_particles.clear()
	_bubble_deterministic_seeds.clear()
	var candidates: Array = []
	for cell in _water_cells:
		var depth := float(cell.depth) if cell.has("depth") else 1.0
		if depth >= 1.5:
			var h := _hash_cell(int(cell.x), int(cell.y))
			if h % 100 < int(depth * 12):
				candidates.append({"x": int(cell.x), "y": int(cell.y), "seed": h})
	# Deterministic: sort by seed descending
	candidates.sort_custom(func(a, b): return a.seed > b.seed)
	var ts := float(_tile_size)
	for i in range(mini(candidates.size(), MAX_BUBBLES)):
		var c: Dictionary = candidates[i]
		_bubble_deterministic_seeds.append({
			"wx": c.x * ts + (c.seed % int(ts * 0.7)) + ts * 0.15,
			"wy": c.y * ts + ((c.seed / 7) % int(ts * 0.7)) + ts * 0.15,
			"seed": c.seed,
			"period": 2.0 + float(c.seed % 100) * 0.03,
			"radius": 0.8 + float(c.seed % 5) * 0.3,
			"alpha_base": 0.12 + float(c.seed % 30) * 0.004,
		})
	# Spawn initial particles
	for s in _bubble_deterministic_seeds:
		_bubble_particles.append(s.duplicate())
		_bubble_particles[-1]["t"] = randf() * s.period


func _update_bubble_particles(delta: float) -> void:
	if _bubble_deterministic_seeds.is_empty():
		return
	var ts := float(_tile_size)
	var cell_w := float(_map_width) * ts
	var cell_h := float(_map_height) * ts
	for i in range(_bubble_particles.size() - 1, -1, -1):
		var bp = _bubble_particles[i]
		bp.t += delta
		bp.wy -= delta * 8.0 * (1.0 + float(bp.seed % 5) * 0.1)
		bp.wx += sin(bp.t * 1.7 + float(bp.seed) * 0.1) * delta * 3.0
		var phase = fmod(bp.t, bp.period) / bp.period
		var bp_alpha := 1.0
		if phase < 0.2:
			bp_alpha = phase / 0.2
		elif phase > 0.7:
			bp_alpha = 1.0 - (phase - 0.7) / 0.3
		bp.alpha = bp_alpha * bp.alpha_base
		var out_of_bounds: bool = bp.wy < 0 or bp.wy > cell_h or bp.wx < 0 or bp.wx > cell_w
		if out_of_bounds or not _water_set.has("%d,%d" % [int(bp.wx / ts), int(bp.wy / ts)]):
			_respawn_bubble(i)


func _respawn_bubble(idx: int) -> void:
	var seeds := _bubble_deterministic_seeds
	if seeds.is_empty():
		_bubble_particles.remove_at(idx)
		return
	var s = seeds[idx % seeds.size()]
	var bp = _bubble_particles[idx]
	bp.wx = s.wx
	bp.wy = s.wy
	bp.seed = s.seed + (idx * 7)
	bp.t = 0.0
	bp.period = s.period
	bp.radius = s.radius
	bp.alpha_base = s.alpha_base
	bp.alpha = 0.0


func _draw_bubbles() -> void:
	if _bubble_particles.is_empty():
		return
	var vis := _visible_rect()
	for bp in _bubble_particles:
		var pos := Vector2(bp.wx, bp.wy)
		if not vis.has_point(pos):
			continue
		var alpha_val: float = bp.get("alpha", bp.alpha_base)
		if alpha_val <= 0.0:
			continue
		var color := Color(0.9, 0.98, 1.0, alpha_val)
		draw_circle(pos, bp.radius, color)


# === Sparkle effects (one-shot) ===

func trigger_sparkle(world_pos: Vector2) -> void:
	_sparkles.append({
		"pos": world_pos,
		"t": 0.0,
		"lifetime": 0.6 + randf() * 0.3,
		"seed": randi(),
	})
	# Cap sparkles
	while _sparkles.size() > 20:
		_sparkles.pop_front()


func _update_sparkles(delta: float) -> void:
	for i in range(_sparkles.size() - 1, -1, -1):
		var s = _sparkles[i]
		s.t += delta
		if s.t >= s.lifetime:
			_sparkles.remove_at(i)


func _draw_sparkles() -> void:
	if _sparkles.is_empty():
		return
	# Phase 4: viewport culling — sparkle 위치가 카메라 영역 내일 때만 그리기
	var vis := _visible_rect()
	for s in _sparkles:
		var p = s.pos
		if not vis.has_point(p):
			continue
		var progress = s.t / s.lifetime
		var alpha = 1.0 - progress
		if alpha <= 0.0:
			continue
		var size = 2.0 + progress * 4.0
		var color := Color(1.0, 0.95, 0.6, alpha)
		draw_line(p + Vector2(-size, 0), p + Vector2(size, 0), color, 1.0)
		draw_line(p + Vector2(0, -size), p + Vector2(0, size), color, 1.0)
