class_name AquariumScoreCalculator
extends RefCounted
##
# AquariumScoreCalculator — 수족관 매력도/세트보너스/수익 계산
#
# Phase 0 (Codex Merge): 순수 계산 함수. 의존성 주입으로 테스트 용이.
#  - fish_appeal + decor_appeal + comfort_bonus + set_bonus = total_appeal
#  - income_multiplier = 활성 세트들의 곱연산
##

const AquariumDataRef := preload("res://scripts/data/AquariumData.gd")


# ---- 공개 API ----

static func calculate(
	fish_slots: Array,
	decorations: Array,
	species_catalog: Dictionary,
	decor_catalog: Dictionary,
	set_bonuses: Dictionary
) -> AquariumDataRef.AquariumScoreResult:

	var result := AquariumDataRef.AquariumScoreResult.new()

	result.fish_appeal = _sum_fish_appeal(fish_slots, species_catalog)
	result.decor_appeal = _sum_decor_appeal(decorations, decor_catalog)

	var set_result := _evaluate_sets(fish_slots, decorations, decor_catalog, species_catalog, set_bonuses)
	result.active_sets = set_result.active_sets
	result.set_details = set_result.set_details
	result.set_bonus = set_result.set_bonus_appeal
	result.income_multiplier = set_result.income_multiplier
	result.comfort_bonus = set_result.comfort_bonus

	result.total_appeal = result.fish_appeal + result.decor_appeal + result.comfort_bonus + result.set_bonus

	return result


# ---- 매력도 합산 ----

static func _sum_fish_appeal(fish_slots: Array, species_catalog: Dictionary) -> int:
	var total := 0
	for i in fish_slots.size():
		var species_id = fish_slots[i].species_id if fish_slots[i] else ""
		var species_data: Dictionary = species_catalog.get(species_id, {})
		total += int(species_data.get("base_appeal", species_data.get("appeal", 0)))
	return total


static func _sum_decor_appeal(decorations: Array, decor_catalog: Dictionary) -> int:
	var total := 0
	for i in decorations.size():
		var item_id = decorations[i].item_id if decorations[i] else ""
		var item_data: Dictionary = decor_catalog.get(item_id, {})
		total += int(item_data.get("appeal", 0))
	return total


# ---- 세트 보너스 평가 ----


static func _evaluate_sets(
	fish_slots: Array,
	decorations: Array,
	decor_catalog: Dictionary,
	species_catalog: Dictionary,
	set_bonuses: Dictionary
) -> Dictionary:

	var active_sets: Array[String] = []
	var set_details := {}
	var total_income_multiplier := 1.0
	var total_comfort_bonus := 0
	var set_bonus_appeal := 0

	# 어종 habitat/rarity 카운트
	var fish_habitat_count := {}
	var fish_rarity_count := {}
	var total_fish := fish_slots.size()

	for i in fish_slots.size():
		var slot = fish_slots[i]
		var species_id = slot.species_id if slot else ""
		var sp: Dictionary = species_catalog.get(species_id, {})
		var habitat := String(sp.get("region", sp.get("habitat", "")))
		var rarity := String(sp.get("rarity", ""))
		if habitat != "":
			fish_habitat_count[habitat] = fish_habitat_count.get(habitat, 0) + 1
		if rarity != "":
			fish_rarity_count[rarity] = fish_rarity_count.get(rarity, 0) + 1

	# 장식 tag/theme 카운트
	var decor_tag_count := {}
	var decor_theme_count := {}

	for i in decorations.size():
		var slot = decorations[i]
		var item = decor_catalog.get(slot.item_id if slot else "", {})
		for tag in item.get("tags", []):
			var t := String(tag)
			decor_tag_count[t] = decor_tag_count.get(t, 0) + 1
		var theme := String(item.get("theme", ""))
		if theme != "":
			decor_theme_count[theme] = decor_theme_count.get(theme, 0) + 1

	# 각 세트 평가
	for set_id in set_bonuses:
		var bonus := set_bonuses[set_id] as Dictionary
		var active := true

		if bonus.get("decor_tag_reqs", {}).size() > 0:
			for tag in bonus["decor_tag_reqs"]:
				if decor_tag_count.get(tag, 0) < bonus["decor_tag_reqs"][tag]:
					active = false
					break
			if not active:
				set_details[set_id] = false
				continue

		if bonus.get("decor_theme_reqs", {}).size() > 0:
			for theme in bonus["decor_theme_reqs"]:
				if decor_theme_count.get(theme, 0) < bonus["decor_theme_reqs"][theme]:
					active = false
					break
			if not active:
				set_details[set_id] = false
				continue

		if bonus.get("fish_habitat_reqs", {}).size() > 0:
			for habitat in bonus["fish_habitat_reqs"]:
				if fish_habitat_count.get(habitat, 0) < bonus["fish_habitat_reqs"][habitat]:
					active = false
					break
			if not active:
				set_details[set_id] = false
				continue

		if bonus.get("fish_rarity_reqs", {}).size() > 0:
			for rarity in bonus["fish_rarity_reqs"]:
				if fish_rarity_count.get(rarity, 0) < bonus["fish_rarity_reqs"][rarity]:
					active = false
					break
			if not active:
				set_details[set_id] = false
				continue

		# 물고기 최소 마리수 (특정 서식지/희귀도 중 하나라도 매칭)
		var min_count := int(bonus.get("fish_min_count", 0))
		if min_count > 0:
			var habitat_any: Array = bonus.get("_fish_habitat_any", [])
			var matching_fish := 0
			if not habitat_any.is_empty():
				for h in habitat_any:
					matching_fish += fish_habitat_count.get(String(h), 0)
			else:
				matching_fish = total_fish
			if matching_fish < min_count:
				active = false
				set_details[set_id] = false
				continue

		# 조건 통과 → 세트 활성
		active_sets.append(set_id)
		set_details[set_id] = true

		total_income_multiplier *= float(bonus.get("income_multiplier", 1.0))
		total_comfort_bonus += int(bonus.get("comfort_bonus", 0))
		set_bonus_appeal += 10

	return {
		"active_sets": active_sets,
		"set_details": set_details,
		"income_multiplier": total_income_multiplier,
		"comfort_bonus": total_comfort_bonus,
		"set_bonus_appeal": set_bonus_appeal,
	}
