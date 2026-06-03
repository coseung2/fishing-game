#!/usr/bin/env python3
"""Phase 9: 파티클 폴리시 — WaterSurfaceEffect 버블/거품/반짝임 보강.

GDScript 패치를 생성하는게 아니라 Main.gd/WaterSurfaceEffect.gd에 직접 적용.
이 스크립트는 패치할 코드 조각을 생성합니다.
"""
import sys

# === Bubble particle 클래스 (WaterSurfaceEffect에 추가할 코드) ===
bubble_code = '''
# === Phase 9: Bubble particles ===
# CPU-based rising bubbles over deeper water cells
var _bubble_particles: Array = []
const MAX_BUBBLES := 40
const BUBBLE_SPAWN_RATE := 0.15  # seconds between spawns
var _bubble_spawn_timer := 0.0
var _bubble_deterministic_seeds: Array = []  # [{x, y, seed}]

func _init_bubbles() -> void:
	if _water_cells.is_empty():
		return
	# Deterministic bubble spawn points (deeper water = more bubbles)
	var candidates: Array = []
	for cell in _water_cells:
		var depth := float(cell.depth) if cell.has("depth") else 1.0
		if depth >= 1.5:  # deeper water only
			var h := _hash_cell(int(cell.x), int(cell.y))
			if h % 100 < int(depth * 12):  # deeper = more likely
				candidates.append({"x": int(cell.x), "y": int(cell.y), "seed": h})
	# Take top MAX_BUBBLES candidates
	candidates.sort_custom(func(a, b): return a.seed > b.seed)
	for i in range(mini(candidates.size(), MAX_BUBBLES)):
		var c := candidates[i]
		var ts := float(_tile_size)
		_bubble_deterministic_seeds.append({
			"wx": c.x * ts + (c.seed % int(ts * 0.7)) + ts * 0.15,
			"wy": c.y * ts + ((c.seed / 7) % int(ts * 0.7)) + ts * 0.15,
			"seed": c.seed,
			"period": 2.0 + float(c.seed % 100) * 0.03,
			"radius": 0.8 + float(c.seed % 5) * 0.3,
			"alpha_base": 0.12 + float(c.seed % 30) * 0.004,
		})
	for s in _bubble_deterministic_seeds:
		_bubble_particles.append({
			"wx": s.wx,
			"wy": s.wy,
			"seed": s.seed,
			"t": randf() * s.period,
			"period": s.period,
			"radius": s.radius,
			"alpha_base": s.alpha_base,
		})

func _update_bubble_particles(delta: float) -> void:
	var ts := float(_tile_size)
	var cell_w := float(_map_width) * ts
	var cell_h := float(_map_height) * ts
	for i in range(_bubble_particles.size() - 1, -1, -1):
		var bp := _bubble_particles[i]
		bp.t += delta
		# Rising motion: up ~12px/s
		bp.wy -= delta * 8.0 * (1.0 + float(bp.seed % 5) * 0.1)
		# Wobble: side-to-side
		bp.wx += sin(bp.t * 1.7 + float(bp.seed) * 0.1) * delta * 3.0
		# Alpha: fade in/out
		var phase := fmod(bp.t, bp.period) / bp.period
		var bp_alpha := 1.0
		if phase < 0.2:
			bp_alpha = phase / 0.2
		elif phase > 0.7:
			bp_alpha = 1.0 - (phase - 0.7) / 0.3
		bp["alpha"] = bp_alpha * bp.alpha_base
		# Respawn if out of bounds
		var out_of_cell: bool = bp.wy < 0 or bp.wy > cell_h or bp.wx < 0 or bp.wx > cell_w
		if out_of_cell or not _water_set.has("%d,%d" % [int(bp.wx / ts), int(bp.wy / ts)]):
			_respawn_bubble(i)

func _respawn_bubble(idx: int) -> void:
	var seeds := _bubble_deterministic_seeds
	if seeds.is_empty():
		_bubble_particles.remove_at(idx)
		return
	# Pick a random deterministic seed
	var s := seeds[idx % seeds.size()]
	var ts := float(_tile_size)
	_bubble_particles[idx] = {
		"wx": s.wx,
		"wy": s.wy,
		"seed": s.seed + (idx * 7),
		"t": 0.0,
		"period": s.period,
		"radius": s.radius,
		"alpha_base": s.alpha_base,
	}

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

# === Phase 9: Sparkle effects (one-shot) ===
var _sparkles: Array = []  # [{pos: Vector2, t: float, lifetime: float, color: Color}]

func trigger_sparkle(world_pos: Vector2) -> void:
	_sparkles.append({
		"pos": world_pos,
		"t": 0.0,
		"lifetime": 0.6 + randf() * 0.3,
		"seed": randi(),
	})

func _update_sparkles(delta: float) -> void:
	for i in range(_sparkles.size() - 1, -1, -1):
		var s := _sparkles[i]
		s.t += delta
		if s.t >= s.lifetime:
			_sparkles.remove_at(i)

func _draw_sparkles() -> void:
	if _sparkles.is_empty():
		return
	for s in _sparkles:
		var progress := s.t / s.lifetime
		var alpha := 1.0 - progress
		if alpha <= 0.0:
			continue
		var step: int = int(s.t * 30) % 4
		var size: float = 2.0 + progress * 4.0
		# Cross sparkle shape
		var color := Color(1.0, 0.95, 0.6, alpha)
		var p := s.pos
		draw_line(p + Vector2(-size, 0), p + Vector2(size, 0), color, 1.0)
		draw_line(p + Vector2(0, -size), p + Vector2(0, size), color, 1.0)
		if step < 2:
			draw_line(p + Vector2(-size * 0.6, -size * 0.6), p + Vector2(size * 0.6, size * 0.6), color, 0.5)
			draw_line(p + Vector2(size * 0.6, -size * 0.6), p + Vector2(-size * 0.6, size * 0.6), color, 0.5)
'''

print("=== Phase 9 파티클 폴리시 ===")
print("""
Phase 9 additions to WaterSurfaceEffect.gd:

1. Bubble particles (40 bubbling spots over deep water)
   - Deterministic seed from water cell hash
   - Rising motion ~8px/s with side wobble
   - Alpha pulse (fade in/out per bubble)
   - Respawns when leaving water area

2. Sparkle effects (one-shot trigger)
   - trigger_sparkle(pos) public API
   - Cross-shaped 4-point star
   - 0.6-0.9s lifetime with fade
   - Used for: catch reward, special location

3. Hook points in existing code:
   - _init_bubbles() in set_map_data()
   - _update_bubble_particles(delta) in _process()
   - _draw_bubbles() in _draw()
   - _draw_sparkles() in _draw()
   - trigger_sparkle() public method
""")
