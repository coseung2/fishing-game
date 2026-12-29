extends "res://tools/CheckedTree.gd"
## CI: (?m)^Purse: \d+ checks, 0 failures$
## What is earned and bought (Purse): fish kept and requests done bring
## points, the lodge's shelf takes them, bait goes by the cast where each has
## its own takers, and a worm on the first hook is always there. Saves live in
## a folder of their own, removed at the end.
## godot --headless --audio-driver Dummy --path fishing_3d --script res://tests/PurseTrial.gd
const Purse := preload("res://scripts/shop/Purse.gd")
const Requests := preload("res://scripts/records/Requests.gd")
const DT := 1.0 / 60.0
const PERIODS := ["dawn", "day", "dusk", "night"]
var checks := 0
var failures := 0
var g
var f


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("PURSE_FAIL: ", what)


func _initialize() -> void: run.call_deferred()


func press(code: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		root.push_input(e, true)


## Opens the bait cell with B, picks one there and goes back with B.
func pick_bait(id: String) -> bool:
	press(KEY_B)
	if g.screen != "gear": return false
	var at: int = g.tackle_bench.options().find_custom(func(one: Dictionary) -> bool: return one.id == id)
	var ok: bool = at >= 0 and g.tackle_bench.choose_index(at)
	press(KEY_B)
	return ok and g.screen == "play"


func click(at: Vector2) -> void:
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = at
		e.global_position = at
		e.pressed = down
		root.push_input(e, true)


func row(id: String) -> int:
	return f.catalog.find_custom(func(one: Dictionary) -> bool: return one.species_id == id)


## Throws the line and lets it land. The rod has to be at rest.
func cast() -> void:
	f.bail_open = true
	f.click(true, g.p, g.w)
	f.tick(36.0 * DT, g.p)
	f.click(false, g.p, g.w)
	for i in 600:
		if f.phase != "flight": break
		f.tick(DT, g.p)


## Puts a fish on the card and keeps it there.
func keep(id: String, cm: float, place: String) -> void:
	f.cancel()
	g.menu("play")
	f.index = row(id)
	f.hooked_cm = cm
	f._landed_entry = f._catch_entry(f.index, cm)
	g.landed(f.index, cm)
	g.landing._process(2.1)
	g.decide(place)


## Points a bite brings in on average, over some days, stations and hours.
func income(bait: String, rig: String, hook: int) -> float:
	f.hook_size = hook
	f._spot_place = "sanbit_reservoir"
	var sum := 0.0
	var casts := 0
	for day in range(100, 103):
		f.schools.turn(day)
		for station: Array in f.schools.stations:
			for period: String in PERIODS:
				f.bite_conditions = {"time": period, "weather": "clear"}
				f.spot_conditions = f.Spots.conditions(g.w, Vector3(station[0].x, 0, station[0].y), 1 << 30)
				if f.schools.tell(f._bite_traits, station[0].x, station[0].y, period): f.spot_conditions["school"] = "here"
				var odds: Array = f._species_odds(bait, rig, true)
				var all := 0.0
				for w in odds: all += w
				casts += 1
				for i in odds.size():
					if odds[i] <= 0.0: continue
					var one: Dictionary = f.catalog[i]
					var kg: float = one.grams_per_cm3 * pow(one.nominal_cm, 3) * .001
					sum += odds[i] / all * clampf(1.0 - f.Hooks.outmatched(hook, kg) * .5, 0.0, 1.0) * Purse.worth(one, one.nominal_cm, "bag")
	return sum / casts


func alone(at: String) -> void:
	var p := Purse.new(at)
	check(p.points == 0 and p.has_bait("worm") and p.has_hook(5) and not p.has_bait("paste") and not p.has_hook(7), "a new purse has a worm and the first hook")
	check(p.buy_bag("paste") == "1,500원이 모자라요" and p.buy_hook(7) == "12,000원이 모자라요" and p.points == 0 and p.left("paste") == 0, "nothing is had for nothing")
	check(p.buy_bag("worm") != "" and p.buy_hook(5) != "" and not FileAccess.file_exists(at), "what is free is not sold")
	check(p.earn(160) and p.buy_bag("paste") == "" and p.buy_hook(7) == "", "a bag and a hook")
	check(p.points == 25 and p.left("paste") == 10 and p.has_hook(7), "paid for: %d" % p.points)
	check(p.buy_hook(7) == "이미 있어요" and p.points == 25, "a hook is bought once")
	p.use("paste")
	p.use("worm")
	check(p.left("paste") == 9 and p.flush(), "a cast takes one, a worm none")
	check(p.pay_requests(["crucian_first", "kinds_5"]) == 60 and p.pay_requests(["crucian_first", "kinds_5"]) == 0 and p.points == 85, "a request pays once")
	var kinds := [{"nominal_cm": 50.0, "value": 16}, {"nominal_cm": 10.0, "value": 5}]
	var log := {"journal": [{"id": 0, "cm": 50.0, "place": "bag"}]}
	p.begin(log)
	check(p.settle(log, kinds) == {"points": 0, "live": 0, "live_points": 0, "saved": true}, "fish from before the purse are not paid for")
	log.journal.append_array([{"id": 1, "cm": 10.0, "place": "bag"}, {"id": 0, "cm": 50.0, "place": "bag"}, {"id": 1, "cm": 10.0, "place": "release"}])
	check(p.settle(log, kinds) == {"points": 3, "live": 1, "live_points": 3, "saved": true} and p.points == 88 and p.left("minnow") == 1 and p.keepnet.size() == 1, "one fish enters keepnet and small one pays rounded half, goes into the bucket: %d" % p.points)
	check(p.settle(log, kinds).points == 0 and p.points == 88 and p.keepnet.size() == 1, "each once")
	var again := Purse.new(at)
	check(again._data() == p._data() and not again.locked, "all of it is there the next day")
	check(again.pay_requests(["kinds_5"]) == 0 and again.settle(log, kinds).points == 0, "the paid ones too")

	# A pre-policy purse has an existing settled small-fish mark and bucket.
	# Its actual saved balance is authoritative: no new credit on reopening.
	var former_path:=at.get_base_dir().path_join("former.json")
	var former:=Purse.new(former_path)
	var old_rows:={"journal":[{"id":1,"cm":10.0,"place":"bag","appearance_seed":31}]}
	former.begin(old_rows)
	check(former.earn(37),"old settled fixture saved")
	former.bait["minnow"]=1
	check(former.earn(0),"old bucket persisted")
	var former_data:=former._data()
	var loaded:=Purse.new(former_path)
	loaded.begin(old_rows)
	check(loaded.settle(old_rows,kinds).points==0 and loaded._data()==former_data,"old settled bait no retroactive money")
	old_rows.journal.append({"id":1,"cm":10.0,"place":"bag","appearance_seed":32})
	check(loaded.settle(old_rows,kinds).live_points==3 and loaded.points==40 and loaded.left("minnow")==2,"new bait pays rounded half only")
	check(loaded.settle(old_rows,kinds).points==0 and Purse.new(former_path)._data()==loaded._data(),"repeat/restart no duplicate payout")
	DirAccess.remove_absolute(former_path)
	if FileAccess.file_exists(former_path+".bak"): DirAccess.remove_absolute(former_path+".bak")

	# Integer rounding and maximum wallet value are both the real currency rules.
	check(Purse.live_reward({"nominal_cm":10.0,"value":1},10.0)==1 and Purse.live_reward(kinds[1],10.0)==3,"half reward rounds to 100 won, minimum one")
	var topped:=Purse.new()
	var capped_rows:={"journal":[]}
	topped.begin(capped_rows)
	topped.earn(Purse.MOST_POINTS-1)
	capped_rows.journal.append({"id":1,"cm":10.0,"place":"bag"})
	var cap:Dictionary=topped.settle(capped_rows,kinds)
	check(cap.live_points==1 and cap.points==1 and topped.points==Purse.MOST_POINTS and topped.left("minnow")==1,"full currency ceiling applies to actual receipt")
	check(topped.settle(capped_rows,kinds).points==0,"capped reward still settles the mark")

	# No room to write: the change is undone, not half kept, and owed until it works.
	var nowhere := at.get_base_dir().path_join("nowhere")
	var gone := Purse.new(nowhere.path_join("x.json"))
	check(not gone.earn(50) and gone.points == 0 and gone.trouble, "points that cannot be written down are not given")
	var caught := {"journal": []}
	var idle := Purse.new(at.get_base_dir().path_join("idle.json"))
	idle.begin(caught)
	check(idle.flush() and not FileAccess.file_exists(idle.path), "a new game with nothing caught writes no purse")
	gone.begin(caught)
	caught.journal.append({"id": 1, "cm": 10.0, "place": "bag"})
	check(not gone.settle(caught, kinds).saved and gone.points == 0 and gone.left("minnow") == 0, "nor for a fish")
	gone.bait["paste"] = 1
	gone.use("paste")
	check(not gone.flush(true) and not gone.flush(), "the last bait is not written either")
	DirAccess.make_dir_absolute(nowhere)
	check(not gone.flush() and gone.trouble, "it does not ask the disk every frame")
	check(gone.flush(true) and not gone.trouble, "but does once more on the way out")
	check(Purse.new(gone.path).left("paste") == 0, "so the used bait does not come back")
	var next := Purse.new(gone.path)
	next.begin(caught)
	check(next.settle(caught, kinds) == {"points": 3, "live": 1, "live_points": 3, "saved": true}, "and the next day pays for the fish")
	check(next.points == 3 and next.settle(caught, kinds).points == 0 and Purse.new(gone.path).settle(caught, kinds).points == 0, "retry pays once")
	# The record is cut short, goes on, and is mended later.
	var fish: Array = [1, 2, 3, 4, 5].map(func(n: int) -> Dictionary: return {"id": 1, "cm": 10.0, "place": "tank", "appearance_seed": n})
	next.settle({"journal": fish.slice(0, 4)}, kinds)
	var had := next.points
	var short := {"journal": fish.slice(0, 2)}
	next = Purse.new(gone.path)
	next.begin(short)
	check(next.settle(short, kinds).points == 0 and next.points == had, "a record cut short pays nothing")
	short.journal.append(fish[4])
	check(next.settle(short, kinds).points == 0 and next.settled.journal.length() >= Purse.MARK * 3, "and goes on from there")
	next = Purse.new(gone.path)
	next.begin({"journal": fish})
	check(next.settle({"journal": fish}, kinds).points == 0, "nor does it pay twice for the fish that come back")
	# Another save in its place, and two fish that are just alike.
	var other := {"journal": [{"id": 0, "cm": 50.0, "place": "bag"}, {"id": 0, "cm": 50.0, "place": "bag"}]}
	next.begin(other)
	check(next.settle(other, kinds).points == 0, "another angler's fish are not paid for")
	other.journal.append({"id": 0, "cm": 50.0, "place": "bag"})
	check(next.settle(other, kinds).points == 0 and next.keepnet.size() == 1 and next.settle(other, kinds).points == 0 and next.keepnet.size() == 1, "the next one is, though it is just like them")
	# The very first fish, and the game is gone before it was paid for.
	var first := Purse.new(nowhere.path_join("first.json"))
	first.begin({"journal": []})
	check(first.ready_for_catch() and FileAccess.file_exists(first.path), "there is a purse before the first fish is written down")
	first = Purse.new(first.path)
	first.begin({"journal": [fish[0]]})
	check(first.settle({"journal": [fish[0]]}, kinds).points == 0 and first.settled.journal.length() == Purse.MARK, "so that fish is paid for the next day")
	for left in DirAccess.get_files_at(nowhere): DirAccess.remove_absolute(nowhere.path_join(left))
	DirAccess.remove_absolute(nowhere)

	# A file that cannot be read stays as it is.
	var file := FileAccess.open(at, FileAccess.WRITE)
	file.store_string("{not a purse")
	file.close()
	var hurt := Purse.new(at)
	check(hurt.locked and hurt.has_hook(7) and hurt.notice != "", "a hurt file: what the copy knows is shown")
	check(not hurt.earn(10) and hurt.buy_bag("corn") != "" and FileAccess.get_file_as_string(at) == "{not a purse", "and nothing is written over it")
	for bad: Dictionary in [{"points": -5}, {"points": 1.5}, {"bait": {"gold": 3}}, {"hooks": [7]}, {"hooks": [5, 8]}, {"paid": ["x"]}, {"settled": {"journal": "abc"}}, {"settled": []}]:
		var data := p._data()
		data.merge(bad, true)
		file = FileAccess.open(at, FileAccess.WRITE)
		file.store_string(JSON.stringify(data))
		file.close()
		check(Purse._read(at).is_empty(), "not a purse: %s" % bad)

	var carp := {"nominal_cm": 50.0, "value": 16}
	check(Purse.worth(carp, 50, "bag") == 16 and Purse.worth(carp, 75, "bag") == 24 and Purse.worth(carp, 500, "bag") == 32, "a bigger one brings more, up to twice")
	check(Purse.worth(carp, 50, "tank") == 0 and Purse.worth(carp, 50, "release") == 0, "less in the aquarium, nothing let go")
	check(Purse.won(0) == "0원" and Purse.won(9) == "900원" and Purse.won(1234567) == "123,456,700원", "money is shown in won")
	var rare := carp.merged({"conservation": {"notice": "보호종"}})
	check(Purse.worth(rare, 50, "bag") == 16 and Purse.worth(rare, 50, "tank") == 0 and Purse.worth(rare, 50, "release") == 24, "a protected kind may be kept, and brings more let go")
	check(Requests.LIST.all(func(one: Dictionary) -> bool: return Purse.REQUESTS.has(one.id)) and Purse.REQUESTS.size() == Requests.LIST.size(), "every request has its pay")


func run() -> void:
	seed(4711)
	var here := "user://purse-trial-" + Crypto.new().generate_random_bytes(8).hex_encode()
	DirAccess.make_dir_absolute(here)
	alone(here.path_join("alone.json"))

	g = load("res://Lake.tscn").instantiate()
	g.save_path = here.path_join("journal.json")
	g.aquarium_save_path = here.path_join("decor.json")
	g._shop_profile_dir = here
	root.add_child(g)
	g.set_physics_process(false)
	await process_frame
	f = g.f
	var purse = f.purse
	check(purse != null and purse.path == here.path_join("journal.purse-v1.json"), "the game keeps a purse beside its save")
	g.menu("play")
	g.pointer.mode = "drag"

	# With nothing bought.
	press(KEY_B)
	check(g.screen == "gear" and g.tackle_bench.picked == 6 and f.chosen_bait() == "worm", "B opens the bait cell and changes nothing")
	var listed: Array = g.tackle_bench.options()
	var shrimp_at: int = listed.find_custom(func(one: Dictionary) -> bool: return one.id == "shrimp")
	var minnow_at: int = listed.find_custom(func(one: Dictionary) -> bool: return one.id == "minnow")
	check(shrimp_at >= 0 and not listed[shrimp_at].owned and not listed[shrimp_at].selectable and listed[shrimp_at].about == "산빛 저수지 관리소에서 사요", "a bait not bought cannot be picked and says where to buy it")
	check(minnow_at >= 0 and not listed[minnow_at].owned and not listed[minnow_at].selectable, "nor a live fish without small fish in the bucket")
	check(not g.tackle_bench.choose_index(shrimp_at) and f.chosen_bait() == "worm", "the empty bait stays")
	press(KEY_B)
	check(g.screen == "play" and g.message.text == "", "and nothing is said on the water")
	press(KEY_N)
	check(g.screen == "gear" and g.tackle_bench.picked == 6 and f.chosen_bait() == "worm" and not f.minnow_equipped, "N opens the bait cell without picking the live fish")
	press(KEY_ESCAPE)
	check(g.screen == "play" and f.chosen_bait() == "worm", "Esc goes back to the water unchanged")
	check(not f.set_hook(9) and f.hook_size == 5, "nor a bigger hook")
	press(KEY_U)
	var page = g.tackle_bench
	page.pick(4)
	var hooks: Array = page.options()
	check(hooks.filter(func(one: Dictionary) -> bool: return one.selectable).map(func(one: Dictionary) -> int: return one.id) == [5], "only the first hook can be picked with nothing bought")
	var big_hook: int = hooks.find_custom(func(one: Dictionary) -> bool: return one.id == 9)
	check(big_hook >= 0 and not hooks[big_hook].owned and not hooks[big_hook].selectable and not page.choose_index(big_hook) and f.hook_size == 5, "an unbought hook cannot be picked")
	g.menu("play")

	# Fish kept bring points, and the log's requests theirs.
	keep("crucian_carp", 24.0, "bag")
	check(purse.points == 20 and purse.keepnet.size() == 1, "a crucian carp and the first request: %d" % purse.points)
	check(g.message.text == "어망에 담음", "and the line says so: " + g.message.text)
	check(g._later_notices.has("의뢰 완료: 붕어 한 마리 낚기  +2,000원"), "the request's too: %s" % [g._later_notices])
	keep("bingeo", 10.0, "bag")
	var smelt_reward: int=Purse.live_reward(f.catalog[row("bingeo")],10.0)
	check(purse.points == 20+smelt_reward and purse.left("minnow") == 1 and purse.keepnet.size() == 1 and g.card._live_count==1 and g.card._live_value==smelt_reward and ("반값 +"+Purse.won(smelt_reward)) in g.message.text, "a smelt goes into the bucket, card and receipt show half: %d, %d" % [purse.points, purse.left("minnow")])
	keep("bingeo", 10.0, "tank")
	check(purse.points == 20+smelt_reward and purse.left("minnow") == 1 and g.card._live_count==1, "one in the aquarium does not pay or enter the bucket")
	keep("crucian_carp", 24.0, "release")
	check(purse.points == 20+smelt_reward, "one let go brings nothing")
	# 어름치: 86 points at its usual length, half as much again let go.
	var eoreumchi: Dictionary = f.catalog[f.catalog.find_custom(func(one: Dictionary) -> bool: return one.species_id == "eoreumchi")]
	keep("eoreumchi", float(eoreumchi.nominal_cm), "release")
	check(purse.points == 20 + smelt_reward + roundi(eoreumchi.value * 1.5) and "방생 완료  +12,900원" in g.message.text, "a protected one let go does: %d, %s" % [purse.points, g.message.text])
	check(g.card._freed_reward == 129 and g.card._shop_rewards.x == 86, "and the card showed both")
	purse.points = 20
	# A purse that could not be written for a while.
	var home: String = purse.path
	purse.path = here.path_join("away/purse.json")
	g._later_notices.clear()
	keep("bingeo", 10.0, "bag")
	check(purse.points == 20 and purse.left("minnow") == 1 and purse.trouble, "not saved, and it says so: " + g.message.text)
	g._mind_purse()
	purse.path = home
	purse._retry_at = 0
	g._mind_purse()
	check(purse.points == 20+smelt_reward and purse.left("minnow") == 2, "paid as soon as it can be: %d %s" % [purse.points, g._later_notices])
	g._mind_purse()
	check(purse.points == 20+smelt_reward and Purse.new(home).points == 20+smelt_reward and Purse.new(home).left("minnow") == 2, "once")
	# A request done before there was a purse is told at the lodge, not beside another.
	purse.paid.erase("crucian_first")
	g._later_notices.clear()
	keep("crucian_carp", 24.0, "bag")
	check(purse.points == 20+smelt_reward and purse.keepnet.size() == 2 and "crucian_first" not in purse.paid, "it does not slip in with a catch: %d" % purse.points)

	# The lodge's shelf, by the pointer.
	purse.earn(1000)
	g.station_shop.set_purse(purse, f.hook_size, f.catalog, g.fish_portraits)
	g.menu("shop")
	g.station_shop.show_tab(&"goods")
	await process_frame
	await process_frame
	var shelf = g.station_shop.shelf
	check(shelf.is_visible_in_tree() and not g.station_shop._cards.is_visible_in_tree(), "the shelf stands in for the ledger's goods")
	check(shelf.get_global_rect().end.y <= g.station_shop._panel.get_global_rect().end.y and g.station_shop._panel.get_global_rect().end.y <= root.get_visible_rect().size.y, "and fits its page: %s in %s" % [shelf.get_global_rect(), g.station_shop._panel.get_global_rect()])
	var before: int = purse.points
	click(shelf._rows["paste"].buy.get_global_rect().get_center())
	check(purse.left("paste") == 10 and purse.points == before - 15, "a click buys a bag")
	var gear_scroll:ScrollContainer=shelf._rows[9].buy.get_parent().get_parent().get_parent().get_parent()
	gear_scroll.ensure_control_visible(shelf._rows[9].buy)
	await process_frame
	click(shelf._rows[9].buy.get_global_rect().get_center())
	check(purse.has_hook(9) and not shelf._rows[9].buy.visible and shelf._rows[9].had.text == "가지고 있음", "and a hook, once")
	check(shelf._points.text == Purse.won(purse.points) and shelf._rows["paste"].had.text == "10번 남음", "the shelf says what is left")
	var history_count:int=g.records.size()+g.ext_records.size()
	g.station_shop.show_tab(&"sell")
	await process_frame
	var sales=g.station_shop._sales
	check(sales.is_visible_in_tree() and sales._rows.get_child_count()==2 and not sales._all.disabled,"real station sale page shows both fish")
	check(sales._balance_head.visible and sales._balance_text.text==Purse.won(purse.points),"station sale header shows money")
	check(sales._rows.get_global_rect().size.x<=900 and sales._rows.get_child(0).get_node("SalePortrait").has_meta("key"),"compact station rows with existing portrait key")
	check(sales._rows.get_child(0).get_children().any(func(c):return c is Label and c.text.begins_with("신선도 ")) and sales._sum.text.begins_with("합계 "),"plain labeled freshness and aggregate")
	var all_value:int=purse.sale_total(f.catalog)
	var balance:int=purse.points
	var first_button:Button=sales._rows.get_child(0).get_node("SellOne")
	click(first_button.get_global_rect().get_center())
	await process_frame
	check(purse.keepnet.size()==1 and purse.points>balance,"one clicked sale")
	click(sales._all.get_global_rect().get_center())
	await process_frame
	check(purse.keepnet.is_empty() and purse.points==balance+all_value and sales._all.disabled,"all clicked sale and exact total")
	check(g.records.size()+g.ext_records.size()==history_count,"station sales do not remove catch records")
	g.menu("play")
	g.menu("bag")
	await process_frame
	check(g.bag_page._kept.is_empty(),"bag no longer shows sold fish")

	g.menu("play")
	check(f.set_hook(9) and not f.set_hook(12), "the hook can be put on")

	# Paste goes by the cast; the last of it stays on the hook till it is in.
	f.schools.settle(g.w, f.catalog, f.species_weights, 100)
	check(pick_bait("paste") and f.chosen_bait() == "paste" and g.chrome._bait_now() == ["paste", "떡밥 10"], "the bait list puts the paste on: %s" % [g.chrome._bait_now()])
	cast()
	check(f.phase == "wait" and f._cast_bait == "paste" and purse.left("paste") == 9, "a cast takes one: %s %s %d" % [f.phase, f._cast_bait, purse.left("paste")])
	f.cancel()
	purse.bait["paste"] = 1
	cast()
	check(purse.left("paste") == 0 and f._cast_bait == "paste" and f.chosen_bait() == "paste" and g.chrome._bait_now() == ["paste", "떡밥 마지막"], "the last is on the hook")
	f.cancel()
	check(f.chosen_bait() == "worm", "and then there is the worm")
	cast()
	check(f._cast_bait == "worm" and purse.left("paste") == 0, "which is what the next cast has")
	f.cancel()
	f.rig = "lure"
	purse.bait["paste"] = 5
	cast()
	check(purse.left("paste") == 5, "a lure takes none")
	f.cancel()
	f.rig = "float"
	purse.bait["minnow"] = 1
	check(pick_bait("minnow"), "the bait list puts the live fish on")
	check(f.chosen_bait() == "minnow", "the live fish is chosen")
	cast()
	check(f._cast_bait == "minnow" and purse.left("minnow") == 0, "and it goes too")
	f.cancel()
	check(f.chosen_bait() == "paste" and not f.minnow_equipped, "back to the bait before it: " + f.chosen_bait())
	keep("bingeo", 10.0, "bag")
	g.menu("play")
	check(purse.left("minnow") == 1 and f.chosen_bait() == "paste", "one kept after that waits in the bucket")
	check(pick_bait("minnow") and f.chosen_bait() == "minnow", "till the bait list puts it on")
	check(pick_bait("paste") and f.chosen_bait() == "paste" and purse.left("minnow") == 1, "and picking paste takes it off again")
	purse.bait["minnow"] = 0
	check(pick_bait("worm") and f.chosen_bait() == "worm", "and the free worm still goes on from there: " + f.chosen_bait())

	# Hook prices are now a user-approved independent equipment budget. Record the
	# actual fish quotient, but do not retain the old 15–25 fish pricing rule.
	for step: Array in [["worm", "bottom", 5, 7], ["shrimp", "bottom", 7, 9], ["shrimp", "bottom", 9, 12]]:
		var each: float = income(step[0], step[1], step[2])
		var fish: float = Purse.HOOK_PRICES[step[3]] / each
		print("PURSE hook %d, %s: %.1f a bite, %.0f fish to hook %d" % [step[2], step[0], each, fish, step[3]])
		check(each>0.0 and Purse.HOOK_PRICES[step[3]]=={7:120,9:180,12:220}[step[3]], "approved hook price %d" % step[3])

	# Where baits are not told apart they are free, as before.
	f.schools.forget(f._bite_traits)
	purse.bait = {}
	f.bait = 1
	check(f.chosen_bait() == "shrimp" and not f.counts_bait() and g.chrome._bait_now() == ["shrimp", "새우"], "another water's shrimp is free")

	print("Purse: %d checks, %d failures" % [checks, failures])
	g.queue_free()
	await process_frame
	for file in DirAccess.get_files_at(here): DirAccess.remove_absolute(here.path_join(file))
	DirAccess.remove_absolute(here)
	quit(0 if failures == 0 else 1)
