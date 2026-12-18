extends SceneTree
## CI: (?m)^RIG_GUIDE_TRIAL: [1-9]\d* checks, 0 failures$
## Z names the fish of this place that the new rig suits: only fish that
## live here, only fish the rig makes bite more readily (the plain float
## names the most common ones), most likely first, three at most. Sanbit,
## where every fish is as common as the next, keeps the plain float's own
## words, and a rig that suits no fish here says so.
## No scene, map, weather node, shop wallet or save file is opened.
const BiteModel := preload("res://scripts/fishing/BiteModel.gd")
const Rigs := preload("res://scripts/fishing/Rigs.gd")
const RigGuide := preload("res://scripts/fishing/RigGuide.gd")
const MapCatalog := preload("res://maps/MapCatalog.gd")

var checks := 0
var failures := 0
var notices: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, name: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("RIG_GUIDE_FAIL: " + name)


func _run() -> void:
	var actor = load("res://Angling.gd").new()
	actor.notice.connect(func(text): notices.append(text))
	var catalog: Array = actor.catalog
	var traits: Dictionary = actor._bite_traits

	_check(RigGuide.subject_particle("우럭") == "이" and RigGuide.subject_particle("농어") == "가" \
		and RigGuide.subject_particle("") == "가" and RigGuide.subject_particle("bass") == "가", "subject particle follows the last sound")

	# Every place and rig: real fish of the place, raised by the rig, in order.
	for place in MapCatalog.PLACES:
		var weights: Array = place.species
		var plain := BiteModel.odds(catalog, weights, "")
		for rig_id in Rigs.ORDER:
			var rows := RigGuide.suited(catalog, weights, rig_id, traits)
			var odds := plain if rig_id == Rigs.DEFAULT else BiteModel.odds(catalog, weights, Rigs.info(rig_id).bait, Rigs.conditions(rig_id), traits)
			var where := "%s with %s" % [place.id, rig_id]
			_check(rows.size() <= RigGuide.LISTED, "%s names three fish at most" % where)
			var ordered := true
			for n in rows.size():
				var i: int = rows[n]
				_check(BiteModel.place_share(weights, catalog[i], i) > 0.0, "%s names a fish of the place (row %d)" % [where, i])
				if rig_id != Rigs.DEFAULT:
					_check(float(odds[i]) > float(plain[i]), "%s names a fish the rig raises (row %d)" % [where, i])
				var column: String = Rigs.info(rig_id).column
				if rig_id != Rigs.DEFAULT and Rigs.info(rig_id).bait == "":
					_check(Rigs.FEEDS.get(catalog[i].species_id, "") == column, "%s names a fish feeding at its column (row %d)" % [where, i])
				if n > 0 and float(odds[rows[n - 1]]) < float(odds[i]):
					ordered = false
			_check(ordered, "%s names the most likely fish first" % where)
			# No fish left out is more likely than a fish named.
			if rows.size() == RigGuide.LISTED:
				var last := float(odds[rows[-1]])
				for i in odds.size():
					if i in rows or float(odds[i]) <= 0.0:
						continue
					if rig_id != Rigs.DEFAULT and float(odds[i]) <= float(plain[i]):
						continue
					_check(float(odds[i]) <= last, "%s leaves out no likelier fish (row %d)" % [where, i])
			var text := RigGuide.line(catalog, weights, rig_id, traits)
			if rows.is_empty():
				_check(text == ("" if rig_id == Rigs.DEFAULT else "여기선 이 채비로 노릴 물고기가 드물어요"), "%s says when it has no fish to name" % where)
			else:
				_check(text.begins_with("여기선 ") and text.contains(str(catalog[rows[0]].name)), "%s names its first fish" % where)

	# Sanbit: every fish is as common as the next, so the plain float names none.
	var sanbit: Array = MapCatalog.find("sanbit_reservoir").species
	_check(RigGuide.suited(catalog, sanbit, Rigs.DEFAULT, traits).is_empty(), "Sanbit's plain float names no fish")
	_check(RigGuide.suited(catalog, [], Rigs.DEFAULT, traits).is_empty(), "no place list: the plain float names no fish")
	_check(not RigGuide.suited(catalog, sanbit, "bottom", traits).is_empty(), "Sanbit's bottom rig still names bottom fish")

	# The breakwater's bottom rig names its bottom fish; the riffle's shallow float finds none.
	var breakwater: Array = MapCatalog.find("estuary_breakwater").species
	var bottom_rows := RigGuide.suited(catalog, breakwater, "bottom", traits)
	_check(bottom_rows.size() == RigGuide.LISTED, "the breakwater's bottom rig names three fish")
	var riffle: Array = MapCatalog.find("casimbu_riffle").species
	_check(RigGuide.line(catalog, riffle, "float_shallow", traits) == "여기선 이 채비로 노릴 물고기가 드물어요", "the riffle's shallow float says few fish suit it")
	_check(RigGuide.line(catalog, riffle, Rigs.DEFAULT, traits).ends_with("많이 물어요"), "the riffle's plain float names its fish")

	# The Z notice carries the guide, or the rig's own words where there is none.
	actor.species_weights = breakwater
	_check(actor.set_rig("bottom"), "bottom rig set at the breakwater")
	var expected := "Z · %s · %s" % [Rigs.info("bottom").title, RigGuide.line(catalog, breakwater, "bottom", traits)]
	_check(notices.size() == 1 and notices[-1] == expected, "Z at the breakwater names its bottom fish")
	actor.species_weights = sanbit
	_check(actor.set_rig(Rigs.DEFAULT), "plain float set at Sanbit")
	_check(notices[-1] == "Z · %s · %s" % [Rigs.info(Rigs.DEFAULT).title, Rigs.info(Rigs.DEFAULT).hint], "Z at Sanbit keeps the plain float's words")
	actor.species_weights = riffle
	actor.set_rig("float_shallow")
	_check(str(notices[-1]).ends_with("드물어요"), "Z tells when a rig suits no fish here")

	actor.free()
	print("RIG_GUIDE_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
