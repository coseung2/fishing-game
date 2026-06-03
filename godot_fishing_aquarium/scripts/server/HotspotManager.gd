class_name HotspotManager
extends Node
##
# HotspotManager — 서버 권한 핫스팟 생성/소멸 + Interest Area (Phase 6)
#
# ServerWorld의 snapshot 브로드캐스트에 핫스팟 데이터를 포함시킨다.
# (별도 RPC 대신 기존 receive_world_snapshot에 데이터 추가)
#
# Phase 6 추가:
# - manifest.hotspot_zones를 zone pool로 사용 (가중치 가중 랜덤)
# - pool이 비어있으면 기존 random water cell fallback (v26/v28 호환)
# - zone에 interest_radius_px, spawn_rate_mult 저장
# - get_interest_areas(player_positions): 각 활성 hotspot의 Interest Area 내 플레이어 수 카운트
##

const FishingDetectorScript := preload("res://scripts/fishing/FishingDetector.gd")

const HOTSPOT_SPAWN_INTERVAL := 30.0
const HOTSPOT_DURATION := 120.0
const MAX_HOTSPOTS := 5
const MIN_WATER_CELLS := 10

var map_path := "res://assets/maps/fishery_overworld_tilemap_v29.json"
var detector: FishingDetector
var hotspots: Dictionary = {}  # hotspot_id -> {id, world_pos, spawn_time, active, zone_id, interest_radius_px, spawn_rate_mult, max_duration}
var next_hotspot_id := 0
var spawn_timer := 0.0
var hotspot_ready := false

# Phase 6: manifest zone pool [{id, kind, x, y, w, h, interest_radius_px, spawn_rate_mult, max_duration, weight}, ...]
var manifest_zones: Array = []


func _ready() -> void:
	_load_map()


func _load_map() -> void:
	var abs_path := ProjectSettings.globalize_path(map_path)
	if not FileAccess.file_exists(abs_path):
		push_error("[HOTSPOT] map not found: %s" % abs_path)
		return
	var file := FileAccess.open(abs_path, FileAccess.READ)
	if file == null:
		push_error("[HOTSPOT] failed to open: %s" % abs_path)
		return
	var text := file.get_as_text()
	file.close()
	var json := JSON.new()
	if json.parse(text) != OK:
		push_error("[HOTSPOT] JSON parse err: %s" % json.get_error_message())
		return
	var map_data: Dictionary = json.data
	if map_data.is_empty():
		push_error("[HOTSPOT] empty map data")
		return
	detector = FishingDetectorScript.new()
	if not detector.setup(map_data):
		push_error("[HOTSPOT] detector setup failed")
		return
	# Phase 6: manifest.hotspot_zones 로드 (없거나 비었으면 빈 pool → fallback)
	_load_manifest_zones(map_data)
	print("[HOTSPOT] loaded %s — %d water cells, %d manifest zones" % [map_path, detector.water_cells.size(), manifest_zones.size()])
	if detector.water_cells.size() >= MIN_WATER_CELLS:
		hotspot_ready = true
		_spawn_hotspot()


func _load_manifest_zones(map_data: Dictionary) -> void:
	manifest_zones.clear()
	var raw_zones: Array = map_data.get("hotspot_zones", [])
	if raw_zones.is_empty():
		return
	for z in raw_zones:
		if not z is Dictionary:
			continue
		var w := int(z.get("w", 0))
		var h := int(z.get("h", 0))
		if w <= 0 or h <= 0:
			continue
		manifest_zones.append({
			"id": String(z.get("id", "")),
			"kind": String(z.get("kind", "water_a")),
			"x": int(z.get("x", 0)),
			"y": int(z.get("y", 0)),
			"w": w,
			"h": h,
			"interest_radius_px": float(z.get("interest_radius_px", 192.0)),
			"spawn_rate_mult": float(z.get("spawn_rate_mult", 2.0)),
			"max_duration": float(z.get("max_duration", HOTSPOT_DURATION)),
			"weight": float(z.get("weight", 1.0)),
		})


# zone rect 내부에 있는 water cell 반환 (detector.water_cells 기반)
func _zone_water_cells(zone: Dictionary) -> Array:
	var cells: Array = []
	if detector == null or detector.water_cells.is_empty():
		return cells
	var zx := int(zone.get("x", 0))
	var zy := int(zone.get("y", 0))
	var zw := int(zone.get("w", 0))
	var zh := int(zone.get("h", 0))
	for cell in detector.water_cells:
		var pos: Vector2i = cell.get("pos", Vector2i.ZERO) if cell is Dictionary else Vector2i.ZERO
		if pos.x >= zx and pos.x < zx + zw and pos.y >= zy and pos.y < zy + zh:
			cells.append(cell)
	return cells


func _process(delta: float) -> void:
	if not hotspot_ready:
		return
	var now := Time.get_ticks_msec() / 1000.0
	# 소멸 체크
	for hid in hotspots.keys():
		var h: Dictionary = hotspots[hid]
		if not h.get("active", false):
			continue
		var max_dur := float(h.get("max_duration", HOTSPOT_DURATION))
		if now - h.get("spawn_time", now) >= max_dur:
			h["active"] = false
			print("[HOTSPOT] #%d exhausted" % hid)
	# 주기적 생성
	spawn_timer += delta
	if spawn_timer >= HOTSPOT_SPAWN_INTERVAL:
		spawn_timer = 0.0
		var active_count := 0
		for h in hotspots.values():
			if h.get("active", false):
				active_count += 1
		if active_count < MAX_HOTSPOTS:
			_spawn_hotspot()


func _spawn_hotspot() -> void:
	if detector == null or detector.water_cells.is_empty():
		return
	# Phase 6: manifest zone pool 우선 (weighted pick)
	if not manifest_zones.is_empty():
		var picked_zone: Dictionary = _pick_weighted_zone()
		if not picked_zone.is_empty():
			var cells: Array = _zone_water_cells(picked_zone)
			if not cells.is_empty():
				var cell: Variant = cells[randi() % cells.size()]
				_assign_hotspot(cell, picked_zone)
				return
			# zone에 water cell 없으면 fallback으로 random
	# Fallback: 랜덤 water cell
	var candidates: Array = []
	for cell in detector.water_cells:
		var kind: String = String(cell.get("kind", ""))
		if "water" in kind:
			candidates.append(cell)
	if candidates.is_empty():
		candidates = detector.water_cells.duplicate()
	var cell: Variant = candidates[randi() % candidates.size()]
	_assign_hotspot(cell, {})


func _pick_weighted_zone() -> Dictionary:
	if manifest_zones.is_empty():
		return {}
	var total_w := 0.0
	for z in manifest_zones:
		total_w += float(z.get("weight", 1.0))
	if total_w <= 0.0:
		return manifest_zones[randi() % manifest_zones.size()]
	var r := randf() * total_w
	var acc := 0.0
	for z in manifest_zones:
		acc += float(z.get("weight", 1.0))
		if r <= acc:
			return z
	return manifest_zones[manifest_zones.size() - 1]


func _assign_hotspot(cell: Dictionary, zone: Dictionary) -> void:
	var world_pos: Vector2 = cell.get("world_pos", Vector2.ZERO)
	var hid := next_hotspot_id
	next_hotspot_id += 1
	var zone_id := String(zone.get("id", ""))
	var zone_is_empty := zone.is_empty()
	hotspots[hid] = {
		"id": hid,
		"world_pos": world_pos,
		"spawn_time": Time.get_ticks_msec() / 1000.0,
		"active": true,
		"zone_id": zone_id,
		"interest_radius_px": float(zone.get("interest_radius_px", 0.0)) if not zone_is_empty else 0.0,
		"spawn_rate_mult": float(zone.get("spawn_rate_mult", 1.0)) if not zone_is_empty else 1.0,
		"max_duration": float(zone.get("max_duration", HOTSPOT_DURATION)) if not zone_is_empty else HOTSPOT_DURATION,
	}
	print("[HOTSPOT] spawned #%d at (%.0f, %.0f) zone=%s" % [hid, world_pos.x, world_pos.y, zone_id if zone_id != "" else "random"])


# ServerWorld가 snapshot broadcast에 포함시킬 핫스팟 데이터 반환
func get_snapshot_data() -> Dictionary:
	if not hotspot_ready:
		return {}
	var now := Time.get_ticks_msec() / 1000.0
	var packed := {}
	for hid in hotspots.keys():
		var h: Dictionary = hotspots[hid]
		var max_dur := float(h.get("max_duration", HOTSPOT_DURATION))
		var remaining: float = max_dur - (now - h.get("spawn_time", now))
		packed[str(hid)] = {
			"p": [h.world_pos.x, h.world_pos.y],
			"a": h.get("active", false),
			"r": maxf(0.0, remaining),
			"m": float(h.get("spawn_rate_mult", 1.0)),
			"ra": float(h.get("interest_radius_px", 0.0)),
			"z": String(h.get("zone_id", "")),
		}
	return packed


# Phase 6: Interest Area 카운트
# player_positions: Array of Vector2 (각 플레이어의 픽셀 좌표)
# 반환: { "<hotspot_id>": {"c": int, "m": float} } — c=zone 내 플레이어 수, m=spawn_rate_mult
func get_interest_areas(player_positions: Array) -> Dictionary:
	var result := {}
	if not hotspot_ready:
		return result
	for hid in hotspots.keys():
		var h: Dictionary = hotspots[hid]
		if not h.get("active", false):
			continue
		var radius: float = float(h.get("interest_radius_px", 0.0))
		if radius <= 0.0:
			continue  # Interest Area 미설정 zone
		var pos: Vector2 = h.world_pos
		var count := 0
		for pp in player_positions:
			if pp is Vector2 and pos.distance_to(pp) <= radius:
				count += 1
		if count == 0:
			continue
		result[str(hid)] = {
			"c": count,
			"m": float(h.get("spawn_rate_mult", 1.0)),
		}
	return result


# Debug/QA: zone pool + 현재 hotspots + interest_radius 설정된 zone 수
func debug_stats() -> Dictionary:
	var with_interest := 0
	for h in hotspots.values():
		if float(h.get("interest_radius_px", 0.0)) > 0.0:
			with_interest += 1
	return {
		"manifest_zones": manifest_zones.size(),
		"hotspots_total": hotspots.size(),
		"hotspots_active": hotspots.values().filter(func(h): return h.get("active", false)).size(),
		"hotspots_with_interest": with_interest,
	}
