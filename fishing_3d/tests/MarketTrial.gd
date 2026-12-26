extends SceneTree
## CI: (?m)^MARKET_TRIAL: [1-9]\d* checks, 0 failures$
## The auction hall at Solbaram harbour (FishMarket, ui/MarketPage.gd): the
## board says the same all day and something else the next, what came in plenty
## bites better there and nowhere else, only today's kept fish are weighed, once
## each and no more than the board takes, points and book never disagree when a
## file cannot be written or read, and the page opens before the board alone.
## Saves live in a folder of their own, removed at the end.

const FishMarket := preload("res://scripts/shop/FishMarket.gd")
const Purse := preload("res://scripts/shop/Purse.gd")
const MapCatalog := preload("res://maps/MapCatalog.gd")
const BiteModel := preload("res://scripts/fishing/BiteModel.gd")
const MarketBell := preload("res://scripts/audio/MarketBell.gd")
const Outward := preload("res://tests/OutwardMeshTrial.gd")
const DAYS := 420
const FROM := 20800
const FOREIGN := ["cypress_bayou", "fuji_lake", "amazon_blackwater", "casimbu_riffle"]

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
		printerr("MARKET_FAIL: ", what)


func run() -> void:
	catalog = JSON.parse_string(FileAccess.get_file_as_string("res://catalog.json"))
	here = "user://market-trial-" + Crypto.new().generate_random_bytes(8).hex_encode()
	DirAccess.make_dir_absolute(here)
	boards()
	bites()
	book()
	late()
	broken()
	await harbour()
	for file in DirAccess.get_files_at(here): DirAccess.remove_absolute(here.path_join(file))
	DirAccess.remove_absolute(here)
	print("MARKET_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


# --- What the board says ------------------------------------------------------------

func boards() -> void:
	var local: Array = MapCatalog.find(FishMarket.PLACE).species
	for id: String in FishMarket.KNOWN:
		var row: int = catalog.find_custom(func(one: Dictionary) -> bool: return one.species_id == id)
		check(row >= 0 and not catalog[row].has("conservation"), id + " is in the catalogue and not protected")
		check(MapCatalog.PLACES.any(func(place: Dictionary) -> bool:
			return place.id not in FOREIGN and row < place.species.size() and place.species[row] > 0), id + " bites somewhere in Korea")
	var same := 0
	var sized := 0
	var off := PackedStringArray()
	var seen := {}
	for day in range(FROM, FROM + DAYS):
		var says: Dictionary = FishMarket.board(day, catalog)
		if JSON.stringify(says) != JSON.stringify(FishMarket.board(day, catalog)): off.append("%d twice" % day)
		if JSON.stringify(says) == JSON.stringify(FishMarket.board(day - 1, catalog)): same += 1
		var rows: Array = says.scarce.map(func(one: Dictionary) -> int: return one.row)
		if rows.size() != 3 or rows[0] == rows[1] or rows[1] == rows[2] or rows[0] == rows[2]: off.append("%d kinds" % day)
		if not says.scarce[0].here or local[rows[0]] <= 0: off.append("%d nothing from here" % day)
		if says.scarce[1].here or rows[1] < local.size() and local[rows[1]] > 0: off.append("%d nothing from elsewhere" % day)
		var month: int = Time.get_date_dict_from_unix_time(day * 86400).month
		for one: Dictionary in says.scarce:
			seen[one.species] = true
			if one.times < 2.0 or one.times > 4.0 or one.most < 1 or one.most > 3: off.append("%d %s" % [day, one])
			if month in FishMarket.CLOSED.get(one.species, []): off.append("%d %s out of season" % [day, one.species])
			if one.over != FishMarket.TOO_SMALL.get(one.species, 0) or one.min_cm > 0 and one.min_cm <= one.over: off.append("%d size %s" % [day, one])
			sized += int(one.min_cm > 0)
			# A size asked for has to be one that is caught.
			if one.min_cm > float(catalog[one.row].nominal_cm) * 1.2: off.append("%d too long %s" % [day, one])
		if says.plenty.size() < 2 or says.plenty.size() > 3: off.append("%d plenty" % day)
		for row: int in says.plenty:
			if row in rows or local[row] <= 0: off.append("%d plenty %d" % [day, row])
	check(off.is_empty(), "every day's board is in order: %s" % [off.slice(0, 6)])
	check(same == 0, "the next day it says something else: %d alike" % same)
	check(sized > DAYS / 4 and sized < DAYS * 3 / 4, "a size is asked for on some days: %d of %d" % [sized, DAYS])
	check(seen.size() > FishMarket.KNOWN.size() * .9, "nearly every kind has its day: %d of %d" % [seen.size(), FishMarket.KNOWN.size()])
	check(FishMarket.gain({"nominal_cm": 30.0, "value": 20}, 30.0, 3.0) == 40, "at three times its worth it adds two")
	check(FishMarket.gain({"nominal_cm": 30.0, "value": 20}, 30.0, .7) == 0, "and nothing had is ever taken back")
	var clip := MarketBell.clip()
	check(clip != null and clip.data.size() > 20000 and clip.get_length() < 1.5, "the bell is made")


## What came in plenty bites better off the breakwater, and the draw still
## costs the dice one throw.
func bites() -> void:
	var local: Array = MapCatalog.find(FishMarket.PLACE).species
	var says: Dictionary = FishMarket.board(FROM, catalog)
	var now: Array = FishMarket.odds_here(FishMarket.PLACE, local, FROM, catalog)
	var ok := now.size() == local.size()
	for i in local.size():
		var by: float = FishMarket.PLENTY if i in says.plenty else FishMarket.SCARCE if says.scarce.any(func(one: Dictionary) -> bool: return one.here and one.row == i) else 1.0
		ok = ok and is_equal_approx(now[i], local[i] * by) and (local[i] == 0) == (now[i] == 0.0)
	check(ok, "plenty bites more, the scarce less, and none is shut out")
	check(MapCatalog.PLACES.all(func(place: Dictionary) -> bool:
		return place.id == FishMarket.PLACE or is_same(FishMarket.odds_here(place.id, place.species, FROM, catalog), place.species)), "no other place is touched")
	var after := []
	for weights: Array in [local, now]:
		seed(99)
		BiteModel.pool(BiteModel.odds(catalog, weights, "worm")).pick_random()
		after.append(randi())
	check(after[0] == after[1], "a draw takes the dice no further than before")


# --- The book of the day ---------------------------------------------------------------

func fish(want: Dictionary, cm: float, tag: int, place := "bag") -> Dictionary:
	return {"id": want.row, "cm": cm, "grams": 100, "place": place, "appearance_seed": tag}


## Keeps a fish as the game does: the book first, then the record, then its worth.
func keep(hall: FishMarket, purse: Purse, day: int, records: Dictionary, rec: Dictionary) -> void:
	purse.ready_for_catch()
	hall.mind_day(day, purse, records)
	records.extended.append(rec)
	purse.settle(records, catalog)


func size_for(want: Dictionary) -> float:
	return maxf(float(catalog[want.row].nominal_cm), maxf(want.min_cm, want.over + 1.0))


## A day whose first kind is taken three times over, to have something to count.
func big_day() -> int:
	for day in range(FROM, FROM + DAYS):
		if FishMarket.board(day, catalog).scarce[0].most == 3: return day
	return FROM


func book() -> void:
	var at := here.path_join("book.market-v1.json")
	check(FishMarket.path_for("user://a/journal.json") == "user://a/journal.market-v1.json", "the book lies beside the save")
	var purse := Purse.new(here.path_join("book.purse.json"))
	var day := big_day()
	var want: Dictionary = FishMarket.board(day, catalog).scarce[0]
	var cm := size_for(want)
	var records := {"extended": [fish(want, cm, 1), fish(want, cm, 2)]}
	purse.begin(records)
	var hall := FishMarket.new(at, purse)
	check(hall.lines(day, records, catalog, purse)[0].ready.is_empty() and hall.weigh(day, records, catalog, purse).count == 0, "fish from before today are not weighed")
	check(not FileAccess.file_exists(at), "nor is a book begun for them")
	keep(hall, purse, day, records, fish(want, cm, 3))
	check(FileAccess.file_exists(at), "the first fish of the day begins it")
	keep(hall, purse, day, records, fish(want, cm, 4, "tank"))
	keep(hall, purse, day, records, fish(want, cm, 5, "release"))
	keep(hall, purse, day, records, fish(want, float(catalog[want.row].nominal_cm) * .3, 6))
	var line: Dictionary = hall.lines(day, records, catalog, purse)[0]
	check(line.ready.size() == (1 if want.min_cm > 0 or want.over > 0 else 2), "only what is in the bag, and long enough: %s" % line)
	records.extended.pop_back()
	var had := purse.points
	var done: Dictionary = hall.weigh(day, records, catalog, purse)
	var each := FishMarket.gain(catalog[want.row], cm, want.times)
	check(done == {"count": 1, "points": each, "why": ""} and purse.points == had + each and each > 0, "it adds what is over its worth: %s" % done)
	check(records.extended.size() == 5, "and takes nothing out of the records")
	check(hall.weigh(day, records, catalog, purse).count == 0 and purse.points == had + each, "a fish is weighed once")
	hall = FishMarket.new(at, purse)
	check(hall.weigh(day, records, catalog, purse).count == 0, "after a restart too")
	for n in 4: keep(hall, purse, day, records, fish(want, cm + n * .1, 20 + n))
	line = hall.lines(day, records, catalog, purse)[0]
	check(line.done == 1 and line.ready.size() == 2 and is_equal_approx(line.ready[0].cm, cm + .3), "no more than the board takes, the longest first: %s" % line)
	check(hall.weigh(day, records, catalog, purse).count == 2 and hall.weigh(day, records, catalog, purse).count == 0, "and then it is full")

	# The next day, and a clock turned back and forth.
	check(hall.lines(day + 1, records, catalog, purse).all(func(one: Dictionary) -> bool: return one.ready.is_empty() and one.done == 0), "yesterday's fish are not today's")
	var other: Dictionary = FishMarket.board(day + 1, catalog).scarce[0]
	keep(hall, purse, day + 1, records, fish(other, size_for(other), 40))
	check(hall.lines(day + 1, records, catalog, purse)[0].ready.size() == 1, "today's are")
	check(hall.lines(day, records, catalog, purse)[0].ready.is_empty(), "turning the clock back brings none")
	keep(hall, purse, day, records, fish(want, cm, 41))
	check(hall.lines(day, records, catalog, purse)[0].ready.size() == 1, "nor does catching one on the day gone back to, but that one: %s" % hall.lines(day, records, catalog, purse)[0])
	# Fish too short for the law.
	for id: String in FishMarket.TOO_SMALL:
		var limit := float(FishMarket.TOO_SMALL[id])
		check(not FishMarket.fits({"min_cm": 0, "over": limit}, limit) and FishMarket.fits({"min_cm": 0, "over": limit}, limit + .1), "%s of %d cm goes back" % [id, limit])
	var seen := 0
	for on in range(FROM, FROM + DAYS):
		var says: Array = FishMarket.board(on, catalog).scarce
		var at_line: int = says.find_custom(func(one: Dictionary) -> bool: return one.over > 0)
		if at_line < 0: continue
		var small: Dictionary = says[at_line]
		purse = Purse.new()
		hall = FishMarket.new()
		records = {"extended": []}
		purse.begin(records)
		keep(hall, purse, on, records, fish(small, small.over, 1))
		line = hall.lines(on, records, catalog, purse)[at_line]
		var points := purse.points
		if line.small == 1 and line.ready.is_empty() and hall.weigh(on, records, catalog, purse).count == 0 and purse.points == points and points > 0: seen += 1
		else: check(false, "day %d: %s" % [on, line])
	check(seen > 10, "the desk turns away what is too short, and leaves its first points be: %d days" % seen)


## A fish kept before today whose worth was only settled after the day began
## is still yesterday's; one put in the bag today is still weighed.
func late() -> void:
	var day := big_day()
	var want: Dictionary = FishMarket.board(day, catalog).scarce[0]
	var cm := size_for(want)
	var records := {"extended": [fish(want, cm - .2, 70)]}
	var purse := Purse.new(here.path_join("late.purse.json"))
	purse.begin(records)
	var old := fish(want, cm, 71)
	records.extended.append(old)
	var hall := FishMarket.new(here.path_join("late.market-v1.json"), purse)
	hall.mind_day(day, purse, records)
	purse.settle(records, catalog)
	check(hall.lines(day, records, catalog, purse)[0].ready.is_empty(), "an old fish settled after the day began is not today's")
	var now := fish(want, cm + .2, 72)
	records.extended.append(now)
	purse.settle(records, catalog)
	var line: Dictionary = hall.lines(day, records, catalog, purse)[0]
	var mark: String = Purse._marks(records.extended)[records.extended.size() - 1]
	check(line.ready.size() == 1 and line.ready[0].mark == mark, "but one kept today still is: %s" % line)


## A disk that will not take it, a game cut off in between, and a book that
## cannot be read.
func broken() -> void:
	var day := big_day()
	var want: Dictionary = FishMarket.board(day, catalog).scarce[0]
	var cm := size_for(want)
	var records := {"extended": []}
	var purse := Purse.new(here.path_join("broken.purse.json"))
	purse.begin(records)
	var at := here.path_join("broken.market-v1.json")
	var hall := FishMarket.new(at, purse)
	keep(hall, purse, day, records, fish(want, cm, 1))
	var had := purse.points
	var start := FishMarket._read(at)
	# The book cannot be written.
	hall.path = here.path_join("away/book.json")
	hall._digest = ""
	check(hall.weigh(day, records, catalog, purse).why == FishMarket.UNSAVED and purse.points == had, "no book, no points")
	hall = FishMarket.new(at, purse)
	# The purse cannot.
	var home := purse.path
	purse.path = here.path_join("away/purse.json")
	check(hall.weigh(day, records, catalog, purse).why == FishMarket.UNSAVED and purse.points == had, "no purse, no points")
	purse.path = home
	check(FishMarket._read(at) == start and hall.lines(day, records, catalog, purse)[0].ready.size() == 1, "and the book is as it was")
	# Cut off after the book, before the purse.
	var mark: String = hall.lines(day, records, catalog, purse)[0].ready[0].mark
	var cut: Dictionary = hall._day.duplicate(true)
	cut.weighed.append({"mark": mark, "species": want.species})
	cut.open = {"purse": FileAccess.get_sha256(home), "count": 1}
	check(hall._write(cut), "a book left open")
	hall = FishMarket.new(at, purse)
	check(hall.lines(day, records, catalog, purse)[0].done == 0 and hall.lines(day, records, catalog, purse)[0].ready.size() == 1, "points that never came: the fish was not weighed")
	# Cut off after the purse.
	check(hall._write(cut) and purse.earn(7), "the points came")
	hall = FishMarket.new(at, purse)
	check(hall.lines(day, records, catalog, purse)[0].done == 1 and hall.lines(day, records, catalog, purse)[0].ready.is_empty(), "so it was")
	check(not FishMarket._read(at).has("open"), "and the book is closed again")
	# Two windows: the one that comes second reads what the first has written.
	keep(hall, purse, day, records, fish(want, cm, 2))
	var second := FishMarket.new(at, purse)
	check(hall.weigh(day, records, catalog, purse).count == 1, "one window weighs it")
	had = purse.points
	check(second.weigh(day, records, catalog, purse).why == FishMarket.UNSAVED and purse.points == had and second.weigh(day, records, catalog, purse).count == 0, "the other cannot again")
	# A hurt purse, a hurt book.
	purse.locked = true
	check(hall.weigh(day, records, catalog, purse).why != "", "nothing is weighed with a purse that cannot be read")
	purse.locked = false
	# One hurt original: read the backup beside it and put it back.
	var saved := FileAccess.get_file_as_string(at)
	check(DirAccess.copy_absolute(at, at + ".bak") == OK, "a good backup beside the book")
	var hurt := FileAccess.open(at, FileAccess.WRITE)
	hurt.store_string("{not a book")
	hurt.close()
	hall = FishMarket.new(at, purse)
	check(not hall.locked and FileAccess.get_file_as_string(at) == saved and hall._day == FishMarket._read(at), "a hurt book is read from its backup and put back")
	# Both hurt, so there is nothing left to read from.
	for bad: String in ["{not a book", "[]", '{"version":2,"day":1,"from":{},"weighed":[]}', '{"version":1,"day":-1,"from":{},"weighed":[]}', '{"version":1,"day":1,"from":{"a":1.5},"weighed":[]}',
			'{"version":1,"day":1,"from":{},"weighed":[{"mark":"a"}]}', '{"version":1,"day":1,"from":{},"weighed":[],"open":{"purse":"","count":3}}',
			'{"version":1,"day":1,"from":{},"weighed":[],"already":"a"}']:
		for hurt_path: String in [at, at + ".bak"]:
			var file := FileAccess.open(hurt_path, FileAccess.WRITE)
			file.store_string(bad)
			file.close()
		hall = FishMarket.new(at, purse)
		hall.mind_day(day, purse)
		check(hall.locked and hall.weigh(day, records, catalog, purse).why == FishMarket.UNREAD and purse.points == had \
			and FileAccess.get_file_as_string(at) == bad and FileAccess.get_file_as_string(at + ".bak") == bad, "left alone: " + bad)


# --- At the harbour --------------------------------------------------------------------

func press(code: Key, down := true) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	root.push_input(e, true)


func hold(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


## Puts a fish on the card and keeps it there.
func land(row: int, cm: float, place: String) -> void:
	g.f.cancel()
	g.menu("play")
	g.f.index = row
	g.f.hooked_cm = cm
	g.f._landed_entry = g.f._catch_entry(row, cm)
	g.landed(row, cm)
	g.landing._process(2.1)
	g.decide(place)


func stand(at: Vector3, facing: Vector3) -> void:
	g.p.position = at
	g.p.velocity = Vector3.ZERO
	g.p.rotation.y = atan2(at.x - facing.x, at.z - facing.z)
	g.p.eye.rotation.x = 0.0


func harbour() -> void:
	g = load("res://Lake.tscn").instantiate()
	g.save_path = here.path_join("journal.json")
	g.aquarium_save_path = here.path_join("decor.json")
	g._shop_profile_dir = here
	root.add_child(g)
	await process_frame
	g.set_physics_process(false)
	check(g.market != null and g.market.path == here.path_join("journal.market-v1.json"), "the game keeps the book beside its save")
	g.menu("play")
	g.pointer.mode = "drag"
	var page = g.market_page
	check(not page.offered(), "the reservoir has no such board")
	await process_frame
	check(page._warm_day == -1, "nor are the harbour's portraits prepared away from it")
	g.travel(FishMarket.PLACE)
	g.menu("play")
	g.pointer.mode = "drag"
	await process_frame
	check(page._warm_day == FishMarket.today(), "the harbour prepares today's portraits there")
	check(g.f.species_weights == FishMarket.odds_here(FishMarket.PLACE, MapCatalog.find(FishMarket.PLACE).species, FishMarket.today(), catalog), "the day's catch is about off the breakwater")
	for i in 6: await physics_frame
	check(not page.offered(), "nor can it be read from the breakwater")
	var stall: Node3D = g.w.get_node("MarketStall")
	meshes(stall)
	placement(g.w, stall)
	check(stall.day == FishMarket.today() and stall._writing != null, "the day is chalked up")

	# On foot: from the quay edge through the open bay to the board.
	var board: Vector3 = g.w.market_board.origin
	var before := Vector3(board.x, 0, board.z - 1.75)
	stand(Vector3(2.6, 1.35, 39.2), Vector3(11.0, 0, 40.8))
	hold(KEY_W, true)
	hold(KEY_SHIFT, true)
	var legs := [Vector3(11.0, 0, 39.2), before]
	for i in 900:
		var to: Vector3 = legs[0]
		if Vector2(g.p.position.x - to.x, g.p.position.z - to.z).length() < .35:
			legs.pop_front()
			if legs.is_empty(): break
			continue
		g.p.rotation.y = atan2(g.p.position.x - to.x, g.p.position.z - to.z)
		await physics_frame
		g.p.step(1.0 / 60.0, true)
	hold(KEY_W, false)
	hold(KEY_SHIFT, false)
	check(legs.is_empty(), "the board is reached on foot: at %s, still to go %s" % [g.p.position, legs])
	stand(g.p.position, board)
	for i in 12:
		await physics_frame
		g.p.step(1.0 / 60.0, true)
	check(g.p.is_on_floor() and page.offered(), "and read there: %s" % g.p.position)
	await process_frame
	check(page._key.visible and not page.visible, "with the key shown and nothing more")
	# Not through it, not with one's back to it, not from the side.
	var spot: Vector3 = g.p.position
	check(g.p.test_move(g.p.global_transform, Vector3(0, 0, 2.2)), "the board stands in the way")
	stand(spot, spot + Vector3(0, 0, -5))
	check(not page.offered(), "not with one's back to it")
	press(KEY_E)
	check(g.screen == "play", "and E does nothing then")
	press(KEY_E, false)
	stand(spot + Vector3(-3.0, 0, 0), board)
	g.p.move_and_slide()
	check(not page.offered(), "nor from beyond the pillar")
	stand(spot + Vector3(0, 0, -3.0), board)
	check(not page.offered(), "nor from across the hall")

	# Today's fish, by the page.
	var today := FishMarket.today()
	var wants: Array = FishMarket.board(today, catalog).scarce
	land(wants[0].row, size_for(wants[0]), "bag")
	land(wants[1].row, size_for(wants[1]), "tank")
	var had: int = g.f.purse.points
	var kept: int = g.records.size() + g.ext_records.size()
	g.menu("play")
	g.pointer.mode = "drag"
	stand(spot, board)
	for i in 3:
		await physics_frame
		g.p.step(1.0 / 60.0, true)
	press(KEY_E)
	press(KEY_E, false)
	check(g.screen == "market" and page.visible and page._list.get_child_count() == 3, "E opens the page")
	var waiting := true
	for picture: TextureRect in page._list.find_children("Picture", "TextureRect", true, false):
		var glow := picture.get_parent().get_node_or_null("Glow") as CanvasItem
		waiting = waiting and glow != null and glow.visible == (picture.texture != null)
	check(waiting, "a portrait not yet ready stays an empty slot without its glow")
	check(not page._weigh.disabled and page._rows[0].ready.size() == 1 and page._rows[1].ready.is_empty(), "with the one in the bag ready")
	var gain := FishMarket.gain(catalog[wants[0].row], size_for(wants[0]), wants[0].times)
	check(page._sum.text == "+%d점" % gain, "and what it adds: " + page._sum.text)
	check(page._row_stamps.size() == 3 and page._row_stamps.values().all(func(mark) -> bool: return mark.stamp().is_empty()), "before weighing, the three stamp places are empty")
	await process_frame
	await process_frame
	var rail: Vector3 = g.w.market_board * Vector3(0.0, -stall.SIZE.y * .5 - .03, .06)
	var on_rail: Vector2 = g.p.eye.unproject_position(rail)
	check(page._key.get_global_rect().get_center().distance_to(on_rail) < 3.0,
		"the E key sits on the board's lower rail: %s at %s" % [page._key.get_global_rect().get_center(), on_rail])
	var room: Rect2 = root.get_visible_rect()
	check(room.encloses(page._weigh.get_global_rect()) and room.encloses(page._list.get_global_rect()), "all on the screen: %s %s" % [page._weigh.get_global_rect(), page._list.get_global_rect()])
	press(KEY_ENTER)
	press(KEY_ENTER, false)
	check(g.f.purse.points == had + gain and page._weigh.disabled and page._said.text.contains("+%d점" % gain), "Enter weighs it: " + page._said.text)
	check(g.market_stamps != null and g.market_stamps.stamp(str(wants[0].species)).get("day", -1) == today \
		and is_equal_approx(float(g.market_stamps.stamp(str(wants[0].species)).get("cm", 0.0)), size_for(wants[0])), "and leaves its stamp in the book: %s" % g.market_stamps.stamp(str(wants[0].species)))
	check(page._row_stamps.get(str(wants[0].species), null) != null and not page._row_stamps[str(wants[0].species)].stamp().is_empty(), "with the stamp shown on its line")
	press(KEY_ENTER)
	press(KEY_ENTER, false)
	check(g.f.purse.points == had + gain and Purse.new(g.f.purse.path).points == had + gain, "once")
	check(g.records.size() + g.ext_records.size() == kept, "and it stays in the bag")
	# An angler's catch is not for sale, so nothing here may say so.
	var words := PackedStringArray([page.page_text(), page._said.text, page._plenty.text, page.note.text, page._weigh.text, page.heading.text, FileAccess.get_file_as_string("res://ui/MarketPage.gd"),
		FileAccess.get_file_as_string("res://maps/photoreal/MarketStall.gd"), FileAccess.get_file_as_string("res://scripts/shop/FishMarket.gd")])
	var none := RegEx.create_from_string("팔아|팔았|팔기|판매|경매|\\d원")
	check(none.search("\n".join(words)) == null, "no word of selling")
	press(KEY_ESCAPE)
	press(KEY_ESCAPE, false)
	check(g.screen == "play" and not page.visible, "Esc goes back to the hall")
	g.queue_free()
	await process_frame


## Where the stall stands in the rebuilt Solbaram auction hall: on the 1.30m
## apron under the roof (underside 4.61m), centred in the west open bay, clear
## of the hall pillars, street lamps, cart, washstand, dock net heaps and the
## rear piloti service equipment.
func placement(w, stall: Node3D) -> void:
	var r: float = w.ROOT_Z
	var board: Vector3 = w.market_board.origin
	var half: float = stall.SIZE.x * .5 + .04
	check(board.x - half > 9.25 and board.x + half < 12.95, "the board stands in the west bay between the front pillars")
	check(absf(board.z + .47 - (r + 7.27)) < .001 and board.z - 1.0 <= r + 8.0, "the board and its soles are on the apron")
	var fixtures: Array = []
	for x: float in [9.0, 13.2, 17.4, 21.6, 25.8]:
		for z: float in [r + 4.5, r + 10.3]: fixtures.append(["pillar", Rect2(x - .25, z - .25, .5, .5)])
	for x: float in [3.0, 15.0, 30.0]: fixtures.append(["street lamp", Rect2(x - .49, r + 7.32, .98, .56)])
	fixtures.append(["ice cart", Rect2(19.30, r + 3.56, 1.0, 1.18)])
	fixtures.append(["washstand", Rect2(22.02, r + 6.11, 1.32, 1.12)])
	fixtures.append(["post coil", Rect2(16.9, r + 4.0, 1.0, 1.1)])
	for x: float in [7.0, 12.4, 24.6, 32.8]: fixtures.append(["dock crates", Rect2(x - 1.9, r + 2.1, 3.8, 1.9)])
	fixtures.append(["net heap", Rect2(8.67, r + 2.2, 1.65, 1.25)])
	fixtures.append(["net heap", Rect2(13.15, r + 2.98, 1.9, 1.26)])
	fixtures.append(["net heap", Rect2(25.77, r + 1.68, 2.02, 1.28)])
	fixtures.append(["piloti bench", Rect2(10.67, r + 9.25, 1.66, 1.09)])
	fixtures.append(["piloti tank", Rect2(22.49, r + 9.25, 1.62, 1.09)])
	var hit := 0
	var boards := 0
	for one in stall.get_children():
		if not one is MeshInstance3D: continue
		boards += 1
		var bb: AABB = one.global_transform * one.get_aabb()
		var foot := Rect2(bb.position.x, bb.position.z, bb.size.x, bb.size.z)
		for item: Array in fixtures:
			if foot.intersects(item[1]): hit += 1
		check(bb.position.y >= 1.294 and bb.end.y <= 4.625, "part %d fits between apron and hall roof: y %.3f..%.3f" % [boards, bb.position.y, bb.end.y])
	check(hit == 0 and boards > 25, "the stall clears the hall and dock fixtures: %d overlaps, %d parts" % [hit, boards])


## The stall's own meshes show their outside.
func meshes(stall: Node3D) -> void:
	var count := 0
	for one in stall.get_children():
		if not one is MeshInstance3D: continue
		count += 1
		var tool := MeshDataTool.new()
		tool.create_from_surface(one.mesh, 0)
		var against := 0
		for f in tool.get_face_count():
			var face := tool.get_face_normal(f)
			for k in 3:
				if face.length() > .5 and face.dot(tool.get_vertex_normal(tool.get_face_vertex(f, k))) < -.05: against += 1
		check(against == 0, "part %d is lit from the side it shows: %d of %d against" % [count, against, tool.get_face_count() * 3])
		# The shades' linings are seen from within and the book's leaves are sheets.
		if not one.has_meta(&"open"): check(Outward.held(one.mesh) > 0.0, "part %d faces out: %f" % [count, Outward.held(one.mesh)])
	check(count > 25, "the stall is built: %d parts" % count)
	check(stall.find_children("*", "MeshInstance3D", true, false).all(func(one: MeshInstance3D) -> bool: return one.mesh is ArrayMesh), "of worked meshes, no bare boxes")
