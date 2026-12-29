extends "res://tools/CheckedTree.gd"
## CI: (?m)^Tackle picker: [1-9]\d* checks, 0 failures$
## B, N, Z and X open the tackle page on their cell and change nothing by
## themselves; the page lists the choices as cards and picks one by click or
## left/right and Enter; unavailable bait and hooks cannot be picked; the line
## in the water only lets one look; the same key or Esc returns to the water;
## and each rod keeps its own rig, hook, bait and alarm.
## godot --headless --audio-driver Dummy --path fishing_3d --script res://tests/TacklePickerTrial.gd
const Baits := preload("res://scripts/fishing/Baits.gd")
const Hooks := preload("res://scripts/fishing/Hooks.gd")
const Rigs := preload("res://scripts/fishing/Rigs.gd")
const RigGuide := preload("res://scripts/fishing/RigGuide.gd")
const BiteAlarm := preload("res://assets/BiteAlarm.gd")
const CELL_HOOK := 4
const CELL_RIG := 5
const CELL_BAIT := 6
const CELL_ALARM := 7
var checks := 0
var failures := 0
var g
var page


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("PICKER_FAIL: ", what)


func press(code: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		root.push_input(e, true)


func click(at: Vector2) -> void:
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = at
		e.global_position = at
		e.pressed = down
		root.push_input(e, true)


func option(id: Variant) -> int:
	return page.options().find_custom(func(one: Dictionary) -> bool: return one.id == id)


## Opens the cell from the water (Escape first if the page is already open).
func open_cell(key: Key, cell: int) -> void:
	if g.screen == "gear": press(KEY_ESCAPE)
	if key == KEY_U:
		press(KEY_U)
		page.pick(cell)
	else:
		press(key)


## Picks one card from the cell's list, then returns to the water.
func choose_cell(key: Key, cell: int, id: Variant) -> bool:
	open_cell(key, cell)
	var at := option(id)
	var ok: bool = at >= 0 and page.choose_index(at)
	if g.screen == "gear": press(KEY_ESCAPE)
	return ok


func rig_about(f, id: String) -> String:
	var about: Dictionary = Rigs.info(id)
	# The branched rig's card says which lake it is for, and there what it does.
	if id == Rigs.STRING.rig: return Rigs.STRING.here if g.map_id == Rigs.STRING.place else str(about.hint)
	var cast_rig: String = f._guide_rig(id, str(about.bait))
	var here: String = RigGuide.line(f.catalog, f.species_weights, cast_rig, f._bite_traits, f._guide_bait()) if f.catalog is Array else ""
	if cast_rig != id: here = f.SHOP_BAIT_ON_LURE + ("" if here.is_empty() else "  " + here)
	return str(about.hint) if here.is_empty() else here


func reset(f) -> void:
	f.bait = 0
	f.minnow_equipped = false
	f.rig = "float"
	f.hook_size = Hooks.DEFAULT
	f.alarm = "bell"
	f.phase = "idle"


func run() -> void:
	var folder := DirAccess.create_temp("picker-trial-XXXXXX")
	g = load("res://Lake.tscn").instantiate()
	g.save_path = folder.get_current_dir().path_join("journal.json")
	g.aquarium_save_path = folder.get_current_dir().path_join("decor.json")
	g._shop_profile_dir = folder.get_current_dir()
	root.add_child(g)
	g.set_physics_process(false)
	await process_frame
	var f = g.f
	page = g.tackle_bench
	g.f.purse.bait = {"shrimp": 3, "maggot": 4, "corn": 5, "minnow": 2}
	g.f.purse.hooks.assign([5, 7])
	f.schools.settle(g.w, f.catalog, f.species_weights, 100)
	g.menu("play")
	g.pointer.mode = "drag"
	reset(f)
	await process_frame
	check(g.screen == "play" and f.phase == "idle" and g.camp.hand == 0, "starts on the water with a rod in hand")

	# Each key opens its cell and changes nothing.
	for one: Array in [[KEY_B, CELL_BAIT], [KEY_N, CELL_BAIT], [KEY_Z, CELL_RIG], [KEY_X, CELL_ALARM]]:
		var before: Array = [f.chosen_bait(), f.minnow_equipped, f.rig, f.hook_size, f.alarm]
		var msg: String = g.message.text
		press(one[0])
		check(g.screen == "gear" and page.visible and page.picked == one[1], "%s opens its cell" % OS.get_keycode_string(one[0]))
		check([f.chosen_bait(), f.minnow_equipped, f.rig, f.hook_size, f.alarm] == before, "%s changes nothing" % OS.get_keycode_string(one[0]))
		check(g.message.text == msg, "%s writes nothing on the water" % OS.get_keycode_string(one[0]))
		check(page.options().size() > 0 and page._cards.size() == page.options().size(), "%s shows the cards" % OS.get_keycode_string(one[0]))
		check(page.options().any(func(o: Dictionary) -> bool: return o.chosen), "%s marks the fitted one" % OS.get_keycode_string(one[0]))
		press(one[0])
		check(g.screen == "play" and not page.visible, "the same %s goes back to the water" % OS.get_keycode_string(one[0]))
	press(KEY_N)
	check(not f.minnow_equipped and f.chosen_bait() == "worm" and page.cursor == 0, "N opens on the bait cell without putting the live fish on")
	press(KEY_N)
	press(KEY_U)
	check(g.screen == "gear" and page.picked == -1 and not page._picker.visible, "U opens the whole rod")
	press(KEY_ESCAPE)
	check(g.screen == "play" and not page.visible, "Esc goes back to the water")

	# Bait list: pictures, names, hints and what is left; click and keys pick.
	press(KEY_B)
	var baits: Array = page.options()
	check(baits.map(func(o: Dictionary) -> String: return o.id) == Baits.ORDER + [Baits.LIVE], "every bait here and the live fish are listed")
	var paste_at := option("paste")
	check(paste_at >= 0 and not baits[paste_at].owned and not baits[paste_at].selectable, "a bait not bought cannot be picked")
	check(baits[paste_at].about == "산빛 저수지 관리소에서 사요", "and says where to buy it")
	var corn_at := option("corn")
	check(corn_at >= 0 and baits[corn_at].owned and baits[corn_at].selectable and baits[corn_at].about == Baits.HINTS["corn"] and baits[corn_at].extra == "남음 5번", "a bought bait shows its hint and how many are left")
	check(not page.choose_index(paste_at) and f.chosen_bait() == "worm", "picking an unbought bait changes nothing")
	check(page._cards[paste_at].press.disabled, "an unbought card is disabled")
	check(page.cursor == 0 and not page._cards[0].mark.visible, "the cursor starts on the fitted bait, which needs no second frame")
	press(KEY_RIGHT)
	press(KEY_ENTER)
	check(f.chosen_bait() == "shrimp" and g.screen == "gear", "right and Enter pick the next bait")
	check(page.options().filter(func(o: Dictionary) -> bool: return o.chosen).map(func(o: Dictionary) -> String: return o.id) == ["shrimp"], "the picked bait is marked")
	press(KEY_B)
	check(g.screen == "play" and f.chosen_bait() == "shrimp", "the chosen bait stays after B returns to the water")
	reset(f)

	# Rig list carries the fish the rig suits instead of a water notice.
	var msg_before: String = g.message.text
	press(KEY_Z)
	var rigs: Array = page.options()
	check(rigs.size() == Rigs.ORDER.size() and rigs.map(func(o: Dictionary) -> String: return o.id) == Rigs.ORDER, "every rig is listed")
	check(rigs.all(func(o: Dictionary) -> bool: return o.about == rig_about(f, o.id)), "each rig card carries its guide")
	check(page.cursor == Rigs.ORDER.find(f.rig), "the cursor starts on the fitted rig")
	press(KEY_RIGHT)
	press(KEY_ENTER)
	check(f.rig == Rigs.ORDER[1], "right and Enter pick another rig")
	check(g.message.text == msg_before, "picking a rig raises no notice on the water")
	press(KEY_Z)
	check(g.screen == "play" and f.rig == Rigs.ORDER[1], "the rig stays after Z returns")
	# Only the lure under a shop's bait is explained, once, as it is picked.
	f._managed_cast = true
	f._free_bait = false
	var told: Array = []
	var hear := func(text: String) -> void: told.append(text)
	f.notice.connect(hear)
	check(choose_cell(KEY_Z, CELL_RIG, "lure") and f.rig == "lure" and told == [f.SHOP_BAIT_ON_LURE] and g.message.text == f.SHOP_BAIT_ON_LURE, "a lure under a shop's bait says it is fished on the float: %s" % [told])
	check(choose_cell(KEY_Z, CELL_RIG, "lure") and told.size() == 1, "the same lure again says nothing")
	check(g.expire > 0.0 and choose_cell(KEY_Z, CELL_RIG, "bottom") and told.size() == 1 and g.expire <= 0.0, "another rig takes the words with it")
	f.notice.disconnect(hear)
	f._managed_cast = false
	reset(f)

	# Alarm list: left and Enter pick one.
	press(KEY_X)
	check(page.options().map(func(o: Dictionary) -> String: return o.id) == BiteAlarm.ORDER, "every alarm is listed")
	check(page.cursor == BiteAlarm.ORDER.find(f.alarm), "the cursor starts on the fitted alarm")
	press(KEY_LEFT)
	press(KEY_ENTER)
	check(f.alarm == BiteAlarm.ORDER[0], "left and Enter pick the previous alarm")
	press(KEY_X)
	check(g.screen == "play" and f.alarm == BiteAlarm.ORDER[0], "the alarm stays after X returns")
	reset(f)

	# Hook list: weight, unowned ones and a real click on a card.
	press(KEY_U)
	page.pick(CELL_HOOK)
	var hooks: Array = page.options()
	check(hooks.map(func(o: Dictionary) -> int: return o.id) == Hooks.ORDER, "every hook size is listed")
	var hook7 := option(7)
	var hook9 := option(9)
	check(hook7 >= 0 and hooks[hook7].owned and hooks[hook7].selectable and hooks[hook7].extra == "버티는 무게 %s" % Hooks.made_for(7), "a bought hook shows what it holds")
	check(hook9 >= 0 and not hooks[hook9].owned and not hooks[hook9].selectable and hooks[hook9].about == "산빛 저수지 관리소에서 사요", "an unbought hook cannot be picked and says where to buy it")
	check(not page.choose_index(hook9) and f.hook_size == Hooks.DEFAULT, "picking an unbought hook changes nothing")
	await process_frame
	var rect: Rect2 = page._cards[hook7].press.get_global_rect()
	check(rect.size.x > 0 and rect.size.y > 0, "a card has a place on the page")
	click(rect.get_center())
	await process_frame
	check(f.hook_size == 7, "clicking a hook card fits it")
	press(KEY_U)
	check(g.screen == "play" and f.hook_size == 7, "U goes back after a click")
	reset(f)

	# Keys inside the page move between cells; the same one goes back.
	press(KEY_B)
	press(KEY_Z)
	check(g.screen == "gear" and page.picked == CELL_RIG, "Z moves the open page to the rig cell")
	press(KEY_X)
	check(page.picked == CELL_ALARM, "X moves it to the alarm cell")
	press(KEY_B)
	check(page.picked == CELL_BAIT, "B moves it to the bait cell")
	press(KEY_B)
	check(g.screen == "play", "and the same B goes back")

	# The line in the water: the page opens but nothing changes.
	# A bite opens it as well as a still float does, or the page would tell of it.
	f.phase = "bite"
	g.open_gear(&"bait")
	check(g.screen == "gear", "a bite does not lock the page")
	g.menu("play")
	f.phase = "wait"
	var waiting: Array = [f.chosen_bait(), f.minnow_equipped, f.rig, f.hook_size, f.alarm]
	for one: Array in [[KEY_B, CELL_BAIT], [KEY_Z, CELL_RIG], [KEY_X, CELL_ALARM]]:
		press(one[0])
		check(g.screen == "gear" and page.picked == one[1] and page.note.text == "줄이 물에 있어 지금은 볼 수만 있어요", "%s opens only to look with the line out" % OS.get_keycode_string(one[0]))
		check(page.options().all(func(o: Dictionary) -> bool: return not o.selectable), "nothing can be picked with the line out")
		check(not page.choose_index(0) and [f.chosen_bait(), f.minnow_equipped, f.rig, f.hook_size, f.alarm] == waiting, "picking is refused with the line out")
		press(one[0])
		check(g.screen == "play" and f.phase == "wait", "the same %s returns to the waiting line" % OS.get_keycode_string(one[0]))
	f.phase = "idle"

	# No page during a cast, a fight or a retrieve, nor bare-handed.
	for phase: String in ["charge", "flight", "fight", "retrieve", "land"]:
		f.phase = phase
		for code: Key in [KEY_B, KEY_N, KEY_Z, KEY_X, KEY_U]:
			press(code)
			check(g.screen == "play" and not page.visible, "%s blocks %s" % [phase, OS.get_keycode_string(code)])
		f.phase = "idle"
	g.camp.hand = -1
	for code: Key in [KEY_B, KEY_N, KEY_Z, KEY_X, KEY_U]:
		press(code)
		check(g.screen == "play" and not page.visible, "empty hands ignore %s" % OS.get_keycode_string(code))
	g.camp.hand = 0

	# A shop bait rule still owns the choice: the list only tells and cannot pick.
	g._protected_tackle_requested = true
	press(KEY_B)
	check(page.options().all(func(o: Dictionary) -> bool: return not o.selectable), "a managed bait list cannot be picked")
	check(page.options().all(func(o: Dictionary) -> bool: return o.about == "관리소에서 고른 미끼를 써요"), "and says the lodge chooses it")
	check(not page.choose_index(option("shrimp")) and f.chosen_bait() == "worm", "nothing changes under a managed bait")
	press(KEY_B)
	g._protected_tackle_requested = false

	# A lure makes the bait cell show the lure alone.
	f.rig = "lure"
	press(KEY_B)
	check(page.options().size() == 1 and page.options()[0].id == "lure" and page.options()[0].chosen and not page.options()[0].selectable, "the lure rig shows the lure alone")
	check(page.options()[0].about == "루어에는 미끼를 달지 않아요" and not page.choose_index(0), "and cannot be swapped for a bait")
	press(KEY_B)
	press(KEY_U)
	page.pick(CELL_HOOK)
	check(page.options().all(func(o: Dictionary) -> bool: return not o.selectable), "a lure keeps its own hook")
	press(KEY_U)
	reset(f)

	# Each rod remembers its own rig, hook, bait and alarm.
	check(choose_cell(KEY_B, CELL_BAIT, "shrimp"), "rod 1 chooses a bait")
	check(choose_cell(KEY_Z, CELL_RIG, "bottom"), "rod 1 chooses a rig")
	check(choose_cell(KEY_X, CELL_ALARM, "wireless"), "rod 1 chooses an alarm")
	check(choose_cell(KEY_U, CELL_HOOK, 7), "rod 1 chooses a hook")
	check(f.chosen_bait() == "shrimp" and f.rig == "bottom" and f.hook_size == 7 and f.alarm == "wireless", "rod 1 has them all")
	press(KEY_U)
	press(KEY_2)
	check(g.camp.hand == 1 and g.screen == "gear", "2 takes up rod 2 on the page")
	press(KEY_ESCAPE)
	check(choose_cell(KEY_B, CELL_BAIT, "corn"), "rod 2 chooses another bait")
	check(choose_cell(KEY_Z, CELL_RIG, "float_deep"), "rod 2 chooses another rig")
	check(choose_cell(KEY_X, CELL_ALARM, "alarm"), "rod 2 chooses another alarm")
	check(choose_cell(KEY_U, CELL_HOOK, 5), "rod 2 chooses another hook")
	check(f.chosen_bait() == "corn" and f.rig == "float_deep" and f.hook_size == 5 and f.alarm == "alarm", "rod 2 has its own set")
	press(KEY_U)
	press(KEY_1)
	check(g.camp.hand == 0 and f.chosen_bait() == "shrimp" and f.rig == "bottom" and f.hook_size == 7 and f.alarm == "wireless", "rod 1 is remembered")
	press(KEY_2)
	check(g.camp.hand == 1 and f.chosen_bait() == "corn" and f.rig == "float_deep" and f.hook_size == 5 and f.alarm == "alarm", "rod 2 is remembered")
	press(KEY_ESCAPE)
	check(g.screen == "play" and not page.visible, "Esc leaves the rod page")

	print("Tackle picker: %d checks, %d failures" % [checks, failures])
	g.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
