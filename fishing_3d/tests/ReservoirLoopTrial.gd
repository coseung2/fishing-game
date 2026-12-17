extends "res://tests/DirectFightTrial.gd"
## CI: (?m)^Reservoir loop: 2 live casts, tank 4, free N at E, bag 7, scene reload, no wallet$
## Test-only 4.6.1 native event replay. A fresh Lake in the same process is not an OS restart,
## browser persistence, a hardware input trace or visual/performance evidence.
## Use the existing disposable Linux checkout in ci/godot_web_gate.py only.
## --reservoir-reopen additionally verifies this same route after a full native process exit.

const JOURNAL := "loop.json"
const LOOP_DONE := "Reservoir loop: 2 live casts, tank 4, free N at E, bag 7, scene reload, no wallet"
var _rows: Array = []
var _first_skin := ""
var _stroke := 0


func _initialize() -> void:
	_loop_run.call_deferred()


func _visit(path: String) -> bool:
	lake = LAKE.instantiate()
	lake.save_path = path.path_join(JOURNAL)
	lake.aquarium_save_path = path.path_join("decor.json")
	lake._shop_profile_dir = path
	root.add_child(lake)
	await physics_frame
	if not _need(lake.screen == "intro" and lake.journal != null and lake.journal.notice.is_empty()
			and lake._uses_ordinary_bait() and lake._shop_wallet == null and not lake._can_offer_catch_reward(),
			"ordinary intro and no owner"):
		return false
	_button(LEFT, true)
	_button(LEFT, false)
	return _need(lake.screen == "play" and lake.f.phase == "idle" and not lake.f.bail_open
		and lake.f.bait == 0 and not lake.f.minnow_equipped and lake.f.beginner, "neutral new visit")


func _observe_throw() -> void:
	var rod: Node3D = lake.gear.rod
	if not rod.visible or not lake.f.bail_open or not rod.has_node("CastingHand"):
		return
	if lake.f.phase == "charge" and rod.rotation.x > .30 and rod.position.z > -.39:
		_stroke = 1
	elif _stroke == 1 and lake.f.phase == "flight" and rod.position.z < -.443 and rod.rotation.x < .08 \
			and lake.gear.line.visible and lake.gear.line.mesh is ImmediateMesh:
		_stroke = 2


func _land(second: bool) -> bool:
	_stroke = 0
	physics_frame.connect(_observe_throw)
	# The inherited route uses the actual R dock shortcut, walks W to the head
	# and presses V, then LMB for 18 ticks. Same seed, different free bait.
	var accepted: bool = await _cast(STRAIGHT, second)
	physics_frame.disconnect(_observe_throw)
	if not accepted or not _need(_stroke == 2 and lake.f.bail_open and lake.ring_time == 0.0
			and lake.ring_at.is_equal_approx(lake.f.target) and lake.gear.bob.visible
			and lake.gear.rod.position.is_equal_approx(Vector3(.29, -.33, -.39))
			and not lake.f._managed_cast and lake.f._cast_loadout.line_strength == 102, "stroke and splash"):
		return false
	_tap(KEY_V)
	if not (await _until("play", "bite", 305)):
		return false
	await _ticks(6)
	var start := _xz(lake.p.position)
	_button(RIGHT, true)
	_key(KEY_W, true, true)
	await _ticks(10)
	_key(KEY_W, false, true)
	if not _need(lake.f.phase == "fight" and not lake.f.bail_open and lake.f.pulling
			and lake.p.is_on_floor() and _xz(lake.p.position).y < start.y - .16
			and lake.f.line_delta < 0.0, "RMB hook and real forward step under load"):
		return false
	var specimen: Node3D = lake.landing.specimen
	await _ticks(8)
	_button(LEFT, true)
	await _ticks(4)
	if not _need(lake.f.held and lake.f.pulling and lake.f.tech.lift > .65 and not lake.f.tech.winding,
			"lift wins chord"):
		return false
	_button(RIGHT, false)
	await _ticks(21)
	if not _need(lake.f.held and not lake.f.pulling and lake.f.tech.winding, "lower and wind"):
		return false
	if not (await _until("lift", "idle", 2400)):
		return false
	_button(LEFT, false)
	if not _need(lake.f.state.result == "caught" and lake.landing.origin.z < 23.0, "natural landing"):
		return false
	if not (await _until("result", "idle", 240)):
		return false
	return _need(mask == 0 and lake.card.visible and lake.card._shop_rewards == Vector2i.ZERO
		and is_instance_valid(specimen) and lake.landing.specimen == specimen
		and lake.pending.get("id") == (7 if second else 4) and lake.pending.cm > 0 and lake.pending.grams > 0,
		"same live specimen on undecided card")


func _checkpoint(folder: DirAccess) -> bool:
	# The ordinary journal commits sorted full-precision JSON. Check the bytes
	# as well as the fresh in-memory view, which reloads JSON numbers as floats.
	var path := folder.get_current_dir().path_join(JOURNAL)
	var names := folder.get_files()
	var count := _rows.size()
	if not _need(folder.get_directories().is_empty() and names.size() == count and lake.records.size() == count
			and lake.tank.get_child_count() == (3 if count == 0 else 4)
			and lake._shop_wallet == null and not lake._can_offer_catch_reward(), "isolated file and stock count"):
		return false
	if count == 0:
		return true
	var payload := JSON.stringify(_rows, "", true, true)
	if not _need(names.has(JOURNAL) and FileAccess.get_sha256(path) == payload.sha256_text()
			and (lake.records == _rows or lake.records == JSON.parse_string(payload)),
			"exact live rows and disk bytes"):
		return false
	return count == 1 or _need(names.has(JOURNAL + ".bak")
		and FileAccess.get_sha256(path + ".bak") == JSON.stringify([_rows[0]], "", true, true).sha256_text(),
		"second choice preserved first-generation bytes")


func _choose(folder: DirAccess, second: bool) -> bool:
	if not (await _land(second)) or not _checkpoint(folder):
		return false
	var caught: Dictionary = lake.pending.duplicate(true)
	if not second:
		var skin: Texture2D = lake.landing.specimen.coating.get_shader_parameter("skin_tex")
		_first_skin = skin.resource_path
	var code := KEY_1 if second else KEY_3
	_tap(code)
	_tap(code) # Obsolete second choice must not add another row.
	await _ticks(2)
	caught.place = "bag" if second else "tank"
	_rows.append(caught)
	return _need(caught.size() == 4 and lake.screen == "play" and lake.f.phase == "idle"
		and lake.pending.is_empty() and not lake.card.visible and not lake.f.bail_open,
		"single explicit uncredited disposition") and _checkpoint(folder)


func _inspect_tank() -> bool:
	_tap(KEY_T)
	await process_frame
	if not _need(lake.screen == "tank" and root.get_camera_3d() == lake.tank_cam
			and lake.tank.get_child_count() == 4, "one resident in the actual aquarium"):
		return false
	var resident = lake.tank.get_child(3)
	var skin: Texture2D = resident.coating.get_shader_parameter("skin_tex")
	var before: Vector3 = resident.position
	await _ticks(6)
	await process_frame
	if not _need(not _first_skin.is_empty() and skin.resource_path == _first_skin
			and is_equal_approx(resident.scale.x, clampf(float(_rows[0].cm) / 50, .51, 1.26))
			and resident.position.distance_to(before) > .001, "first catch skin, size and motion"):
		return false
	_tap(KEY_ESCAPE)
	if not _need(lake.screen == "pause", "aquarium exits safely"):
		return false
	_tap(KEY_ENTER)
	return _need(lake.screen == "play" and lake.f.phase == "idle", "resume without casting")


func _counter_visit() -> bool:
	# Same west-door path as DirectFightTrial, without substituting a new Lake.
	_tap(KEY_R)
	await _ticks(39)
	_key(KEY_S, true, true)
	await _ticks(54)
	_key(KEY_S, false, true)
	await _ticks(18)
	_key(KEY_D, true, true)
	_key(KEY_S, true, true)
	await _ticks(90)
	_key(KEY_S, false, true)
	_key(KEY_D, false, true)
	await _ticks(18)
	_key(KEY_D, true, true)
	await _ticks(80)
	_key(KEY_D, false, true)
	await _ticks(18)
	for _i in 3:
		_turn(PI / (6.0 * .0024))
	await _ticks(2)
	if not _need(lake.p.is_on_floor() and lake._can_open_shop(), "walk to actual counter"):
		return false
	_tap(KEY_N)
	_tap(KEY_E)
	var shop: Node = lake.station_shop
	_tap(KEY_B) # Must not leak through the modal.
	if not _need(lake.screen == "shop" and lake.f.minnow_equipped and lake.f.bait == 0
			and shop._summary.text == "무료 작은 물고기 미끼 · 기본 낚싯줄"
			and shop._shrimp_buy.disabled and shop._line_buy.disabled and shop._shrimp_equip.disabled
			and shop._worm_equip.disabled and shop._starter_equip.disabled
			and lake._shop_wallet == null and not lake._can_offer_catch_reward(), "free bait, read-only gear"):
		return false
	_tap(KEY_ESCAPE)
	if not _need(lake.screen == "pause", "exit store to pause"):
		return false
	_tap(KEY_ENTER)
	return _need(lake.screen == "play" and lake.f.minnow_equipped and not lake.f.bail_open
		and not lake.pointer.down and not lake._right_down, "return with no inherited cast")


func _route(folder: DirAccess) -> bool:
	if not (await _visit(folder.get_current_dir())) or not _checkpoint(folder):
		return false
	if not (await _choose(folder, false)) or not (await _inspect_tank()):
		return false
	if not (await _counter_visit()) or not _checkpoint(folder):
		return false
	if not (await _choose(folder, true)):
		return false
	# Destroy every game object. Re-open this same throwaway journal via _ready.
	lake.free()
	if not (await _visit(folder.get_current_dir())) or not _checkpoint(folder):
		return false
	return (await _review_collection()) and _checkpoint(folder) and _need(casts == 2 and joins > 80 and mask == 0,
		"two complete fights, no orphan input")


func _review_collection() -> bool:
	_tap(KEY_I)
	if not _need(lake.screen == "bag" and lake.title.text.contains("1마리")
			and lake.hint.text.contains("%s     1마리" % lake.f.catalog[7].name), "only second fish in bag"):
		return false
	_tap(KEY_ENTER)
	_tap(KEY_J)
	if not _need(lake.screen == "book" and lake.status.text.contains("종 중 2종 발견"), "two discovered"):
		return false
	_tap(KEY_ENTER)
	return await _inspect_tank()


func _reopen(folder: DirAccess) -> bool:
	var path := folder.get_current_dir().path_join(JOURNAL)
	# Compare to the live catches, not a new reference manufactured after loading.
	if (not folder.get_directories().is_empty() or folder.get_files().size() != 2
			or not folder.file_exists(JOURNAL) or not folder.file_exists(JOURNAL + ".bak")
			or folder.is_link(JOURNAL) or folder.is_link(JOURNAL + ".bak")
			or FileAccess.get_sha256(path) != OS.get_environment("QA_LOOP_SHA")
			or FileAccess.get_sha256(path + ".bak") != OS.get_environment("QA_LOOP_BAK")):
		return false
	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if (not saved is Array or saved.size() != 2 or not saved[0] is Dictionary or not saved[1] is Dictionary
			or saved[0].get("id") != 4 or saved[0].get("place") != "tank"
			or saved[1].get("id") != 7 or saved[1].get("place") != "bag"
			or JSON.parse_string(FileAccess.get_file_as_string(path + ".bak")) != [saved[0]]):
		return false
	_rows = saved
	_first_skin = OS.get_environment("QA_LOOP_SKIN")
	if not (await _visit(folder.get_current_dir())) or not _need(lake.records == _rows, "fresh process rows"):
		return false
	return (await _review_collection()) and _need(casts == 0 and mask == 0 and lake.records == _rows
		and lake._shop_wallet == null and not lake._can_offer_catch_reward(), "reopen without recast or reward")


func _process_phase(args: PackedStringArray, data: String) -> bool:
	if (args.size() != 2 or args[0] not in ["seed", "reopen"] or args[1].length() != 32
			or data != OS.get_environment("HOME").path_join("data/qa-loop-" + args[1])
			or Engine.get_version_info().hash != "14d19694e0c88a3f9e82d899a0400f27a24c176e"
			or OS.get_user_data_dir() != data.path_join("godot/app_userdata/Evening Angler")):
		return false
	for digit in args[1]:
		if not "0123456789abcdef".contains(digit):
			return false
	var base := DirAccess.open(data)
	if base == null or base.is_link("pair"):
		return false
	var folder := DirAccess.open(data.path_join("pair"))
	if folder == null:
		return false
	folder.include_hidden = true
	if args[0] == "reopen":
		if not (await _reopen(folder)):
			return false
		print("RESERVOIR_REOPEN ", OS.get_process_id())
	else:
		if not folder.get_files().is_empty() or not folder.get_directories().is_empty():
			return false
		if not (await _route(folder)):
			return false
		print("RESERVOIR_SEED ", OS.get_process_id(), " ", JSON.stringify(_rows, "", true, true).sha256_text(),
			" ", JSON.stringify([_rows[0]], "", true, true).sha256_text(), " ", _first_skin)
	return true


func _loop_run() -> void:
	var home := OS.get_environment("HOME")
	var data := OS.get_environment("XDG_DATA_HOME")
	var args := OS.get_cmdline_user_args()
	if (DisplayServer.get_name() != "headless" or not OS.has_feature("linux")
			or Engine.get_version_info().hex != 0x040601 or Engine.physics_ticks_per_second != 60
			or not home.is_absolute_path() or not home.get_file().begins_with("fishing-gate-")
			or (args.is_empty() and data != home.path_join("data")) or not OS.get_user_data_dir().begins_with(data + "/")
			or ProjectSettings.globalize_path("res://project.godot") != home.path_join("fishing_3d/project.godot")):
		printerr("ReservoirLoopTrial requires the isolated Linux CI copy.")
		quit(2)
		return
	if not args.is_empty():
		var ok := await _process_phase(args, data)
		if is_instance_valid(lake):
			for code in [KEY_W, KEY_S, KEY_D]:
				_key(code, false, true)
			lake.free()
		if ok and fault.is_empty():
			if args[0] == "seed":
				print(LOOP_DONE)
			quit(0)
		else:
			quit(1)
		return
	var folder := DirAccess.create_temp("sanbit-loop-" + Crypto.new().generate_random_bytes(12).hex_encode(), true)
	if folder == null:
		quit(2)
		return
	folder.include_hidden = true
	if not folder.get_files().is_empty() or not folder.get_directories().is_empty():
		quit(2)
		return
	var path := folder.get_current_dir()
	var passed: bool = await _route(folder)
	for code in [KEY_W, KEY_S, KEY_D]:
		_key(code, false, true)
	lake.free()
	for file in [JOURNAL, JOURNAL + ".bak"]:
		if folder.file_exists(file) and folder.remove(file) != OK:
			passed = false
	folder = null
	if DirAccess.remove_absolute(path) != OK or not passed:
		quit(1)
		return
	print(LOOP_DONE)
	quit(0)
