extends RefCounted
## Fictional credits only. Historical receipt/price rules must not be rescored.
const ECONOMY_VERSION := 1
const SHRIMP_PACK := "shrimp_pack"
const REINFORCED_LINE := "reinforced_line"
const STARTER_LINE := "starter_line"
const WORM := "worm"
const SHRIMP := "shrimp"
const SHRIMP_PER_PACK := 3
const SHRIMP_STOCK_LIMIT := 99
const STARTER_STRENGTH := 102
const REINFORCED_STRENGTH := 108
# Both current tackle sets have the same 100 m reel; this is cast runtime data only.
const SPOOL_CAPACITY_M := 100.0

static func receipt_value(disposition: String, version: int = ECONOMY_VERSION) -> int:
	if version != 1:
		return -1
	match disposition:
		"bag": return 8
		"tank": return 5
		"release": return 0
	return -1

static func price(sku: String, version: int = ECONOMY_VERSION) -> int:
	if version != 1:
		return -1
	match sku:
		SHRIMP_PACK: return 5
		REINFORCED_LINE: return 24
	return -1

static func valid_line(line: String) -> bool:
	return line == STARTER_LINE or line == REINFORCED_LINE

static func valid_bait(bait: String) -> bool:
	return bait == WORM or bait == SHRIMP

static func strength(line: String) -> int:
	return REINFORCED_STRENGTH if line == REINFORCED_LINE else STARTER_STRENGTH

static func loadout(bait: String, line: String) -> Dictionary:
	return {"bait": bait, "line": line, "line_strength": strength(line), "line_capacity_m": SPOOL_CAPACITY_M}

static func free_loadout() -> Dictionary:
	return loadout(WORM, STARTER_LINE)
