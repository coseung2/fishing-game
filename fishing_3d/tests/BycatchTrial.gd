extends "res://tools/CheckedTree.gd"
## CI: (?m)^BYCATCH_TRIAL: [1-9]\d* checks, 0 failures$
## What comes up that is no fish (Bycatch): how often it does, that the fish's
## own dice are left alone, that the fish kept waiting is there on the next
## cast, and that it is looked at, used, let go or kept, and written down.
const LAKE := preload("res://Lake.tscn")
const Bycatch := preload("res://scripts/fishing/Bycatch.gd")
const Chum := preload("res://scripts/fishing/Chum.gd")
const Book := preload("res://scripts/records/BycatchBook.gd")
const DT := 1.0 / 60.0

var checks := 0
var failures := 0
var lake
var f


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("BYCATCH_FAIL: ", what)


func dice(from := 1) -> RandomNumberGenerator:
	var out := RandomNumberGenerator.new()
	out.seed = from
	return out


# --- The rules by themselves --------------------------------------------------------

func rates() -> void:
	var d := dice()
	for place: String in Bycatch.WALKS:
		var came := 0
		for i in 20000: came += int(Bycatch.walk(place, "bottom", "worm", "edge", 40.0, d) != null)
		check(came / 200.0 > .8 and came / 200.0 <= 6.0, "%s: %.1f in a hundred casts" % [place, came / 200.0])
	var plain := 0
	var fine := 0
	for i in 20000:
		plain += int(Bycatch.walk("tidal_flat", "bottom", "corn", "open", 40.0, d) != null)
		fine += int(Bycatch.walk("tidal_flat", "bottom", "worm", "edge", 40.0, d) != null)
	check(plain * 4 < fine, "corn on open ground draws few: %d against %d" % [plain, fine])
	for i in 2000:
		check_quiet(Bycatch.walk("tidal_flat", "bottom", "worm", "edge", 12.0, d) == null and Bycatch.walk("tidal_flat", "wakasagi", "worm", "edge", 40.0, d) == null
			and Bycatch.walk("mist_valley", "bottom", "worm", "edge", 40.0, d) == null and Bycatch.cling("solgae_bend", "bottom", "edge", d) == null, "none where it has no business")
	for place: String in Bycatch.CLINGS:
		var up := 0
		for i in 20000: up += int(Bycatch.cling(place, "bottom", "edge", d) != null)
		check(up / 200.0 >= 5.0 and up / 200.0 <= 20.0, "%s: %.1f in a hundred empty rigs" % [place, up / 200.0])
	for id: String in Bycatch.KINDS:
		var row: Dictionary = Bycatch.KINDS[id]
		var gone := 0
		for i in 400:
			var one: Bycatch = Bycatch.of(id, d)
			check_quiet(one.size >= row.size.x and one.size <= row.size.y and one.kg >= row.kg.x and one.kg <= row.kg.y, id + " is of its own size")
			check_quiet(row.seed < 0 or posmod(one.seed_, row.every) == row.seed, id + " wears its own shape")
			gone += int(one.goes < 1.0)
			one.t = i * .07
			check_quiet(one.load_now() >= 0.0 and one.load_now() < 1.2 and one.moved().is_finite() and one.pulls() >= 0.0 and one.pulls() <= 1.0, id + " pulls within reason")
		check(absf(gone / 400.0 - row.lets_go) < .07, "%s lets go %.2f of the time" % [id, gone / 400.0])
		check(Bycatch.of(id, d).choices(true).size() >= 1, id + " has something to be done with it")


var _said := {}
func check_quiet(ok: bool, what: String) -> void:
	if ok and _said.has(what): return
	_said[what] = true
	check(ok, what)


func book(folder: String) -> void:
	var path := folder.path_join("one.bycatch-v1.json")
	var one := Book.new(path)
	check(one.flush(true) and not FileAccess.file_exists(path), "nothing up, nothing written")
	var crab: Bycatch = Bycatch.of("mud_crab", dice())
	check(one.note(crab) and not one.note(crab), "only the first of a kind is news")
	one.keep(Bycatch.of("slider", dice()), "cypress_bayou", 20000)
	check(one.flush(true), "it is written")
	var again := Book.new(path)
	check(again.seen == one.seen and again.kept == one.kept and not again.locked, "and read back the same")
	var bad := FileAccess.open(path, FileAccess.WRITE)
	bad.store_string("{\"version\": 1, \"seen\": 3}")
	bad.close()
	var broken := Book.new(path)
	broken.note(crab)
	check(broken.locked and broken.notice != "" and broken.flush(true) and FileAccess.get_file_as_string(path) == "{\"version\": 1, \"seen\": 3}", "a file that cannot be read is left as it is")

	check(not broken.note(crab) and broken.seen == {} and broken.owed.is_empty(), "and nothing is said to be kept in it")
	paid_once(folder)


## Bait made of what came up is had once, wherever the game is closed in between.
func paid_once(folder: String) -> void:
	var Purse := load("res://scripts/shop/Purse.gd")
	var book_path := folder.path_join("two.bycatch-v1.json")
	var purse_path := folder.path_join("two.purse-v1.json")
	var ledger := Book.new(book_path)
	ledger.owe(1, "shrimp", 3)
	check(ledger.flush(true), "it is owed on paper first")
	# Closed before the purse had it.
	ledger = Book.new(book_path)
	var purse = Purse.new(purse_path)
	check(ledger.owed.size() == 1 and purse.pay_haul(1, "shrimp", 3) == 3, "and paid at the next start")
	# Closed after the purse had it and before it was struck out.
	ledger = Book.new(book_path)
	purse = Purse.new(purse_path)
	check(ledger.owed.size() == 1 and purse.pay_haul(1, "shrimp", 3) == 0 and purse.left("shrimp") == 3, "but not twice")
	ledger.struck_out(1)
	check(ledger.flush(true) and Book.new(book_path).owed.is_empty(), "then it is struck out")
	purse.bait["shrimp"] = Purse.MOST - 1
	check(purse.pay_haul(2, "shrimp", 3) == 1 and purse.left("shrimp") == Purse.MOST, "a full box takes what goes in")
	# A purse that cannot be written gives nothing, and it stays owed.
	var nowhere = Purse.new(folder.path_join("no such folder/three.purse-v1.json"))
	check(nowhere.pay_haul(3, "shrimp", 3) == -1 and nowhere.left("shrimp") == 0 and nowhere.hauls_paid == 0, "unwritten, it is still owed")


## In the game nothing is paid that is not first written down as owed.
func paid_in_order(folder: String) -> void:
	var was_book = lake.odd_book
	var was_purse = f.purse
	var Purse := load("res://scripts/shop/Purse.gd")
	var book_path := folder.path_join("order.bycatch-v1.json")
	var purse_path := folder.path_join("order.purse-v1.json")
	var crab := Bycatch.of("mud_crab", dice())
	lake.odd_book = Book.new(book_path)
	f.purse = Purse.new(purse_path)
	# Something stands where the book is to be staged: it cannot be written.
	DirAccess.make_dir_recursive_absolute(book_path + ".tmp")
	lake.menu("haul")
	lake.haul_done(crab, "bait")
	check(f.purse.left("shrimp") == 0 and lake.odd_book.owed.size() == 1, "nothing is paid while the book cannot be written")
	lake._mind_purse()
	check(f.purse.left("shrimp") == 0, "nor between casts")
	DirAccess.remove_absolute(book_path + ".tmp")
	lake.odd_book._retry_at = 0
	lake._mind_purse()
	var n := int(crab.row().bait)
	check(f.purse.left("shrimp") == n and lake.odd_book.owed.is_empty(), "it is paid when it can")
	lake._mind_purse()
	lake._pay_hauls()
	check(f.purse.left("shrimp") == n and Book.new(book_path).owed.is_empty(), "and once")
	# Closed with the purse written and the book not yet struck out.
	lake.odd_book.owe(f.purse.hauls_paid, "shrimp", n)
	lake.odd_book.flush(true)
	lake.odd_book = Book.new(book_path)
	f.purse = Purse.new(purse_path)
	lake._pay_hauls()
	check(f.purse.left("shrimp") == n and lake.odd_book.owed.is_empty(), "nor again at the next start")
	# A book that cannot be read offers no bait and pays none.
	lake.odd_book.locked = true
	lake.odd_book.owe(99, "shrimp", n)
	lake._pay_hauls()
	check(lake.odd_book.owed.is_empty() and f.purse.left("shrimp") == n, "a locked book owes nothing")
	lake.odd_book = was_book
	f.purse = was_purse
	lake.menu("play")


# --- In the game ----------------------------------------------------------------------

func throw(seed_value: int, band := {}) -> void:
	lake.menu("play")
	f.cancel()
	f.bail_open = true
	f.click(true, lake.p, lake.w)
	f.tick(.7, lake.p)
	f.click(false, lake.p, lake.w)
	seed(seed_value)
	if not band.is_empty(): f.chum_read = band
	for i in 600:
		if f.phase != "flight": break
		f.tick(DT, lake.p, lake.gear.tip.global_position, lake.w)


func step(n: int) -> void:
	for i in n:
		if lake.screen != "play": return
		f.tick(DT, lake.p, lake.gear.tip.global_position, lake.w)
		lake.gear.update_gear(f, DT)
		lake.haul.follow(DT)


func reel_in(id: String) -> void:
	throw(5)
	f.visitor = Bycatch.of(id, dice(3))
	f.visitor.goes = 2.0
	f._visit_in = 0.0
	# What only clings is met as the rig is wound in.
	if float(Bycatch.KINDS[id].stays) > 0.0: step(60)
	f.reel_up()


func play() -> void:
	f.set_rig("bottom")
	lake._landed_once = true
	# A visitor stands the fish's clock still, and then the fish is as near as it was.
	throw(7)
	check(f.phase == "wait", "the line is out")
	f.visitor = null
	var due: float = -f.timer
	f.visitor = Bycatch.of("swimming_crab", dice())
	f._visit_in = 1.0
	f.coming = 0.0
	step(120)
	check(f.visitor != null and f.visitor.t > .9 and absf(-f.timer - (due - 1.0)) < .1, "the fish waits while something is at the bait: %.2f of %.2f" % [-f.timer, due])
	check(f.phase == "wait" and f.bob.is_finite(), "and no bite comes of it")
	step(60 * 16)
	check(f.visitor == null and f.phase in ["wait", "bite"], "left alone it goes away again")

	for id: String in Bycatch.KINDS:
		reel_in(id)
		var fish: int = f.index
		check(f.phase == "retrieve" and f.clung != null and f.in_s >= 2.2 and f.in_s <= 10.0, "%s is on, %.1f s to the bank" % [id, f.in_s])
		step(5)
		# Another thread makes it; the headless trial does not wait at sixty a second.
		for i in 100:
			if lake.haul.body != null: break
			OS.delay_msec(100)
			RenderingServer.force_sync()
			lake.haul.follow(DT)
		check(lake.haul.body != null, id + " is seen on the line")
		var bent: float = lake.gear.nod
		step(40)
		check(lake.gear.nod > .12, "%s bends the rod: %.2f" % [id, maxf(bent, lake.gear.nod)])
		step(60 * 12)
		check(lake.screen == "haul" and f.phase == "idle" and lake.haul.card.visible, id + " is held up to be looked at")
		for i in 40: lake.haul._process(DT)
		var held: Vector3 = lake.haul.body.position
		check(held.z < -.1 and held.z > -1.6 and absf(held.x) < 1.0, "%s is before the eyes: %s" % [id, held])
		var kept_before: int = lake.odd_book.kept.size()
		var shrimp: int = f.purse.left("shrimp") if f.purse != null else 0
		var what: Array = lake.haul._choices
		lake.haul._choose(1 if what.size() > 1 else 0)
		check(lake.screen == "play" and lake.haul.body == null and not lake.haul.card.visible, id + " is put away and the water is back")
		if what.size() > 1 and what[1][0] == "keep": check(lake.odd_book.kept.size() == kept_before + 1, id + " is taken home")
		elif what.size() > 1: check(f.purse.left("shrimp") == shrimp + int(Bycatch.KINDS[id].bait), id + " gives bait")
		check(lake.odd_book.seen[id].times == 1, id + " is written down")
		# The fish it kept from the bait has the next cast.
		check(f._owed[f._cast_like()].index == fish, "the fish is owed the next cast")
		var left: float = f._owed[f._cast_like()].left
		throw(99)
		check(f.index == fish and -f.timer <= left + .01 and f._owed.is_empty(), "and has it")

	# Put away at once while its model is still being made, and nothing stays behind.
	reel_in("snapping_turtle")
	step(2)
	var began := Time.get_ticks_usec()
	lake.haul.clear()
	var took := (Time.get_ticks_usec() - began) / 1000.0
	check(took < 8.0 and lake.haul.body == null and lake.haul.thing == null, "it is put away in %.1f ms" % took)
	f.cancel()
	for i in 200:
		lake.haul._process(DT)
		if lake.haul._left.is_empty(): break
		OS.delay_msec(50)
		RenderingServer.force_sync()
	check(lake.haul._left.is_empty(), "and the late model with it")

	# A fish that was kept waiting is had once, whichever rod is taken up, and a
	# visitor does not stay with a rod that is put away.
	var elsewhere := "elsewhere/float/worm"
	f._owed = {elsewhere: {"index": 7, "left": 5.0}}
	throw(21)
	check(f._owed.has(elsewhere), "another kind of cast leaves it waiting")
	# Another visitor there keeps another fish waiting, and the first still waits.
	f.visitor = Bycatch.of("mud_crab", dice())
	f.visitor.t = .5
	f._visit_in = 0.0
	f.index = 9
	f._odd_takes()
	check(f._owed.size() == 2 and f._owed[elsewhere].index == 7 and f._owed[f._cast_like()].index == 9, "each kind of cast keeps its own: %s" % f._owed)
	f.clung = null
	f._owed = {f._cast_like(): f._owed[elsewhere]}
	f.visitor = Bycatch.of("mud_crab", dice())
	var kept: Dictionary = lake.camp._kept()
	check(not kept.has("_owed") and not kept.has("visitor"), "neither is put away with the rod")
	throw(22)
	check(f._owed.is_empty() and f.index == 7, "and the next like it has the fish")
	throw(23)
	check(f._owed.is_empty(), "once")
	f.cancel()
	paid_in_order(OS.get_user_data_dir().path_join("bycatch-trial-%d" % OS.get_process_id()))
	await among_rocks()

	# One that lets go leaves an empty line, not a card.
	reel_in("mud_crab")
	f.clung.goes = .6
	step(60 * 14)
	check(lake.screen == "play" and f.phase == "idle" and lake.haul.body == null, "one that lets go is gone")

	# With the dice loaded the fish are the ones they were without them.
	var fish_of := func(odd: bool) -> Array:
		var out := []
		for i in 12:
			f._odd_cast = -99 if odd else f.casts_made + 99
			f._owed = {}
			throw(500 + i)
			out.append([f.index, snappedf(f.timer, .001)])
		return out
	check(fish_of.call(true) == fish_of.call(false), "the fish's own dice are left alone")
	# Nor does an owed fish take a throw of them, in a band of chum either.
	var band := {"kind": "band", "near": 1.0, "strength": 1.0, "held": 0.0, "over": false}
	check(Chum.robbing(band) > 0.0, "the fry are about")
	for i in 6:
		f._owed = {}
		f._odd_cast = f.casts_made + 99
		throw(700 + i, band)
		var drawn: int = f.index
		var next := randf()
		f._owed = {f._cast_like(): {"index": drawn, "left": 99.0}}
		throw(700 + i, band)
		check(f._owed.is_empty() and randf() == next, "nor for a fish that is owed, %d" % i)
	f._owed = {}
	f.cancel()

	# None while the first fish is still to come.
	lake._landed_once = false
	var log = f.catch_log
	f.catch_log = load("res://scripts/records/CatchLog.gd").new("")
	f._odd_cast = -99
	check(f.learning() and not f._odd_may(), "none before the first fish")
	f.catch_log = log


## The rig and a hooked fish are never seen inside a rock, on any step.
func among_rocks() -> void:
	throw(31)
	var way: Vector3 = ((f.bob - lake.p.position) * Vector3(1, 0, 1)).normalized()
	var across := way.cross(Vector3.UP)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load("res://assets/photoreal/mossy_rock_diff.webp")
	var far: float = Vector2(f.bob.x - lake.p.position.x, f.bob.z - lake.p.position.z).length()
	var set_ := []
	for one: Array in [[.70, 0.0, .9], [.55, .5, .6], [.55, -.7, 2.6], [.40, .1, .35], [.28, -.2, .8]]:
		var node := MeshInstance3D.new()
		node.mesh = SphereMesh.new()
		node.material_override = mat
		var at: Vector3 = lake.p.position + way * far * one[0] + across * one[1]
		node.transform = Transform3D(Basis.from_scale(Vector3(1.6, 2.0 * (one[2] + 1.0), 1.4)), Vector3(at.x, -1.0, at.z))
		lake.w.add_child(node)
		set_.append(node)
	if lake.w.blocks != null: lake.w.blocks.free()
	lake.w.blocks = null
	var stones = lake.w.ready_blocks(lake.p)
	stones.near(lake.p.position)
	stones.finish()
	for i in 3: await physics_frame
	check(stones.count >= 4, "the rocks stand there: %d" % stones.count)
	# The slack line as it is drawn: where the straight one would pass over a rock
	# and its belly would not.
	var gear = lake.gear
	var sagged := 0
	var cut := 0
	var met := 0
	for i in 120:
		var out: Vector3 = lake.p.position + way * far * lerpf(.35, 1.1, i / 120.0) + across * sin(i * .7) * 1.2
		out.y = .04
		if stones.stands(out.x, out.z): continue
		gear.tip.global_position = lake.p.position + Vector3.UP * (1.2 + .02 * (i % 60))
		gear.slack = 1.0
		gear.hung_line = PackedVector3Array()
		gear.connect_hanging_line(out, 0.0)
		if gear.hung_line.is_empty(): continue
		sagged += 1
		met += int(not gear._bending.is_empty())
		# Looked at afresh, to the very end, not by the game's own rule.
		var line: PackedVector3Array = gear.hung_line
		for k in line.size() - 1:
			var hit: Dictionary = stones._hit(line[k], line[k + 1], stones.LAYER)
			if hit.is_empty() or (k == line.size() - 2 and (stones.inside(line[k + 1]) or hit.position.distance_to(line[k + 1]) < .002)): continue
			cut += 1
			break
	check(sagged > 60 and met > 5 and cut == 0, "the drawn line is clear of the rocks: %d of %d through, %d bent" % [cut, sagged, met])
	f.reel_up()
	f.clung = Bycatch.of("slider", dice())
	f.clung.goes = 2.0
	var inside := 0
	var steps := 0
	var crossed := 0
	while lake.screen == "play" and f.phase == "retrieve" and steps < 1200:
		var from: Vector3 = f.bob
		f.tick(DT, lake.p, lake.gear.tip.global_position, lake.w)
		steps += 1
		if f.phase == "retrieve":
			inside += int(stones.inside(f.bob + Vector3.UP * .06))
			crossed += int(not stones._hit(from, f.bob, stones.LAYER).is_empty())
	check(steps > 60 and inside == 0 and crossed == 0, "a rig comes in over the rocks: %d of %d steps in one, %d through" % [inside, steps, crossed])
	if lake.screen == "haul": lake.haul._choose(0)
	var landing = lake.landing
	landing.real_size = .4
	for lane: float in [-.7, 0.0, .5]:
		landing._seen_at = Vector3.INF
		landing._shut_in = 0.0
		landing._over = false
		landing._round = [0]
		var hits := 0
		var was := Vector3.INF
		var last := Vector3.ZERO
		for i in 1100:
			var part := clampf(i / 700.0, 0.0, 1.0)
			var at: Vector3 = lake.p.position + way * far * lerpf(1.0, .15, part) + across * (lane + .4 * sin(i * .03))
			last = Vector3(at.x, -.3, at.z)
			var seen: Vector3 = landing._kept_out(last, DT)
			hits += int(stones.inside(seen + Vector3.UP * .06))
			if was != Vector3.INF: hits += int(not stones._hit(was, seen, stones.LAYER).is_empty())
			was = seen
		check(hits == 0, "a fish swims round them along %.1f: %d steps in one" % [lane, hits])
		check(Vector2(was.x - last.x, was.z - last.z).length() < .8 or stones.stands(last.x, last.z), "and is where it should be at the end: %.2f m off" % Vector2(was.x - last.x, was.z - last.z).length())
	landing.clear_fish()
	for node in set_: node.free()
	stones.free()
	lake.w.blocks = null
	lake.menu("play")


func run() -> void:
	var folder := OS.get_user_data_dir().path_join("bycatch-trial-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	rates()
	book(folder)
	lake = LAKE.instantiate()
	lake.save_path = folder.path_join("save.json")
	lake.aquarium_save_path = folder.path_join("decor.json")
	lake._shop_profile_dir = folder
	root.add_child(lake)
	lake.set_process(false)
	lake.set_physics_process(false)
	lake.landing.set_process(false)
	lake.haul.set_process(false)
	await process_frame
	f = lake.f
	check(not f.by_chance, "a trial meets nothing but fish unless it asks")
	f.by_chance = true
	f.log_landed(5, 20.0)
	await play()
	lake.free()
	for file in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("BYCATCH_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(mini(failures, 1))
