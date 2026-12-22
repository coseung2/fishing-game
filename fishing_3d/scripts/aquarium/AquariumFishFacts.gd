extends RefCounted
## What the aquarium can say about one fish. Everything comes from its journal
## row, the catalog, the catch log and the hour; nothing is tracked, runs down
## or can go wrong.
const SizeClass := preload("res://scripts/data/SizeClass.gd")
const Profile := preload("res://scripts/data/SanbitCatchProfile.gd")
const Individual := preload("res://scripts/data/Individual.gd")
const Feeding := preload("res://scripts/fishing/Feeding.gd")
const GameClock := preload("res://scripts/fishing/GameClock.gd")
const Weathers := preload("res://scripts/fishing/Weathers.gd")
const MapCatalog := preload("res://maps/MapCatalog.gd")
const CatchLogView := preload("res://scripts/records/CatchLogView.gd")
const Baits := preload("res://scripts/fishing/Baits.gd")
const BookHints := preload("res://scripts/records/BookHints.gd")


## {"id","cm","name","size","length","weight","build","mood","reason","friends",
## "baits","likes","met","notice"}; empty strings for what is not known.
static func of(rec: Dictionary, catalog: Array, mates: Array, period: String, catch_log) -> Dictionary:
	var id := int(rec.id)
	var row: Dictionary = catalog[id] if id >= 0 and id < catalog.size() else {}
	var species := str(row.get("species_id", ""))
	var cm := float(rec.cm)
	var out := {"name": str(row.get("name", "물고기")), "size": SizeClass.NAMES[SizeClass.of(id, cm)],
		"id": id, "cm": cm, "length": "%.1f cm" % cm, "weight": "", "build": "",
		"likes": "", "met": "", "notice": str((row.get("conservation", {}) as Dictionary).get("notice", ""))}
	var grams := int(rec.get("grams", 0))
	if grams <= 0:
		grams = Individual.weight_grams(id, cm, int(rec.get("appearance_seed", 0)))
	if grams > 0:
		out.weight = "%.2f kg" % (grams / 1000.0) if grams >= 1000 else "%d g" % grams
		var usual := pow(cm, 3) * Profile.grams_per_cm3_for(id)
		if usual > 0.0:
			var ratio := grams / usual
			out.build = "통통한 편" if ratio > 1.10 else "날씬한 편" if ratio < 0.92 else "알맞은 몸집"
	var times: Dictionary = (Feeding.bite_traits().get(species, {}) as Dictionary).get("time", {})
	var lively := float(times.get(period, 1.0))
	var now: String = GameClock.WORDS.get(period, "")
	if lively >= 1.3:
		out.mood = "활발해요"
		out.reason = "%s에 힘이 나는 물고기예요" % now
	elif lively <= 0.75:
		out.mood = "느긋해요"
		out.reason = "%s에는 조용히 쉬어요" % now
	else:
		out.mood = "편안해요"
		out.reason = "물이 잘 맞아요"
	var alike := 0
	for mate: Dictionary in mates:
		if int(mate.id) == id:
			alike += 1
	out.friends = "같은 종 %d마리와 함께" % (alike - 1) if alike > 1 else \
		"다른 물고기 %d마리와 함께" % (mates.size() - 1) if mates.size() > 1 else "혼자 지내요"
	out.likes = ", ".join(PackedStringArray(BookHints.best_times(species) + BookHints.best_weathers(species)))
	out.baits = ", ".join(PackedStringArray(Baits.liked(row).map(
		func(bait: String) -> String: return CatchLogView.BAIT_WORDS.get(bait, bait))))
	out.met = _met(species, cm, catch_log)
	return out


static func _met(species: String, cm: float, catch_log) -> String:
	if catch_log == null or species.is_empty():
		return ""
	var rows: Array = catch_log.recent()
	for i in range(rows.size() - 1, -1, -1):
		var row: Dictionary = rows[i]
		if str(row.get("species", "")) != species or absf(float(row.get("cm", 0.0)) - cm) > 0.051:
			continue
		var words := PackedStringArray()
		var place := MapCatalog.find(str(row.get("place", "")))
		if not place.is_empty():
			words.append(str(place.get("title", "")))
		if GameClock.WORDS.has(row.get("time", "")):
			words.append(GameClock.WORDS[row.time])
		if Weathers.WORDS.has(row.get("weather", "")):
			words.append(Weathers.WORDS[row.weather])
		return "  ".join(words)
	return ""
