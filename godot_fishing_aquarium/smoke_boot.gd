# Сигнал 확인용 임시 스크립트: is_walkable + map_selection
extends Node2D

var Main

func _ready() -> void:
	# 메인 scene의 root 찾기
	await get_tree().process_frame
	Main = get_node("/root/Main")
	if Main == null:
		print("FAIL: Main node not found")
		get_tree().quit(1)
		return
	_run_tests()
	get_tree().quit(0)

func _run_tests() -> void:
	var failures := []
	
	# 1. is_walkable 테스트
	var test_positions := [
		Vector2(260, 420),
		Vector2(270, 420),
		Vector2(250, 420),
		Vector2(260, 430),
		Vector2(260, 410),
	]
	for pos in test_positions:
		var w := Main.is_walkable(pos)
		var w_info := "walkable" if w else "BLOCKED"
		print("is_walkable(%0.1f,%0.1f)=%s" % [pos.x, pos.y, w_info])
		if not w:
			failures.append("pos blocked: %0.1f,%0.1f" % [pos.x, pos.y])
	
	# 2. MapSelection 열기 + key click 시뮬레이션
	var map_sel := Main.get_node("MapSelectionLayer") if Main.has_node("MapSelectionLayer") else null
	if map_sel == null:
		print("MapSelectionLayer not found (not added yet)")
		# 직접 열어보기
		Main.open_map_selection()
		await get_tree().process_frame
		map_sel = Main.get_node("MapSelectionLayer")
		if map_sel:
			print("open_map_selection: OK, visible=%s" % map_sel.visible)
		else:
			print("open_map_selection: FAILED - not created")
			failures.append("map_selection_layer creation failed")
	else:
		print("MapSelectionLayer already exists, visible=%s" % map_sel.visible)
	
	# 3. 맵 전환 시뮬레이션 (equatorial)
	if map_sel and map_sel.visible:
		# 키보드로 navigate + select 모방
		print("Simulating map selection for 'equatorial'...")
		Main._on_map_selection_chosen("equatorial")
		await get_tree().process_frame
		print("After selection: current_map_key=%s, current_world_size=%s, player_pos=%s" % [
			Main.current_map_key, Main.current_world_size, Main.player_pos
		])
		if Main.current_map_key != "equatorial":
			failures.append("map did NOT change to equatorial")
	
	# 4. 현재 상태 출력
	print("--- STATE DUMP ---")
	print("current_map_key=%s" % Main.current_map_key)
	print("active_region_key=%s" % Main.active_region_key)
	print("current_world_size=%s" % Main.current_world_size)
	print("player_pos=%s" % Main.player_pos)
	print("view_mode=%d phase=%d main_menu_visible=%s" % [Main.view_mode, Main.phase, Main.main_menu_visible])
	print("fishing_spots count=%d" % Main.fishing_spots.size())
	print("base_fishing_spots count=%d" % Main.base_fishing_spots.size())
	print("--- FAILURES ---")
	for f in failures:
		print("FAIL: %s" % f)
	if failures.is_empty():
		print("ALL CHECKS PASSED")
