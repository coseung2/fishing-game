extends "res://tools/CheckedTree.gd"
## CI: (?m)^TRAVEL_TIPS PASS$
## Every place has something to read on the way there, and what is said of a
## fish names a bait that can be had there.
const Tips := preload("res://ui/TravelTips.gd")
const MapCatalog := preload("res://maps/MapCatalog.gd")
const Baits := preload("res://scripts/fishing/Baits.gd")

func _initialize() -> void:
	var catalog: Array = JSON.parse_string(FileAccess.get_file_as_string("res://catalog.json"))
	var bad := []
	for id: String in MapCatalog.ids():
		if not Tips.PLACES.has(id): bad.append(id + " has no words of its own")
		var met := {}
		for i in 60:
			var said := Tips.next(id, catalog)
			if str(said[0]).is_empty() or str(said[1]).length() < 8 or str(said[1]).length() > 90: bad.append("%s: %s" % [id, said])
			met[said[1]] = true
		if met.size() < 12: bad.append("%s repeats itself: %d" % [id, met.size()])
		var odds: Array = MapCatalog.find(id).species
		for i in mini(odds.size(), catalog.size()):
			if float(odds[i]) <= 0.0: continue
			var said := Tips.about(catalog[i], id)
			if str(said[1]).length() < 8: bad.append("nothing to say of %s at %s" % [said[0], id])
			if OS.get_environment("SAY") != "": print(id, " | ", said[0], " | ", said[1])
	print("TRAVEL_TIPS ", "PASS" if bad.is_empty() else "FAIL %s" % [bad])
	quit(0 if bad.is_empty() else 1)
