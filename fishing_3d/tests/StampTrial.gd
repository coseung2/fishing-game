extends SceneTree
## CI: (?m)^STAMP_TRIAL: [1-9]\d* checks, 0 failures$
## The auction hall's stamps beside the save (MarketStamps): the first day
## and longest length weighed for each kind, one file with its own backup,
## and the book and page slots that show them. Saves are disposable.

const FishMarket := preload("res://scripts/shop/FishMarket.gd")
const MarketStamps := preload("res://scripts/shop/MarketStamps.gd")
const Purse := preload("res://scripts/shop/Purse.gd")
const LAKE := preload("res://Lake.tscn")
const DAYS := 420
const FROM := 20800

var checks := 0
var failures := 0
var here := ""
var catalog: Array
var g


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("STAMP_FAIL: ", what)


func write(at: String, text: String) -> void:
	var file := FileAccess.open(at, FileAccess.WRITE)
	if file != null:
		file.store_string(text)
		file.close()


func same(at: MarketStamps, id: String, day: int, cm: float) -> bool:
	var one: Dictionary = at.stamp(id)
	return not one.is_empty() and int(one.day) == day and is_equal_approx(float(one.cm), cm)


func fish(want: Dictionary, cm: float, tag: int) -> Dictionary:
	return {"id": want.row, "cm": cm, "grams": 100, "place": "bag", "appearance_seed": tag}


func size_for(want: Dictionary) -> float:
	return maxf(float(catalog[want.row].nominal_cm), maxf(want.min_cm, want.over + 1.0))


func run() -> void:
	catalog = JSON.parse_string(FileAccess.get_file_as_string("res://catalog.json"))
	here = "user://stamp-trial-" + Crypto.new().generate_random_bytes(8).hex_encode()
	DirAccess.make_dir_absolute(here)
	book()
	weighing()
	legacy()
	await pages()
	for file in DirAccess.get_files_at(here):
		DirAccess.remove_absolute(here.path_join(file))
	var ui_dir := here.path_join("ui")
	if DirAccess.dir_exists_absolute(ui_dir):
		for file in DirAccess.get_files_at(ui_dir): DirAccess.remove_absolute(ui_dir.path_join(file))
		DirAccess.remove_absolute(ui_dir)
	DirAccess.remove_absolute(here)
	print("STAMP_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


## The first stamp, a longer fish, then a shorter one; and the file.
func book() -> void:
	var at := here.path_join("journal.json")
	var stamps_path := MarketStamps.path_for(at)
	check(stamps_path == here.path_join("journal.market-stamps-v1.json"), "the stamp book lies beside the save")
	var day := FROM + 12
	var st := MarketStamps.new(stamps_path)
	check(not st.locked and st.stamped.is_empty() and not FileAccess.file_exists(stamps_path), "a new stamp book starts empty without a file")
	check(st.total(catalog) == 53, "the board can call 53 kinds: %d" % st.total(catalog))
	check(st.record(day, [{"species": "jopibollak", "cm": 24.4}]), "the first weighing writes a stamp")
	check(FileAccess.file_exists(stamps_path) and same(st, "jopibollak", day, 24.4), "with its first day and length: %s" % st.stamp("jopibollak"))
	check(st.count(catalog) == 1, "one kind stamped")
	check(st.record(day + 3, [{"species": "jopibollak", "cm": 31.2}]), "a longer fish rewrites the stamp")
	check(same(st, "jopibollak", day, 31.2), "keeping the first day and the longer length: %s" % st.stamp("jopibollak"))
	check(FileAccess.file_exists(stamps_path + ".bak"), "the earlier stamp book is kept as its backup")
	var kept_text := FileAccess.get_file_as_string(stamps_path)
	var kept_file := FileAccess.get_sha256(stamps_path)
	check(st.record(day + 4, [{"species": "jopibollak", "cm": 20.0}]), "a smaller fish is no change")
	check(same(st, "jopibollak", day, 31.2) and FileAccess.get_sha256(stamps_path) == kept_file and FileAccess.get_file_as_string(stamps_path) == kept_text, "and the stamp and file stay as they were")
	check(st.record(day + 5, [{"species": "jopibollak", "cm": 25.0}, {"species": "jopibollak", "cm": 33.0}, {"species": "gamseongdom", "cm": 27.1}]), "a day of weighing stamps what is new and longer")
	check(same(st, "jopibollak", day, 33.0) and same(st, "gamseongdom", day + 5, 27.1), "the largest of the day and another kind: %s %s" % [st.stamp("jopibollak"), st.stamp("gamseongdom")])
	check(st.count(catalog) == 2, "two kinds stamped")
	check(MarketStamps.date_words(day).contains("월") and MarketStamps.date_words(day).contains("일"), "a stamp date is written as month and day")
	# A hurt original is read from the backup beside it and put back.
	var bak := MarketStamps._read(stamps_path + ".bak")
	check(not bak.is_empty(), "the backup holds the earlier stamp book")
	write(stamps_path, "{not a stamp book")
	var restored := MarketStamps.new(stamps_path)
	check(not restored.locked and FileAccess.get_file_as_string(stamps_path) == FileAccess.get_file_as_string(stamps_path + ".bak"), "a hurt stamp book is read from its backup and put back")
	check(same(restored, "jopibollak", day, 31.2), "and keeps what the backup held: %s" % restored.stamp("jopibollak"))
	# Both hurt: locked, left alone, and nothing new recorded.
	var bad := "{not a stamp book"
	write(stamps_path, bad)
	write(stamps_path + ".bak", bad)
	var hurt := MarketStamps.new(stamps_path)
	check(hurt.locked and hurt.stamped.is_empty() and not hurt.record(day + 9, [{"species": "gamseongdom", "cm": 50.0}]), "both hurt locks the stamp book")
	check(FileAccess.get_file_as_string(stamps_path) == bad and FileAccess.get_file_as_string(stamps_path + ".bak") == bad, "and leaves both files alone")
	# A missing original with a good backup is put back too.
	var missing_path := here.path_join("missing.market-stamps-v1.json")
	var good := '{"version":1,"stamps":{"daegu":{"day":%d,"cm":41.0}}}' % day
	write(missing_path + ".bak", good)
	var missing := MarketStamps.new(missing_path)
	check(not missing.locked and FileAccess.file_exists(missing_path) and FileAccess.get_file_as_string(missing_path) == good and same(missing, "daegu", day, 41.0), "a missing stamp book is put back from its backup")


## The scale writes the stamp with the weighing, and adds no points itself.
func weighing() -> void:
	var day := FROM
	for on in range(FROM, FROM + DAYS):
		if FishMarket.board(on, catalog).scarce[0].most == 3:
			day = on
			break
	var want: Dictionary = FishMarket.board(day, catalog).scarce[0]
	var cm := size_for(want)
	var records := {"extended": []}
	var purse := Purse.new(here.path_join("weigh.purse.json"))
	purse.begin(records)
	var hall := FishMarket.new(here.path_join("weigh.market-v1.json"), purse)
	var st := MarketStamps.new(MarketStamps.path_for(here.path_join("weigh.json")))
	hall.mind_day(day, purse, records)
	records.extended.append(fish(want, cm, 1))
	purse.settle(records, catalog)
	var had := purse.points
	var done: Dictionary = hall.weigh(day, records, catalog, purse, st)
	check(done.why == "" and done.count == 1 and done.points > 0, "the scale weighs the fish: %s" % done)
	check(same(st, str(want.species), day, cm), "and its stamp carries the same day and length: %s" % st.stamp(str(want.species)))
	check(purse.points == had + int(done.points), "the stamp adds no points of its own")


## A save from before stamps starts empty and keeps its old day book readable.
func legacy() -> void:
	var save := here.path_join("legacy.json")
	var book_path := FishMarket.path_for(save)
	var stamps_path := MarketStamps.path_for(save)
	var old_book := '{"version":1,"day":%d,"from":{"extended":0},"weighed":[{"mark":"aaaaaaaa","species":"jopibollak"}]}' % (FROM + 1)
	write(book_path, old_book)
	var hall := FishMarket.new(book_path)
	var st := MarketStamps.new(stamps_path)
	check(not hall.locked and hall._day.day == FROM + 1 and hall._day.weighed.size() == 1, "the old day book still reads")
	check(not st.locked and st.stamped.is_empty() and st.count(catalog) == 0 and not FileAccess.file_exists(stamps_path), "an old save starts with no stamps and writes nothing")


## Both pages: the count over the list, one stamped kind and its empty slots.
func pages() -> void:
	var save := here.path_join("ui").path_join("journal.json")
	DirAccess.make_dir_recursive_absolute(save.get_base_dir())
	var today := FishMarket.today()
	var scarce: Dictionary = FishMarket.board(today, catalog).scarce[0]
	var seed := MarketStamps.new(MarketStamps.path_for(save))
	check(seed.record(today - 2, [{"species": scarce.species, "cm": 31.0}]), "a stamp already in the file")
	g = LAKE.instantiate()
	g.save_path = save
	g.aquarium_save_path = here.path_join("ui").path_join("decor.json")
	g._shop_profile_dir = here.path_join("ui")
	root.add_child(g)
	await process_frame
	g.set_physics_process(false)
	var book = g.fish_book
	book.open(scarce.row)
	await process_frame
	await process_frame
	check(book._stamps_mark.text == "위판장 1/53", "the book counts stamped kinds over the board's kinds: %s" % book._stamps_mark.text)
	check(not book._stamp.stamp().is_empty() and int(book._stamp.stamp().day) == today - 2 and is_equal_approx(float(book._stamp.stamp().cm), 31.0), "a weighed kind carries its stamp on its page: %s" % book._stamp.stamp())
	var other := -1
	for i in catalog.size():
		if str(catalog[i].get("species_id", "")) != str(scarce.species):
			other = i
			break
	book.open(other)
	await process_frame
	check(book._stamp.stamp().is_empty(), "a kind never weighed has an empty stamp place")
	var page = g.market_page
	page.open()
	await process_frame
	await process_frame
	check(page._row_stamps.size() == 3, "the page keeps a stamp place on each of the three lines")
	check(page._row_stamps.get(str(scarce.species), null) != null and not page._row_stamps[str(scarce.species)].stamp().is_empty(), "the weighed kind's line shows its stamp")
	var empty_slots := 0
	for species: String in page._row_stamps:
		if page._row_stamps[species].stamp().is_empty(): empty_slots += 1
	check(empty_slots == 2, "the other two wait as empty stamp places: %d" % empty_slots)
	page.close()
	g.queue_free()
	await process_frame
