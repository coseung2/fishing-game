extends SceneTree

const DataDBScript := preload("res://scripts/data/DataDB.gd")
const FishingDetectorScript := preload("res://scripts/fishing/FishingDetector.gd")
const MapSelectionScript := preload("res://scripts/ui/MapSelection.gd")
const RegionMapScript := preload("res://scripts/world/RegionMap.gd")

func _init() -> void:
	var failures := []

	# 0. Main 인스턴스 (Save 마이그레이션 함수용)
	var MainScene := load("res://scenes/Main.tscn") as PackedScene
	if MainScene == null:
		failures.append("could not load Main.tscn")
		print("\nSMOKE FAIL: no Main scene")
		quit(1)
		return
	var main := MainScene.instantiate()
	get_root().add_child(main)
	# _ready()가 즉시 실행될 수 있도록 한 프레임 대기 없이 호출
	# Main은 _ready에서 fishing을 시작하므로 시간이 걸릴 수 있음

	# 1. DataDB 맵 선택
	var keys := DataDBScript.get_map_selection_keys()
	if keys.size() != 4:
		failures.append("expected 4 map keys, got %d" % keys.size())
	for k in keys:
		var e := DataDBScript.get_map_selection_entry(String(k))
		if e.is_empty():
			failures.append("entry empty for %s" % k)
		if String(e.get("map_path", "")) == "":
			failures.append("map_path empty for %s" % k)
	# 알 수 없는 키
	if not DataDBScript.get_map_selection_entry("nope").is_empty():
		failures.append("unknown key returned non-empty")
	# is_map_selection_key
	for k in keys:
		if not DataDBScript.is_map_selection_key(String(k)):
			failures.append("is_map_selection_key false for %s" % k)
	if DataDBScript.is_map_selection_key(""):
		failures.append("is_map_selection_key true for empty")

	# 2. FishingDetector
	var det := FishingDetectorScript.new()
	var ok := det.setup({})
	if ok:
		failures.append("empty data should not be ready")
	if det.is_ready():
		failures.append("empty data reports ready")

	# base 맵
	var base_map_path := "res://assets/maps/fishery_overworld_tilemap_v26.json"
	var base_data := _load_json(base_map_path)
	if base_data.is_empty():
		failures.append("could not load base map JSON")
	else:
		det.setup(base_data)
		if not det.is_ready():
			failures.append("base detector not ready (no water cells?)")
		var stats := det.stats()
		print("[base] map_size=%s water=%d shore=%d" % [stats["map_size"], stats["water_cells"], stats["shore_cells"]])
		# base 맵은 우측에 water 분포. water cell 첫 번째 위치에서 테스트
		var base_ctx := Dictionary()
		if det.water_cells.size() > 0:
			var first_water: Dictionary = det.water_cells[0]
			var wp: Vector2 = first_water.world_pos
			var ctx := det.get_fishing_context(wp, Vector2(0, 1), "base", "day")
			print("[base] ctx (at first water): habitats=%s habitat=%s" % [ctx.get("habitats", []), ctx.get("habitat", "(none)")])
			if ctx.is_empty():
				failures.append("base detector returned empty context at first water cell")
		else:
			failures.append("base detector has no water_cells")

	# 지역 맵
	for map_key in ["equatorial", "mid_latitude", "polar"]:
		var map_path := "res://assets/maps/region_%s_map_v01.json" % map_key
		var d := _load_json(map_path)
		if d.is_empty():
			failures.append("could not load %s map JSON" % map_key)
			continue
		det.setup(d)
		if not det.is_ready():
			failures.append("%s detector not ready" % map_key)
		var stats := det.stats()
		print("[%s] map_size=%s water=%d shore=%d" % [map_key, stats["map_size"], stats["water_cells"], stats["shore_cells"]])
		var ctx := det.get_fishing_context(Vector2(520, 420), Vector2(0, 1), map_key, "day")
		print("[%s] ctx: habitats=%s habitat=%s" % [map_key, ctx.get("habitats", []), ctx.get("habitat", "(none)")])
		if ctx.is_empty():
			failures.append("%s detector returned empty context at spawn" % map_key)
		elif ctx.get("habitats", []).size() == 0:
			failures.append("%s context has no habitats" % map_key)

	# 3. MapSelection (in-tree test) + 시그널 검증
	var ms := MapSelectionScript.new()
	get_root().add_child(ms)
	# SceneTree._init에서 add_child만으로는 _ready가 호출 안 될 수 있음
	# _ready를 강제로 호출 (SceneTree이 idle 됐을 때 동기 실행 가능)
	if ms.buttons.is_empty():
		ms._build_ui()
		ms._ready() if ms.has_method("_ready") else null
		ms._build_ui()  # 안전망
	if not ms is CanvasLayer:
		failures.append("MapSelection not CanvasLayer")
	# 시그널을 받을 임시 콜백
	var sig_received := {"hit": false, "key": ""}
	ms.map_selected.connect(func(k: String) -> void:
		sig_received["hit"] = true
		sig_received["key"] = k
	)
	# 공개 API 확인
	if not ms.has_method("open"):
		failures.append("MapSelection missing open()")
	if not ms.has_method("close"):
		failures.append("MapSelection missing close()")
	# 버튼 카운트가 4개 (MAP_SELECTION_KEYS)
	if ms.buttons.size() != 4:
		failures.append("MapSelection button count: expected 4, got %d" % ms.buttons.size())
	for key in ms.buttons.keys():
		if not (ms.buttons[key] is Button):
			failures.append("MapSelection entry not Button: %s" % key)
		if String(key) not in ["base", "equatorial", "mid_latitude", "polar"]:
			failures.append("MapSelection unexpected key: %s" % key)
	ms.queue_free()

	# 4. RegionMap (class only, no node)
	if not (RegionMapScript.new()) is Node2D:
		failures.append("RegionMap not Node2D")

	# 5. FishSpawner 새 로직 - habitats 배열 매칭
	var FishSpawnerScript := preload("res://scripts/fishing/FishSpawner.gd")
	var spawner := FishSpawnerScript.new()
	var fake_catalog := [
		{"species_id": "test_common", "habitats": ["jungle_river"], "baits": ["worm"], "rarity": "common", "value": 10, "depth_min": 0.5, "depth_max": 4.0, "difficulty": 30.0},
		{"species_id": "test_legend", "habitats": ["tropical_breakwater"], "baits": ["worm"], "rarity": "legend", "value": 100, "depth_min": 1.0, "depth_max": 6.0, "difficulty": 70.0},
		{"species_id": "test_lake", "habitats": ["large_lake"], "baits": ["worm"], "rarity": "common", "value": 5, "depth_min": 0.2, "depth_max": 2.0, "difficulty": 20.0},
	]
	# habitat 정확 매칭
	var ctx_exact := {"habitat": "jungle_river", "habitats": ["jungle_river", "coral_lagoon"]}
	var r1 := spawner.roll(ctx_exact, "worm", 2.0, 4.0, 60.0, fake_catalog, 1, 1)
	if r1.is_empty() or String(r1.get("species_id", "")) != "test_common":
		failures.append("FishSpawner exact match failed: %s" % r1)
	# habitats 풀 매칭 (habitat 라벨이 비어있는 자유 낚시)
	var ctx_pool := {"habitat": "", "habitats": ["large_lake", "valley_stream"]}
	var r2 := spawner.roll(ctx_pool, "worm", 1.0, 2.0, 50.0, fake_catalog, 1, 1)
	if r2.is_empty() or String(r2.get("species_id", "")) != "test_lake":
		failures.append("FishSpawner pool match failed: %s" % r2)
	# 최종 fallback (bait만 매칭, common만)
	var ctx_fallback := {"habitat": "", "habitats": []}
	var r3 := spawner.roll(ctx_fallback, "worm", 1.0, 2.0, 50.0, fake_catalog, 1, 1)
	if r3.is_empty():
		failures.append("FishSpawner fallback returned empty")

	# 6. Save 마이그레이션 로직 (직접 함수 호출)
	var v1_map_key: String = main._v1_to_v2_map_key("equatorial")
	if v1_map_key != "equatorial":
		failures.append("v1→v2 migration: equatorial → got %s" % v1_map_key)
	var v1_unknown: String = main._v1_to_v2_map_key("atlantis")
	if v1_unknown != "base":
		failures.append("v1→v2 migration: unknown → expected base, got %s" % v1_unknown)
	var v1_ser_pos: Dictionary = main._serialize_map_positions({"base": Vector2(100, 200), "equatorial": [300.0, 400.0]})
	if v1_ser_pos.get("base", null) != [100.0, 200.0]:
		failures.append("serialize_map_positions Vector2: got %s" % v1_ser_pos)
	if v1_ser_pos.get("equatorial", null) != [300.0, 400.0]:
		failures.append("serialize_map_positions Array: got %s" % v1_ser_pos)
	var v1_deser: Dictionary = main._deserialize_map_positions({"base": [100.0, 200.0], "equatorial": [300.0, 400.0]})
	if v1_deser.get("base", null) != Vector2(100, 200):
		failures.append("deserialize_map_positions: got %s" % v1_deser)

	# Report
	if failures.is_empty():
		print("\nSMOKE OK")
		quit(0)
	else:
		print("\nSMOKE FAIL (%d):" % failures.size())
		for f in failures:
			print("  - %s" % f)
		quit(1)


func _load_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if not parsed is Dictionary:
		return {}
	return parsed
