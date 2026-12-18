extends SceneTree
## CI: (?m)^RIG_GUIDE_TRIAL: [1-9]\d* checks, 0 failures$
## Z names the fish of this place that the new rig suits on the bait the
## player has chosen: only fish that live here, only fish the rig makes bite
## more readily than the plain float on the same bait (the plain float names
## the most likely ones), most likely first, three at most, and never a fish
## picked out of several that are all as likely. Where those are all the rig
## suits, a column rig speaks of its column. A rig that suits no fish says
## few fish suit it only where it lowers their odds. While a shop hands out
## the bait, the lure is fished on the plain float and Z says so.
## No scene, map, weather node, shop wallet or save file is opened.
const BiteModel := preload("res://scripts/fishing/BiteModel.gd")
const Rigs := preload("res://scripts/fishing/Rigs.gd")
const RigGuide := preload("res://scripts/fishing/RigGuide.gd")
const MapCatalog := preload("res://maps/MapCatalog.gd")
const Angler := preload("res://Angling.gd")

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


func _same(a: float, b: float) -> bool:
	return is_equal_approx(a, b)


## The rig the Z guide expects for a rig id, read the way set_rig reads it.
func _guide(actor: Object, id: String) -> String:
	return actor._guide_rig(id, str(Rigs.info(id).bait))


func _run() -> void:
	var actor = Angler.new()
	actor.notice.connect(func(text): notices.append(text))
	var catalog: Array = actor.catalog
	var traits: Dictionary = actor._bite_traits

	_check(RigGuide.subject_particle("우럭") == "이" and RigGuide.subject_particle("농어") == "가" \
		and RigGuide.subject_particle("") == "가" and RigGuide.subject_particle("bass") == "가", "subject particle follows the last sound")

	# Every place, bait and rig: real fish of the place, raised by the rig on
	# that bait, in order, with no arbitrary cut.
	for place in MapCatalog.PLACES:
		var weights: Array = place.species
		for bait in ["worm", "shrimp", "minnow"]:
			var plain := BiteModel.odds(catalog, weights, bait)
			for rig_id in Rigs.ORDER:
				var rig_bait: String = Rigs.info(rig_id).bait
				var odds := plain if rig_id == Rigs.DEFAULT else BiteModel.odds(catalog, weights, bait if rig_bait.is_empty() else rig_bait, Rigs.conditions(rig_id), traits)
				var where := "%s, %s on %s" % [place.id, rig_id, bait]
				var seen := RigGuide.read(catalog, weights, rig_id, traits, bait)
				var rows: Array = seen.named
				_check(rows == RigGuide.suited(catalog, weights, rig_id, traits, bait), "%s: suited is what the guide names" % where)
				_check(rows.size() <= RigGuide.LISTED, "%s names three fish at most" % where)
				# Fish the rig suits, as the guide should count them.
				var raised: Array = []
				var lowered := false
				for i in odds.size():
					if float(odds[i]) <= 0.0 and float(plain[i]) <= 0.0:
						continue
					if rig_id == Rigs.DEFAULT or (float(odds[i]) > float(plain[i]) and not _same(float(odds[i]), float(plain[i]))):
						if float(odds[i]) > 0.0:
							raised.append(i)
					elif float(odds[i]) < float(plain[i]) and not _same(float(odds[i]), float(plain[i])):
						lowered = true
				_check(int(seen.raised) == raised.size() and bool(seen.lowered) == lowered, "%s counts the fish it suits and lowers" % where)
				var ordered := true
				for n in rows.size():
					var i: int = rows[n]
					_check(i in raised and BiteModel.place_share(weights, catalog[i], i) > 0.0, "%s names a fish of the place it suits (row %d)" % [where, i])
					if rig_id != Rigs.DEFAULT and rig_bait.is_empty():
						_check(Rigs.FEEDS.get(catalog[i].species_id, "") == Rigs.info(rig_id).column, "%s names a fish feeding at its column (row %d)" % [where, i])
					if n > 0 and float(odds[rows[n - 1]]) < float(odds[i]):
						ordered = false
				_check(ordered, "%s names the most likely fish first" % where)
				# Every fish left out is less likely than every fish named.
				for i in raised:
					if i in rows:
						continue
					for j in rows:
						_check(float(odds[i]) < float(odds[j]) and not _same(float(odds[i]), float(odds[j])), "%s leaves out only less likely fish (row %d)" % [where, i])
				# Fewer than three names with more fish suited means a tie at the cut.
				if rows.size() < RigGuide.LISTED and raised.size() > rows.size():
					var next_odds := -1.0
					for i in raised:
						if not i in rows:
							next_odds = maxf(next_odds, float(odds[i]))
					var tied := 0
					for i in raised:
						if _same(float(odds[i]), next_odds):
							tied += 1
					_check(rows.size() + tied > RigGuide.LISTED, "%s drops names only for a tie at the cut" % where)
				var text := RigGuide.line(catalog, weights, rig_id, traits, bait)
				if not rows.is_empty():
					_check(text.begins_with("여기선 ") and text.contains(str(catalog[rows[0]].name)), "%s names its first fish" % where)
				elif rig_id == Rigs.DEFAULT:
					_check(text == "", "%s keeps the plain float's words" % where)
				elif not raised.is_empty():
					var column: String = Rigs.info(rig_id).column
					var expected: String = RigGuide.EVEN_ON_RIG if not rig_bait.is_empty() else "여기선 %s 물고기가 고르게 잘 물어요" % RigGuide.COLUMN_WORDS[column]
					_check(text == expected, "%s speaks of its column or its bait when its fish are all as likely" % where)
				else:
					_check(text == (RigGuide.FEW if lowered else ""), "%s says few fish suit it only where it lowers them" % where)

	# The plain float names the fish most likely on the bait chosen.
	var breakwater: Array = MapCatalog.find("estuary_breakwater").species
	var worm_odds := BiteModel.odds(catalog, breakwater, "worm")
	var top: int = RigGuide.suited(catalog, breakwater, Rigs.DEFAULT, traits, "worm")[0]
	for i in worm_odds.size():
		_check(float(worm_odds[i]) <= float(worm_odds[top]), "the breakwater's plain float on worm names its likeliest fish first (row %d)" % i)

	# Sanbit: many fish are all as likely, so the plain float names none.
	var sanbit: Array = MapCatalog.find("sanbit_reservoir").species
	_check(RigGuide.line(catalog, sanbit, Rigs.DEFAULT, traits, "") == "", "Sanbit's plain float with no bait names no fish")
	_check(RigGuide.line(catalog, [], Rigs.DEFAULT, traits, "") == "", "no place list: the plain float names no fish")

	# The riffle has one bottom fish: the deep float keeps its odds, the shallow float lowers them.
	var riffle: Array = MapCatalog.find("casimbu_riffle").species
	_check(RigGuide.line(catalog, riffle, "float_deep", traits, "worm") == "", "the riffle's deep float keeps its own words")
	_check(RigGuide.line(catalog, riffle, "float_shallow", traits, "worm") == RigGuide.FEW, "the riffle's shallow float says few fish suit it")
	_check(RigGuide.line(catalog, riffle, Rigs.DEFAULT, traits, "worm").ends_with("많이 물어요"), "the riffle's plain float names its fish")

	# The Z notice carries the guide for the bait chosen, or the rig's own words.
	actor.species_weights = breakwater
	actor.bait = 0
	actor.minnow_equipped = false
	_check(actor._guide_bait() == "worm", "the guide reads the worm chosen with B")
	_check(actor.set_rig("bottom"), "bottom rig set at the breakwater")
	var expected_line := RigGuide.line(catalog, breakwater, "bottom", traits, "worm")
	_check(notices.size() == 1 and notices[-1] == "Z · %s · %s" % [Rigs.info("bottom").title, Rigs.info("bottom").hint if expected_line.is_empty() else expected_line], "Z at the breakwater speaks for the worm")
	actor.minnow_equipped = true
	_check(actor._guide_bait() == "minnow", "the guide reads the minnow chosen with N")
	actor.minnow_equipped = false
	actor._managed_cast = true
	actor._cast_loadout = {"bait": "shrimp"}
	_check(actor._guide_bait() == "shrimp", "the guide reads the bait a working shop handed out")
	# A lure picked while the shop hands out bait is fished on the plain float.
	_check(_guide(actor, "lure") == Rigs.DEFAULT and _guide(actor, "bottom") == "bottom", "the shop's bait keeps the lure on the plain float only")
	actor.set_rig("lure")
	var shop_line := RigGuide.line(catalog, breakwater, Rigs.DEFAULT, traits, "shrimp")
	var shop_notice := "Z · %s · %s" % [Rigs.info("lure").title, Angler.SHOP_BAIT_ON_LURE + ("" if shop_line.is_empty() else " · " + shop_line)]
	_check(notices[-1] == shop_notice, "Z on the lure with a shop bait speaks for the plain float: %s" % str(notices[-1]))
	_check(actor.rig == "lure", "the lure stays chosen for casts the shop leaves free")
	actor._free_bait = true
	_check(actor._guide_bait() == "worm", "a free cast goes back to the bait chosen with B")
	_check(_guide(actor, "lure") == "lure", "a free cast fishes the lure")
	actor.set_rig("lure")
	var lure_line := RigGuide.line(catalog, breakwater, "lure", traits, "worm")
	_check(notices[-1] == "Z · %s · %s" % [Rigs.info("lure").title, Rigs.info("lure").hint if lure_line.is_empty() else lure_line], "Z on the lure with a free cast speaks for the lure")
	# The guide and the cast pick the same rig for every rig and bait source:
	# [managed cast, free bait]. Outside a managed cast the free-bait flag
	# changes nothing; inside one, only the shop's paid bait keeps the lure
	# on the plain float.
	for source in [[false, false], [false, true], [true, false], [true, true]]:
		actor._managed_cast = source[0]
		actor._free_bait = source[1]
		for id in Rigs.ORDER:
			actor.rig = id
			actor._bite_bait(actor._guide_bait())
			_check(actor._cast_rig == _guide(actor, id), "the guide and the cast agree on %s (shop %s, free %s)" % [id, source[0], source[1]])
	actor._managed_cast = false
	actor._free_bait = false
	actor.species_weights = sanbit
	_check(actor.set_rig(Rigs.DEFAULT), "plain float set at Sanbit")
	var sanbit_line := RigGuide.line(catalog, sanbit, Rigs.DEFAULT, traits, "worm")
	_check(notices[-1] == "Z · %s · %s" % [Rigs.info(Rigs.DEFAULT).title, Rigs.info(Rigs.DEFAULT).hint if sanbit_line.is_empty() else sanbit_line], "Z at Sanbit follows the guide")
	actor.species_weights = riffle
	actor.set_rig("float_deep")
	_check(notices[-1] == "Z · %s · %s" % [Rigs.info("float_deep").title, Rigs.info("float_deep").hint], "Z keeps a rig's own words where it changes no odds")
	actor.set_rig("float_shallow")
	_check(str(notices[-1]).ends_with("드물어요"), "Z tells when a rig lowers the fish here")

	actor.free()
	print("RIG_GUIDE_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
