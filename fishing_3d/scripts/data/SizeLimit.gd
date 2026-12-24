extends RefCounted
## Fish that may not be kept because they are too small: one of these this
## long or shorter goes back. A protected kind is not forced back: it goes on
## the card like any other fish (FISH_GUIDE 7). The ones an angler kept before
## this rule stay where they are.
## No fish of these this long or shorter may be kept (cm).
const TOO_SMALL := {"mandarin_fish": 18.0}


## Why this fish has to go back, for the card, or "" when it may be kept.
static func why(row: Dictionary, cm: float) -> String:
	var least: float = TOO_SMALL.get(str(row.get("species_id", "")), 0.0)
	return "%dcm 이하는 놓아줘요" % int(least) if cm <= least else ""


## Why any of the fish caught on one line has to go back, or "" when all may
## be kept. A string goes or stays as one choice on the card.
static func why_any(row: Dictionary, cms: Array) -> String:
	for cm in cms:
		var told := why(row, float(cm))
		if told != "": return told
	return ""
