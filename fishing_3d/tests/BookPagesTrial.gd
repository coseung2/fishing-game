extends "res://tools/CheckedTree.gd"
## CI: (?m)^Book pages: \d+ checks, 0 failures$
## Run after importing: godot --headless --audio-driver Dummy --path fishing_3d --script tests/BookPagesTrial.gd
## The catalog and journals are disposable: species are extended only in memory
## and every save lives in a fresh user:// folder that the test removes.

const LAKE := preload("res://Lake.tscn")
const SizeClass := preload("res://scripts/data/SizeClass.gd")
const BookHints := preload("res://scripts/records/BookHints.gd")
const BOOK_PAGE := 15
var lake: Node
var checks := 0
var failures := 0
var cleanup_dirs: Array[String] = []
## Rows past the original nine live in the separate v2 history, not the v1
## journal. These synthetic catalogs repeat species keys, so the trial hands
## Lake those rows as its read-only v2 view instead of a v2 file.
var extended_rows := {}

class Watched extends "res://ui/FishPortraits.gd":
	var dropped := 0
	func drop_pending() -> void: dropped += 1


func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("BOOK_PAGES_FAIL: ", description)

## ---- input helpers -------------------------------------------------------

func key(code: Key, down: bool, repeat := false, ctrl := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	event.echo = repeat
	event.ctrl_pressed = ctrl
	root.push_input(event, true)

func tap(code: Key, ctrl := false) -> void:
	key(code, true, false, ctrl)
	key(code, false)

func mouse_event(down: bool, pos: Vector2, source: int = 0) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.position = pos
	event.global_position = pos
	event.device = source
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	return event

func mouse(pos: Vector2, source: int = 0) -> void:
	lake._input(mouse_event(true, pos, source))
	lake._input(mouse_event(false, pos, source))

func touch_event(index: int, pos: Vector2, down: bool) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = pos
	event.pressed = down
	return event

func touch(index: int, pos: Vector2, down: bool) -> void:
	lake._input(touch_event(index, pos, down))

func emulated(pos: Vector2, down: bool) -> void:
	lake._input(mouse_event(down, pos, InputEvent.DEVICE_ID_EMULATION))

func tap_mouse_center() -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = Vector2(root.size) * 0.5
	event.global_position = event.position
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(event, true)
	var up := mouse_event(false, event.position)
	root.push_input(up, true)

## ---- fixtures ------------------------------------------------------------

func open_fixture(rows: Array) -> String:
	var folder := "user://book-pages-" + Crypto.new().generate_random_bytes(12).hex_encode()
	if DirAccess.dir_exists_absolute(folder) or DirAccess.make_dir_absolute(folder) != OK:
		return ""
	var path := folder.path_join("journal.json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return ""
	file.store_string(JSON.stringify(rows.filter(func(r): return int(r.id) < 9)))
	extended_rows[path] = rows.filter(func(r): return int(r.id) >= 9)
	file.close()
	cleanup_dirs.append(path)
	for suffix in ["", ".bak", ".tmp"]:
		cleanup_dirs.append(path.get_basename() + ".purse-v1.json" + suffix) # v3 initialization can make a backup.
	cleanup_dirs.append(folder)
	return path

func set_catalog_size(count: int) -> void:
	var base: Array = lake.f.catalog.duplicate(true)
	if base.is_empty() or count <= 0:
		return
	var expanded: Array = []
	for i in count:
		if i < base.size():
			expanded.append(base[i].duplicate(true))
		else:
			var entry: Dictionary = base[i % base.size()].duplicate(true)
			entry.name = "시험어 %d" % (i + 1)
			entry.depth_min = 1.0 + float(i % 5)
			entry.depth_max = 10.0 + float(i % 7)
			expanded.append(entry)
	lake.f.catalog = expanded

func mount(path: String, species: int = 0) -> void:
	navigation_inventory=false
	lake = LAKE.instantiate()
	if species > 0:
		set_catalog_size(species)
	lake.save_path = path
	root.add_child(lake)
	lake.ext_records = extended_rows.get(path, []).duplicate(true)
	lake.f.purse.begin(lake._kept_fish())
	lake.set_process(false)
	lake.set_physics_process(false)
	lake.landing.set_process(false)
	await process_frame

func enter_play() -> void:
	mouse(Vector2(root.get_visible_rect().size) * 0.5)
	check(lake.screen == "play", "mouse click enters play")

func rows_20() -> Array:
	return [
		{"id": 0, "cm": 4.0, "place": "bag"},
		{"id": 0, "cm": 6.0, "place": "bag"},
		{"id": 1, "cm": 75.0, "place": "bag"},
		{"id": 2, "cm": 40.0, "place": "release"},
		{"id": 4, "cm": 45.5, "place": "bag"},
		{"id": 9, "cm": 33.3, "place": "bag"},
		{"id": 10, "cm": 12.3, "place": "release"},
		{"id": 19, "cm": 55.5, "place": "bag"},
	]

func rows_50() -> Array:
	var rows := rows_20()
	rows.append({"id": 25, "cm": 22.2, "place": "bag"})
	rows.append({"id": 35, "cm": 11.1, "place": "release"})
	rows.append({"id": 49, "cm": 60.0, "place": "bag"})
	return rows

## ---- text helpers --------------------------------------------------------

func book_lines() -> Array[String]:
	var out: Array[String] = []
	out.assign(Array(lake.fish_book.page_text().split("\n")))
	return out

func book_row_ids() -> Array[int]:
	var ids: Array[int] = []
	for line in book_lines():
		ids.append(int(line.substr(0, 2)))
	return ids

func expected_book_row(i: int, count: int, longest: float) -> String:
	var hint_line: String = BookHints.line(lake.f.catalog, i, lake.catchable_species_weights)
	if count == 0:
		return "%02d     미발견" % (i + 1) + (BookHints.SEP + hint_line if not hint_line.is_empty() else "")
	var species: Dictionary = lake.f.catalog[i]
	var notice: String = species.get("conservation", {}).get("notice", "")
	var detail: String = ("수심 %s~%s m" % [str(species.depth_min), str(species.depth_max)]) if notice.is_empty() else ("현실: " + notice)
	var row := "%02d     %s    %s    최고 %.1f cm %s" % [
		i + 1, species.name, detail, longest, SizeClass.NAMES[SizeClass.of(i, longest)]]
	if not hint_line.is_empty():
		row += "    " + hint_line
	return row

## The bag's cards: the fish kept, the newest first.
var navigation_inventory:=false

func expected_bag(rows: Array) -> Array[String]:
	var out: Array[String] = []
	if not navigation_inventory: return out
	for rec in lake.catch_view():
		if rec.get("place", "tank") == "bag":
			out.push_front("%s     %.1f cm" % [lake.f.catalog[int(rec.id)].name, float(rec.cm)])
	return out

func bag_lines() -> Array[String]:
	var out: Array[String] = []
	for line in lake.bag_page.page_text().split("\n", false):
		var said: PackedStringArray = line.split("     ")
		out.append("%s     %s" % [said[0], said[1].split(" · ")[0].split("    ")[0]])
	return out

func check_bag(rows: Array, page: int, pages: int) -> void:
	var bag = lake.bag_page
	check(lake.screen == "bag" and bag.visible and not lake.title.visible and not lake.hint.visible and not lake.fish_book.visible, "the bag draws its own page")
	check(bag.note.text == "%d / %d" % [expected_bag(rows).size(),lake.f.purse.KEEPNET_CAPACITY], "and says how many it holds: %s" % bag.note.text)
	check(bag.page == page and bag.pages() == pages and bag._next.visible == (pages > 1), "bag page %d of %d" % [page + 1, pages])
	check(bag_lines() == Array(expected_bag(rows).slice(page * bag.PAGE, (page + 1) * bag.PAGE), TYPE_STRING, &"", null), "each kept fish once, the newest first")

func expected_book_status(rows: Array) -> String:
	var discovered := {}
	var trophies := 0
	for rec in rows:
		discovered[int(rec.id)] = true
		if SizeClass.of(int(rec.id), float(rec.cm)) == SizeClass.TROPHY:
			trophies += 1
	return "%d종 중 %d종 발견     트로피 %d마리" % [lake.f.catalog.size(), discovered.size(), trophies]

func check_page_lines(species: int, rows: Array, page: int) -> void:
	var counts := {}
	var longest := {}
	for rec in rows:
		var id: int = int(rec.id)
		counts[id] = int(counts.get(id, 0)) + 1
		longest[id] = maxf(float(longest.get(id, 0.0)), float(rec.cm))
	var start := page * BOOK_PAGE
	var end := mini(start + BOOK_PAGE, species)
	var expected: Array[String] = []
	var undiscovered := 0
	for i in range(start, end):
		expected.append(expected_book_row(i, int(counts.get(i, 0)), float(longest.get(i, 0.0))))
		undiscovered += int(not counts.has(i))
	check(book_lines() == expected, "book page %d has the exact rows %d..%d for %d species" % [page + 1, start + 1, end, species])
	check(lake.fish_book.page_text().count("미발견") == undiscovered, "book page %d undiscovered count" % (page + 1))

func check_page_chrome(page: int, pages: int) -> void:
	var shown = lake.fish_book
	check(shown.visible and not lake.title.visible and not lake.hint.visible and not lake.bag_page.visible, "the book draws its own page")
	check(shown.summary() == expected_book_status(lake.catch_view()), "book totals on page %d" % (page + 1))
	check(shown.page == page and shown.pages() == pages and shown._page_text.text == "%d / %d" % [page + 1, pages], "book page %d of %d" % [page + 1, pages])
	check(shown._previous.disabled == (page == 0) and shown._next.disabled == (page == pages - 1), "book button boundary state")
	check(shown.picked / BOOK_PAGE == page, "the picked fish is on the page")

## ---- tests ---------------------------------------------------------------

func test_nine_species() -> void:
	var rows := [
		{"id": 1, "cm": 39.2, "place": "bag"},
		{"id": 1, "cm": 47.3, "place": "release"},
		{"id": 4, "cm": 36.6, "place": "release"},
		{"id": 0, "cm": 7.7, "place": "bag"},
	]
	var path := open_fixture(rows)
	if path == "":
		check(false, "create disposable nine-species journal")
		return
	var digest := FileAccess.get_sha256(path)
	await mount(path, 9)
	check(lake.f.catalog.size() == 9 and lake.catch_view().size() == 4, "nine-species fixture")
	enter_play()
	tap(KEY_J)
	check(lake.screen == "book", "J opens the book")
	check(lake.fish_book.summary() == "9종 중 3종 발견     트로피 0마리", "nine-species totals")
	check(book_row_ids() == [1, 2, 3, 4, 5, 6, 7, 8, 9], "nine-species IDs on one page")
	var said: String = lake.fish_book.page_text()
	check(said.count("미발견") == 6 and said.contains("최고 47.3 cm") and said.contains("송어/연어") and not said.contains("중위도 메기"), "met fish by name and record, the others unnamed")
	check_page_chrome(0, 1)
	check_page_lines(9, rows, 0)
	tap(KEY_RIGHT)
	check(lake.fish_book.picked == 1 and lake.fish_book._name.text == "중위도 잉어" and lake.fish_book._record.text.contains("47.3 cm     2마리"), "right key picks the next fish")
	tap(KEY_RIGHT)
	check(lake.fish_book.picked == 2 and lake.fish_book._name.text == "미발견" and lake.fish_book._table.get_child_count() == 14
		and lake.fish_book._places.get_child_count() > 0, "a fish not met keeps its name but not its fishing notes")
	tap(KEY_DOWN)
	check(lake.fish_book.picked == 7, "down picks the one below")
	tap(KEY_DOWN)
	check(lake.fish_book.picked == 7, "and stops on the last row")
	tap(KEY_I)
	check(lake.screen == "book", "book ignores I")
	tap_mouse_center()
	check(lake.screen == "book", "a click on the page does not close it")
	tap(KEY_J)
	check(lake.screen == "play", "J closes the book again")
	tap(KEY_I)
	check_bag(rows, 0, 1)
	check(FileAccess.get_sha256(path) == digest, "viewing nine-species journal leaves it untouched")
	tap_mouse_center()
	check(lake.screen == "bag", "a click on the page does not close it")
	tap(KEY_I)
	check(lake.screen == "play", "I closes the bag again")
	# Opening the bag must leave the pictures it asks for in the queue.
	var watch := Watched.new()
	var before = lake.fish_book.portraits
	lake.fish_book.portraits = watch
	tap(KEY_I)
	check(lake.screen == "bag" and watch.dropped == 0, "the closed book leaves the bag's pictures alone")
	lake.fish_book.portraits = before
	watch.free()
	tap(KEY_I)
	lake.free()
	lake = null

func test_twenty_species() -> void:
	var rows := rows_20()
	var path := open_fixture(rows)
	if path == "":
		check(false, "create disposable twenty-species journal")
		return
	var digest := FileAccess.get_sha256(path)
	await mount(path, 20)
	check(lake.f.catalog.size() == 20 and lake.catch_view().size() == 8, "twenty-species fixture")
	enter_play()
	tap(KEY_J)
	check(lake.fish_book.summary() == expected_book_status(rows) and lake.fish_book.summary().contains("20종 중 7종 발견"), "twenty-species totals and trophy span pages")
	check_page_chrome(0, 2)
	check_page_lines(20, rows, 0)
	tap(KEY_PAGEUP)
	check_page_chrome(0, 2)
	tap(KEY_PAGEDOWN)
	check_page_chrome(1, 2)
	check_page_lines(20, rows, 1)
	tap(KEY_PAGEDOWN)
	check_page_chrome(1, 2)
	tap(KEY_LEFT)
	check_page_chrome(0, 2)
	check(lake.fish_book.picked == 14, "left from the first fish goes to the last of the page before")
	tap(KEY_D)
	check(lake.fish_book.picked == 15 and lake.fish_book.page == 1, "D goes on to the next page")
	tap(KEY_PAGEUP, true)
	check(lake.fish_book.page == 1, "Ctrl+PageUp does not page")
	await process_frame
	await process_frame
	click(lake.fish_book._previous)
	check_page_chrome(0, 2)
	click(lake.fish_book._next)
	check_page_chrome(1, 2)
	click(lake.fish_book._filters[&"met"])
	check(book_row_ids() == [1, 2, 3, 5, 10, 11, 20] and lake.fish_book.pages() == 1, "only the fish met")
	click(lake.fish_book._filters[&"unmet"])
	check(book_row_ids().size() == 13 and not lake.fish_book._visit.visible, "only the fish not met")
	click(lake.fish_book._filters[&"here"])
	check(book_row_ids().all(func(id): return lake.fish_book.lives_here(id - 1)), "only the fish of this water")
	click(lake.fish_book.find_child("Back", true, false))
	check(lake.screen == "play", "the button closes the book")
	tap(KEY_J)
	check(lake.fish_book.page == 0 and lake.fish_book.picked == 0 and lake.fish_book.filter == &"all", "reopening starts from the first page")
	tap(KEY_ENTER)
	check(lake.screen == "play", "Enter closes the book")
	# Old journal fixtures alone do not grant saleable fish. Seed independent
	# newly admitted test catches for the existing card navigation assertions.
	check(lake.f.purse.keepnet.is_empty(),"old history not imported to the keepnet")
	var fresh:={"navigation-fixture":[]}
	lake.f.purse.begin(fresh)
	lake.f.purse.bait["minnow"]=lake.f.purse.BUCKET
	for rec:Dictionary in lake.catch_view():
		if rec.place=="bag": fresh["navigation-fixture"].append(rec.duplicate())
	check(lake.f.purse.settle(fresh,lake.f.catalog).saved,"fresh inventory fixture")
	navigation_inventory=true
	tap(KEY_I)
	check_bag(rows, 0, 1)
	tap(KEY_RIGHT)
	check_bag(rows, 0, 1)
	check(FileAccess.get_sha256(path) == digest, "paging twenty-species journal leaves it untouched")
	await process_frame
	await process_frame
	var bag = lake.bag_page
	click(bag._grid.get_child(2))
	check(bag.picked == 2 and bag._sheet.title.text == lake.f.catalog[int(bag._kept[2].id)].name, "a click on a card shows that fish large")
	tap(KEY_LEFT)
	check(bag.picked == 1 and bag._sheet.note.text == "2 / %d" % bag._kept.size(), "the arrows step through the fish")
	click(lake.bag_page.find_child("Back", true, false))
	check(lake.screen == "play", "the button closes the bag")
	lake.free()
	lake = null

func test_fifty_species() -> void:
	var rows := rows_50()
	var path := open_fixture(rows)
	if path == "":
		check(false, "create disposable fifty-species journal")
		return
	var digest := FileAccess.get_sha256(path)
	await mount(path, 50)
	check(lake.f.catalog.size() == 50 and lake.catch_view().size() == 11, "fifty-species fixture")
	enter_play()
	tap(KEY_J)
	check(lake.fish_book.summary().contains("50종 중 10종 발견"), "fifty-species totals and trophy")
	var seen_ids: Array[int] = []
	for page in 4:
		check_page_chrome(page, 4)
		check_page_lines(50, rows, page)
		seen_ids.append_array(book_row_ids())
		tap(KEY_PAGEDOWN)
	check(seen_ids == Array(range(1, 51), TYPE_INT, &"", null), "all fifty IDs appear once across four pages")
	tap(KEY_ENTER)
	check(lake.screen == "play", "Enter returns from 50-species notebook")
	tap(KEY_I)
	check_bag(rows, 0, 1)
	check(FileAccess.get_sha256(path) == digest, "paging fifty-species journal leaves it untouched")
	tap(KEY_ESCAPE)
	check(lake.screen == "play", "Esc returns from the bag")
	lake.free()
	lake = null

## Every fish's page, met and not, fits the board and the board the screen.
func test_every_page() -> void:
	var catalog: Array = JSON.parse_string(FileAccess.get_file_as_string("res://catalog.json"))
	var rows: Array = []
	for i in catalog.size():
		rows.append({"id": i, "cm": float(catalog[i].nominal_cm), "place": "tank" if i % 9 == 0 else "bag"})
	var path := open_fixture(rows)
	await mount(path)
	enter_play()
	tap(KEY_J)
	var shown = lake.fish_book
	root.size = Vector2i(1280, 720)
	await process_frame
	await process_frame
	# The five filter buttons and the first row of cells share the same columns.
	var filters: Array = []
	for id: StringName in [&"all", &"here", &"met", &"unmet", &"tank"]:
		filters.append(shown._filters.get(id))
	check(filters.all(func(b): return b != null), "five filters including the aquarium")
	var row: Array = shown._grid.get_children().slice(0, 5)
	check(filters.size() == 5 and row.size() == 5, "five columns of filters and cells")
	var lined := true
	for i in 5:
		var a: Rect2 = filters[i].get_global_rect()
		var b: Rect2 = row[i].get_global_rect()
		lined = lined and absf(a.position.x - b.position.x) <= 1.0 and absf(a.end.x - b.end.x) <= 1.0
	check(lined, "filter buttons and first-row cells share left and right edges")
	var back: Button = shown.find_child("Back", true, false)
	check(back.get_global_rect().end.x <= shown.get_global_rect().end.x and absf(back.get_global_rect().end.x - shown._sheet.get_global_rect().end.x) <= 40.0 and back.get_global_rect().end.y < row[4].get_global_rect().position.y,
		"the close button is at the page's upper right")
	click(shown._filters[&"tank"])
	check(shown.filter == &"tank" and shown._rows == Array(range(0, catalog.size(), 9), TYPE_INT, &"", null),
		"the aquarium filter keeps only fish kept in a tank")
	# With nothing to show, the last filter's fish go and a line says why.
	var kept: Dictionary = shown._in_tank.duplicate()
	shown._in_tank.clear()
	click(shown._filters[&"all"])
	check(shown._grid.get_child_count() == 15, "all fish again")
	click(shown._filters[&"tank"])
	check(shown._rows.is_empty() and shown._grid.get_child_count() == 0 and shown._empty.visible
		and not shown._empty.text.is_empty() and shown._page_text.text == "1 / 1" and shown._next.disabled, "an empty filter clears the page")
	shown._in_tank = kept
	shown.show_filter(&"all")
	var tallest := 0.0
	var clipped := ""
	var places_wrapped := true
	var long_place := false
	for i in catalog.size():
		shown._pick(i)
		await process_frame
		await process_frame
		var board: Rect2 = shown.find_child("Page", true, false).get_parent().get_parent().get_global_rect()
		tallest = maxf(tallest, board.size.y)
		if shown._name.get_minimum_size().x > shown._name.size.x + 0.5:
			clipped = str(catalog[i].name)
		for node in shown._places.find_children("*", "Label", true, false):
			var title := node as Label
			if title == null: continue
			places_wrapped = places_wrapped and not title.clip_text and title.autowrap_mode != TextServer.AUTOWRAP_OFF and title.get_visible_line_count() == title.get_line_count()
			if title.text == "솔바람항 방파제":
				long_place = true
				places_wrapped = places_wrapped and (title.get_line_count() >= 2 or title.size.x > 90.0)
	check(tallest <= 720.0, "the tallest page fits the screen: %.0f" % tallest)
	check(clipped.is_empty(), "every name fits its page: " + clipped)
	check(places_wrapped and long_place, "every place name wraps inside its cell and is read whole: wrapped=%s long=%s" % [places_wrapped, long_place])
	# To the aquarium and back to the same page.
	shown._pick(9)
	check(shown._visit.visible, "a fish in the aquarium can be visited")
	shown._visit.pressed.emit()
	check(lake.screen == "tank" and lake.aquarium.mode == &"fish" and int(lake.aquarium._entry(lake.aquarium._picked).rec.id) == 9, "its card opens in its tank")
	var key: String = lake.aquarium._picked
	lake.aquarium._card.book_requested.emit()
	check(lake.screen == "book" and shown.picked == 9 and shown.page == 0, "the card opens the book on that fish")
	tap(KEY_ESCAPE)
	check(lake.screen == "tank" and lake.aquarium._picked == key and lake.aquarium._card.visible, "and the book closes on the same fish")
	lake.free()
	lake = null


func click(button: Control) -> void:
	var at := button.get_global_rect().get_center()
	root.push_input(mouse_event(true, at), true)
	root.push_input(mouse_event(false, at), true)

func run() -> void:
	if DisplayServer.get_name() != "headless":
		quit(2)
		return
	await test_nine_species()
	await test_twenty_species()
	await test_fifty_species()
	await test_every_page()
	for item in cleanup_dirs:
		if FileAccess.file_exists(item):
			check(DirAccess.remove_absolute(item) == OK, "remove trial file")
		elif DirAccess.dir_exists_absolute(item):
			check(DirAccess.remove_absolute(item) == OK, "remove trial directory")
	if checks < 100:
		failures += 1
		printerr("BOOK_PAGES_FAIL: incomplete exercise")
	print("Book pages: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
