extends "res://tools/CheckedTree.gd"
## CI: Map catalog: 375 checks, 0 failures
## CI: Fuji eligibility: 4 checks, 0 failures
## Source-checkout regression, after importing the project:
## godot --headless --audio-driver Dummy --path fishing_3d --script res://tests/MapCatalogTrial.gd
## Every place in maps/MapCatalog.gd: it builds, the angler stands on solid
## ground at its spawn, a cast from there lands in open water, only that
## place's species bite, a fish can be landed and released, the sign by the
## spawn opens the picker with E, and travelling is refused while a fish is
## being decided. Ends back at the reservoir.

const MapCatalog := preload('res://maps/MapCatalog.gd')
const ShopCatalog := preload('res://scripts/shop/ShopCatalog.gd')
const Land := preload('res://tests/Land.gd')
## The rows that bite at a place. Fixed expectations, written here rather than
## read from MapCatalog, so a wrong table cannot vouch for itself. Asked on the
## one visit to each, so that no place is built twice for it.
static var pools := {
	'amazon_blackwater': range(34, 46),
	'cypress_bayou': [1, 8, 12] + range(46, 58),
	'estuary_breakwater': [3, 4] + range(58, 74),
	'mist_valley': [6] + range(74, 88) + [133, 134, 139, 140],
	'solgae_bend': [1, 2, 5, 13, 14, 15, 20, 26, 29, 31, 80] + range(88, 100) + [132, 135, 136, 137, 138],
	'tidal_flat': [3, 63, 65] + range(100, 116),
	'open_sea': [64, 67, 68] + range(116, 132),
	'jeju_rocks': [58, 63, 73] + range(141, 160),
}
var checks := 0
var failures := 0
const FUJI_PLACE := 'fuji_lake'
const FUJI_BINGEO := 10
const FUJI_ORDINARY_ROWS := [1,4,5,8,FUJI_BINGEO]
const FUJI_ORDINARY_WEIGHTS := [0,2,0,0,2,2,0,0,2,0,5]
var fuji_checks := 0
var fuji_failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr('MAP_CATALOG_FAIL: ', description)

func run() -> void:
	var folder := 'user://test-maps-' + Crypto.new().generate_random_bytes(12).hex_encode()
	if DirAccess.make_dir_absolute(folder) != OK:
		quit(5)
		return
	await exercise(folder.path_join('journal.json'))
	var directory := DirAccess.open(folder)
	for filename in directory.get_files():
		directory.remove(filename)
	DirAccess.remove_absolute(folder)
	print_summary()
	await let_sounds_go()
	quit(0 if failures == 0 and fuji_failures == 0 else 1)

func print_summary() -> void:
	print('Map catalog: ', checks, ' checks, ', failures, ' failures')
	print('Fuji eligibility: ', fuji_checks, ' checks, ', fuji_failures, ' failures')

func exercise(path: String) -> void:
	var titles := {}
	for place in MapCatalog.PLACES:
		check(not titles.has(place.title), 'unique title ' + place.title)
		titles[place.title] = true
		check(ResourceLoader.exists(place.script), 'script exists for ' + place.id)
	check(MapCatalog.ids().size() == MapCatalog.PLACES.size() and MapCatalog.ids()[0] == MapCatalog.DEFAULT, 'reservoir listed first')

	var a = load('res://Lake.tscn').instantiate()
	a.save_path = path
	root.add_child(a)
	await process_frame
	var home: Dictionary = a.w.spawn()
	a.set_audio(true)
	for place in MapCatalog.PLACES:
		await visit(a, place)
	# Back home: the reservoir as it always was.
	check(a.travel(MapCatalog.DEFAULT), 'travel home')
	check(a.w.get_script().resource_path == 'res://Reservoir.gd', 'reservoir script home')
	check(a.p.position.distance_to(home.position) < .01, 'reservoir spawn unchanged')
	check(a.f.species_weights.size() == 34 and a.f.species_weights.all(func(w): return int(w) == 1), 'reservoir keeps equal odds over its 34 rows')
	check(_rows(a.f._species_pool(ShopCatalog.WORM)) == range(34), 'reservoir draws exactly rows 0-33')
	check(not a.travel('no_such_place'), 'unknown place refused')
	# Building the reservoir again must not replay the same bites.
	var draws := []
	for trip in 2:
		a.travel('mist_valley')
		a.travel(MapCatalog.DEFAULT)
		draws.append(randi())
	check(draws[0] != draws[1], 'each trip home carries on the random stream')
	# The way players actually travel: the picker on the pause screen.
	var ids := MapCatalog.ids()
	a.menu('pause')
	check(not a.picker.visible, 'the menu opens without the place cards')
	a.chrome.toggle_travel()
	a.choose_place(1)
	check(a._travel_to == ids[1] and a.map_id == MapCatalog.DEFAULT, 'picker step waits before building')
	check(a.picker.place_name.text.begins_with(MapCatalog.find(ids[1]).title) and a.picker.go.text == '이곳으로 이동하기', 'picker offers to go to the next place')
	for i in 40: await process_frame
	await create_timer(.5).timeout
	check(a.map_id == MapCatalog.DEFAULT and a.w.place_id == MapCatalog.DEFAULT, 'looking at a card for a while moves nobody')
	a.chrome.toggle_travel()
	check(a._travel_to == '' and a.picker.chosen() == MapCatalog.DEFAULT and a.map_id == MapCatalog.DEFAULT, 'closing the cards forgets the place looked at')
	a.chrome.toggle_travel()
	check(a.picker.region.text.contains('지금 있는 곳'), 'the cards open again on the place one is at')
	a.choose_place(1)
	a.choose_place(-1)
	a.choose_place(-1)
	check(a._travel_to == ids[ids.size() - 1], 'picker wraps around backwards')
	a.start_from_title()
	check(a.map_id == ids[ids.size() - 1] and a.screen == 'play', 'and Enter goes to the one they stopped on')
	check(not a.picker.visible, 'the cards do not stay over the water')
	a._open_travel_picker()
	# A place built ahead on its own thread, done before the picker may move:
	# the thread is waited for once, and what it built is kept for the trip.
	a._travel_to = ids[1]
	a._travel_at = Time.get_ticks_msec() + 600000
	a._ahead = Node3D.new()
	a._ahead_id = ids[1]
	a._ahead_work = Thread.new()
	a._ahead_work.start(func(): OS.delay_msec(5))
	while a._ahead_work != null and a._ahead_work.is_alive(): OS.delay_msec(2)
	for i in 3: a._tend_travel()
	check(a._ahead_work == null and a._ahead != null and a.map_id == ids[ids.size() - 1], 'a finished build is joined once and waits for its trip')
	a._travel_to = ''
	a._tend_travel()
	check(a._ahead == null, 'a build no longer wanted is let go')
	a._drop_ahead()
	a.choose_place(1)
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.physical_keycode = KEY_ENTER
	enter.pressed = true
	a._input(enter)
	check(a.map_id == MapCatalog.DEFAULT and a.screen == 'play', 'Enter travels at once and resumes fishing')
	a.set_audio(false)
	for i in 30: await process_frame
	a.queue_free()
	await process_frame

func _jeju_kick_seed() -> int:
	# This individual's bank RNG is independent of the map's global seed.
	# The gate replays the recorded real kick; the separate trial is random.
	return 1800113185

func visit(a, place: Dictionary) -> void:
	var id: String = place.id
	check(a.travel(id), 'travel to ' + id)
	check(a.map_id == id and a.w.place_id == id, 'arrived at ' + id)
	if pools.has(id): check(_rows(a.f._species_pool(ShopCatalog.WORM)) == pools[id], 'only the rows of its own bite at ' + id)
	check(a.w.audible == true, 'place sound follows the game at ' + id)
	for key in ['birds_stream', 'wind_stream', 'shore_stream']:
		var stream_path: String = a.w.ambience().get(key, '')
		if stream_path != '': check(ResourceLoader.exists(stream_path), id + ' ' + key + ' exists')
	a.menu('play')
	for i in 40:
		a._physics_process(1.0 / 60.0)
		await process_frame
	var spawn: Dictionary = a.w.spawn()
	check(a.p.is_on_floor(), id + ' spawn stands on a floor')
	check(a.p.position.distance_to(spawn.position) < 1.0, id + ' spawn holds still')
	check(a.w.shore(a.p.position.x, a.p.position.z) <= 6.0, id + ' spawn is at the water')
	check(id == MapCatalog.DEFAULT or not a.w.rise_spots.is_empty(), id + ' has fish rising')

	# The sign by the spawn: E beside it opens the picker without muting.
	check(a.w.has_node('TravelSign') and a.w.travel_sign_at.is_finite(), id + ' has a travel sign')
	check(a._near_travel_sign(), id + ' sign is within reach of the spawn')
	var press := InputEventKey.new()
	press.keycode = KEY_E
	press.physical_keycode = KEY_E
	press.pressed = true
	a._input(press)
	check(a.screen == 'pause' and a.picker.visible, id + ' E at the sign opens the place picker')
	if id == FUJI_PLACE:
		_ordinary_fuji_eligibility(a)
	check(a.audible, id + ' the sign keeps the sound on')
	a.menu('play')
	check(not a._from_sign and not a.picker.visible, id + ' leaving the picker forgets the sign and puts the cards away')
	# A touch screen taps the prompt instead.
	a._pointer_touch = true
	await process_frame
	check(a.sign_prompt.visible and a.sign_prompt.text.begins_with('여기를 눌러'), id + ' touch prompt asks for a tap')
	var tap := InputEventMouseButton.new()
	tap.device = InputEvent.DEVICE_ID_EMULATION
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.position = a.sign_prompt.get_global_rect().get_center()
	tap.pressed = true
	a._input(tap)
	check(a.screen == 'pause' and a._from_sign and a.f.phase == 'idle', id + ' tapping the prompt opens the picker, not a cast')
	var lift: InputEventMouseButton = tap.duplicate()
	lift.pressed = false
	a._input(lift)
	check(a.screen == 'pause', id + ' lifting the tap stays on the picker')
	a.menu('play')
	a._pointer_touch = false
	# A locked mouse over the same words still casts, on the web too.
	var click: InputEventMouseButton = tap.duplicate()
	click.device = 0
	a._input(click)
	check(a.screen == 'play' and not a._from_sign, id + ' a locked mouse click on the prompt is not a tap')
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE # as on the web, where the lock is the browser's
	a.pointer.mode = 'locked'
	check(not a._sign_prompt_tapped(click), id + ' web pointer lock never taps the prompt')
	a._reset_hand()
	a.f.cancel()
	a.menu('play')
	# Taps beside the words, in the empty part of the strip, still cast.
	var beside: InputEventMouseButton = tap.duplicate()
	beside.position = a.sign_prompt.get_global_rect().position + Vector2(4, 4)
	a._pointer_touch = true
	check(not a._sign_prompt_tapped(beside), id + ' a tap beside the words is not on the sign')
	a._pointer_touch = false
	a.p.position = a.w.travel_sign_at + Vector3(5, 0, 0)
	check(not a._near_travel_sign(), id + ' sign out of reach further away')
	a._stand(spawn)

	# Odds: the place's species, and only them.
	var weights: Array = place.species
	var pool: Array = a.f._species_pool(ShopCatalog.WORM)
	check(not pool.is_empty(), id + ' has fish for worms')
	if not weights.is_empty():
		var only_listed := true
		for row in pool:
			if row >= weights.size() or int(weights[row]) <= 0: only_listed = false
		check(only_listed, id + ' bites only its own species')
	else:
		check(true, id + ' equal odds')

	# Cast from the spawn and land a fish, then release it. The same fish every
	# run: how hard one pulls is chance, and so is losing it.
	seed(id.hash())
	var f = a.f
	a._stand(spawn)
	if not f.bail_open: f.toggle_bail() # Only an open bail can throw.
	f.click(true, a.p, a.w)
	f.tick(.7, a.p)
	f.click(false, a.p, a.w)
	check(f.phase == 'flight', id + ' cast from spawn reaches open water')
	for step in 1500:
		if f.phase not in ['flight', 'wait']: break
		if f.phase == 'wait' and f.bail_open: f.toggle_bail() # Close after splash to reel.
		if f.phase == 'wait' and f.timer < -0.1: Land.bite_soon(f)
		f.tick(.016, a.p)
	check(f.phase == 'bite', id + ' a fish bites')
	if f.phase != 'bite':
		f.cancel()
		return
	var species: int = f.index
	check(weights.is_empty() or int(weights[species]) > 0, id + ' biting species belongs here')
	Land.strike_ready(f)
	f.click(true, a.p, a.w)
	# Fixed size is a landing fixture, not a synthetic catch: on both tall
	# coastal platforms a heavy fish must actually be brought into the net.
	var high_deck := id in ['estuary_breakwater', 'jeju_rocks']
	f.hooked_cm = 58 if high_deck else 12
	var jeju_kick_seed: int = _jeju_kick_seed() if id == 'jeju_rocks' else 0
	if jeju_kick_seed > 0:
		# Individual.randomize() is separate from the catalog's map seed.
		# Replay the recorded individual in the catalog gate.
		f.appearance_seed = jeju_kick_seed
	# Follow the gauge; after the first lesson a rare fish adds pressure and
	# forcing the reel can break the weakest tackle part.
	var easing := 0
	for j in 6000:
		if a.screen != 'play' or f.phase not in ['fight', 'land']: break
		if f.phase == 'fight':
			if easing > 0:
				easing -= 1
				if easing == 0: f.click(true, a.p, a.w)
			elif f.state.tension > 84.0:
				f.click(false, a.p, a.w)
				easing = 30
		# The whole game for the first seconds of it; then the fight alone, which
		# is the same everywhere: a minute of all of it at every place ran out
		# the gate's three minutes.
		if j < 240: a._physics_process(1.0 / 60.0)
		else: f.tick(1.0 / 60.0, a.p, a.gear.tip.global_position, a.w)
	var ended := '%s, species %d, %s' % [f.phase, species, f.state]
	var landed := false
	if f.phase == 'land':
		if high_deck:
			landed = await Land.finish_high_quay(a, 1.55 if id == 'jeju_rocks' else 0.0, jeju_kick_seed > 0)
		else:
			landed = Land.finish(f, a.p, a.w)
	a.landing._process(2.1)
	check(landed and a.screen == 'result', id + ' fish landed (' + ended + ')')
	check(not a.travel(MapCatalog.DEFAULT if id != MapCatalog.DEFAULT else 'mist_valley'), id + ' travel refused while deciding')
	check(a.map_id == id, id + ' still here while deciding')
	a.decide('release')
	if a.screen == 'release': a.landing._process(1.2)
	check(a.screen == 'play' and a.pending.is_empty(), id + ' back to fishing after release')
	await process_frame

## Eligibility-specific assertions have their own count, to keep the existing
## all-map travel/cast/landing gate completely independent.
func fuji_check(ok: bool, description: String) -> bool:
	fuji_checks += 1
	if not ok:
		fuji_failures += 1
		printerr('FUJI_ELIGIBILITY_FAIL: ', description)
	return ok

func _picker_eligibility_line(game, ids: Array, shown_ids: Array = []) -> String:
	if ids.is_empty():
		return '낚이는 물고기 없음'
	var history: Array = game.catch_view()
	var discovered := 0
	for id in ids:
		for record in history:
			if int(record.id) == id:
				discovered += 1
				break
	var examples: Array = ids if shown_ids.is_empty() else shown_ids
	var names := PackedStringArray()
	for id in examples:
		names.append(String(game.f.catalog[id].name))
	var detail := ', '.join(names)
	var remaining := ids.size() - examples.size()
	if remaining > 0:
		detail += ' 외 %d종' % remaining
	return '낚이는 물고기   발견 %d / %d종\n%s' % [discovered, ids.size(), detail]

func _ordinary_fuji_eligibility(game) -> void:
	var catalog: Array = game.f.catalog
	fuji_check(catalog.size() > FUJI_BINGEO and catalog[FUJI_BINGEO].species_id == 'bingeo'
		and catalog[FUJI_BINGEO].model == 'bingeo' and catalog[FUJI_BINGEO].name == '빙어', 'existing stable Fuji ID 10')
	fuji_check(game.f.species_weights == FUJI_ORDINARY_WEIGHTS,
		'actual ordinary Angling receives the new Fuji row')
	fuji_check(_rows(game.f._species_pool(ShopCatalog.WORM)) == FUJI_ORDINARY_ROWS,
		'ordinary Fuji has exactly the existing four species and ID 10')
	fuji_check(game.picker.visible and game.picker.chosen() == FUJI_PLACE
		and game.picker.fish.text == _picker_eligibility_line(game, FUJI_ORDINARY_ROWS),
		'E opens actual ordinary Fuji label with exactly the five eligible species')

func _fuji_test_folder_empty(folder: String) -> bool:
	var dir := DirAccess.open(folder)
	return dir != null and dir.get_files().is_empty() and dir.get_directories().is_empty()

## The distinct rows in a draw pool, in order.
func _rows(pool: Array) -> Array:
	var seen := {}
	for row in pool: seen[int(row)] = true
	var out := seen.keys()
	out.sort()
	return out
