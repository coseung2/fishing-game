class_name HudTextBuilder
extends RefCounted


func build_fight_text(state: Dictionary) -> String:
	var fishing := _fishing_state(state)
	if fishing.is_empty() or String(state.get("phase_name", state.get("phase", ""))) == "none":
		return "장력 -  거리 -  피로도 -"
	var side := float(fishing.get("fish_side", 0.0))
	var side_text := fight_side_label(side)
	var timing_text := " HIT" if float(fishing.get("strike_window", 0.0)) > 0.0 else ""
	return "장력 %d%%  거리 %dm  수심 %.1f/%.1fm  방향 %s%s" % [
		int(fishing.get("tension", 0)),
		int(fishing.get("distance", 0)),
		float(fishing.get("fish_depth", 0.0)),
		float(fishing.get("bottom_depth", 0.0)),
		side_text,
		timing_text,
	]


func build_gear_text(state: Dictionary) -> String:
	var line_setup: Dictionary = state.get("line_setup", {})
	var hook_setup: Dictionary = state.get("hook_setup", {})
	return "T%d  Z %s  X %s  C %.1fm" % [
		int(state.get("rod_tier", 1)),
		String(line_setup.get("label", "-")),
		String(hook_setup.get("label", "-")),
		float(state.get("float_depth_m", 0.0)),
	]


func build_bait_text(state: Dictionary) -> String:
	return "Q/E 미끼: %s x%d" % [
		String(state.get("bait_label", "-")),
		int(state.get("bait_count", 0)),
	]


func build_top_text(state: Dictionary) -> String:
	return "낚시 수족관  |  골드 %dG  미끼 %s x%d  가방 %d/%d  낚싯대 T%d/10" % [
		int(state.get("gold", 0)),
		String(state.get("bait_label", "-")),
		int(state.get("bait_count", 0)),
		int(state.get("bag_count", 0)),
		int(state.get("bag_limit", 8)),
		int(state.get("rod_tier", 1)),
	]


func build_fishery_panel_text(state: Dictionary) -> String:
	var line_setup: Dictionary = state.get("line_setup", {})
	var hook_setup: Dictionary = state.get("hook_setup", {})
	return "[b]낚시 준비[/b]\n줄 Z: %s · 장력 한계 %d\n바늘 X: %s\n찌 C/Shift+C: %.1fm\n미끼 Q/E: %s x%d\n\n[b]운영[/b]\nR 티어업 비용: %sG\nB 선택 미끼 5개 구매\nG 가방 판매\n\n[b]최근 로그[/b]\n%s" % [
		String(line_setup.get("label", "-")),
		int(line_setup.get("strength", 0)) + int(state.get("rod_tier", 1)) * 2,
		String(hook_setup.get("label", "-")),
		float(state.get("float_depth_m", 0.0)),
		String(state.get("bait_label", "-")),
		int(state.get("bait_count", 0)),
		String(state.get("rod_upgrade_cost", "-")),
		"\n".join(state.get("log", [])),
	]


func build_aquarium_panel_text(state: Dictionary) -> String:
	return "[b]운영[/b]\n전시 %d/%d\n초당 수익 %.1fG\n보너스 x%.2f\n\n[b]전시 목록[/b]\n%s" % [
		int(state.get("aquarium_count", 0)),
		int(state.get("tank_limit", 0)),
		float(state.get("income_per_second", 0.0)),
		float(state.get("bonus_multiplier", 1.0)),
		String(state.get("aquarium_list", "전시 물고기 없음")),
	]


func build_collection_panel_text(state: Dictionary) -> String:
	return "발견 %d/%d\n\n%s" % [
		int(state.get("discovered_count", 0)),
		int(state.get("fish_count", 0)),
		String(state.get("collection_text", "")),
	]


func fight_side_label(side: float) -> String:
	if side < -0.22:
		return "좌"
	if side > 0.22:
		return "우"
	return "중"


func _fishing_state(state: Dictionary) -> Dictionary:
	if state.has("current_fishing") and state["current_fishing"] is Dictionary:
		return state["current_fishing"]
	return state
