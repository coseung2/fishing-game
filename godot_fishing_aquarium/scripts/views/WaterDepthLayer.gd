extends Node2D
class_name WaterDepthLayer

## map_data의 depth_layer를 읽어 수심 컬러 오버레이 + wave 라인을 렌더링.
## toggle_overlay() / show_overlay() / hide_overlay()로 제어.


var _map_data: Dictionary = {}
var _tile_size: int = 32
var _map_width: int = 0
var _map_height: int = 0
var _depth_layer: Array = []
var _visible_overlay := false
var _anim_time := 0.0

# --- wave surface edge cache ---
# [{x, y, depth}] : water cells whose cell above (y-1) is land or oob
var _surface_edges: Array = []
var _depth_rects_dirty := true
var _cached_depth_rects: Array = []  # [{pos: Vector2, color: Color}]

# Color gradient (shallow → deep), real water colors
# Now managed via _current_palette for region transitions
const COLOR_VSHALLOW := Color("#4fc3f7")
const COLOR_SHALLOW  := Color("#29b6f6")
const COLOR_MIDHIGH  := Color("#039be5")
const COLOR_MID      := Color("#0277bd")
const COLOR_DEEPER   := Color("#01579b")
const COLOR_DEEP     := Color("#0d47a1")
const COLOR_ABYSS    := Color("#0a0a3a")

# --- Transition state for region water color lerp ---
var _transition_active := false
var _transition_elapsed := 0.0
var _transition_duration := 0.5
var _from_palette: Array = []
var _to_palette: Array = []
var _current_palette: Array = _default_palette()

# Wave visual params
const WAVE_COLOR := Color(1.0, 1.0, 1.0, 0.14)
const WAVE_DEEP_AMP := 6.0
const WAVE_SHALLOW_AMP := 2.0
const WAVE_FREQ := 0.035


func _process(delta: float) -> void:
	if _transition_active:
		_transition_elapsed += delta
		if _transition_elapsed >= _transition_duration:
			_current_palette = _to_palette
			_transition_active = false
		_depth_rects_dirty = true
		queue_redraw()
	if not _visible_overlay or _surface_edges.is_empty():
		return
	_anim_time = fmod(_anim_time + delta, 3600.0)
	queue_redraw()


func set_map_data(data: Dictionary) -> void:
	_map_data = data
	_tile_size = max(int(data.get("tile_size", 32)), 1)
	_map_width = int(data.get("width", 0))
	_map_height = int(data.get("height", 0))
	_depth_layer = data.get("depth_layer", [])
	_rebuild_surface_edges()
	_depth_rects_dirty = true
	if _visible_overlay:
		queue_redraw()


func show_overlay() -> void:
	_visible_overlay = true
	queue_redraw()


func hide_overlay() -> void:
	_visible_overlay = false
	queue_redraw()


func toggle_overlay() -> void:
	if _visible_overlay:
		hide_overlay()
	else:
		show_overlay()


func is_overlay_visible() -> bool:
	return _visible_overlay


func _draw() -> void:
	if not _visible_overlay or _depth_layer.is_empty():
		return
	var ts := float(_tile_size)
	# Phase 2: viewport culling — 큰 맵(256×144)에서도 카메라 영역만 그리기
	var vis := _visible_rect()
	# 1) Depth color rects (cached, only rebuild on map data change)
	if _depth_rects_dirty:
		_cached_depth_rects.clear()
		for y in range(_depth_layer.size()):
			var row = _depth_layer[y]
			if not row is Array:
				continue
			for x in range(row.size()):
				var val = row[x]
				if typeof(val) != TYPE_FLOAT and typeof(val) != TYPE_INT:
					continue
				if float(val) < 0.0:
					continue
				var pos := Vector2(float(x) * ts, float(y) * ts)
				_cached_depth_rects.append({
					"pos": pos,
					"cell": Vector2i(x, y),
					"color": _color_for_depth(float(val)),
				})
		_depth_rects_dirty = false
	for entry in _cached_depth_rects:
		if not vis.intersects(Rect2(entry.pos, Vector2(ts, ts))):
			continue
		draw_rect(Rect2(entry.pos, Vector2(ts, ts)), entry.color)
	# 2) Wave lines on surface edges (animated, continuous across tiles)
	var t := _anim_time
	for edge in _surface_edges:
		if (int(edge.x) * 17 + int(edge.y) * 31) % 5 in [1, 3]:
			continue
		var ex := float(edge.x) * ts
		var ey := float(edge.y) * ts
		if not vis.intersects(Rect2(Vector2(ex, ey), Vector2(ts, ts))):
			continue
		var depth := float(edge.depth)
		var amp := lerpf(WAVE_SHALLOW_AMP, WAVE_DEEP_AMP, clampf(depth / 4.0, 0.0, 1.0))
		# Continuous sine across tile boundaries: same formula for all x
		var p1 := Vector2(ex, ey + sin(t * 2.0 + ex * WAVE_FREQ) * amp)
		var p2 := Vector2(ex + ts * 0.62, ey + sin(t * 2.0 + (ex + ts * 0.62) * WAVE_FREQ) * amp)
		draw_line(p1, p2, WAVE_COLOR, 1.0)
		# Second shimmer pass with offset frequency
		var s1 := Vector2(ex, ey + 2.0 + sin(t * 1.3 + ex * WAVE_FREQ * 0.7 + 3.0) * amp * 0.5)
		var s2 := Vector2(ex + ts * 0.44, ey + 2.0 + sin(t * 1.3 + (ex + ts * 0.44) * WAVE_FREQ * 0.7 + 3.0) * amp * 0.5)
		draw_line(s1, s2, Color(1, 1, 1, 0.06), 1.0)


## Phase 2: 카메라 viewport rect 계산 (WaterSurfaceEffect._visible_rect()와 동일 패턴)
## - Camera2D가 있으면 카메라 중심 + viewport 크기/zoom 기준
## - 없으면 전체 맵 rect (fallback)
func _visible_rect() -> Rect2:
	var camera := get_viewport().get_camera_2d() if get_viewport() else null
	if camera == null:
		return Rect2(Vector2.ZERO, Vector2(_map_width * _tile_size, _map_height * _tile_size))
	var viewport_rect := get_viewport_rect()
	var center: Vector2 = camera.global_position
	var size: Vector2 = viewport_rect.size / camera.zoom
	return Rect2(center - size * 0.5, size).grow(_tile_size * 2)


func _color_for_depth(depth: float) -> Color:
	var pal := _get_current_palette()
	var color: Color = pal[6]
	if depth < 0.5:
		color = pal[0]
	elif depth < 1.5:
		color = pal[1]
	elif depth < 2.5:
		color = pal[2]
	elif depth < 3.5:
		color = pal[3]
	elif depth < 4.5:
		color = pal[4]
	elif depth < 6.0:
		color = pal[5]
	color.a = 0.34
	return color


func _get_current_palette() -> Array:
	if _transition_active:
		var t: float = clamp(_transition_elapsed / _transition_duration, 0.0, 1.0)
		t = smoothstep(0.0, 1.0, t)
		var result: Array = []
		for i in 7:
			result.append(_from_palette[i].lerp(_to_palette[i], t))
		return result
	return _current_palette


func transition_palette(region_key: String, duration: float = 0.5) -> void:
	_from_palette = _get_current_palette()
	_to_palette = _palette_for_region(region_key)
	_transition_duration = duration
	_transition_elapsed = 0.0
	_transition_active = true


static func _default_palette() -> Array:
	return [
		Color("#4fc3f7"), Color("#29b6f6"), Color("#039be5"),
		Color("#0277bd"), Color("#01579b"), Color("#0d47a1"), Color("#0a0a3a"),
	]


static func _palette_for_region(region_key: String) -> Array:
	match region_key:
		"polar":
			return [
				Color("#6ba3c7"), Color("#4d8bb5"), Color("#2f73a3"),
				Color("#1a5c8a"), Color("#0f4572"), Color("#0a2e55"), Color("#061838"),
			]
		"equatorial":
			return [
				Color("#5dd9b3"), Color("#3cc9a0"), Color("#26b38c"),
				Color("#1a9a78"), Color("#128264"), Color("#0c6b52"), Color("#085540"),
			]
		_:  # base, temperate, default
			return [
				Color("#4fc3f7"), Color("#29b6f6"), Color("#039be5"),
				Color("#0277bd"), Color("#01579b"), Color("#0d47a1"), Color("#0a0a3a"),
			]


func _rebuild_surface_edges() -> void:
	_surface_edges.clear()
	if _depth_layer.is_empty():
		return
	for y in range(_depth_layer.size()):
		var row = _depth_layer[y]
		if not row is Array:
			continue
		for x in range(row.size()):
			var val = row[x]
			if typeof(val) != TYPE_FLOAT and typeof(val) != TYPE_INT:
				continue
			if float(val) < 0.0:
				continue
			# Check cell above: land(-1) or out of bounds = surface edge
			var above := -1.0
			if y > 0:
				var row_above = _depth_layer[y - 1]
				if row_above is Array and x < row_above.size():
					var av = row_above[x]
					if typeof(av) == TYPE_FLOAT or typeof(av) == TYPE_INT:
						above = float(av)
			if above < 0.0:
				_surface_edges.append({"x": x, "y": y, "depth": float(val)})
