extends RefCounted
## Which fish of this place a rig suits, on its card of the tackle page (Z). The
## guide reads the same odds the bite draw uses (BiteModel with the bait on
## the hook and the rig's column and bait), so it names the fish the player
## will actually meet here, never fish that live elsewhere.
##
## The plain float names the place's most likely fish on this bait. Any other
## rig names the fish it makes bite more readily than the plain float with the
## same bait, most likely first. Where the last name would be picked out of
## fish that are all as likely, only the fish above them are named, and where
## none are, a rig that reaches one water column speaks of that column
## instead, and a rig with its own bait (the lure) says several fish take it.
## A rig that raises no fish says few fish suit it only where it really
## lowers their odds; otherwise the rig's own hint stands.
## Spots and each place's way of fishing (Styles) are left out: they depend on
## where the line lands, and the lodge's page lists them.

const BiteModel = preload("res://scripts/fishing/BiteModel.gd")
const Rigs = preload("res://scripts/fishing/Rigs.gd")

## How many fish one line names.
const LISTED := 3
## How a water column is spoken of when fish there are all as likely.
const COLUMN_WORDS := {"surface": "수면", "mid": "중층", "bottom": "바닥"}
const FEW := "여기선 이 채비로 노릴 물고기가 드물어요"
const EVEN_ON_RIG := "여기선 이 채비에 여러 물고기가 고르게 잘 물어요"


## Catalog rows this rig suits at the place, most likely first.
static func suited(catalog: Array, place_weights: Variant, rig_id: String, traits: Dictionary, bait: String = "") -> Array:
	return read(catalog, place_weights, rig_id, traits, bait).named


## What the guide sees: named (rows to name), raised (how many fish the rig
## suits), lowered (whether the rig makes any fish of the place less likely).
static func read(catalog: Array, place_weights: Variant, rig_id: String, traits: Dictionary, bait: String = "") -> Dictionary:
	var plain := BiteModel.odds(catalog, place_weights, bait)
	var with_rig := plain
	if rig_id != Rigs.DEFAULT:
		var rig_bait: String = Rigs.info(rig_id).bait
		with_rig = BiteModel.odds(catalog, place_weights, bait if rig_bait.is_empty() else rig_bait,
			Rigs.conditions(rig_id), traits)
	var raised: Array = []
	var lowered := false
	for i in with_rig.size():
		var odds := float(with_rig[i])
		if odds <= 0.0 and float(plain[i]) <= 0.0:
			continue
		# A rig names only the fish it brings closer; the plain float names
		# the place's own.
		if rig_id == Rigs.DEFAULT or (odds > float(plain[i]) and not is_equal_approx(odds, float(plain[i]))):
			if odds > 0.0:
				raised.append(i)
		elif odds < float(plain[i]) and not is_equal_approx(odds, float(plain[i])):
			lowered = true
	raised.sort_custom(func(a, b):
		var oa := float(with_rig[a])
		var ob := float(with_rig[b])
		return oa > ob if not is_equal_approx(oa, ob) else a < b)
	var named := raised.slice(0, LISTED)
	# The last name would be one of several fish that are all as likely, so
	# name only the fish above them.
	if raised.size() > LISTED and is_equal_approx(float(with_rig[raised[LISTED]]), float(with_rig[raised[LISTED - 1]])):
		var cut := float(with_rig[raised[LISTED - 1]])
		named = named.filter(func(i): return float(with_rig[i]) > cut and not is_equal_approx(float(with_rig[i]), cut))
	return {"named": named, "raised": raised.size(), "lowered": lowered}


## The guide line for the rig's card, or "" to keep the rig's own hint.
static func line(catalog: Array, place_weights: Variant, rig_id: String, traits: Dictionary, bait: String = "") -> String:
	var seen := read(catalog, place_weights, rig_id, traits, bait)
	var rows: Array = seen.named
	if not rows.is_empty():
		var names := PackedStringArray()
		for i in rows:
			names.append(str(catalog[i].get("name", "")))
		var listed := ", ".join(names)
		var verb := "많이 물어요" if rig_id == Rigs.DEFAULT else "잘 물어요"
		return "여기선 %s%s %s" % [listed, subject_particle(listed), verb]
	if rig_id == Rigs.DEFAULT:
		return ""
	if int(seen.raised) > 0:
		var column: String = Rigs.info(rig_id).column
		# A rig with its own bait raises fish by that bait, not only by its
		# column, so it does not speak for the column.
		if not Rigs.info(rig_id).bait.is_empty():
			return EVEN_ON_RIG
		if COLUMN_WORDS.has(column):
			return "여기선 %s 물고기가 고르게 잘 물어요" % COLUMN_WORDS[column]
		return ""
	return FEW if seen.lowered else ""


## 이 after a final consonant, 가 otherwise (and after anything not Hangul).
static func subject_particle(word: String) -> String:
	if word.is_empty():
		return "가"
	var code := word.unicode_at(word.length() - 1)
	if code >= 0xAC00 and code <= 0xD7A3 and (code - 0xAC00) % 28 != 0:
		return "이"
	return "가"


## 으로 after a final consonant other than ㄹ, 로 otherwise.
static func way_particle(word: String) -> String:
	if word.is_empty():
		return "로"
	var code := word.unicode_at(word.length() - 1)
	return "으로" if code >= 0xAC00 and code <= 0xD7A3 and (code - 0xAC00) % 28 not in [0, 8] else "로"
