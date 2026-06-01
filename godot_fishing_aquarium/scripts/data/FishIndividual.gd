class_name FishIndividual
extends RefCounted

const DEFAULT_GENES := {
	"body_color": "gold",
	"secondary_color": "cream",
	"pattern": "spots",
	"tail_type": "round",
	"fin_type": "short",
	"shine": "none",
	"size_scale": 1.0,
}

var individual_id := ""
var species_id := ""
var body_group := ""
var genes := {}
var parents := []
var generation := 0
var mutation_flags := []
var rarity_score := 1.0
var aquarium_appeal := 1.0


static func create_default(id: String, species: String, group: String, overrides: Dictionary = {}) -> RefCounted:
	var fish := new()
	fish.individual_id = id
	fish.species_id = species
	fish.body_group = group
	fish.genes = DEFAULT_GENES.duplicate(true)
	for key in overrides.keys():
		fish.genes[key] = overrides[key]
	fish.rarity_score = fish.calculate_rarity_score()
	fish.aquarium_appeal = 1.0 + (fish.rarity_score - 1.0) * 0.35
	return fish


static func from_dict(data: Dictionary) -> RefCounted:
	var fish := new()
	fish.individual_id = String(data.get("individual_id", ""))
	fish.species_id = String(data.get("species_id", ""))
	fish.body_group = String(data.get("body_group", ""))
	fish.genes = DEFAULT_GENES.duplicate(true)
	var saved_genes: Dictionary = data.get("genes", {})
	for key in saved_genes.keys():
		fish.genes[key] = saved_genes[key]
	fish.parents = data.get("parents", [])
	fish.generation = int(data.get("generation", 0))
	fish.mutation_flags = data.get("mutation_flags", [])
	fish.rarity_score = float(data.get("rarity_score", fish.calculate_rarity_score()))
	fish.aquarium_appeal = float(data.get("aquarium_appeal", 1.0 + (fish.rarity_score - 1.0) * 0.35))
	return fish


func to_dict() -> Dictionary:
	return {
		"individual_id": individual_id,
		"species_id": species_id,
		"body_group": body_group,
		"genes": genes.duplicate(true),
		"parents": parents.duplicate(true),
		"generation": generation,
		"mutation_flags": mutation_flags.duplicate(true),
		"rarity_score": rarity_score,
		"aquarium_appeal": aquarium_appeal,
	}


func offspring_with(other: RefCounted, child_id: String, seed: int = 0) -> RefCounted:
	var child := new()
	child.individual_id = child_id
	child.species_id = species_id
	child.body_group = body_group
	child.parents = [individual_id, other.individual_id]
	child.generation = max(generation, other.generation) + 1
	child.genes = {}
	var keys := DEFAULT_GENES.keys()
	for index in range(keys.size()):
		var key: String = keys[index]
		var use_self := ((seed + index) % 2) == 0
		child.genes[key] = genes.get(key, DEFAULT_GENES[key]) if use_self else other.genes.get(key, DEFAULT_GENES[key])
	child._apply_deterministic_mutation(seed)
	child.rarity_score = child.calculate_rarity_score()
	child.aquarium_appeal = 1.0 + (child.rarity_score - 1.0) * 0.35
	return child


func calculate_rarity_score() -> float:
	var score := 1.0
	if String(genes.get("shine", "none")) != "none":
		score += 0.8
	if String(genes.get("tail_type", "round")) in ["fan", "veil"]:
		score += 0.35
	if String(genes.get("pattern", "none")) not in ["none", "spots"]:
		score += 0.25
	score += max(0.0, float(genes.get("size_scale", 1.0)) - 1.0) * 0.5
	return score


func _apply_deterministic_mutation(seed: int) -> void:
	if seed % 17 == 0:
		genes["shine"] = "silver"
		mutation_flags.append("shine_silver")
	if seed % 23 == 0:
		genes["pattern"] = "gradient"
		mutation_flags.append("pattern_gradient")
