class_name BreedingManager
extends RefCounted

const FishIndividualScript := preload("res://scripts/data/FishIndividual.gd")
const FishSpeciesScript := preload("res://scripts/data/FishSpecies.gd")


func compatible_pair(aquarium: Array) -> Array:
	for left in range(aquarium.size()):
		if not aquarium[left] is Dictionary:
			continue
		var parent_a: Dictionary = aquarium[left]
		var group_a := String(parent_a.get("body_group", ""))
		if group_a == "":
			continue
		for right in range(left + 1, aquarium.size()):
			if not aquarium[right] is Dictionary:
				continue
			var parent_b: Dictionary = aquarium[right]
			if String(parent_b.get("body_group", "")) == group_a:
				return [left, right]
	return []


func selected_pair(aquarium: Array, parent_a_index: int, parent_b_index: int) -> Array:
	if aquarium.size() < 2:
		return []
	var left := wrapi(parent_a_index, 0, aquarium.size())
	var right := wrapi(parent_b_index, 0, aquarium.size())
	if left == right:
		right = wrapi(left + 1, 0, aquarium.size())
	if pair_is_compatible(aquarium, left, right):
		return [left, right]
	var fallback := compatible_pair(aquarium)
	if fallback.size() >= 2:
		return fallback
	return []


func pair_is_compatible(aquarium: Array, left: int, right: int) -> bool:
	if left < 0 or right < 0 or left >= aquarium.size() or right >= aquarium.size() or left == right:
		return false
	if not aquarium[left] is Dictionary or not aquarium[right] is Dictionary:
		return false
	var parent_a: Dictionary = aquarium[left]
	var parent_b: Dictionary = aquarium[right]
	var body_group := String(parent_a.get("body_group", ""))
	return body_group != "" and body_group == String(parent_b.get("body_group", ""))


func preview_offspring(aquarium: Array, seed: int = 0) -> Dictionary:
	var pair := compatible_pair(aquarium)
	if pair.size() < 2:
		return {}
	return breed_pair(aquarium[int(pair[0])], aquarium[int(pair[1])], seed, false)


func preview_selected_offspring(aquarium: Array, parent_a_index: int, parent_b_index: int, seed: int = 0) -> Dictionary:
	var pair := selected_pair(aquarium, parent_a_index, parent_b_index)
	if pair.size() < 2:
		return {}
	return breed_pair(aquarium[int(pair[0])], aquarium[int(pair[1])], seed, false)


func offspring_hint(parent_a: Dictionary, parent_b: Dictionary, seed: int) -> Dictionary:
	var same_species := String(parent_a.get("species_id", "")) == String(parent_b.get("species_id", ""))
	var shine_chance := 6 + (8 if String(parent_a.get("genes", {}).get("shine", "none")) != "none" else 0) + (8 if String(parent_b.get("genes", {}).get("shine", "none")) != "none" else 0)
	var mutation_chance := 4 + (3 if not same_species else 0) + (5 if seed % 17 == 0 or seed % 23 == 0 else 0)
	var appeal_min := 1.0 + (float(parent_a.get("aquarium_appeal", parent_a.get("appeal", 1.0))) + float(parent_b.get("aquarium_appeal", parent_b.get("appeal", 1.0)))) * 0.12
	return {
		"shine_chance": clampi(shine_chance, 2, 42),
		"mutation_chance": clampi(mutation_chance, 2, 38),
		"appeal_min": appeal_min,
		"same_species": same_species,
	}


func breed_pair(parent_a: Dictionary, parent_b: Dictionary, seed: int, committed: bool = true) -> Dictionary:
	var a = FishIndividualScript.from_dict(parent_a)
	var b = FishIndividualScript.from_dict(parent_b)
	var child = a.offspring_with(b, child_id(parent_a, parent_b, seed), seed)
	var child_record: Dictionary = child.to_dict()
	child_record["species_id"] = String(parent_a.get("species_id", child_record.get("species_id", "")))
	child_record["body_group"] = String(parent_a.get("body_group", child_record.get("body_group", "")))
	child_record["habitat"] = String(parent_a.get("habitat", parent_b.get("habitat", "")))
	child_record["size"] = int(round((float(parent_a.get("size", 24)) + float(parent_b.get("size", 24))) * 0.52))
	child_record["dir"] = 1.0
	child_record["breeding_state"] = "offspring" if committed else "preview"
	return child_record


func child_id(parent_a: Dictionary, parent_b: Dictionary, seed: int) -> String:
	var species_id := String(parent_a.get("species_id", "fish"))
	return "%s_child_%d_%d" % [species_id, int(parent_a.get("generation", 0)) + int(parent_b.get("generation", 0)) + 1, seed]
