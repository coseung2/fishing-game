extends RefCounted
## Which fish of this place a rig suits, told when Z changes the rig. The
## guide reads the same odds the bite draw uses (BiteModel with the rig's
## column and bait), so it names the fish the player will actually meet
## here, never fish that live elsewhere.
##
## The plain float names the place's most common fish, or none where more
## fish than one line can name are all as common (Sanbit). Any other rig
## names the fish it makes bite more readily than the plain float, most
## likely first. Spots and each place's way of fishing (Styles) are left out: they
## depend on where the line lands, which is told on landing.

const BiteModel = preload("res://scripts/fishing/BiteModel.gd")
const Rigs = preload("res://scripts/fishing/Rigs.gd")

## How many fish one line names.
const LISTED := 3


## Catalog rows this rig suits at the place, most likely first.
static func suited(catalog: Array, place_weights: Variant, rig_id: String, traits: Dictionary) -> Array:
	var plain := BiteModel.odds(catalog, place_weights, "")
	var with_rig := plain
	var rig_bait: String = Rigs.info(rig_id).bait
	var conditions := Rigs.conditions(rig_id)
	if rig_id != Rigs.DEFAULT:
		with_rig = BiteModel.odds(catalog, place_weights, rig_bait, conditions, traits)
	var rows: Array = []
	for i in with_rig.size():
		var odds := float(with_rig[i])
		if odds <= 0.0:
			continue
		# A rig names only the fish it brings closer; the plain float names
		# the place's own.
		if rig_id != Rigs.DEFAULT and odds <= float(plain[i]):
			continue
		rows.append(i)
	# Where many fish are all as common (Sanbit), the plain float has none
	# to name.
	if rig_id == Rigs.DEFAULT and _all_even(with_rig):
		return []
	rows.sort_custom(func(a, b):
		var oa := float(with_rig[a])
		var ob := float(with_rig[b])
		return oa > ob if not is_equal_approx(oa, ob) else a < b)
	return rows.slice(0, LISTED)


## True when more fish live here than one line names and all are as common.
static func _all_even(odds: Array) -> bool:
	var first := -1.0
	var living := 0
	for value in odds:
		if float(value) <= 0.0:
			continue
		living += 1
		if first < 0.0:
			first = float(value)
		elif not is_equal_approx(float(value), first):
			return false
	return living > LISTED


## The guide line for the Z notice, or "" when the place lists no fish.
static func line(catalog: Array, place_weights: Variant, rig_id: String, traits: Dictionary) -> String:
	var rows := suited(catalog, place_weights, rig_id, traits)
	if rows.is_empty():
		return "" if rig_id == Rigs.DEFAULT else "여기선 이 채비로 노릴 물고기가 드물어요"
	var names := PackedStringArray()
	for i in rows:
		names.append(str(catalog[i].get("name", "")))
	var listed := "·".join(names)
	var verb := "많이 물어요" if rig_id == Rigs.DEFAULT else "잘 물어요"
	return "여기선 %s%s %s" % [listed, subject_particle(listed), verb]


## 이 after a final consonant, 가 otherwise (and after anything not Hangul).
static func subject_particle(word: String) -> String:
	if word.is_empty():
		return "가"
	var code := word.unicode_at(word.length() - 1)
	if code >= 0xAC00 and code <= 0xD7A3 and (code - 0xAC00) % 28 != 0:
		return "이"
	return "가"
