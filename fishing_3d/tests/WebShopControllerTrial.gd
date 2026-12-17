extends SceneTree
## Standalone native harness. Transport replies are fakes, canonical Wallet,
## Journal and Store bytes/promotions are actual in an explicitly empty root.
const Controller := preload("res://scripts/shop/WebShopController.gd")
const Store := preload("res://scripts/shop/WebShopFileStore.gd")
const Admission := preload("res://scripts/shop/ShopWalletAdmission.gd")
const Wallet := preload("res://scripts/shop/ShopWallet.gd")
const Catalog := preload("res://scripts/shop/ShopCatalog.gd")
const Genesis := preload("res://scripts/shop/ShopWebGenesis.gd")
const Point := preload("res://scripts/shop/ShopWebCheckpoint.gd")
const Journal := preload("res://scripts/save/CatchJournal.gd")
const BINDING := "1234567890abcdef1234567890abcdef1234567890abcdef1234567890abcdef"


class ScratchStore extends Store:
	var root := ""
	var mode := ""
	var target_fault := ""
	var promotes := 0

	func _runtime_profile_root() -> String:
		return root

	func _rename(staged: String, dest: String) -> Error:
		promotes += 1
		if dest.get_file() == target_fault and mode == "before":
			return ERR_FILE_CANT_WRITE
		if dest.get_file() == target_fault and mode == "foreign-temp":
			var f := FileAccess.open(staged, FileAccess.WRITE)
			if f:
				f.store_string("unknown stage owner fixture")
				f.close()
			return ERR_FILE_CANT_WRITE
		var error := super._rename(staged, dest)
		if error == OK and dest.get_file() == target_fault and mode == "false-after":
			return ERR_FILE_CANT_WRITE
		return error


class FixtureController extends Controller:
	var fixture: ScratchStore
	var live := true
	var scope := BINDING
	var lease := Crypto.new().generate_random_bytes(16).hex_encode()
	var first := true
	var now := 1000
	var requests: Array[Dictionary] = []
	var highest := 0
	var monotonic := true
	var deny_inline := false

	func _make_store() -> Store:
		return fixture

	func _owner_active() -> bool:
		return live

	func _scope_binding() -> String:
		return scope

	func _live_lease_id() -> String:
		return lease if live else ""

	func _first_origin_allowed() -> bool:
		return first

	func _clock() -> int:
		return now

	func _request_wallet(number: int, catch_requested: bool, receiver: Callable) -> bool:
		return _queue(number, 1, catch_requested, receiver)

	func _request_genesis(number: int, receiver: Callable) -> bool:
		return _queue(number, 2, true, receiver)

	func _queue(number: int, version: int, include_catch: bool, receiver: Callable) -> bool:
		monotonic = monotonic and number == highest + 1
		highest = number
		var packet := {"seq": number, "version": version, "catch": include_catch, "callback": receiver}
		requests.append(packet)
		if deny_inline:
			var matching := {}
			var local: Dictionary = fixture.capture()["hashes"]
			for key in local:
				matching[key] = {"present": local[key] != null, "sha256": "" if local[key] == null else local[key]}
			receiver.call({"seq": number, "version": version, "status": "ok", "files": matching})
			return false
		return true


var _root := ""
var _store: ScratchStore
var _checks := 0
var _fail := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_root = ProjectSettings.globalize_path("user://").trim_suffix("/")
	var args := OS.get_cmdline_user_args()
	if _root != OS.get_environment("SANBIT_CONTROLLER_QA_ROOT") or not "/controller-profile-" in _root or args.size() != 1:
		push_error("Require an explicitly isolated controller-profile root and test mode")
		quit(2)
		return
	_store = ScratchStore.new()
	_store.root = _root
	match args[0]:
		"flow": _flow()
		"reopen": _reopen()
		"foreign-temp": _foreign_temp()
		"denied": _denied()
		"catch-drift": _catch_drift()
		"catch-foreign": _catch_foreign()
		"catch-local-post": _catch_local_post()
		"catch-vanishes": _catch_vanishes()
		"grant-foreign-post": _grant_foreign_post()
		_:
			quit(2)
			return
	print("WEB_SHOP_CONTROLLER_TRIAL: %s pid=%d checks=%d failures=%d; scripted browser witnesses" %
		[args[0], OS.get_process_id(), _checks, _fail])
	quit(0 if _fail == 0 else 1)


func _expect(flag: Variant, label: String) -> void:
	_checks += 1
	if not flag:
		_fail += 1
		push_error(label)


static func _reply_bytes(request: Dictionary, raw: Dictionary, status: String = "ok") -> Dictionary:
	var keys := ["marker", "slot_a", "slot_b"]
	if request.version == 2:
		keys.append("genesis")
	if request["catch"]:
		keys.append("catch")
	var found := {}
	for key in keys:
		var has: bool = raw[key] != null
		var sha := ""
		if has:
			var ctx := HashingContext.new()
			ctx.start(HashingContext.HASH_SHA256)
			if not raw[key].is_empty():
				ctx.update(raw[key])
			sha = ctx.finish().hex_encode()
		found[key] = {"present": has, "sha256": sha}
	return {"seq": request.seq, "version": request.version, "status": status, "files": found}


func _new(first := true) -> FixtureController:
	var controller := FixtureController.new()
	controller.fixture = _store
	controller.first = first
	return controller


func _raw() -> Dictionary:
	return _store.capture()["files"]


func _watch(c: FixtureController, version: int, catch_expected: bool) -> Dictionary:
	c.pump()
	_expect(c.requests.size() == 1 and c.monotonic, "exactly one global transport request, strictly increasing")
	var req: Dictionary = c.requests.pop_front()
	_expect(req.version == version and req["catch"] == catch_expected, "expected readonly protocol and fixed catch coverage")
	c.pump()
	_expect(c.requests.is_empty(), "waiting doesn't open a second request")
	return req


func _send(c: FixtureController, req: Dictionary, raw: Dictionary, status := "ok") -> void:
	req.callback.call(_reply_bytes(req, raw, status))
	c.pump()


func _enter_fresh(c: FixtureController) -> void:
	_expect(c.start() and c.view().phase == "initializing", "live trusted fixture owner checks boot")
	var req := _watch(c, 2, true)
	_send(c, req, _raw())
	_expect(c.view().can_activate and c.view().phase == "activation_required", "exact all-absent proof allows explicit first only")
	_expect(c.request_first_activation() and not c.request_first_activation(), "one deliberate activation")
	_expect(c.view().wallet.is_empty() and c.view().cast_loadout == Catalog.free_loadout(), "no wallet or premium before seal")
	c.pump()
	_expect(_raw().genesis != null and _raw().slot_a == null, "first local permit writes Genesis only")
	var local_pending := _raw()
	req = _watch(c, 2, true)
	var old := local_pending.duplicate()
	old.genesis = null
	_send(c, req, old)
	c.pump()
	_expect(_raw().slot_a == null and c.requests.is_empty(), "old persisted snapshot cannot create a seed")
	c.now += Genesis.POLL_MS
	req = _watch(c, 2, true)
	_send(c, req, local_pending)


func _finish_genesis(c: FixtureController, writes: int) -> void:
	for i in writes:
		c.pump()
		_expect(not c.view().can_transact and not c.request_line_purchase(), "no buys or equip while creating each canonical file")
		var req := _watch(c, 2, true)
		_send(c, req, _raw())
	c.pump()  # Pure certified seal hands off to separate checkpoint open.
	var last_v2 := c.highest
	var read := _watch(c, 1, true)
	_expect(read.seq == last_v2 + 1, "first v1 request immediately follows v2 in global transport order")
	_expect(not c.view().can_transact, "certified seal alone still cannot spend before v1 checkpoint")
	_send(c, read, _raw())
	_expect(c.view().phase == "ready" and c.view().can_transact, "same sealed canonical files independently admitted under checkpoint")


func _open_ready() -> FixtureController:
	var c := _new(false)
	_expect(c.start(), "new live fixture epoch; no fresh-origin auto reset")
	var req := _watch(c, 2, true)
	_send(c, req, _raw())
	_finish_genesis(c, 0)
	return c


func _flow() -> void:
	_expect(not Controller.new().start() and Store.new().capture().is_empty(), "production classes inert on default native runtime")
	if _raw().values().any(func(v): return v != null):
		push_error("Refuse preexisting canonical fixture")
		_fail += 1
		return
	_path_negative_controls()
	var c := _new()
	_enter_fresh(c)
	_store.target_fault = Wallet.FILE_A
	_store.mode = "false-after"
	c.pump()
	_expect(_raw().slot_a != null and _raw().slot_b == null and not c.view().can_transact,
		"false local rename report still waits for exact newly written A")
	var read := _watch(c, 2, true)
	_send(c, read, _raw())
	_store.target_fault = Wallet.FILE_B
	_store.mode = "before"
	var retained: Dictionary = _store.capture()["hashes"]
	c.pump()
	_expect(c.view().phase == "blocked" and c.view().outcome_unknown and not c.start(),
		"failed B blocks, no implicit restart or second attempt")
	_expect(_store.capture()["hashes"] == retained and not FileAccess.file_exists("user://" + Store.SLOT_STAGE),
		"only exact own unpromoted temp removed; A and all prior records preserved")
	c.pump()
	_expect(c.requests.is_empty(), "failed controller never resubmits")
	c.live = false
	_store.mode = ""
	var resumed := _new(false)
	_expect(resumed.start(), "fresh synthetic lease can check known genesis")
	read = _watch(resumed, 2, true)
	_send(resumed, read, _raw())
	_finish_genesis(resumed, 3)  # B, marker, seal; never overwrite A.
	_expect(resumed.view().wallet.generation == 0 and resumed.view().wallet.balance == 0, "exact empty activated wallet")
	var genesis: PackedByteArray = _raw().genesis
	var j := Journal.new(Store.CATCH_PATH, 5)
	for i in 3:
		_grant(resumed, j, i)
	_expect(resumed.view().wallet.balance == 24 and _raw().genesis == genesis, "three unique 8-point caught receipts, same immutable genesis")
	_release_and_unchanged_failure(resumed, j)

	# An abandoned reply after matching reads isn't an authorization.
	var before := _raw()
	_expect(resumed.request_line_purchase(), "explicit line intent")
	read = _watch(resumed, 1, true)
	_send(resumed, read, before, "aborted")
	_expect(resumed.view().phase == "blocked" and resumed.view().wallet.balance == 24
		and resumed.take_confirmation().is_empty() and _raw() == before, "aborted base cannot mutate or report charge")
	resumed.live = false

	var buyer := _open_ready()
	_expect(buyer.request_line_purchase() and not buyer.request_line_purchase(), "one explicit purchase only")
	read = _watch(buyer, 1, true)
	_send(buyer, read, _raw())
	buyer.pump()
	var funded := _raw()
	var local: Dictionary = Admission.new("user://", true).inspect().wallet.snapshot()
	_expect(local.owns_reinforced and local.balance == 0 and buyer.view().wallet.balance == 24
		and not buyer.view().wallet.owns_reinforced and buyer.view().cast_loadout.line_strength == 102,
		"actual local debit and line remain invisible before durable witness")
	buyer.live = false
	buyer.pump()
	_expect(buyer.view().phase == "blocked" and buyer.view().outcome_unknown and buyer.take_confirmation().is_empty()
		and _raw() == funded, "lease loss after local mutation neither retries nor claims success/refund")

	var leaked := _new(false)
	_expect(leaked.start(), "fresh lease can't trust mounted local data without matching evidence")
	read = _watch(leaked, 2, true)
	_send(leaked, read, before)
	_expect(leaked.view().phase == "blocked" and leaked.view().wallet.is_empty(), "current local g4 vs confirmed old g3 is unknown")
	leaked.live = false
	var restored := _open_ready()
	_expect(restored.view().wallet.owns_reinforced and restored.view().wallet.generation == 4
		and restored.view().cast_loadout.line_strength == 108 and restored.take_confirmation().is_empty()
		and not restored.request_line_purchase(), "fresh corroborated canonical buy is restored without replay or previous click success")
	_equip(restored, Catalog.STARTER_LINE)
	_equip(restored, Catalog.REINFORCED_LINE)
	_expect(restored.view().wallet.generation == 6 and restored.view().cast_loadout.bait == Catalog.WORM
		and restored.view().cast_loadout.line_strength == 108 and not restored.view().shrimp_available,
		"fully acknowledged line/existing worm only")
	var completed: Dictionary = _store.capture()["hashes"]
	_expect(restored.request_line_equip(Catalog.STARTER_LINE), "bounded pending operation")
	read = _watch(restored, 1, true)
	restored.now += Point.DEADLINE_MS
	restored.pump()
	_send(restored, read, _raw())
	_expect(restored.view().phase == "blocked" and restored.view().outcome_unknown
		and _store.capture()["hashes"] == completed and restored.take_confirmation().is_empty(),
		"expired previous read cannot authorize, mount remains byte identical")
	print("CONTROLLER_FINAL ", completed)


func _record(c: FixtureController, journal: Journal, row: Dictionary, stale_callback := false) -> void:
	var before := _raw()
	var generation: int = c.view().wallet.generation
	var permit := c.begin_catch_record(row)
	_expect(not permit.is_empty() and c.view().phase == "pending" and c.view().cast_loadout == Catalog.free_loadout()
		and c.begin_catch_record(row).is_empty() and not c.request_next_grant(),
		"same controller owns one real catch append; all further writes remain blocked")
	_expect(journal.append(row) == OK and _raw()["catch"] != before["catch"], "real canonical fixture catch")
	_expect(not c.finish_catch_record("wrong", true) and c.finish_catch_record(permit, true)
		and not c.finish_catch_record(permit, true) and c.take_confirmation().is_empty(),
		"only exact issued permit can queue one disclosure; no local success")
	var req := _watch(c, 1, true)
	_send(c, req, before)
	_expect(c.view().phase == "pending" and c.take_confirmation().is_empty(),
		"only exact immediately previous completed whole state can still wait")
	c.now += Point.POLL_MS
	var next := _watch(c, 1, true)
	if stale_callback:
		req.callback.call(_reply_bytes(req, _raw()))
		c.pump()
		_expect(c.view().phase == "pending" and c.take_confirmation().is_empty() and c.requests.is_empty(),
			"stale callback after reissue cannot consume current request")
	_send(c, next, _raw())
	var event := c.take_confirmation()
	_expect(c.view().phase == "ready" and c.view().wallet.generation == generation
		and event == {"kind": "record_catch", "id": permit, "generation": generation}
		and c.take_confirmation().is_empty(), "exact append observed once without modifying the wallet")


func _grant(c: FixtureController, journal: Journal, i: int) -> void:
	var id := "%032x" % (i + 1)
	_record(c, journal, {"id": 4, "cm": 36.6, "grams": 522, "place": "bag", "receipt_id": id}, i == 0)
	_expect(c.request_next_grant() and not c.request_next_grant(), "only one grant from a confirmed real outbox")
	var before := _raw()
	var req := _watch(c, 1, true)
	_send(c, req, before)
	c.pump()
	_expect(_raw() != before and _raw()["catch"] == before["catch"]
		and c.view().wallet.balance == i * 8 and c.view().cast_loadout.line_strength == 102,
		"local grant exact but old acknowledged balance until same catch and new wallet post proof")
	req = _watch(c, 1, true)
	_send(c, req, _raw())
	_expect(c.view().wallet.balance == (i + 1) * 8 and c.view().wallet.generation == i + 1, "only exact observed post publishes reward")
	var outcome := c.take_confirmation()
	_expect(outcome.get("id") == id and outcome.get("kind") == "grant" and c.take_confirmation().is_empty(),
		"individual durable receipt event features same stable ID once")
	_expect(not c.request_next_grant(), "never re-award prior exact receipts")


func _release_and_unchanged_failure(c: FixtureController, journal: Journal) -> void:
	var row := {"id": 3, "cm": 31.2, "grams": 293, "place": "release"}
	var before := _raw()
	_record(c, journal, row)
	var after := _raw()
	for key in ["genesis", "marker", "slot_a", "slot_b"]:
		_expect(before[key] == after[key], "recorded release does not mutate " + key)
	_expect(not c.request_next_grant(), "confirmed recorded release never creates a reward")
	var permit := c.begin_catch_record(row)
	_expect(not permit.is_empty() and not c.finish_catch_record(permit, false)
		and c.view().phase == "pending" and c.take_confirmation().is_empty(),
		"unfinished/failed append never claims success or permits another write on local assertion")
	var req := _watch(c, 1, true)
	_send(c, req, after)
	_expect(c.view().phase == "ready" and c.take_confirmation().is_empty() and _raw() == after,
		"one completed exact unchanged read can restore ready without acknowledging any catch")


func _equip(c: FixtureController, line: String) -> void:
	var before := _raw()
	var old: String = c.view().wallet.equipped_line
	_expect(c.request_line_equip(line), "explicit fixed-line equip")
	var req := _watch(c, 1, true)
	_send(c, req, before)
	c.pump()
	_expect(c.view().wallet.equipped_line == old and c.view().cast_loadout.line_strength == 102,
		"new line not effective before proof; old display only")
	req = _watch(c, 1, true)
	_send(c, req, _raw())
	var event := c.take_confirmation()
	_expect(c.view().wallet.equipped_line == line and event.kind == "equip_line"
		and event.line == line and c.take_confirmation().is_empty(), "one exact acknowledged gear result")


func _write_fixture(path: String, contents: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	_expect(file != null and file.store_string(contents), "write isolated path negative")
	if file:
		file.close()


func _path_negative_controls() -> void:
	var aliased := "user://SANBIT_SHOP_V1-A.JSON"
	_write_fixture(aliased, "wrong case")
	_expect(_store.capture().is_empty(), "case alias never read")
	_expect(DirAccess.remove_absolute(aliased) == OK, "clean owned alias")
	var wrong := "user://" + Admission.MARKER
	_expect(DirAccess.make_dir_absolute(wrong) == OK and _store.capture().is_empty(), "directory under canonical key refused")
	_expect(DirAccess.remove_absolute(wrong) == OK, "clean owned directory")
	var fixture := "user://link-target.txt"
	_write_fixture(fixture, "fixture symlink target")
	var dir := DirAccess.open("user://")
	var alias := "user://root-link"
	_expect(dir.create_link(_root, ProjectSettings.globalize_path(alias)) == OK, "fixture symlink for root check")
	var symlinked_root := ScratchStore.new()
	symlinked_root.root = ProjectSettings.globalize_path(alias)
	_expect(symlinked_root.capture().is_empty(), "ancestor alias/root link isn't an eligible mount")
	_expect(DirAccess.remove_absolute(alias) == OK, "clean owned link only")
	_expect(dir.create_link(ProjectSettings.globalize_path(fixture), ProjectSettings.globalize_path(wrong)) == OK
		and _store.capture().is_empty(), "file symlink under canonical key refused")
	_expect(DirAccess.remove_absolute(wrong) == OK and DirAccess.remove_absolute(fixture) == OK, "clean only owned test symlink and file")
	var tmp := "user://sanbit_shop_v1-stage-abcdef.tmp"
	_write_fixture(tmp, "stale wallet stage")
	_expect(_store.capture().is_empty(), "foreign known staging debris blocks")
	_expect(DirAccess.remove_absolute(tmp) == OK, "clear deliberate fixture only")
	var catch_temp := Store.CATCH_PATH + ".bak.tmp"
	_write_fixture(catch_temp, "unknown backup-copy stage")
	_expect(_store.capture().is_empty(), "catch backup-stage ambiguity blocks the owner read")
	_expect(DirAccess.remove_absolute(catch_temp) == OK, "clear disposable backup stage")
	var before := _store.capture()
	var forged := {"target": "slot_a", "bytes": "not the wallet seed".to_utf8_buffer(), "replace_only_sha256": null}
	_expect(_store.promote_genesis(forged, before["hashes"], func(): return true) == ERR_INVALID_DATA and _store.capture() == before,
		"the fixed executor also rejects an unowned or noncanonical seed permit")


func _reopen() -> void:
	var current: Dictionary = _store.capture()["hashes"]
	var c := _open_ready()
	_expect(c.view().wallet.generation == 6 and c.view().wallet.balance == 0 and c.view().cast_loadout.line_strength == 108,
		"new Godot process verifies durable local files with same normal worm line")
	_expect(not c.request_next_grant() and not c.request_line_purchase() and c.take_confirmation().is_empty()
		and _store.capture()["hashes"] == current, "restart read-only and no duplicate funds or pending confirmation")
	print("CONTROLLER_FINAL ", current)


func _foreign_temp() -> void:
	if _raw().values().any(func(v): return v != null):
		_expect(false, "fixture must start empty")
		return
	var c := _new()
	_enter_fresh(c)
	_store.mode = "foreign-temp"
	_store.target_fault = Wallet.FILE_A
	c.pump()
	var path := "user://" + Store.SLOT_STAGE
	_expect(c.view().phase == "blocked" and c.view().outcome_unknown and FileAccess.get_file_as_string(path) == "unknown stage owner fixture",
		"failed promotion cannot remove changed/unknown temp")
	_expect(not FileAccess.file_exists("user://" + Wallet.FILE_A) and not FileAccess.file_exists("user://" + Wallet.FILE_B)
		and not FileAccess.file_exists("user://" + Admission.MARKER), "no later unauthorized promotions")
	c.live = false
	var again := _new(false)
	_expect(not again.start() and again.view().phase == "blocked", "ambiguous prior stage not recoverable by resetting")
	_expect(FileAccess.get_file_as_string(path) == "unknown stage owner fixture", "unsafe stage preserved byte-for-byte")


func _denied() -> void:
	var original := _raw()
	var c := _new()
	c.deny_inline = true
	_expect(c.start(), "read is attempted on fixture")
	c.pump()
	c.pump()
	_expect(c.view().phase == "blocked" and not c.request_first_activation() and _raw() == original, "matching inline callback cannot rescue denied bridge")
	var malformed := _new()
	_expect(malformed.start(), "separate fixture read")
	var req := _watch(malformed, 2, true)
	var wrong := _reply_bytes(req, original)
	wrong.version = 1
	req.callback.call(wrong)
	malformed.pump()
	_expect(malformed.view().phase == "blocked" and _raw() == original, "wrong observer protocol never authorizes")
	var changed := _new()
	_expect(changed.start(), "read on exact scope")
	req = _watch(changed, 2, true)
	changed.scope = "9".repeat(64)
	_send(changed, req, original)
	_expect(changed.view().phase == "blocked" and _raw() == original, "origin binding change never consumes same bytes")
	var replaced := _new()
	_expect(replaced.start(), "qualified exact fixture lease")
	req = _watch(replaced, 2, true)
	replaced.lease = "a".repeat(32) if replaced.lease != "a".repeat(32) else "b".repeat(32)
	_send(replaced, req, original)
	_expect(replaced.view().phase == "blocked" and _raw() == original,
		"owner cannot swap leases under same scope and still consume old reply")


func _catch_drift() -> void:
	var c := _open_ready()
	var j := Journal.new(Store.CATCH_PATH, 5)
	var base: Dictionary = _store.capture()["hashes"]
	var newest := {"id": 4, "cm": 37.2, "grams": 701, "place": "tank", "receipt_id": "1434567890abcdef1234567890abcdef"}
	_record(c, j, newest)
	_expect(c.request_next_grant(), "new confirmed eligible catch queues against exact current primary")
	var req := _watch(c, 1, true)
	_send(c, req, _raw())
	var another := {"id": 3, "cm": 31.2, "grams": 293, "place": "release"}
	_expect(j.append(another) == OK, "advance canonical catch bytes between witness and local wallet permit")
	var after_catch: Dictionary = _store.capture()["hashes"]
	c.pump()
	_expect(c.view().phase == "blocked" and c.view().outcome_unknown and c.view().wallet.generation == 6
		and c.view().cast_loadout == Catalog.free_loadout() and c.take_confirmation().is_empty(),
		"old caught bytes cannot authorize any wallet write after catch source changes")
	_expect(_store.capture()["hashes"] == after_catch and after_catch["slot_a"] == base["slot_a"]
		and after_catch["slot_b"] == base["slot_b"] and after_catch["catch"] != base["catch"],
		"new catches are preserved and both wallet generations stay byte-identical")

func _catch_foreign() -> void:
	var c := _open_ready()
	var j := Journal.new(Store.CATCH_PATH, 5)
	var row := {"id": 3, "cm": 31.2, "grams": 293, "place": "release"}
	var permit := c.begin_catch_record(row)
	_expect(not permit.is_empty() and j.append(row) == OK and c.finish_catch_record(permit, true),
		"one known local release before mismatched durable response")
	var req := _watch(c, 1, true)
	var canonical := _raw()
	var alien := canonical.duplicate()
	alien["catch"] = "[{}]".to_utf8_buffer()
	_send(c, req, alien)
	_expect(c.view().phase == "blocked" and c.view().outcome_unknown and c.take_confirmation().is_empty()
		and c.begin_catch_record(row).is_empty() and _raw() == canonical,
		"alien catch with the same wallet blocks immediately, preserving local canonical files")


func _grant_foreign_post() -> void:
	var c := _open_ready()
	var j := Journal.new(Store.CATCH_PATH, 5)
	var row := {"id": 4, "cm": 37.2, "grams": 701, "place": "tank", "receipt_id": "1434567890abcdef1234567890abcdef"}
	_record(c, j, row)
	var before := _raw()
	_expect(c.request_next_grant(), "confirmed eligible record enters exclusive grant flow")
	var req := _watch(c, 1, true)
	_send(c, req, before)
	c.pump()
	var canonical := _raw()
	_expect(canonical["catch"] == before["catch"] and (canonical["slot_a"] != before["slot_a"] or canonical["slot_b"] != before["slot_b"])
		and c.view().wallet.generation == 6, "real predicted local next wallet exists but is not yet acknowledged")
	req = _watch(c, 1, true)
	var alien := canonical.duplicate()
	alien["catch"] = null
	_send(c, req, alien)
	_expect(c.view().phase == "blocked" and c.view().outcome_unknown and c.take_confirmation().is_empty()
		and c.view().wallet.generation == 6 and c.view().cast_loadout == Catalog.free_loadout()
		and _raw() == canonical, "even exact next wallet with missing catch cannot ACK, retry or refund")

func _catch_local_post() -> void:
	var c := _open_ready()
	var journal := Journal.new(Store.CATCH_PATH, 5)
	var release := {"id": 3, "cm": 31.2, "grams": 293, "place": "release"}
	var permit := c.begin_catch_record(release)
	_expect(not permit.is_empty() and journal.append(release) == OK and c.finish_catch_record(permit, true),
		"one exact local release had initially queued")
	var req := _watch(c, 1, true)
	var old_mount := _raw()
	_expect(journal.append({"id": 1, "cm": 51.0, "grams": 1250, "place": "release"}) == OK,
		"fixture simulates a divergent local file after the append snapshot")
	var divergent := _raw()
	_send(c, req, old_mount)
	_expect(divergent["catch"] != old_mount["catch"] and _raw() == divergent
		and c.view().phase == "blocked" and c.view().outcome_unknown and c.take_confirmation().is_empty(),
		"an otherwise exact completed witness cannot acknowledge a divergent live mount")


func _catch_vanishes() -> void:
	var c := _open_ready()
	var prior := _raw()
	_expect(prior["catch"] != null and DirAccess.remove_absolute(ProjectSettings.globalize_path(Store.CATCH_PATH)) == OK,
		"fixture deletes previously certified present catch")
	_expect(not c.request_next_grant() and c.view().phase == "blocked"
		and c.view().cast_loadout == Catalog.free_loadout() and c.take_confirmation().is_empty(),
		"previously certified catch now absent is divergence, never an ordinary empty outbox")
	var after := _raw()
	_expect(after["catch"] == null and after["slot_a"] == prior["slot_a"] and after["slot_b"] == prior["slot_b"],
		"controller does not recreate catch or modify wallet after a disappearance")
