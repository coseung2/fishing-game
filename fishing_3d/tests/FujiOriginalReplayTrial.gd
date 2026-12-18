extends SceneTree
## Full original Lake.tscn through actual input; non-merge #92 QA only.
## Multi-process runner required. Do not add a single-process ## CI marker.
const Catalog = preload("res://maps/MapCatalog.gd")
const StockOracle = preload("res://tests/FujiStockMapOracle.gd")
const Journal = preload("res://scripts/save/CatchJournal.gd")
const Collection = preload("res://scripts/save/ExtendedCollectionStore.gd")
const Codec = preload("res://scripts/save/ExtendedCollectionCodec.gd")
const ResidentOrder = preload("res://scripts/aquarium/AquariumResidentOrder.gd")
const QA_DIR := "user://fuji-id10-original-qa"
const SAVE := QA_DIR + "/catch.json"
const DECOR := QA_DIR + "/decor.json"
const WITNESS := QA_DIR + "/witness.json"
const FISH_ID := 10
const SPECIES := "bingeo"
const MODEL := "res://catch/models/bingeo.glb"
const FUJI := "fuji_lake"
const PROTECTED_EMPTY := ["amazon_blackwater", "open_sea", "jeju_rocks"]
const FUJI_ROW := [0,2,0,0,3,2,0,0,2,0,1]
const ZERO_LEGACY := [0,0,0,0,0,0,0,0,0]
const SEEDS := [923040,923041,923042,923043,923044,923045,923046,923047,923048,
	923049,923050,923051,923052,923053,923054,923055,923056,923057]
var checks := 0
var fails := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		fails += 1
		printerr("FUJI_FAIL: " + label)
	return ok

func key(k: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = k
		ev.physical_keycode = k
		ev.pressed = down
		Input.parse_input_event(ev)
		Input.flush_buffered_events()

func left(down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.position = root.get_visible_rect().size * Vector2(.47,.48)
	ev.global_position = ev.position
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func next_phase(game, phase: String, n: int) -> bool:
	for i in n:
		if game.screen != "play":
			return false
		if game.f.phase == phase:
			return true
		await physics_frame
	return game.screen == "play" and game.f.phase == phase

func isolated_home(mode: String) -> bool:
	var home := OS.get_environment("FUJI_QA_HOME").strip_edges().trim_suffix("/")
	if home.is_empty() or not home.is_absolute_path() or home.simplify_path() != home or OS.has_feature("web"):
		return false
	var expected_user := home + "/data/godot/app_userdata/Evening Angler"
	var actual_user := ProjectSettings.globalize_path("user://").simplify_path().trim_suffix("/")
	var kind := "points" if mode == "points-fixed" else "ordinary"
	return actual_user == expected_user and OS.get_environment("XDG_DATA_HOME") == home + "/data" \
		and FileAccess.get_file_as_string(home + "/.fuji-disposable-profile") == "fuji92-original:" + kind + "\n"

func check_identical_contract(game) -> void:
	var catalog: Array = game.f.catalog
	check(catalog.size() == 160, "current independently pinned catalog count")
	if catalog.size() != 160:
		return
	var seen := {}
	for row in catalog:
		seen[String(row.species_id)] = true
	check(seen.size() == 160 and catalog[FISH_ID].species_id == SPECIES and catalog[FISH_ID].model == SPECIES,
		"same stable species and real model, not substituted")
	check(catalog[9].species_id == "salchi" and Collection.LEGACY_CAP == 9, "existing nearby slot and v1 range unchanged")
	var ids: Array = StockOracle.ids()
	check(ids.size() == 11 and Catalog.ids() == ids and Catalog.DEFAULT == StockOracle.DEFAULT, "all 11 current venue IDs/order/default")
	for id in ids:
		var baseline: Dictionary = StockOracle.find(id)
		var current: Dictionary = Catalog.find(id)
		if id == FUJI:
			var copied: Dictionary = baseline.duplicate(true)
			copied.species = FUJI_ROW
			check(baseline.species == FUJI_ROW.slice(0, Collection.LEGACY_CAP) and current == copied,
				"only exact new Fuji weights; no script or metadata changes")
		else:
			check(current == baseline and Catalog.index_of(id) == StockOracle.index_of(id), "unchanged " + String(id))

func expected_line(game, raw: Array, guarded: bool) -> String:
	var names := PackedStringArray()
	var found := 0
	var history: Array = game.catch_view()
	var catalog: Array = game.f.catalog
	for id in (Collection.LEGACY_CAP if guarded else catalog.size()):
		if not raw.is_empty() and (id >= raw.size() or int(raw[id]) <= 0):
			continue
		names.append(String(catalog[id].name))
		for row in history:
			if int(row.id) == id:
				found += 1
				break
	return "낚이는 물고기 %d / %d 발견   ·   %s" % [found, names.size(), "  ·  ".join(names)]

func preview_all(game, points: bool) -> void:
	check(game.screen == "intro" and game.picker.chosen() == Catalog.DEFAULT, "starts at real title destination chooser")
	var observed := []
	for id in Catalog.ids():
		var raw: Array = Catalog.find(id).species
		check(game.picker.chosen() == id, "title input chose " + String(id))
		var actual: String = game.picker.fish.text
		check(actual == expected_line(game, raw, points), "actual title Label parity " + String(id))
		if id == FUJI:
			check(actual.contains("빙어") == not points, "ordinary-only ID10 preview")
		if points and id in PROTECTED_EMPTY:
			check(game.catchable_species_weights(raw) == ZERO_LEGACY and actual == "낚이는 물고기 0 / 0 발견   ·   ",
				"protected empty eligible pool is a real zero-vector label " + String(id))
		observed.append(game.picker.chosen())
		key(KEY_RIGHT)
	check(observed == Catalog.ids() and game.picker.chosen() == Catalog.DEFAULT, "real title browse wraps exact venue order")

func travel_fuji(game) -> bool:
	for i in Catalog.index_of(FUJI):
		key(KEY_RIGHT)
	if not check(game._travel_to == FUJI and game.screen == "intro", "native title Right selects Fuji"):
		return false
	key(KEY_ENTER)
	await frames(55)
	if not check(game.map_id == FUJI and game.w.place_id == FUJI and game.screen == "play", "native title Enter loads exact Fuji"):
		return false
	check(game.p.is_on_floor() and game.w.shore(game.p.position.x,game.p.position.z) <= 6.0,
		"natural shoreline spawn, not repositioned")
	check(game.pointer.mode in ["drag","locked"], "normal native input path")
	return fails == 0

func roster(game, points: bool) -> void:
	var raw: Array = Catalog.find(FUJI).species
	check(game.f.species_weights == (raw.slice(0, Collection.LEGACY_CAP) if points else raw),
		"real Angling eligibility assigned by Lake on travel")
	check(game.catchable_species_weights(raw) == game.f.species_weights, "same helper as preview")
	var allowed := [1,4,5,8] if points else [1,4,5,8,FISH_ID]
	for bait in ["worm","shrimp","minnow"]:
		var pool: Array = game.f._species_pool(String(bait))
		var valid := true
		for id in pool:
			if id not in allowed:
				valid = false
		check(valid and not pool.is_empty() and ((FISH_ID in pool) == not points),
			"actual current rig/conditions ticket membership " + String(bait))

func cast_to_bite(game, seed_value: int) -> bool:
	if game.f.bail_open:
		key(KEY_V)
	key(KEY_V)
	if not check(game.f.bail_open, "V opens real spinning bail"):
		return false
	seed(seed_value) # No forced ID, game phase, spot, aim, depth, clock, or state.
	left(true)
	if not check(await next_phase(game, "charge", 15), "real left press charges"):
		left(false)
		return false
	await frames(42)
	check(game.f.power > .42 and game.f.power < .66, "native elapsed charge range")
	left(false)
	if not check(await next_phase(game, "flight", 15), "normal release begins flight"):
		return false
	if not check(game.f.cast_depth_m > .12 and not game.w.cast_blocked(game.f.target), "original unblocked water target"):
		return false
	if not check(await next_phase(game, "wait", 80), "normal flight reaches wait"):
		return false
	key(KEY_V)
	if not check(not game.f.bail_open, "V closes bail after splash"):
		return false
	if not check(await next_phase(game, "bite", 432), "normal bite before fixed budget"):
		return false
	print("FUJI_BITE seed=%d id=%d depth=%.3f" % [seed_value, game.f.index, game.f.cast_depth_m])
	return true

func land_smelt(game) -> bool:
	left(true)
	left(false)
	if not check(await next_phase(game, "fight", 20), "ordinary bite tap sets real hook"):
		return false
	left(true)
	var lifted := false
	for i in 4200:
		if game.screen == "lift":
			lifted = true
		if game.screen == "result" or (game.screen == "play" and game.f.phase == "idle"):
			break
		await physics_frame
	left(false)
	return check(lifted and game.screen == "result" and game.card.visible,
		"real fight then lift and visible landed card")

func row_for(record: Dictionary) -> Dictionary:
	return {"id": int(record.id), "species": SPECIES, "cm10": roundi(float(record.cm) * 10.0),
		"grams": int(record.grams), "place": String(record.place), "appearance_seed": int(record.get("appearance_seed",0))}

func _normalized_witness_row(row: Variant, catalog_keys: PackedStringArray) -> Dictionary:
	if not row is Dictionary or row.size() != 6 or not row.has("appearance_seed"):
		return {}
	var encoded := Codec.encode([row], catalog_keys)
	if not encoded.ok:
		return {}
	var decoded := Codec.decode(encoded.text, catalog_keys)
	if not decoded.ok or decoded.rows.size() != 1:
		return {}
	return decoded.rows[0]


func mesh_signature(game, expected: Dictionary) -> String:
	var matches := []
	for child in game.tank.get_children():
		var script: Script = child.get_script() as Script
		if script == null or script.resource_path != "res://Specimen.gd":
			continue
		var model: Node3D = child.get("_model")
		if is_instance_valid(model) and model.scene_file_path == MODEL:
			matches.append(child)
	if not check(matches.size() == 1, "one live exact bingeo model, not an aquarium child count"):
		return ""
	var actor: MeshInstance3D = matches[0]
	var model: Node3D = actor.get("_model")
	var rig: Skeleton3D = actor.get("_skeleton")
	var player: AnimationPlayer = actor.get("_player")
	var material: ShaderMaterial = actor.get("coating")
	var scale_expected := clampf(float(expected.cm10) * .1 / 50.0, .51, 1.26)
	if not check(actor.is_inside_tree() and actor.is_visible_in_tree() and game.tank_cam.current
			and actor.scale.is_equal_approx(Vector3.ONE * scale_expected), "real active aquarium model at the recorded size"):
		return ""
	if not check(is_instance_valid(rig) and rig.find_bone("lip") >= 0 and is_instance_valid(player)
			and player.has_animation("Swim") and player.has_animation("Hover") and player.is_playing()
			and is_instance_valid(material), "live imported weighted face/material and animated rig"):
		return ""
	var values := []
	for setting in ["light","saturation","contrast"]:
		var value: Variant = material.get_shader_parameter(setting)
		if not check((value is int or value is float) and is_finite(float(value)), "real phenotype parameter " + setting):
			return ""
		values.append(snappedf(float(value), .000001))
	var tint: Variant = material.get_shader_parameter("tint")
	if not check(tint is Vector3,"actual rendered-material tint parameters exist"):
		return ""
	for channel in [tint.x,tint.y,tint.z]:
		values.append(snappedf(float(channel),.000001))
	return JSON.stringify({"model":model.scene_file_path, "scale":snappedf(actor.scale.x,.000001),
		"body_depth":snappedf(model.scale.y,.000001), "size_class":int(actor.get("size_class")), "skin":values}, "", true, true).sha256_text()

func read_resident(game, expected: Dictionary) -> String:
	var view: Array = game._aquarium_view().fish
	var candidates := []
	for fish in view:
		if int(fish.id) == FISH_ID and fish.place == "tank":
			candidates.append(row_for(fish))
	if not check(candidates == [expected], "exact journal-backed resident identity, length, mass, seed and place"):
		return ""
	return mesh_signature(game, expected)

func take_tank(game) -> bool:
	key(KEY_T)
	await frames(18)
	return check(game.screen == "tank" and game.tank_cam.current, "normal T opens the aquarium")

func files_exact(v2: String, order: String, written: bool) -> bool:
	var have := DirAccess.get_files_at(QA_DIR)
	var want := PackedStringArray()
	if written:
		for path in [SAVE, v2, v2+".bak", order, WITNESS]:
			want.append(String(path).get_file())
	have.sort()
	want.sort()
	return have == want and DirAccess.get_directories_at(QA_DIR).is_empty()

func write_result(game, v2: String, order: String, v1_before: String, v2_before: String) -> void:
	var found := false
	for seed_value in SEEDS:
		if not await cast_to_bite(game, seed_value):
			break
		if game.f.index == FISH_ID:
			found = true
			break
		key(KEY_Q)
		if not check(await next_phase(game, "idle", 10), "real Q restores idle for an ordinary non-target bite"):
			break
	if not check(found and fails == 0, "natural ID10 selected in the fixed seed list"):
		return
	if not await land_smelt(game):
		return
	var pending: Dictionary = game.pending.duplicate()
	if not check(int(pending.get("id",-1)) == FISH_ID and float(pending.get("cm",0.0)) > 0.0
			and is_finite(float(pending.get("cm",0.0))) and int(pending.get("grams",0)) > 0
			and int(pending.get("appearance_seed",0)) > 0, "real card measured ID10 and appearance"):
		return
	check(FileAccess.get_sha256(SAVE) == v1_before and FileAccess.get_sha256(v2) == v2_before
		and not FileAccess.file_exists(order), "no append, checkpoint or reward before disposition")
	check(not game._can_offer_catch_reward(), "extended catch cannot claim Points receipt/reward")
	pending.place = "tank"
	var expected := row_for(pending)
	key(KEY_3)
	await frames(8)
	if not check(game.screen == "play" and game.pending.is_empty() and game.ext_records.size() == 2,
			"real 3 disposition commits exactly one new v2 row"):
		return
	check(row_for(game.ext_records[-1]) == expected and game.records.size() == 1 and game.catch_view().size() == 3,
		"one actual exact committed record and preserved histories")
	var v2_after := FileAccess.get_sha256(v2)
	var order_after := FileAccess.get_sha256(order) if FileAccess.file_exists(order) else ""
	if not check(FileAccess.get_sha256(SAVE) == v1_before and v2_after != v2_before
			and FileAccess.get_sha256(v2+".bak") == v2_before and not order_after.is_empty(),
			"v1 byte-stable, exact prior v2 backup and #90 order checkpoint"):
		return
	check(not game._can_offer_catch_reward() and game._shop_wallet == null, "no Points receipt or wallet")
	if not await take_tank(game):
		return
	var phenotype := read_resident(game, expected)
	if fails or phenotype.is_empty():
		return
	var file := FileAccess.open(WITNESS, FileAccess.WRITE)
	if not check(file != null, "temporary isolated witness opened"):
		return
	file.store_string(JSON.stringify({"pid":OS.get_process_id(), "row":expected, "phenotype":phenotype,
		"v1_hash":v1_before,"v2_before":v2_before,"v2_hash":v2_after,"order_hash":order_after}, "", true, true))
	file.flush()
	check(file.get_error() == OK, "temporary witness committed")
	file.close()
	check(files_exact(v2, order, true), "only approved journal, backup, order and witness paths were created")

func reopen_result(game, v2: String, order: String) -> void:
	var note: Variant = JSON.parse_string(FileAccess.get_file_as_string(WITNESS))
	if not check(note is Dictionary and int(note.get("pid",0)) > 0 and int(note.pid) != OS.get_process_id()
			and note.get("row") is Dictionary, "witness from a separate real writer process"):
		return
	check(files_exact(v2,order,true) and FileAccess.get_sha256(SAVE) == note.v1_hash
		and FileAccess.get_sha256(v2) == note.v2_hash and FileAccess.get_sha256(v2+".bak") == note.v2_before
		and FileAccess.get_sha256(order) == note.order_hash, "startup preserved all file hashes")
	check(game.records.size() == 1 and game.catch_view().size() == 3 and game.ext_records.size() == 2,
		"both real journals and bag history reloaded")
	var expected := _normalized_witness_row(note.row, Collection.keys_for(game.f.catalog))
	if not check(not expected.is_empty() and not game.ext_records.is_empty()
			and row_for(game.ext_records[-1]) == expected, "exact v2 target restored"):
		return
	key(KEY_ENTER)
	await frames(35)
	if not check(game.screen == "play", "normal title exit after cold restart") or not await take_tank(game):
		return
	var visual := read_resident(game, expected)
	check(not visual.is_empty() and visual == note.phenotype,
		"cold-reopened real rig has matching seeded size and body material parameters")
	check(FileAccess.get_sha256(SAVE) == note.v1_hash and FileAccess.get_sha256(v2) == note.v2_hash
		and FileAccess.get_sha256(order) == note.order_hash and files_exact(v2,order,true),
		"the displayed aquarium did not rewrite any history/checkpoint")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or args[0] not in ["write","reopen","points-fixed"] or not isolated_home(args[0]):
		printerr("FUJI_FAIL: refusing unrecognized mode or any non-disposable user directory")
		quit(2)
		return
	var mode: String = args[0]
	var v2 := Collection.path_for(SAVE)
	var order := ResidentOrder.path_for(SAVE)
	if DirAccess.make_dir_recursive_absolute(QA_DIR) != OK or not files_exact(v2,order,mode=="reopen"):
		printerr("FUJI_FAIL: stale or unexpected isolated profile files")
		quit(3)
		return

	var scene := load("res://Lake.tscn") as PackedScene
	if scene == null:
		printerr("FUJI_FAIL: missing actual Lake scene")
		quit(4)
		return
	var game = scene.instantiate()
	game.save_path = SAVE
	game.aquarium_save_path = DECOR
	game._shop_profile_dir = QA_DIR
	game._points_requested = mode == "points-fixed"  # Native preview intent only; no browser credentials.
	check_identical_contract(game)
	if fails:
		game.free()
		quit(5)
		return
	if mode == "write":
		var legacy := Journal.new(SAVE, Collection.LEGACY_CAP)
		check(legacy.append({"id":1,"cm":42.0,"grams":660,"place":"bag"}) == OK, "seed test-only recipient v1 bag row")
		var store := Collection.new(v2, Collection.keys_for(game.f.catalog))
		var prior: Dictionary = store.row_for({"id":9,"cm":6.2,"grams":13,"appearance_seed":5211},"bag")
		check(store.append(prior) == OK, "seed test-only prior floating v2 bag row")
	if fails:
		game.free()
		quit(5)
		return
	var v1_before := FileAccess.get_sha256(SAVE) if FileAccess.file_exists(SAVE) else ""
	var v2_before := FileAccess.get_sha256(v2) if FileAccess.file_exists(v2) else ""
	root.add_child(game) # Start the genuine Lake entrypoint after ensuring private test paths.
	await process_frame
	check(game.screen == "intro" and game.save_path == SAVE and game.aquarium_save_path == DECOR
		and game._shop_profile_dir == QA_DIR, "production title and all isolated stores")
	if mode == "reopen":
		await reopen_result(game,v2,order)
	else:
		var points := mode == "points-fixed"
		preview_all(game,points)
		if fails == 0 and await travel_fuji(game):
			roster(game,points)
			if points:
				check(game._points_requested and not game._points_active and not game._game_records_allowed()
					and game.journal == null and game._shop_wallet == null and game._aquarium_order == null,
					"native protected preview without wallet, journal or checkpoint")
				check(files_exact(v2,order,false), "isolated native Points preview left all save paths absent")
			elif fails == 0:
				await write_result(game,v2,order,v1_before,v2_before)
	game.queue_free()
	await process_frame
	await process_frame
	if mode == "points-fixed":
		check(files_exact(v2,order,false), "teardown left the Points profile clean")
	print("FUJI_ORIGINAL_QA %s pid=%d checks=%d failures=%d" % [mode, OS.get_process_id(), checks, fails])
	quit(0 if fails == 0 else 1)
