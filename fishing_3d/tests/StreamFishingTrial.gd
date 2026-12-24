extends SceneTree
## CI: (?m)^StreamFishing: [1-9]\d* checks, 0 failures$
## The two mountain waters' own ways: at Mist Valley trout rise at the ends of
## the day and take a float laid on the rise, a shallow one over a deep one; at
## Solgae each stone holds one fish and is empty once it is hooked, with the
## mandarin fish hunting the riffles by night. Protected kinds are kept like
## any other fish; only the too-small mandarin fish goes back.
const Styles := preload("res://scripts/fishing/Styles.gd")
const Spots := preload("res://scripts/fishing/Spots.gd")
const Feeding := preload("res://scripts/fishing/Feeding.gd")
const Rigs := preload("res://scripts/fishing/Rigs.gd")
const Spinning := preload("res://scripts/fishing/Spinning.gd")
const SizeLimit := preload("res://scripts/data/SizeLimit.gd")
const MapCatalog := preload("res://maps/MapCatalog.gd")
var checks := 0
var failures := 0


class FakeRises extends RefCounted:
	var rises: Array = []


class FakeLie extends RefCounted:
	var calls := 0
	func taken(_x: float, _z: float) -> void:
		calls += 1
	func height(_x: float, _z: float) -> float:
		return -1.0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("STREAM_FISHING_FAIL: " + what)


func run() -> void:
	var folder := "user://stream-fishing-" + Crypto.new().generate_random_bytes(12).hex_encode()
	DirAccess.make_dir_recursive_absolute(folder)
	rises()
	homes()
	recent_rises()
	await keeping(folder)
	for file in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("StreamFishing: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


func rises() -> void:
	var share := func(period: String) -> float: return Feeding.rise_share("mist_valley", period)
	check(share.call("dusk") < share.call("dawn") and share.call("dawn") < share.call("day") and share.call("day") < share.call("night"), "fish rise most at dusk, then at dawn")
	for place in MapCatalog.ids():
		if place != "mist_valley": check(Feeding.rise_share(place, "dusk") == 1.0, "%s keeps its own pace" % place)
	var traits := Spots.bite_traits()
	check(traits.sancheoneo.rise.near == Spots.RISE.surface, "a rising trout takes the surface rise factor")
	check(traits.sancheoneo.rise_column.surface > traits.sancheoneo.rise_column.mid, "a rising trout is counted as a surface feeder")
	check(not traits.kkeokji.has("rise_column"), "another kind keeps its own column on a rise")
	check(not Spots.with_rise_column({"column": "surface", "spot": "deep"}).has("rise_column"), "without a rise the column is as before")
	var a = load("res://Angling.gd").new()
	a._spot_place = "mist_valley"
	a.species_weights = MapCatalog.find("mist_valley").species
	for spot in ["", "edge", "dropoff", "deep"]:
		var shallow := _trout_share(a, "float_shallow", spot, true)
		var deep := _trout_share(a, "float_deep", spot, true)
		check(shallow >= deep * 1.5, "on a rise a shallow float beats a deep one at %s: %.3f vs %.3f" % [spot if spot != "" else "open", shallow, deep])
	# Off a rise the rigs keep the balance they had.
	var off_shallow := _trout_share(a, "float_shallow", "", false)
	var off_deep := _trout_share(a, "float_deep", "", false)
	check(off_shallow < off_deep, "off a rise the deep float still suits the trout's column: %.3f vs %.3f" % [off_shallow, off_deep])
	a.free()


func _trout_share(a, rig: String, spot: String, rise: bool) -> float:
	a.bite_conditions = {"time": "dusk"}
	a.spot_conditions = {"rise": "near"} if rise else {}
	if spot != "": a.spot_conditions["spot"] = spot
	a.rig = rig
	var odds: Array = a._species_odds("worm", rig, true)
	var total := 0.0
	var trout := 0.0
	for i in a.catalog.size():
		total += float(odds[i])
		if str(a.catalog[i].species_id) == "sancheoneo": trout = float(odds[i])
	return trout / total if total > 0.0 else 0.0


func homes() -> void:
	var w = load("res://maps/SolgaeBend.gd").new()
	w.lies = [[0.0, 0.0, 2.4, 1.0, "boulder"], [30.0, 0.0, 4.2, .7, "riffle"], [60.0, 0.0, 2.8, 1.0, "undercut"], [90.0, 0.0, 3.4, .9, "deep"]]
	w._fresh = [[1.0, 0], [1.0, 0], [1.0, 0], [1.0, 0], [1.0, 0]]
	w.lies.append([3.0, 0.0, 2.4, 1.0, "boulder"])
	w.taken(0.0, 0.0)
	check(w.freshness(4) == 1.0, "the stone beside it keeps its own")
	for i in 4: w.taken(w.lies[i][0], w.lies[i][1])
	check(w.freshness(0) < .02 and w.freshness(2) < .02, "a stone and a bank are empty with their fish caught: %s %s" % [w.freshness(0), w.freshness(2)])
	check(absf(w.freshness(1) - .65) < .02 and absf(w.freshness(3) - .4) < .02, "a riffle and a pool hold more")
	w.lies.pop_back()
	check(w.lie_at(0.0, 0.0) <= .06, "nothing bites behind the empty stone")
	var now := Time.get_ticks_msec()
	w._fresh[0] = [0.0, now - 240000]
	check(w.freshness(0) > .6 and w.freshness(0) < .72, "in four minutes it is still filling")
	w._fresh[0] = [0.0, now - 361000]
	check(w.freshness(0) == 1.0, "in six another has moved in")
	# Never in the tree, it does not free what it made for itself.
	for part in w.get_property_list():
		var own: Variant = w.get(part.name) if part.usage & PROPERTY_USAGE_SCRIPT_VARIABLE else null
		if own is Node and own != w and own.get_parent() == null: own.free()
	w.free()
	var night: Dictionary = Styles.fit("solgae_bend", "mid", "riffle", "night")
	check(night.species.has("mandarin_fish") and not Styles.fit("solgae_bend", "mid", "riffle", "day").species.has("mandarin_fish"), "the mandarin fish hunts the riffles by night only")
	check(Styles.fit("solgae_bend", "mid", "boulder", "night").is_empty(), "and by night has left the stones")
	check(Styles.STYLES.solgae_bend.tip.contains("걸리면") and not Styles.STYLES.solgae_bend.tip.contains("낚고 나면"), "the bend's tip says a hooked fish empties the lie")
	# The mandarin fish hunting the riffles by night is the best lure at night.
	var a = load("res://Angling.gd").new()
	a._spot_place = "solgae_bend"
	a.species_weights = MapCatalog.find("solgae_bend").species
	var night_riffle := _lure_take(a, "night", "riffle", "mandarin_fish")
	var day_undercut := _lure_take(a, "day", "undercut", "mandarin_fish")
	var night_perch := _lure_take(a, "night", "riffle", "kkeokji")
	check(night_riffle >= day_undercut, "by night the mandarin fish at the riffles bites no less than by day under the bank: %.3f vs %.3f" % [night_riffle, day_undercut])
	check(night_riffle > night_perch, "and more than the aucha perch on the riffle at night: %.3f vs %.3f" % [night_riffle, night_perch])
	for spot in ["undercut", "deep", "boulder"]:
		check(night_riffle > _lure_take(a, "night", spot, "mandarin_fish"), "the night riffle is the best spot for the mandarin fish over %s" % spot)
	check(is_equal_approx(Feeding.lure_hour("mandarin_fish", "night"), .45), "the shared night lure hour is unchanged")
	check(is_equal_approx(Feeding.lure_hour("mandarin_fish", "night", "solgae_bend", "riffle"), 1.3), "the bend's riffle gives the mandarin fish its night")
	check(is_equal_approx(Feeding.lure_hour("mandarin_fish", "night", "solgae_bend", "undercut"), .45), "only at the riffle")
	check(is_equal_approx(Feeding.lure_hour("mandarin_fish", "night", "mist_valley", "riffle"), .45), "other places keep the shared hour")
	# Bait hooked at the bend empties the lie; a lure was already counted at its take.
	var lie := FakeLie.new()
	var struck = load("res://Angling.gd").new()
	_set_bite(struck, "float", 0)
	struck.click(true, null, lie)
	check(lie.calls == 1 and struck.phase == "fight", "a hooked bait empties the lie behind the stone")
	struck.cancel()
	_set_bite(struck, "lure", 0)
	struck.spin = Spinning.new()
	var lure_lie := FakeLie.new()
	struck.click(true, null, lure_lie)
	check(lure_lie.calls == 0 and struck.phase == "fight", "a lure take is not counted twice at the strike")
	struck.cancel()
	struck.free()
	a.free()


func _set_bite(a, rig: String, index: int) -> void:
	a.phase = "bite"
	a.timer = 0.0
	a.rig = rig
	a._cast_rig = rig
	a._spot_place = "solgae_bend"
	a.spot_conditions = {"spot": "riffle"}
	a.bite_conditions = {"time": "day"}
	a.index = index
	a.beginner = true


func _lure_take(a, time: String, spot: String, kind: String) -> float:
	a.bite_conditions = {"time": time}
	a.spot_conditions = {"spot": spot}
	a.rig = "lure"
	var odds: Array = a._species_odds("lure", "lure", true)
	var total := 0.0
	var own := 0.0
	for i in a.catalog.size():
		if "lure" in a.catalog[i].get("baits", []): total += float(odds[i])
		if str(a.catalog[i].species_id) == kind: own = float(odds[i])
	return own * Feeding.lure_hour(kind, time, "solgae_bend", spot) / total if total > 0.0 else 0.0


func recent_rises() -> void:
	var w := FakeRises.new()
	w.rises = [{"at": Vector3(18, 0, 40), "msec": 1000}, {"at": Vector3(2, 0, 41), "msec": 2000}]
	check(Spots.rise_near(w, Vector3(1, 0, 40), 3000), "the nearest of several recent rises counts")
	check(not Spots.rise_near(w, Vector3(12, 0, 40), 3000), "far from every recent rise is not near")
	w.rises = [{"at": Vector3(2, 0, 41), "msec": 1000 - Spots.RISE_MSEC - 1}, {"at": Vector3(20, 0, 40), "msec": 2000}]
	check(not Spots.rise_near(w, Vector3(2, 0, 41), 3000), "an expired rise does not count beside a far fresh one")
	w.rises = [{"at": Vector3(20, 0, 40), "msec": 1000}, {"at": Vector3(2, 0, 41), "msec": 2500}]
	check(Spots.rise_near(w, Vector3(2, 0, 41), 3000), "a fresh rise counts beside an unrelated one")
	var base = load("res://maps/MapBase.gd")
	var has_rises := false
	for prop in base.get_script_property_list():
		if prop.name == "rises": has_rises = true
	check(has_rises, "maps keep the recent rises")
	check(base.RISE_FAR <= 29.6, "rises show within a power cast: %.1f m" % base.RISE_FAR)


## Protected kinds go on the card like any other fish; the too-small mandarin
## fish is the only one shown the way back.
func keeping(folder: String) -> void:
	var lake = load("res://Lake.tscn").instantiate()
	lake.save_path = folder.path_join("save.json")
	lake.aquarium_save_path = folder.path_join("decor.json")
	lake._shop_profile_dir = folder
	root.add_child(lake)
	await process_frame
	lake.set_process(false)
	lake.set_physics_process(false)
	var row_of := func(kind: String) -> int:
		for i in lake.f.catalog.size():
			if str(lake.f.catalog[i].species_id) == kind: return i
		return -1
	var is_protected := func(row: Dictionary) -> bool:
		var told: Variant = row.get("conservation", {})
		var notice := str(told.get("notice", "")) if told is Dictionary else ""
		return "멸종위기" in notice or "천연기념물" in notice
	var guarded: Array = lake.f.catalog.filter(is_protected).map(func(row): return str(row.species_id))
	check(guarded.size() == 13 and "yeolmogeo" in guarded and "kkochi_dongjagae" in guarded, "thirteen kinds the law guards: %s" % str(guarded))
	check(not is_protected.call(lake.f.catalog[row_of.call("pirarucu")]), "a trade rule abroad is not one of them")
	for row in lake.f.catalog.filter(is_protected):
		check(SizeLimit.why(row, 25.0).is_empty(), "%s is met like any catch" % str(row.species_id))
	# A protected fish may be put in the bag or the aquarium.
	for kind in ["yeolmogeo", "kkochi_dongjagae"]:
		var row: int = row_of.call(kind)
		lake.menu("play")
		lake.f.index = row
		lake.f.hooked_cm = 30.0
		lake.landed(row, 30.0)
		lake.landing._process(2.1)
		check(lake.card.offers(0) and lake.card.offers(1) and lake.card.offers(2) and lake.card.offers(3), "%s offers every choice" % kind)
		var kept: int = lake.catch_view().size()
		lake.decide("bag")
		check(lake.screen == "play" and lake.catch_view().size() == kept + 1 and lake.catch_view().back().place == "bag", "%s goes in the bag" % kind)
	var reef: int = row_of.call("dolsangeo")
	lake.menu("play")
	lake.f.index = reef
	lake.f.hooked_cm = 20.0
	lake.landed(reef, 20.0)
	lake.landing._process(2.1)
	var before_tank: int = lake.catch_view().size()
	lake.decide("tank")
	check(lake.screen == "play" and lake.catch_view().size() == before_tank + 1 and lake.catch_view().back().place == "tank", "a protected fish also goes in the aquarium")
	for case in [["mandarin_fish", 18.0, false], ["mandarin_fish", 18.1, true], ["sancheoneo", 25.0, true]]:
		var kind: String = case[0]
		var row: int = row_of.call(kind)
		lake.menu("play")
		lake.f.index = row
		lake.f.hooked_cm = case[1]
		lake.landed(row, case[1])
		lake.landing._process(2.1)
		var free: bool = SizeLimit.why(lake.f.catalog[row], case[1]).is_empty()
		check(free == case[2], "%s of %.1f cm" % [kind, case[1]])
		check(lake.card.offers(0) == free and lake.card.offers(2) == free and lake.card.offers(1) and lake.card.offers(3), "the card offers what may be done with %s" % kind)
		if free:
			var kept: int = lake.catch_view().size()
			lake.decide("bag")
			check(lake.screen == "play" and lake.catch_view().size() == kept + 1 and lake.catch_view().back().place == "bag", "%s of %.1f cm is kept" % [kind, case[1]])
			continue
		var held: int = lake.catch_view().size()
		lake.decide("bag")
		lake.decide("tank")
		check(lake.screen == "result" and not lake.pending.is_empty() and lake.catch_view().size() == held, "and refuses to keep it")
		lake.decide("release")
		var last: Dictionary = lake.catch_view().back()
		check(lake.catch_view().size() == held + 1 and int(last.id) == row and last.place == "release", "let go, it is in the records: %s" % str(last))
		if lake.screen == "release": lake.landing._process(1.2)
	# One too small among several on one line sends the whole string back.
	var many_row: int = row_of.call("mandarin_fish")
	check(SizeLimit.why_any(lake.f.catalog[many_row], [22.0, 17.5]) == "18cm 이하는 놓아줘요", "any fish too small sends the string back")
	lake.menu("play")
	lake.f.index = many_row
	lake.f.hooked_cm = 22.0
	lake.f.strung.assign([{"cm": 17.5, "seed": 9}])
	lake.landed(many_row, 22.0)
	lake.landing._process(2.1)
	check(lake.strung.size() == 1 and not lake.card.offers(0) and not lake.card.offers(2) and lake.card.offers(1), "a string with a too-small fish may only be let go")
	var held: int = lake.catch_view().size()
	lake.decide("bag")
	lake.decide("tank")
	check(lake.screen == "result" and lake.pending.cm == 22.0 and lake.catch_view().size() == held, "and refuses to keep the string")
	lake.f.strung.clear()
	lake.strung.clear()
	lake.pending = {}
	lake.card.hide()
	lake.landing.clear_fish()
	lake.menu("play")
	lake.free()
