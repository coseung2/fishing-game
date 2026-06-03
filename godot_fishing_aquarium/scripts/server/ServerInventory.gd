class_name ServerInventory
extends RefCounted
##
# ServerInventory — Server-authoritative per-player inventory
#
# Tracks all player progression (gold, bait, equipment, bag) on the server
# side so clients cannot cheat. Provides validation and serialization.
#
# Matches Main.gd constants (LINE_SETUPS, HOOK_SETUPS, BAIT_KEYS) exactly.
##

# Mirror of Main.gd constants — keep in sync
const BAIT_KEYS := ["worm", "shrimp", "minnow", "lure"]
const LINE_SETUPS := [
	{"label": "1.5호", "strength": 84.0, "control": 1.18, "cost": 0},
	{"label": "2.5호", "strength": 104.0, "control": 1.0, "cost": 24},
	{"label": "4호", "strength": 126.0, "control": 0.84, "cost": 42},
]
const HOOK_SETUPS := [
	{"label": "작은 바늘", "bite": 1.18, "hold": 0.82},
	{"label": "표준 바늘", "bite": 1.0, "hold": 1.0},
	{"label": "대물 바늘", "bite": 0.78, "hold": 1.28},
]

const BAIT_CATALOG := {
	"worm": {"label": "지렁이", "cost": 3},
	"shrimp": {"label": "새우", "cost": 6},
	"minnow": {"label": "피라미", "cost": 10},
	"lure": {"label": "루어", "cost": 15},
}

const ROD_UPGRADE_COST_BASE := 80
const ROD_MAX_TIER := 10

# --- State ---
var peer_id: int = 0

var gold: float = 80.0
var bait: Dictionary = {"worm": 10, "shrimp": 4, "minnow": 2, "lure": 3}
var selected_bait: String = "worm"
var rod_tier: int = 1
var line_setup: int = 0  # index into LINE_SETUPS
var hook_setup: int = 1  # index into HOOK_SETUPS (standard)
var bag: Array = []  # caught fish waiting to be sold/exhibited
var aquarium: Array = []  # exhibited fish
var discovered: Array = []
var discovered_by_region: Dictionary = {}
var metrics: Dictionary = {"caught": 0, "failed": 0, "rare": 0}

# Non-persistent: current fishing session equipment state
var float_depth_m: float = 1.2

# --- Ranks ---
var current_rod_upgrade_cost: int = 0


func _init(p_id: int = 0) -> void:
	peer_id = p_id
	_recalc_upgrade_cost()


## Build tackle data for fight start based on actual equipment
func build_tackle_data() -> Dictionary:
	return {
		"bottom_depth": 3.0,
		"float_depth_m": float_depth_m,
		"line_strength": LINE_SETUPS[line_setup].strength,
		"line_control": LINE_SETUPS[line_setup].control,
		"hook_hold": HOOK_SETUPS[hook_setup].hold,
		"rod_tier": rod_tier,
		"distance": 30.0,
	}


## Get hook bite multiplier
func get_hook_bite() -> float:
	return HOOK_SETUPS[hook_setup].bite


## Get line strength with rod tier bonus
func get_effective_line_strength() -> float:
	return float(LINE_SETUPS[line_setup].strength) + rod_tier * 3.0 + 12.0


## Get line control with rod tier bonus
func get_effective_line_control() -> float:
	return float(LINE_SETUPS[line_setup].control) * (1.0 + rod_tier * 0.085)


# --- Validation ---

func can_afford(amount: int) -> bool:
	return gold >= amount


func has_bait(bait_key: String, count: int = 1) -> bool:
	return bait.get(bait_key, 0) >= count


# --- Inventory Operations (server-authoritative) ---

## Buy bait: deduct gold, add 5 bait. Returns false if cannot afford.
func buy_bait(bait_key: String) -> bool:
	if not BAIT_KEYS.has(bait_key):
		return false
	var cost: int = BAIT_CATALOG[bait_key].cost
	if gold < cost:
		return false
	gold -= cost
	bait[bait_key] = bait.get(bait_key, 0) + 5
	return true


## Cycle to next/prev bait (-1 or +1)
func cycle_bait(direction: int) -> void:
	var index := BAIT_KEYS.find(selected_bait)
	index = (index + direction + BAIT_KEYS.size()) % BAIT_KEYS.size()
	selected_bait = BAIT_KEYS[index]


## Cycle line setup (index +1)
func cycle_line() -> void:
	line_setup = (line_setup + 1) % LINE_SETUPS.size()


## Cycle hook setup (index +1)
func cycle_hook() -> void:
	hook_setup = (hook_setup + 1) % HOOK_SETUPS.size()


## Try to upgrade rod. Returns true on success.
func upgrade_rod() -> bool:
	if rod_tier >= ROD_MAX_TIER:
		return false
	var cost: int = _rod_upgrade_cost()
	if gold < cost:
		return false
	gold -= cost
	rod_tier += 1
	_recalc_upgrade_cost()
	return true


## Get the cost to upgrade to next tier
func rod_upgrade_cost() -> int:
	return _rod_upgrade_cost()


## Add caught fish to bag
func add_to_bag(fish: Dictionary) -> void:
	bag.append(fish.duplicate())


## Calculate total sell value of bag contents
func bag_sell_value() -> int:
	var total := 0
	for f in bag:
		total += int(f.get("value", 0))
	return total


## Sell all bag fish. Returns gold earned.
func sell_bag() -> int:
	var earned := bag_sell_value()
	gold += float(earned)
	bag.clear()
	return earned


## Record fish as discovered (if new)
func record_discovery(fish_name: String) -> bool:
	if not discovered.has(fish_name):
		discovered.append(fish_name)
		return true
	return false


# --- Serialization ---

func serialize() -> Dictionary:
	return {
		"version": 1,
		"gold": gold,
		"bait": bait,
		"selected_bait": selected_bait,
		"rod_tier": rod_tier,
		"line_setup": line_setup,
		"hook_setup": hook_setup,
		"bag": bag,
		"aquarium": aquarium,
		"discovered": discovered,
		"discovered_by_region": discovered_by_region,
		"metrics": metrics,
	}


func deserialize(data: Dictionary) -> void:
	var v := int(data.get("version", 1))
	gold = float(data.get("gold", 80.0))
	if data.get("bait", {}) is Dictionary:
		bait = data["bait"]
	selected_bait = String(data.get("selected_bait", "worm"))
	rod_tier = int(data.get("rod_tier", 1))
	line_setup = clampi(int(data.get("line_setup", 0)), 0, LINE_SETUPS.size() - 1)
	hook_setup = clampi(int(data.get("hook_setup", 1)), 0, HOOK_SETUPS.size() - 1)
	if data.get("bag", []) is Array:
		bag = data["bag"]
	if data.get("aquarium", []) is Array:
		aquarium = data["aquarium"]
	if data.get("discovered", []) is Array:
		discovered = data["discovered"]
	if data.get("discovered_by_region", {}) is Dictionary:
		discovered_by_region = data["discovered_by_region"]
	if data.get("metrics", {}) is Dictionary:
		metrics = data["metrics"]
	_recalc_upgrade_cost()


func get_profile() -> Dictionary:
	"""Minimal profile for snapshot transmission to client."""
	return {
		"gold": gold,
		"bait": bait,
		"selected_bait": selected_bait,
		"rod_tier": rod_tier,
		"line_setup": line_setup,
		"hook_setup": hook_setup,
	}


func get_bag_counts() -> Dictionary:
	"""Return bag summary: count and total value."""
	var count := bag.size()
	var value := bag_sell_value()
	return {"count": count, "value": value}


# --- Private ---

func _rod_upgrade_cost() -> int:
	return ROD_UPGRADE_COST_BASE + rod_tier * 40


func _recalc_upgrade_cost() -> void:
	current_rod_upgrade_cost = _rod_upgrade_cost()
