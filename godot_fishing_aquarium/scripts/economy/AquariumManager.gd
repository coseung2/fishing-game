class_name AquariumManager
extends RefCounted


func total_appeal(aquarium: Array) -> float:
	var value := 0.0
	for fish in aquarium:
		if fish is Dictionary:
			value += float(fish.get("appeal", 0.0)) + float(fish.get("size", 0.0)) / 36.0
	return value


func bonuses(aquarium: Array) -> Array:
	var result := []
	var habitat_counts := count_by(aquarium, "habitat")
	for habitat in habitat_counts:
		if int(habitat_counts[habitat]) >= 3:
			result.append({"label": "%s 세트" % habitat_label(habitat), "mult": 1.12})

	var rare_count := 0
	for fish in aquarium:
		if fish is Dictionary:
			var rarity := String(fish.get("rarity", ""))
			if rarity == "rare" or rarity == "legend":
				rare_count += 1
	if rare_count >= 2:
		result.append({"label": "희귀 전시", "mult": 1.18})
	return result


func bonus_multiplier(aquarium: Array) -> float:
	var mult := 1.0
	for bonus in bonuses(aquarium):
		if bonus is Dictionary:
			mult *= float(bonus.get("mult", 1.0))
	return mult


func income_per_second(aquarium: Array, rod_tier: int) -> float:
	return bonus_multiplier(aquarium) * (total_appeal(aquarium) * 0.08 + float(rod_tier) * 0.03)


func can_exhibit(aquarium: Array, tank_limit: int) -> bool:
	return aquarium.size() < tank_limit


func visitors_per_minute(aquarium: Array, decoration_appeal: float, ticket_price: int) -> float:
	if aquarium.is_empty():
		return 0.0
	var appeal := total_appeal(aquarium) + decoration_appeal
	var fair_price := clampf(1.5 + sqrt(appeal) * .24, 1.5, 4.5)
	var demand := exp(-pow(float(ticket_price) / fair_price, 2.0) * .45)
	return (6.0 + appeal * 1.35) * bonus_multiplier(aquarium) * demand


func admission_income(aquarium: Array, decoration_appeal: float, ticket_price: int) -> float:
	return visitors_per_minute(aquarium, decoration_appeal, ticket_price) * ticket_price / 60.0


static func count_by(items: Array, key: String) -> Dictionary:
	var counts := {}
	for item in items:
		if item is Dictionary:
			var value := String(item.get(key, "unknown"))
			counts[value] = int(counts.get(value, 0)) + 1
	return counts


static func habitat_label(habitat: String) -> String:
	return {"river": "강", "lake": "호수", "sea": "바다"}.get(habitat, habitat)
