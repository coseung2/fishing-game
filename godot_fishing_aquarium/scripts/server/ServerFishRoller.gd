class_name ServerFishRoller
extends RefCounted
##
# ServerFishRoller — Server-authoritative fish rolling for casting RPC
#
# Lightweight wrapper around FishSpawner for headless server.
# Maintains the canonical fish catalog (same as Main.gd fish_catalog) and
# provides roll() to generate fish_data for start_fight.
#
# On the server there's no UI/spot-picker, so we use a default habitat
# and the player's equipped bait (from server-side state).
##

const FishSpawnerScript := preload("res://scripts/fishing/FishSpawner.gd")

# Canonical fish catalog (mirror of Main.gd lines 212-222)
const FISH_CATALOG: Array = [
	{"name": "송사리", "habitats": ["river", "lake"], "baits": ["worm"], "rarity": "common", "value": 7, "appeal": 1, "speed": 0.9, "difficulty": 18, "pattern": "steady", "depth_min": 0.3, "depth_max": 1.2},
	{"name": "붕어", "habitats": ["lake"], "baits": ["worm", "shrimp"], "rarity": "common", "value": 12, "appeal": 2, "speed": 0.65, "difficulty": 24, "pattern": "steady", "depth_min": 1.0, "depth_max": 2.5},
	{"name": "청줄돔", "habitats": ["sea"], "baits": ["shrimp", "lure"], "rarity": "common", "value": 14, "appeal": 2, "speed": 1.1, "difficulty": 28, "pattern": "dash", "depth_min": 1.0, "depth_max": 3.5},
	{"name": "비단잉어", "habitats": ["lake"], "baits": ["worm", "shrimp"], "rarity": "uncommon", "value": 28, "appeal": 5, "speed": 0.72, "difficulty": 38, "pattern": "steady", "depth_min": 1.0, "depth_max": 2.8},
	{"name": "은어", "habitats": ["river"], "baits": ["lure", "worm"], "rarity": "uncommon", "value": 32, "appeal": 5, "speed": 1.35, "difficulty": 44, "pattern": "dash", "depth_min": 0.4, "depth_max": 1.6},
	{"name": "메기", "habitats": ["river", "lake"], "baits": ["minnow", "shrimp"], "rarity": "rare", "value": 58, "appeal": 9, "speed": 0.55, "difficulty": 58, "pattern": "dive", "depth_min": 2.0, "depth_max": 5.0},
	{"name": "야광해파리", "habitats": ["sea"], "baits": ["shrimp"], "rarity": "rare", "value": 68, "appeal": 12, "speed": 0.45, "difficulty": 48, "pattern": "erratic", "depth_min": 2.0, "depth_max": 6.5},
	{"name": "대물 농어", "habitats": ["lake", "sea"], "baits": ["lure", "minnow"], "rarity": "rare", "value": 82, "appeal": 14, "speed": 1.2, "difficulty": 70, "pattern": "dash", "depth_min": 1.0, "depth_max": 4.0},
	{"name": "황금참치", "habitats": ["sea"], "baits": ["minnow", "lure"], "rarity": "legend", "value": 150, "appeal": 24, "speed": 1.45, "difficulty": 88, "pattern": "dive", "depth_min": 5.0, "depth_max": 9.0},
]

var spawner: FishSpawnerScript
var _bait_key: String = "worm"


func _init() -> void:
	spawner = FishSpawnerScript.new()


## Set the default bait key for this session
func set_bait(bait: String) -> void:
	_bait_key = bait


## Roll a fish for the given fishing context.
## Returns fish_data Dictionary (empty if no fish available)
func roll(hotspot_mult: float = 1.0) -> Dictionary:
	# Build a minimal fishing spot for FishSpawner.roll()
	# On the server we can't pick a UI spot, so we default to "lake"
	# with fallback habitats
	var spot := {
		"habitat": "lake",
		"habitats": ["lake", "river", "sea"],
	}
	
	var fish_data := spawner.roll(
		spot,
		_bait_key,
		1.2,   # default bait_depth
		3.0,   # default bottom_depth
		30.0,  # default cast_distance
		FISH_CATALOG,
		1,     # default hook_setup
		1,     # default rod_tier
	)
	return fish_data


## Build default tackle_data for starting a fight (mirrors client defaults)
func default_tackle() -> Dictionary:
	return {
		"bottom_depth": 3.0,
		"float_depth_m": 1.2,
		"line_strength": 104.0,
		"line_control": 1.0,
		"hook_hold": 1.0,
		"rod_tier": 1,
		"distance": 30.0,
	}
