class_name ProgressionManager
extends RefCounted


func rod_upgrade_cost(rod_tier: int) -> int:
	return int(85.0 * pow(float(rod_tier + 1), 1.65))


func current_tier_quest(rod_tier: int, metrics: Dictionary, aquarium: Array, discovered: Array) -> Dictionary:
	var next_tier: int = min(rod_tier + 1, 10)
	var habitat_counts := count_by(aquarium, "habitat")
	var has_set := false
	for value in habitat_counts.values():
		if int(value) >= 3:
			has_set = true

	var caught := int(metrics.get("caught", 0))
	var rare := int(metrics.get("rare", 0))
	var earned := int(metrics.get("earned", 0))
	var goals := {
		2: {"label": "물고기 1마리 잡기", "done": caught >= 1, "progress": "%d/1" % caught},
		3: {"label": "수족관에 2마리 전시", "done": aquarium.size() >= 2, "progress": "%d/2" % aquarium.size()},
		4: {"label": "도감 3종 발견", "done": discovered.size() >= 3, "progress": "%d/3" % discovered.size()},
		5: {"label": "희귀어 1마리 잡기", "done": rare >= 1, "progress": "%d/1" % rare},
		6: {"label": "수족관 세트 보너스 만들기", "done": has_set, "progress": "세트 %s" % ("완료" if has_set else "없음")},
		7: {"label": "도감 6종 발견", "done": discovered.size() >= 6, "progress": "%d/6" % discovered.size()},
		8: {"label": "누적 판매/수익 1200G", "done": earned >= 1200, "progress": "%d/1200" % earned},
		9: {"label": "희귀어 3마리 잡기", "done": rare >= 3, "progress": "%d/3" % rare},
		10: {"label": "황금참치 발견", "done": discovered.has("황금참치"), "progress": "발견" if discovered.has("황금참치") else "미발견"},
	}
	return goals.get(next_tier, {"label": "티어 10 완료", "done": true, "progress": "완료"})


func quest_for_next_tier_done(rod_tier: int, metrics: Dictionary, aquarium: Array, discovered: Array) -> bool:
	return bool(current_tier_quest(rod_tier, metrics, aquarium, discovered).get("done", false))


static func count_by(items: Array, key: String) -> Dictionary:
	var counts := {}
	for item in items:
		if item is Dictionary:
			var value := String(item.get(key, "unknown"))
			counts[value] = int(counts.get(value, 0)) + 1
	return counts


static func habitat_label(habitat: String) -> String:
	return {"river": "강", "lake": "호수", "sea": "바다"}.get(habitat, habitat)
