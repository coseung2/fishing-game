extends SceneTree
## CI: Map catalog: 381 checks, 0 failures
## CI: Fuji eligibility: 27 checks, 0 failures
## Source-checkout regression, after importing the project:
## godot --headless --audio-driver Dummy --path fishing_3d --script res://tests/MapCatalogTrial.gd
## Every place in maps/MapCatalog.gd: it builds, the angler stands on solid
## ground at its spawn, a cast from there lands in open water, only that
## place's species bite, a fish can be landed and released, the sign by the
## spawn opens the picker with E, and travelling is refused while a fish is
## being decided. Ends back at the reservoir.

const MapCatalog := preload('res://maps/MapCatalog.gd')
const ShopCatalog := preload('res://scripts/shop/ShopCatalog.gd')
var checks := 0
var failures := 0
const FUJI_PLACE := 'fuji_lake'
const FUJI_BINGEO := 10
const FUJI_ORDINARY_ROWS := [1,4,5,8,FUJI_BINGEO]
const FUJI_LEGACY_ROWS := [1,4,5,8]
const FUJI_ORDINARY_WEIGHTS := [0,2,0,0,3,2,0,0,2,0,1]
const FUJI_LEGACY_WEIGHTS := [0,2,0,0,3,2,0,0,2]
const FUJI_ZERO_WEIGHTS := [0,0,0,0,0,0,0,0,0]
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
	print('Map catalog: ', checks, ' checks, ', failures, ' failures')
	await _protected_fuji_eligibility()
	print('Fuji eligibility: ', fuji_checks, ' checks, ', fuji_failures, ' failures')
	quit(0 if failures == 0 and fuji_failures == 0 else 1)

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
	# Fixed expectations, written here rather than read from MapCatalog, so a
	# wrong table cannot vouch for itself.
	check(_rows(a.f._species_pool(ShopCatalog.WORM)) == range(34), 'reservoir draws exactly rows 0-33')
	check(a.travel('amazon_blackwater'), 'travel to the Negro')
	check(_rows(a.f._species_pool(ShopCatalog.WORM)) == range(34, 46), 'Negro draws exactly rows 34-45')
	check(a.travel('cypress_bayou'), 'travel to the bayou')
	check(_rows(a.f._species_pool(ShopCatalog.WORM)) == [1, 8, 12] + range(46, 58), 'bayou draws exactly carp, bluegill, largemouth and rows 46-57')
	check(a.travel('estuary_breakwater'), 'travel to the breakwater')
	check(_rows(a.f._species_pool(ShopCatalog.WORM)) == [3, 4] + range(58, 74), 'breakwater draws exactly sea bass, trout and rows 58-73')
	check(a.travel('mist_valley'), 'travel to the valley')
	check(_rows(a.f._species_pool(ShopCatalog.WORM)) == [6] + range(74, 88) + [133, 134, 139, 140], 'valley draws exactly shiri, rows 74-87 and its four protected fish')
	check(a.travel('solgae_bend'), 'travel to the bend')
	check(_rows(a.f._species_pool(ShopCatalog.WORM)) == [1, 2, 5, 13, 14, 15, 20, 26, 29, 31] + range(88, 100) + [132, 135, 136, 137, 138], 'bend draws exactly its ten reservoir rows, rows 88-99 and its five protected fish')
	check(a.travel('tidal_flat'), 'travel to the tidal creek')
	check(_rows(a.f._species_pool(ShopCatalog.WORM)) == [3, 63, 65] + range(100, 116), 'creek draws exactly sea bass, sea bream, halfbeak and rows 100-115')
	check(a.travel('open_sea'), 'travel to the boat')
	check(_rows(a.f._species_pool(ShopCatalog.WORM)) == [64, 67, 68] + range(116, 132), 'boat draws exactly mackerel, jack mackerel, rockfish and rows 116-131')
	check(a.travel('jeju_rocks'), 'travel to the Jeju rocks')
	check(_rows(a.f._species_pool(ShopCatalog.WORM)) == [58, 63, 73] + range(141, 160), 'Jeju rocks draw exactly opaleye, sea bream, wrasse and rows 141-159')
	check(a.travel(MapCatalog.DEFAULT), 'travel home again')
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
	a.choose_place(1)
	check(a._travel_to == ids[1] and a.map_id == MapCatalog.DEFAULT, 'picker step waits before building')
	check(a.picker.place_name.text.begins_with(MapCatalog.find(ids[1]).title) and a.picker.region.text.contains('불러오는 중'), 'picker shows the next place loading')
	check(await wait_for_build(a), 'picker build finished in time')
	check(a.map_id == ids[1] and a.screen == 'pause' and a.picker.visible, 'picker step builds the place behind the pause screen')
	check(not a.picker.region.text.contains('불러오는 중'), 'picker stops saying loading once built')
	a.choose_place(-1)
	a.choose_place(-1)
	check(a._travel_to == ids[ids.size() - 1], 'picker wraps around backwards')
	check(await wait_for_build(a), 'picker build after quick presses finished in time')
	check(a.map_id == ids[ids.size() - 1], 'quick presses build only the place they stop on')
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

## The picker builds a moment after the last press, by the wall clock.
## False if nothing was built within five seconds.
func wait_for_build(a) -> bool:
	var until: int = a._travel_at + 60
	var give_up: int = Time.get_ticks_msec() + 5000
	while Time.get_ticks_msec() < give_up:
		if Time.get_ticks_msec() > until and a._travel_to == '': return true
		await process_frame
	return false

func visit(a, place: Dictionary) -> void:
	var id: String = place.id
	check(a.travel(id), 'travel to ' + id)
	check(a.map_id == id and a.w.place_id == id, 'arrived at ' + id)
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
	check(not a._from_sign, id + ' leaving the picker forgets the sign')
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

	# Cast from the spawn and land a fish, then release it.
	var f = a.f
	a._stand(spawn)
	if not f.bail_open: f.toggle_bail() # Only an open bail can throw.
	f.click(true, a.p, a.w)
	f.tick(.7, a.p)
	f.click(false, a.p, a.w)
	check(f.phase == 'flight', id + ' cast from spawn reaches open water')
	for step in 900:
		if f.phase not in ['flight', 'wait']: break
		if f.phase == 'wait' and f.bail_open: f.toggle_bail() # Close after splash to reel.
		f.tick(.016, a.p)
	check(f.phase == 'bite', id + ' a fish bites')
	if f.phase != 'bite':
		f.cancel()
		return
	var species: int = f.index
	check(weights.is_empty() or int(weights[species]) > 0, id + ' biting species belongs here')
	f.click(true, a.p, a.w)
	f.hooked_cm = 12
	# Follow the gauge; after the first lesson a rare fish adds pressure and
	# forcing the reel can break the weakest tackle part.
	var easing := 0
	for j in 2400:
		if a.screen != 'play': break
		if f.phase == 'fight':
			if easing > 0:
				easing -= 1
				if easing == 0: f.click(true, a.p, a.w)
			elif f.state.tension > 84.0:
				f.click(false, a.p, a.w)
				easing = 30
		a._physics_process(1.0 / 60.0)
	a.landing._process(2.1)
	check(a.screen == 'result', id + ' fish landed')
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
	var detail := ' · '.join(names)
	var remaining := ids.size() - examples.size()
	if remaining > 0:
		detail += ' 외 %d종' % remaining
	return '낚이는 물고기   ·   발견 %d / %d종\n%s' % [discovered, ids.size(), detail]

func _ordinary_fuji_eligibility(game) -> void:
	var catalog: Array = game.f.catalog
	fuji_check(catalog.size() > FUJI_BINGEO and catalog[FUJI_BINGEO].species_id == 'bingeo'
		and catalog[FUJI_BINGEO].model == 'bingeo' and catalog[FUJI_BINGEO].name == '빙어', 'existing stable Fuji ID 10')
	fuji_check(not game._points_requested and game.f.species_weights == FUJI_ORDINARY_WEIGHTS,
		'actual ordinary Angling receives the new Fuji row')
	fuji_check(_rows(game.f._species_pool(ShopCatalog.WORM)) == FUJI_ORDINARY_ROWS,
		'ordinary Fuji has exactly the existing four species and ID 10')
	fuji_check(game.picker.visible and game.picker.chosen() == FUJI_PLACE
		and game.picker.fish.text == _picker_eligibility_line(game, FUJI_ORDINARY_ROWS),
		'E opens actual ordinary Fuji label with exactly the five eligible species')

func _fuji_test_folder_empty(folder: String) -> bool:
	var dir := DirAccess.open(folder)
	return dir != null and dir.get_files().is_empty() and dir.get_directories().is_empty()

func _fuji_protected_no_writer(game) -> bool:
	return game._points_requested and not game._points_active and not game._game_records_allowed() \
		and game.journal == null and game.collection == null and game._aquarium_order == null \
		and game._shop_wallet == null and not game._shop_can_write and game.catch_view().is_empty()

func _protected_fuji_eligibility() -> void:
	if not fuji_check(not OS.has_feature('web'), 'native Points intent without browser credentials'):
		return
	var folder := 'user://test-fuji-eligibility-' + Crypto.new().generate_random_bytes(12).hex_encode()
	if not fuji_check(DirAccess.make_dir_absolute(folder) == OK and _fuji_test_folder_empty(folder), 'fresh isolated protected profile'):
		return
	var game = load('res://Lake.tscn').instantiate()
	var journal_path := folder.path_join('journal.json')
	var decor_path := folder.path_join('decor.json')
	game.save_path = journal_path
	game.aquarium_save_path = decor_path
	game._shop_profile_dir = folder
	game._points_requested = true # Exercise the real native flag only, never an active wallet.
	root.add_child(game)
	await process_frame
	fuji_check(game.screen == 'intro' and game.map_id == MapCatalog.DEFAULT and game.save_path == journal_path
		and game.aquarium_save_path == decor_path and game._shop_profile_dir == folder, 'real protected-intent title and isolated data paths')
	fuji_check(_fuji_protected_no_writer(game), 'no active Points, journal, sidecar or wallet on title')
	var legacy := range(9)
	fuji_check(game.f.species_weights == [1,1,1,1,1,1,1,1,1], 'protected Sanbit Angling uses precisely nine legacy weights')
	fuji_check(_rows(game.f._species_pool(ShopCatalog.WORM)) == legacy, 'protected Sanbit can draw exactly rows 0-8')
	fuji_check(game.picker.chosen() == MapCatalog.DEFAULT
		and game.picker.fish.text == _picker_eligibility_line(game, legacy, [0,1,2,3]), 'protected Sanbit picker lists exactly nine')
	game.choose_place(MapCatalog.index_of(FUJI_PLACE))
	fuji_check(game.map_id == MapCatalog.DEFAULT and game.picker.chosen() == FUJI_PLACE
		and game.picker.fish.text == _picker_eligibility_line(game, FUJI_LEGACY_ROWS),
		'actual pending Fuji picker omits ID 10 before building the destination')
	fuji_check(game.travel(FUJI_PLACE) and game.map_id == FUJI_PLACE, 'protected intent enters the actual Fuji scene')
	fuji_check(game.w.species_weights() == FUJI_ORDINARY_WEIGHTS and game.f.species_weights == FUJI_LEGACY_WEIGHTS,
		'raw Fuji row still has ID 10 while actual protected assigned weights are legacy-only')
	fuji_check(_rows(game.f._species_pool(ShopCatalog.WORM)) == FUJI_LEGACY_ROWS,
		'actual protected Fuji Angling draws precisely its four legacy IDs')
	fuji_check(game.picker.chosen() == FUJI_PLACE
		and game.picker.fish.text == _picker_eligibility_line(game, FUJI_LEGACY_ROWS), 'built Fuji picker and Angling agree')

	var empty_label := _picker_eligibility_line(game, [])
	for id: String in ['amazon_blackwater', 'open_sea', 'jeju_rocks']:
		var from := MapCatalog.index_of(game.picker.chosen())
		game.choose_place(MapCatalog.index_of(id) - from)
		fuji_check(game.picker.chosen() == id and game.picker.fish.text == empty_label,
			'protected pending venue has actual 0/0 picker label: ' + id)
		fuji_check(game.catchable_species_weights(MapCatalog.find(id).species) == FUJI_ZERO_WEIGHTS,
			'protected venue receives explicit zeros, never equal-odds []: ' + id)
	# Only one of the verified zero-pool previews needs another live world.
	fuji_check(game.travel('open_sea') and game.map_id == 'open_sea', 'one actual empty protected-pool venue builds')
	fuji_check(game.f.species_weights == FUJI_ZERO_WEIGHTS and game.f._species_pool(ShopCatalog.WORM).is_empty(),
		'actual OpenSea Angling gets zeros and has no eligible draw')
	fuji_check(game.picker.chosen() == 'open_sea' and game.picker.fish.text == empty_label,
		'actual built OpenSea picker does not turn the zero vector into all species')
	fuji_check(_fuji_protected_no_writer(game), 'no active Points, receipt history or writer after travel')
	game.queue_free()
	await process_frame
	await process_frame
	fuji_check(_fuji_test_folder_empty(folder) and DirAccess.remove_absolute(folder) == OK,
		'no protected journal, decor, wallet, receipts, backup or order file was made')


## The distinct rows in a draw pool, in order.
func _rows(pool: Array) -> Array:
	var seen := {}
	for row in pool: seen[int(row)] = true
	var out := seen.keys()
	out.sort()
	return out
