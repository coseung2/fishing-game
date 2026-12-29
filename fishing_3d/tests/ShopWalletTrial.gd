extends "res://tools/CheckedTree.gd"
## CI: (?m)^Shop wallet: [1-9]\d* checks, 0 failures
## All cases use freshly created fixture directories, never the actual wallet.
const Wallet = preload("res://scripts/shop/ShopWallet.gd")
const Catalog = preload("res://scripts/shop/ShopCatalog.gd")

class FaultWallet extends "res://scripts/shop/ShopWallet.gd":
	var fault := ""
	func _promote(staged: String, dest: String) -> Error:
		match fault:
			"refuse":
				return ERR_FILE_CANT_WRITE
			"remove_inactive":
				DirAccess.remove_absolute(dest)
				return ERR_FILE_CANT_WRITE
			"error_after_replace":
				super._promote(staged, dest)
				return ERR_FILE_CANT_WRITE
			"unreadable_result":
				super._promote(staged, dest)
				var f := FileAccess.open(dest, FileAccess.WRITE)
				f.store_string("bad bytes; commit result unproved")
				f.close()
				return ERR_FILE_CANT_WRITE
		return super._promote(staged, dest)

class CountingWallet extends "res://scripts/shop/ShopWallet.gd":
	var scans := 0

	func _inspect() -> Dictionary:
		scans += 1
		return super._inspect()


var _location := ""
var _checks := 0
var _failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_location = "user://shop-wallet-trial-" + Crypto.new().generate_random_bytes(16).hex_encode()
	var abs_path := ProjectSettings.globalize_path(_location)
	if DirAccess.dir_exists_absolute(abs_path) or DirAccess.make_dir_absolute(abs_path) != OK:
		push_error("Unable to create a fresh temporary shop fixture")
		quit(2)
		return
	_catalog_and_first_run()
	_earn_spend_and_equipment()
	_faults_and_recovery()
	_rejects_forged_history()
	_stale_owner_and_bounds()
	_receipt_replay_plan()
	_receipt_replay_bounds_and_recovery()
	_remove_fixture(abs_path)
	print("Shop wallet: %d checks, %d failures; isolated fixture, no production journal" % [_checks, _failed])
	quit(0 if _failed == 0 else 1)


func expect(ok: bool, name: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("Shop wallet FAIL: " + name)


func key(n: int) -> String:
	return "%032x" % n


func room(name: String) -> String:
	var path := _location.path_join(name)
	expect(DirAccess.make_dir_absolute(ProjectSettings.globalize_path(path)) == OK, "create new " + name)
	return path


func fingerprint(path: String) -> Array:
	return [FileAccess.get_sha256(path.path_join(Wallet.FILE_A)), FileAccess.get_sha256(path.path_join(Wallet.FILE_B))]


func write(path: String, bytes: PackedByteArray) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		expect(false, "write test marker " + path.get_file())
		return
	f.store_buffer(bytes)
	f.close()


func _catalog_and_first_run() -> void:
	expect(Catalog.receipt_value("bag") == 8 and Catalog.receipt_value("tank") == 5 and Catalog.receipt_value("release") == 0, "exact v1 pay table")
	expect(Catalog.receipt_value("failed") == -1 and Catalog.receipt_value("bag", 2) == -1, "invalid outcome/version rejected")
	expect(Catalog.price(Catalog.SHRIMP_PACK) == 5 and Catalog.SHRIMP_PER_PACK == 3, "exact shrimp offer")
	expect(Catalog.price(Catalog.REINFORCED_LINE) == 24 and Catalog.strength(Catalog.REINFORCED_LINE) == 108 and Catalog.strength(Catalog.STARTER_LINE) == 102, "exact line offer")
	var path := room("first")
	var w := Wallet.new(path)
	expect(w.snapshot()["status"] == Wallet.UNINITIALIZED and w.snapshot()["balance"] == null, "empty store is not silently initialized")
	expect(w.grant_receipt(key(1), "bag")["credited"] == 0 and w.buy(Catalog.SHRIMP_PACK, key(2))["charged"] == 0, "no early paid/credit side effect")
	var draft := w.issue_cast_token()
	var free := w.authorize_accepted_cast(draft)
	expect(free["may_cast"] and free["loadout"] == Catalog.free_loadout() and free["shrimp_debited"] == 0, "free fallback before wallet activation")
	expect(fingerprint(path) == ["", ""], "free fallback and rejected credits leave no files")
	expect(w.initialize_empty() == Wallet.OK_STATUS, "explicit activation")
	var before := fingerprint(path)
	expect(before[0] != "" and before[0] == before[1], "genesis has two identical verified slots")
	expect(w.initialize_empty() == Wallet.DUPLICATE and fingerprint(path) == before, "repeat initialization does not reset")
	expect(Wallet.new(path).snapshot()["balance"] == 0, "reopen genesis at zero")
	expect(Wallet.new("user://../bad").snapshot()["status"] == Wallet.INVALID, "no escape from user directory")


func _earn_spend_and_equipment() -> void:
	var path := room("earned")
	var w := Wallet.new(path)
	expect(w.initialize_empty() == Wallet.OK_STATUS, "initialize earning case")
	expect(w.grant_receipt(key(100), "bag")["credited"] == 8, "pay bag after explicit receipt")
	expect(w.grant_receipt(key(101), "tank")["credited"] == 5, "pay tank after explicit receipt")
	expect(w.grant_receipt(key(102), "release") == {"status": Wallet.OK_STATUS, "credited": 0}, "release fences the ID but pays nothing")
	var saved := fingerprint(path)
	expect(w.grant_receipt(key(101), "tank")["status"] == Wallet.DUPLICATE, "tank no repeated admission payout")
	expect(w.grant_receipt(key(102), "bag")["status"] == "conflicting_id", "released ID cannot become a bag reward")
	expect(w.grant_receipt(key(100), "tank")["status"] == "conflicting_id", "conflicting admission cannot change credit rate")
	expect(w.grant_receipt("bad", "bag")["status"] == Wallet.INVALID, "malformed receipt ID rejected")
	expect(w.grant_receipt(key(105), "unrecorded")["status"] == Wallet.INVALID and w.grant_receipt(key(106), "failed")["status"] == Wallet.INVALID, "failure and unrecorded can't be credited")
	expect(w.snapshot()["balance"] == 13 and saved == fingerprint(path), "replayed, trimmed, or failed receipt inputs don't change acknowledged balance")
	w = Wallet.new(path)
	expect(w.snapshot()["earned"] == 13 and w.grant_receipt(key(100), "bag")["credited"] == 0, "new wallet reads earned balance and deduplicates older receipt")
	expect(w.buy(Catalog.REINFORCED_LINE, key(300))["status"] == "insufficient_credits", "no underflow buying line")
	expect(w.select_loadout(Catalog.WORM, Catalog.REINFORCED_LINE) == "item_not_owned", "locked line cannot be equipped")
	expect(w.buy(Catalog.SHRIMP_PACK, key(301)) == {"status": Wallet.OK_STATUS, "charged": 5}, "pay exactly 5 for pack")
	expect(w.snapshot()["balance"] == 8 and w.snapshot()["shrimp"] == 3, "purchase changes funds and stock together")
	var purchased := fingerprint(path)
	expect(w.buy(Catalog.SHRIMP_PACK, key(301)) == {"status": Wallet.DUPLICATE, "charged": 0}, "same purchase stable")
	expect(w.buy(Catalog.REINFORCED_LINE, key(301))["status"] == "conflicting_id" and fingerprint(path) == purchased, "purchase ID cannot buy two items")
	expect(w.select_loadout(Catalog.SHRIMP, Catalog.STARTER_LINE) == Wallet.OK_STATUS, "persist selected shrimp mode")
	var canceled := w.issue_cast_token()
	w.discard_cast_token(canceled)
	expect(not w.authorize_accepted_cast(canceled)["may_cast"] and w.snapshot()["shrimp"] == 3, "canceled cast has no consume")
	var token := w.issue_cast_token()
	var cast := w.authorize_accepted_cast(token)
	expect(cast["may_cast"] and cast["loadout"]["bait"] == Catalog.SHRIMP and cast["shrimp_debited"] == 1, "accepted cast spends one shrimp")
	var duplicate := w.authorize_accepted_cast(token)
	expect(not duplicate["may_cast"] and duplicate["loadout"] == Catalog.free_loadout() and w.snapshot()["shrimp"] == 2, "same accepted cast cannot repeat or give out premium bait")
	w = Wallet.new(path)
	var closed_replay := w.authorize_accepted_cast(token)
	expect(not closed_replay["may_cast"] and closed_replay["loadout"] == Catalog.free_loadout() and w.snapshot()["shrimp"] == 2, "paid token remains deduplicated and neutral across a fresh instance")
	var free_id := w.issue_cast_token()
	w.discard_cast_token(free_id)
	w = Wallet.new(path)
	expect(not w.authorize_accepted_cast(free_id)["may_cast"] and w.snapshot()["shrimp"] == 2, "old unpaid token cannot consume across restart")
	for i in 2:
		var more := w.authorize_accepted_cast(w.issue_cast_token())
		expect(more["shrimp_debited"] == 1, "additional accepted cast spends exactly one " + str(i))
	var dry := fingerprint(path)
	var fallback := w.authorize_accepted_cast(w.issue_cast_token())
	expect(fallback["may_cast"] and fallback["status"] == "bait_empty" and fallback["loadout"]["bait"] == Catalog.WORM and fingerprint(path) == dry, "empty shrimp free fallback needs no write")
	expect(w.snapshot()["shrimp"] == 0 and w.snapshot()["balance"] == 8, "cast never charges currency again or underflows stock")
	w.grant_receipt(key(110), "bag")
	w.grant_receipt(key(111), "bag")
	expect(w.snapshot()["balance"] == 24, "verified funds exactly equal reinforcement price")
	expect(w.buy(Catalog.REINFORCED_LINE, key(302)) == {"status": Wallet.OK_STATUS, "charged": 24}, "purchase unlocks/equips line at exact balance")
	w = Wallet.new(path)
	expect(w.snapshot()["balance"] == 0 and w.snapshot()["equipped_line"] == Catalog.REINFORCED_LINE and w.snapshot()["owns_reinforced"], "owned reinforced line survives reopening")
	expect(w.buy(Catalog.REINFORCED_LINE, key(303))["status"] == "already_owned" and w.snapshot()["balance"] == 0, "permanent line cannot be bought a second time")
	expect(w.authorize_accepted_cast(w.issue_cast_token())["loadout"] == Catalog.loadout(Catalog.WORM, Catalog.REINFORCED_LINE), "free worm compatible with equipped upgrade")
	expect(w.select_loadout(Catalog.WORM, Catalog.STARTER_LINE) == Wallet.OK_STATUS, "can re-equip starter")
	expect(Wallet.new(path).snapshot()["equipped_line"] == Catalog.STARTER_LINE, "starter re-equip persists")


func _faults_and_recovery() -> void:
	var path := room("faults")
	var w := FaultWallet.new(path)
	expect(w.initialize_empty() == Wallet.OK_STATUS, "initialize write failure case")
	w.grant_receipt(key(10), "bag")
	var old := fingerprint(path)
	w.fault = "refuse"
	expect(w.buy(Catalog.SHRIMP_PACK, key(11))["status"] == Wallet.UNSAVED, "failed replace is an observable refusal")
	expect(fingerprint(path) == old and w.snapshot()["balance"] == 8 and w.snapshot()["shrimp"] == 0, "failed stage keeps wallet and stock intact")
	w.fault = "error_after_replace"
	expect(w.buy(Catalog.SHRIMP_PACK, key(11))["charged"] == 5 and w.snapshot()["shrimp"] == 3, "known verified bytes win over a contradictory replace status")
	expect(w.buy(Catalog.SHRIMP_PACK, key(11))["charged"] == 0 and Wallet.new(path).snapshot()["balance"] == 3, "commit acknowledged once after contradictory return")
	w.fault = ""
	expect(w.select_loadout(Catalog.SHRIMP, Catalog.STARTER_LINE) == Wallet.OK_STATUS, "select shrimp before failed spend")
	var token := w.issue_cast_token()
	w.fault = "refuse"
	var fallback := w.authorize_accepted_cast(token)
	expect(fallback["may_cast"] and fallback["loadout"]["bait"] == Catalog.WORM and fallback["shrimp_debited"] == 0, "verified failed shrimp debit falls back to free")
	w.fault = ""
	expect(not w.authorize_accepted_cast(token)["may_cast"] and w.snapshot()["shrimp"] == 3, "late retry cannot consume recovered stock for the same cast")
	w.fault = "unreadable_result"
	var uncertain := w.authorize_accepted_cast(w.issue_cast_token())
	expect(uncertain["status"] == Wallet.UNCERTAIN and uncertain["shrimp_debited"] == null and uncertain["loadout"] == Catalog.free_loadout(), "ambiguous write does not assert charge or refund")
	expect(w.snapshot()["balance"] == null and Wallet.new(path).snapshot()["status"] == Wallet.DEGRADED, "corrupted newer slot can't quietly award old balance/spending")

	var lost := room("inactive-loss")
	var remove := FaultWallet.new(lost)
	expect(remove.initialize_empty() == Wallet.OK_STATUS, "init simulated lost inactive")
	remove.grant_receipt(key(21), "bag")
	var active_path := lost.path_join(Wallet.FILE_B)
	var active_sha := FileAccess.get_sha256(active_path)
	remove.fault = "remove_inactive"
	expect(remove.grant_receipt(key(22), "tank")["status"] == Wallet.DEGRADED, "simulated Windows loss of inactive file is explicit")
	expect(FileAccess.get_sha256(active_path) == active_sha and FileAccess.file_exists(active_path), "accepted active after inactive replacement error still byte-identical")
	var refused := Wallet.new(lost)
	expect(refused.snapshot()["status"] == Wallet.DEGRADED and refused.initialize_empty() == Wallet.DEGRADED, "missing inactive does not reset wallet")
	expect(refused.authorize_accepted_cast(refused.issue_cast_token())["loadout"] == Catalog.free_loadout(), "degraded wallet still freely fishable")

	var tmp_path := room("interrupted")
	var clean := Wallet.new(tmp_path)
	expect(clean.initialize_empty() == Wallet.OK_STATUS, "init interrupted staging case")
	clean.grant_receipt(key(31), "bag")
	write(tmp_path.path_join("sanbit_shop_v1-stage-" + key(32) + ".tmp"), "{\"partial\":".to_utf8_buffer())
	expect(Wallet.new(tmp_path).snapshot()["balance"] == 8, "unpromoted temporary bytes never count as money")
	var a := tmp_path.path_join(Wallet.FILE_A)
	var b := tmp_path.path_join(Wallet.FILE_B)
	var old_a := FileAccess.get_file_as_bytes(a)
	var old_b := FileAccess.get_file_as_bytes(b)
	write(b, "{}".to_utf8_buffer())
	expect(Wallet.new(tmp_path).snapshot()["status"] == Wallet.DEGRADED, "malformed latest does not fall back to spendable genesis")
	write(a, old_a)
	write(b, old_b)
	expect(Wallet.new(tmp_path).snapshot()["balance"] == 8, "matching verified pair can be reopened")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(a))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(b))
	var missing := Wallet.new(tmp_path)
	expect(missing.snapshot()["status"] == Wallet.UNINITIALIZED and missing.grant_receipt(key(31), "bag")["credited"] == 0, "both missing files do not imply automatic wallet reset")
	expect(missing.buy(Catalog.SHRIMP_PACK, key(33))["charged"] == 0 and fingerprint(tmp_path) == ["", ""], "no silent reactivation after complete file loss")


func _rejects_forged_history() -> void:
	var path := room("history")
	var w := Wallet.new(path)
	expect(w.initialize_empty() == Wallet.OK_STATUS, "init checksum-present history case")
	expect(w.grant_receipt(key(1), "bag")["credited"] == 8, "seed acknowledged historical receipt")
	var a := path.path_join(Wallet.FILE_A)
	var b := path.path_join(Wallet.FILE_B)
	var initial_a := FileAccess.get_file_as_bytes(a)
	var last_b := FileAccess.get_file_as_bytes(b)
	var next := w._data.duplicate(true)
	next["receipts"].clear()
	next["receipts"][key(2)] = "tank"
	# Both slots remain parseable and individually checksummed. The higher
	# slot is ineligible because it rewrote the already paid receipt.
	var forged := w._encode(w._generation + 1, w._digest, next)
	write(a, forged["raw"].to_utf8_buffer())
	var invalid := Wallet.new(path)
	expect(invalid.snapshot()["status"] == Wallet.DEGRADED and invalid.snapshot()["balance"] == null, "valid checksums do not authorize trimmed/replaced receipt history")
	expect(invalid.buy(Catalog.SHRIMP_PACK, key(3))["charged"] == 0, "non-prefix pair cannot spend")
	expect(FileAccess.get_file_as_bytes(b) == last_b, "rejecting a bad newer slot preserves the known active bytes")
	write(a, initial_a)
	var healthy := Wallet.new(path)
	expect(healthy.snapshot()["balance"] == 8 and healthy.grant_receipt(key(1), "bag")["credited"] == 0, "exact restored pair doesn't repay settled receipt")
	write(a, "{malformed inactive slot".to_utf8_buffer())
	expect(Wallet.new(path).snapshot()["status"] == Wallet.DEGRADED and FileAccess.get_file_as_bytes(b) == last_b, "unprovable backup cannot trigger reset or mutate valid peer")


func _stale_owner_and_bounds() -> void:
	var path := room("stale")
	var first := Wallet.new(path)
	expect(first.initialize_empty() == Wallet.OK_STATUS, "init multi-reader fixture")
	var old := Wallet.new(path)
	first.grant_receipt(key(1), "bag")
	var backed := fingerprint(path)
	expect(old.grant_receipt(key(2), "tank")["status"] == Wallet.STALE, "stale object will not change durable state")
	expect(backed == fingerprint(path) and old.snapshot()["balance"] == null, "no stale balance or stale promotion")
	expect(Wallet.new(path).snapshot()["balance"] == 8, "latest healthy state unchanged")
	var bounded := Wallet.new(room("capacity"))
	expect(bounded.initialize_empty() == Wallet.OK_STATUS, "init capacity fixture")
	for i in 25:
		expect(bounded.grant_receipt(key(1000+i), "bag")["credited"] == 8, "credit fixture catch " + str(i))
	for i in 33:
		expect(bounded.buy(Catalog.SHRIMP_PACK, key(2000+i))["charged"] == 5, "pack inventory " + str(i))
	expect(bounded.snapshot()["shrimp"] == 99 and bounded.snapshot()["balance"] == 35, "inventory cap and exact spend")
	expect(bounded.buy(Catalog.SHRIMP_PACK, key(3000))["status"] == "bait_capacity" and bounded.snapshot()["balance"] == 35, "inventory cap can't still charge funds")

	var schema: Dictionary = {"receipts": {}, "purchases": {}, "paid_casts": {}, "bait": Catalog.WORM, "line": Catalog.STARTER_LINE}
	for i in Wallet.MAX_RECEIPTS:
		schema["receipts"][key(i)] = "bag"
	expect(bounded._valid_data(schema), "bounded receipt ledger still preserves every ID")
	schema["receipts"][key(Wallet.MAX_RECEIPTS)] = "bag"
	expect(not bounded._valid_data(schema), "oversized receipt ledger fails instead of truncating")
	schema["receipts"].clear()
	schema["purchases"][key(3001)] = Catalog.SHRIMP_PACK
	expect(not bounded._valid_data(schema), "well-shaped overspent state rejected")
	schema["purchases"].clear()
	schema["paid_casts"][key(3002)] = Catalog.STARTER_LINE
	expect(not bounded._valid_data(schema), "well-shaped negative stock state rejected")


func replay_row(id: int, disposition: String) -> Dictionary:
	return {"receipt_id": key(id), "disposition": disposition}


func _receipt_replay_plan() -> void:
	var path := room("plan")
	var w := CountingWallet.new(path)
	var never := w.plan_receipt_replay([replay_row(1, "bag")])
	expect(never == {"status": Wallet.UNINITIALIZED, "unseen": []}
			and fingerprint(path) == ["", ""], "planning never activates a missing wallet")
	expect(w.initialize_empty() == Wallet.OK_STATUS, "activate planned-replay fixture")
	expect(w.grant_receipt(key(1), "tank")["credited"] == 5
			and w.grant_receipt(key(2), "release") == {"status": Wallet.OK_STATUS, "credited": 0},
			"seed an acknowledged bag/tank variant and a historical zero-credit release fence")
	var original := fingerprint(path)
	var seeds := [replay_row(1, "tank"), replay_row(4, "bag"), replay_row(2, "release"), replay_row(3, "tank")]
	var scan_start := w.scans
	var out := w.plan_receipt_replay(seeds)
	expect(w.scans - scan_start == 1, "one complete pair scan for all replay IDs")
	expect(out == {"status": Wallet.OK_STATUS, "unseen": [replay_row(4, "bag"), replay_row(3, "tank")]},
			"skip exact acknowledged receipts and preserve unseen adapter order")
	expect(fingerprint(path) == original and w.snapshot()["earned"] == 5, "successful planning cannot mint or write")
	if out["unseen"].size() == 2:
		out["unseen"][0]["disposition"] = "tank"
		out["unseen"].append(replay_row(8, "bag"))
	expect(seeds[1] == replay_row(4, "bag") and w.plan_receipt_replay(seeds)["unseen"] == [replay_row(4, "bag"), replay_row(3, "tank")],
			"caller cannot mutate incoming rows, a future plan or durable wallet through a result")

	var first := replay_row(9, "bag")
	for bad in [null, 3, {"receipt_id": key(20)}, {"receipt_id": 20, "disposition": "bag"},
			{"receipt_id": key(20), "disposition": 5}, {"receipt_id": key(20), "disposition": "bag", "extra": 0},
			{"receipt_id":"FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF","disposition":"bag"},
			replay_row(20, "unknown"), replay_row(20, "release"), first]:
		expect(w.plan_receipt_replay([first, bad]) == {"status": Wallet.INVALID, "unseen": []},
				"no prefix leaks through invalid or duplicate tail: " + str(bad))
	var rejected := w.plan_receipt_replay([first, replay_row(2, "bag")])
	expect(rejected == {"status": "conflicting_id", "unseen": []}, "release fence rejects reclassification all-or-none")
	rejected["unseen"].append(first)
	expect(w.plan_receipt_replay([first, replay_row(1, "bag")]) == {"status": "conflicting_id", "unseen": []},
			"refusal array is detached; conflicting historical disposition returns no work")
	expect(w.plan_receipt_replay({"receipt_id": key(77)}) == {"status": Wallet.INVALID, "unseen": []}
			and fingerprint(path) == original, "wrong top-level shape and rejected plans never write")
	expect(w.plan_receipt_replay([]) == {"status": Wallet.OK_STATUS, "unseen": []}, "empty healthy outbox is a no-op")

	var item := w.plan_receipt_replay(seeds)["unseen"][0] as Dictionary
	var gen := int(w.snapshot()["generation"])
	expect(w.grant_receipt(item["receipt_id"], item["disposition"]) == {"status": Wallet.OK_STATUS, "credited": 8}
			and int(w.snapshot()["generation"]) == gen + 1, "one existing durable transaction for one selected unseen ID")
	var restarted := Wallet.new(path)
	expect(restarted.plan_receipt_replay(seeds) == {"status": Wallet.OK_STATUS, "unseen": [replay_row(3, "tank")]},
			"restart skips committed head and preserves unapplied tail")
	expect(restarted.grant_receipt(item["receipt_id"], item["disposition"]) == {"status": Wallet.DUPLICATE, "credited": 0},
			"the existing single-transaction ACK remains idempotent")


func _make_full_replay_pair(path: String, count: int, generation: int) -> void:
	var w := Wallet.new(path)
	var data := {"receipts": {}, "purchases": {}, "paid_casts": {}, "bait": Catalog.WORM, "line": Catalog.STARTER_LINE}
	for i in count - 1:
		data["receipts"][key(i + 1)] = "bag"
	var low := w._encode(generation - 1, "1".repeat(64), data)
	data["receipts"][key(count)] = "tank"
	var high := w._encode(generation, low["digest"], data)
	write(path.path_join(Wallet.FILE_A), low["raw"].to_utf8_buffer())
	write(path.path_join(Wallet.FILE_B), high["raw"].to_utf8_buffer())


func _receipt_replay_bounds_and_recovery() -> void:
	for bound in [Wallet.MAX_RECEIPTS, Wallet.MAX_GENERATION]:
		var path := room("bound-" + str(bound))
		var count := Wallet.MAX_RECEIPTS if bound == Wallet.MAX_RECEIPTS else 2
		_make_full_replay_pair(path, count, bound)
		var at_cap := Wallet.new(path)
		var before := fingerprint(path)
		expect(at_cap.plan_receipt_replay([replay_row(1, "bag"), replay_row(count, "tank")]) ==
				{"status": Wallet.OK_STATUS, "unseen": []}, "at exact hard cap old IDs stay recognized")
		expect(at_cap.plan_receipt_replay([replay_row(count, "tank"), replay_row(count + 1, "bag")]) ==
				{"status": Wallet.LIMIT, "unseen": []} and fingerprint(path) == before,
				"the exact receipt/generation cap returns no partial unseen work")
		var too_many: Array = []
		too_many.resize(Wallet.MAX_RECEIPTS + 1)
		expect(at_cap.plan_receipt_replay(too_many) == {"status": Wallet.LIMIT, "unseen": []},
				"outbox scan bounded at the exact receipt cap")

	var uncertain := room("plan-unknown")
	var live := FaultWallet.new(uncertain)
	expect(live.initialize_empty() == Wallet.OK_STATUS, "start stale and unknown controls")
	var outdated := Wallet.new(uncertain)
	live.grant_receipt(key(41), "tank")
	var latest := fingerprint(uncertain)
	expect(outdated.plan_receipt_replay([replay_row(41, "tank"), replay_row(42, "bag")]) ==
			{"status": Wallet.STALE, "unseen": []} and latest == fingerprint(uncertain),
			"stale pair cannot report even one unseen receipt")
	live.fault = "unreadable_result"
	var failed := live.grant_receipt(key(42), "bag")
	expect(failed == {"status": Wallet.UNCERTAIN, "credited": null},
			"ambiguous write cannot be acknowledged as a definite reward")
	var last := fingerprint(uncertain)
	expect(live.plan_receipt_replay([replay_row(41, "tank"), replay_row(42, "bag")]) ==
			{"status": Wallet.DEGRADED, "unseen": []} and last == fingerprint(uncertain),
			"unproved state cannot reissue known/new IDs or repair itself")


func _remove_fixture(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for child in dir.get_directories():
		_remove_fixture(path.path_join(child))
	for file in dir.get_files():
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)
