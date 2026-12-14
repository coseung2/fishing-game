class_name FishSpecies
extends RefCounted

const CATALOG_FIELDS := [
	"species_id",
	"name",
	"habitats",
	"baits",
	"rarity",
	"value",
	"appeal",
	"color",
	"speed",
	"difficulty",
	"pattern",
	"depth_min",
	"depth_max",
	"asset_key",
	"turn_asset_key",
	# Phase 8c: 물리 파라미터 (선택, 없으면 기존 필드에서 자동 매핑)
	"burst_speed",
	"turn_rate",
	"direction_change_frequency",
	"stamina_drain_rate",
	"preferred_depth_bias",
	"drag_profile",
]

const INDIVIDUAL_FIELDS := [
	"individual_id",
	"species_id",
	"habitat",
	"size",
	"dir",
	"bait",
	"hook_depth",
	"bottom_depth",
	"cast_distance",
	"depth_score",
	"body_group",
	"genes",
	"parents",
	"generation",
	"mutation_flags",
	"rarity_score",
	"aquarium_appeal",
	"breeding_state",
]

const NAME_TO_ID := {
	"송사리": "minnow",
	"붕어": "carp",
	"청줄돔": "sea_bream",
	"비단잉어": "golden_carp",
	"은어": "ayu",
	"메기": "catfish",
	"야광해파리": "jellyfish",
	"대물 농어": "bass",
	"황금참치": "golden_tuna",
}

const BODY_GROUP_BY_SPECIES := {
	"minnow": "minnow_like",
	"ayu": "minnow_like",
	"carp": "carp_like",
	"golden_carp": "carp_like",
	"catfish": "catfish_like",
}


static func species_id_for(fish: Dictionary) -> String:
	var existing := String(fish.get("species_id", ""))
	if existing != "":
		return existing
	return String(NAME_TO_ID.get(String(fish.get("name", "")), "unknown"))


static func body_group_for_species(species_id: String) -> String:
	return String(BODY_GROUP_BY_SPECIES.get(species_id, ""))


static func ensure_catalog_species_ids(catalog: Array) -> Array:
	var output := []
	for item in catalog:
		if item is Dictionary:
			var fish: Dictionary = item.duplicate(true)
			fish["species_id"] = species_id_for(fish)
			output.append(fish)
	return output


static func catalog_by_species_id(catalog: Array, species_id: String) -> Dictionary:
	for item in catalog:
		if item is Dictionary:
			var fish: Dictionary = item
			if species_id_for(fish) == species_id:
				return fish.duplicate(true)
	return {}


static func individual_save_record(fish: Dictionary) -> Dictionary:
	var record := {}
	for field in INDIVIDUAL_FIELDS:
		if fish.has(field):
			record[field] = fish[field]
	if not record.has("species_id"):
		record["species_id"] = species_id_for(fish)
	return record


static func hydrate_individual(record: Dictionary, catalog: Array) -> Dictionary:
	var species_id := String(record.get("species_id", ""))
	var fish := catalog_by_species_id(catalog, species_id)
	if fish.is_empty():
		fish = catalog_by_species_id(catalog, species_id_for(record))
	if fish.is_empty() and not catalog.is_empty() and catalog[0] is Dictionary:
		fish = catalog[0].duplicate(true)
	for field in INDIVIDUAL_FIELDS:
		if record.has(field):
			fish[field] = record[field]
	if not fish.has("species_id"):
		fish["species_id"] = species_id_for(fish)
	return fish


# ── Phase 8c: 물리 파라미터 매핑 ──

static func physics_profile_for(fish: Dictionary) -> Dictionary:
	## 기존 speed/difficulty/pattern에서 물리 파라미터 추론.
	## catalog에 신규 필드가 있으면 우선 사용, 없으면 기본 매핑.
	var pattern := String(fish.get("pattern", "steady"))
	var speed := float(fish.get("speed", 1.0))
	var difficulty := float(fish.get("difficulty", 24.0))

	return {
		"burst_speed": float(fish.get("burst_speed", speed * (1.4 if pattern == "dash" else 1.0))),
		"turn_rate": float(fish.get("turn_rate", 1.0 + speed * 0.6)),
		"direction_change_frequency": float(fish.get("direction_change_frequency", 0.5 + speed * 0.35)),
		"stamina_drain_rate": float(fish.get("stamina_drain_rate", 1.0 + difficulty / 80.0)),
		"preferred_depth_bias": float(fish.get("preferred_depth_bias", 0.0)),
		"drag_profile": String(fish.get("drag_profile", pattern)),
	}
