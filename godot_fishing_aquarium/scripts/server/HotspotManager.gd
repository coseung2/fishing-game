class_name HotspotManager
extends Node
##
# HotspotManager — 서버 권한 핫스팟 생성/소멸 (Phase 4)
#
# ServerWorld의 snapshot 브로드캐스트에 핫스팟 데이터를 포함시킨다.
# (별도 RPC 대신 기존 receive_world_snapshot에 데이터 추가)
##

const FishingDetectorScript := preload("res://scripts/fishing/FishingDetector.gd")

const HOTSPOT_SPAWN_INTERVAL := 30.0
const HOTSPOT_DURATION := 120.0
const MAX_HOTSPOTS := 5
const MIN_WATER_CELLS := 10

var map_path := "res://assets/maps/fishery_overworld_tilemap_v26.json"
var detector: FishingDetector
var hotspots: Dictionary = {}  # hotspot_id -> {id, world_pos, spawn_time, active}
var next_hotspot_id := 0
var spawn_timer := 0.0
var hotspot_ready := false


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
	print("[HOTSPOT] loaded %s — %d water cells" % [map_path, detector.water_cells.size()])
	if detector.water_cells.size() >= MIN_WATER_CELLS:
		hotspot_ready = true
		_spawn_hotspot()


func _process(delta: float) -> void:
	if not hotspot_ready:
		return
	var now := Time.get_ticks_msec() / 1000.0
	# 소멸 체크
	for hid in hotspots.keys():
		var h: Dictionary = hotspots[hid]
		if not h.get("active", false):
			continue
		if now - h.get("spawn_time", now) >= HOTSPOT_DURATION:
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
	var candidates: Array = []
	for cell in detector.water_cells:
		var kind: String = String(cell.get("kind", ""))
		if "water" in kind:
			candidates.append(cell)
	if candidates.is_empty():
		candidates = detector.water_cells.duplicate()
	var cell: Variant = candidates[randi() % candidates.size()]
	var world_pos: Vector2 = cell.get("world_pos", Vector2.ZERO)
	var hid := next_hotspot_id
	next_hotspot_id += 1
	hotspots[hid] = {
		"id": hid,
		"world_pos": world_pos,
		"spawn_time": Time.get_ticks_msec() / 1000.0,
		"active": true,
	}
	print("[HOTSPOT] spawned #%d at (%.0f, %.0f)" % [hid, world_pos.x, world_pos.y])


# ServerWorld가 snapshot broadcast에 포함시킬 핫스팟 데이터 반환
func get_snapshot_data() -> Dictionary:
	if not hotspot_ready:
		return {}
	var now := Time.get_ticks_msec() / 1000.0
	var packed := {}
	for hid in hotspots.keys():
		var h: Dictionary = hotspots[hid]
		var remaining: float = HOTSPOT_DURATION - (now - h.get("spawn_time", now))
		packed[str(hid)] = {
			"p": [h.world_pos.x, h.world_pos.y],
			"a": h.get("active", false),
			"r": maxf(0.0, remaining),
		}
	return packed
