extends RefCounted
## Fish that may not be kept in Korea: a kind the catalogue marks as endangered
## or a natural monument (its `conservation` notice, with the source of it), and
## one too small to take. It is met, logged and let go; the ones an angler kept
## before this rule stay where they are.
const LAWS := ["멸종위기", "천연기념물"]
## No fish of these this long or shorter may be kept (cm).
const TOO_SMALL := {"mandarin_fish": 18.0}


static func is_kind(row: Dictionary) -> bool:
	var told: Variant = row.get("conservation", {})
	var notice := str(told.get("notice", "")) if told is Dictionary else ""
	return LAWS.any(func(law: String) -> bool: return law in notice)


## Why this fish has to go back, for the card, or "" when it may be kept.
static func why(row: Dictionary, cm: float) -> String:
	if is_kind(row): return "보호종이라 놓아줘요"
	var least: float = TOO_SMALL.get(str(row.get("species_id", "")), 0.0)
	return "%dcm 이하는 놓아줘요" % int(least) if cm <= least else ""


## Why any of the fish caught on one line has to go back, or "" when all may
## be kept. A string goes or stays as one choice on the card.
static func why_any(row: Dictionary, cms: Array) -> String:
	for cm in cms:
		var told := why(row, float(cm))
		if told != "": return told
	return ""
