extends SceneTree
## CI: (?m)^StreamFishing: [1-9]\d* checks, 0 failures$
## The two mountain waters' own ways: at Mist Valley trout rise at the ends of
## the day and take a float laid on the rise; at Solgae each stone holds one
## fish, and is empty once it is caught. Protected kinds go back.
const Styles := preload("res://scripts/fishing/Styles.gd")
const Spots := preload("res://scripts/fishing/Spots.gd")
const Feeding := preload("res://scripts/fishing/Feeding.gd")
const Rigs := preload("res://scripts/fishing/Rigs.gd")
const Protected := preload("res://scripts/data/Protected.gd")
const MapCatalog := preload("res://maps/MapCatalog.gd")
var checks := 0
var failures := 0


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
	await letting_go(folder)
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
	check(traits.sancheoneo.rise.near > Spots.RISE.surface, "a trout takes a float laid on its rise")
	check(traits.kkeokji.rise.near == Spots.RISE[Rigs.FEEDS.kkeokji], "another kind as before")
	for rule in Styles.STYLES.mist_valley.rules:
		check(not rule.species.has("yeolmogeo"), "no way of fishing goes after a protected trout")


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


## A protected fish on the card can only be let go; the log still has it.
func letting_go(folder: String) -> void:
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
	var guarded: Array = lake.f.catalog.filter(func(row): return Protected.is_kind(row)).map(func(row): return str(row.species_id))
	check(guarded.size() == 13 and "yeolmogeo" in guarded and "kkochi_dongjagae" in guarded, "thirteen kinds the law guards: %s" % str(guarded))
	check(not Protected.is_kind(lake.f.catalog[row_of.call("pirarucu")]), "a trade rule abroad is not one of them")
	for place in Styles.STYLES:
		for rule in Styles.STYLES[place].rules: check(not rule.species.keys().any(func(id): return id in guarded), "%s sends nobody after them" % place)
	for case in [["yeolmogeo", 25.0], ["sancheoneo", 25.0], ["mandarin_fish", 18.0], ["mandarin_fish", 18.1]]:
		var kind: String = case[0]
		var row: int = row_of.call(kind)
		lake.menu("play")
		lake.f.index = row
		lake.f.hooked_cm = case[1]
		lake.landed(row, case[1])
		lake.landing._process(2.1)
		var free: bool = Protected.why(lake.f.catalog[row], case[1]).is_empty()
		check(free == (kind == "sancheoneo" or case[1] > 18.0 and kind == "mandarin_fish"), "%s of %.1f cm" % case)
		check(lake.card.offers(0) == free and lake.card.offers(2) == free and lake.card.offers(1) and lake.card.offers(3), "the card offers what may be done with %s" % kind)
		if free: continue
		var kept: int = lake.catch_view().size()
		lake.decide("bag")
		lake.decide("tank")
		check(lake.screen == "result" and not lake.pending.is_empty() and lake.catch_view().size() == kept, "and refuses to keep it")
		lake.decide("release")
		var last: Dictionary = lake.catch_view().back()
		check(lake.catch_view().size() == kept + 1 and int(last.id) == row and last.place == "release", "let go, it is in the records: %s" % str(last))
		if lake.screen == "release": lake.landing._process(1.2)
	# One too small among several on one line sends the whole string back.
	var many_row: int = row_of.call("mandarin_fish")
	check(Protected.why_any(lake.f.catalog[many_row], [22.0, 17.5]) == "18cm 이하는 놓아줘요", "any fish too small sends the string back")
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
