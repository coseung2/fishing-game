extends "res://tools/CheckedTree.gd"
## CI: (?m)^SHOP_ADAPTER_TRIAL: [1-9]\d* checks, 0 failures$
## No real player profile or external runtime service is accessed.
const Journal = preload("res://scripts/save/CatchJournal.gd")
const Wallet = preload("res://scripts/shop/ShopWallet.gd")
const Catalog = preload("res://scripts/shop/ShopCatalog.gd")
const Angling = preload("res://Angling.gd")
const World = preload("res://Reservoir.gd")

const FIRST_ID := "00000000000000000000000000000001"
const SECOND_ID := "00000000000000000000000000000002"
const THIRD_ID := "00000000000000000000000000000003"
const PURCHASE_ID := "00000000000000000000000000000010"
const LINE_ID := "00000000000000000000000000000011"
const LEGACY := '[{"id":0,"cm":8.2,"future":{"skin":"청록 🐟","tags":[1,true,null]}}]'

class ReportedFailure extends Journal:
	var report_failure := true

	func _promote(tmp: String) -> Error:
		var result := super._promote(tmp)
		if result == OK and report_failure:
			report_failure = false
			return ERR_FILE_CANT_WRITE
		return result


class WrongPromotion extends Journal:
	func _promote(tmp: String) -> Error:
		var f := FileAccess.open(tmp, FileAccess.WRITE)
		if f == null or not f.store_string('[]'):
			return ERR_FILE_CANT_WRITE
		f.close()
		return super._promote(tmp)


class ShiftedDuringScan extends Journal:
	var change := false

	func _read(path: String, inspect_receipts: bool = false) -> Dictionary:
		var result := super._read(path, inspect_receipts)
		if inspect_receipts and change:
			change = false
			var f := FileAccess.open(path, FileAccess.WRITE)
			if f:
				f.store_string("[]")
				f.close()
		return result


class WalkerFixture extends Node3D:
	var eye := Camera3D.new()
	var wait_for_keys := false # Walker: keys held across a menu stay ignored.

	func _ready() -> void:
		add_child(eye)
		eye.position.y = 1.6


var _folder: String
var _checks := 0
var _errors := 0
var _resolver_calls := 0
var _wallet: Wallet
var _angler: Angling


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_folder = "user://qa-shop-adapters-" + Journal.new_receipt_id()
	if DirAccess.make_dir_absolute(_folder) != OK:
		push_error("Could not create isolated shop adapter QA folder")
		quit(1)
		return
	_entropy()
	_valid_and_uncertain()
	_bad_metadata()
	_recovered_receipts()
	_wallet_reconciliation()
	_casts()
	var directory := DirAccess.open(_folder)
	for file in directory.get_files():
		_check(directory.remove(file) == OK, "remove isolated fixture")
	_check(DirAccess.remove_absolute(_folder) == OK, "remove isolated QA folder")
	print("SHOP_ADAPTER_TRIAL: %d checks, %d failures" % [_checks, _errors])
	quit(0 if _errors == 0 else 1)


func _check(value: Variant, label: String) -> void:
	_checks += 1
	if not value:
		_errors += 1
		push_error(label)


func _write(path: String, raw: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	_check(f != null and f.store_string(raw), "write isolated fixture")
	if f:
		f.close()


func _row(receipt: String, place: String = "bag") -> Dictionary:
	return {"id": 4, "cm": 36.6, "grams": 522, "place": place, "receipt_id": receipt}


func _put(path: String, rows: Array) -> void:
	_write(path, JSON.stringify(rows, "", true, true))


func _entropy() -> void:
	seed(182762)
	var sample := randi()
	seed(182762)
	var taken := {}
	for i in 32:
		var id := Journal.new_receipt_id()
		_check(id.length() == 32 and id == id.to_lower() and not taken.has(id), "opaque random ID " + str(i))
		taken[id] = true
	_check(randi() == sample, "receipt OS entropy does not consume seeded gameplay RNG")


func _valid_and_uncertain() -> void:
	var path := _folder.path_join("valid.json")
	var j := Journal.new(path, 5)
	var out := j.read_reward_outbox()
	_check(out.error == OK and not out.primary_exists and out.receipts.is_empty(), "missing clean primary has no rewards")
	_write(path, LEGACY)
	_check(j.read_reward_outbox().error == ERR_BUSY, "stale absent snapshot cannot see new primary")
	j = Journal.new(path, 5)
	_check(j.read_reward_outbox().receipts.is_empty(), "legacy catch earns nothing")
	var a := _row(FIRST_ID)
	_check(j.probe_receipt(a) == ERR_DOES_NOT_EXIST, "valid complete legacy history confirms absence")
	_check(j.append(a) == OK and not j.last_append_replayed, "real durable bag save")
	_check(FileAccess.get_file_as_string(path + ".bak") == LEGACY, "exact legacy source remains in normal backup")
	_check(j.records[0].future.skin == "청록 🐟" and not j.records[0].has("receipt_id"), "existing legacy row preserved without automatic rewards")
	var saved := FileAccess.get_sha256(path)
	var backup := FileAccess.get_sha256(path + ".bak")
	_check(j.append(a.duplicate(true)) == OK and j.last_append_replayed, "same immutable typed receipt is acknowledged without another write")
	_check(j.probe_receipt(a) == OK and j.records.size() == 2, "exact current proof is read-only")
	_check(FileAccess.get_sha256(path) == saved and FileAccess.get_sha256(path + ".bak") == backup, "replay neither writes primary nor rotates backup")
	_check(j.append(_row(FIRST_ID, "tank")) == ERR_INVALID_DATA and not j.last_append_replayed, "same ID cannot change disposition")
	var altered := a.duplicate()
	altered.grams += 1
	_check(j.probe_receipt(altered) == ERR_INVALID_DATA, "same ID and place cannot change typed catch identity")
	var release := _row(THIRD_ID, "release")
	_check(j.append(release) == ERR_INVALID_DATA, "release cannot carry receipt")
	release.erase("receipt_id")
	_check(j.append(release) == OK, "ordinary release keeps normal journal behavior")
	_check(j.append(_row(SECOND_ID, "tank")) == OK, "verified tank admission has a new receipt")
	var fresh := Journal.new(path, 5)
	out = fresh.read_reward_outbox()
	_check(out.error == OK and out.primary_exists and out.receipts == [
		{"receipt_id": FIRST_ID, "disposition": "bag"}, {"receipt_id": SECOND_ID, "disposition": "tank"}
	], "fresh instance reads exact ordered accepted receipts only")
	_check(fresh.probe_receipt(a) == OK and fresh.probe_receipt(altered) == ERR_INVALID_DATA, "reopened identity does not mistake JSON numeric Variants")
	out.receipts[0].receipt_id = THIRD_ID
	_check(fresh.read_reward_outbox().receipts[0].receipt_id == FIRST_ID, "outbox returns detached receipt view")
	var touched := FileAccess.get_sha256(path)
	_check(DirAccess.make_dir_absolute(path + ".tmp") == OK, "block canonical temp")
	_check(j.append(_row(THIRD_ID)) != OK and j.read_reward_outbox().receipts.size() == 2, "failed save earns nothing")
	_check(FileAccess.get_sha256(path) == touched, "failed save leaves all committed records")
	_check(DirAccess.remove_absolute(path + ".tmp") == OK, "unblock isolated temp")

	path = _folder.path_join("uncertain.json")
	_write(path, LEGACY)
	var uncertain := ReportedFailure.new(path, 5)
	var shown := uncertain.records
	_check(uncertain.append(a) == ERR_BUSY and shown.size() == 1, "reported promotion failure with changed primary requires a fresh retry")
	fresh = Journal.new(path, 5)
	_check(fresh.continues_history(shown) and fresh.probe_receipt(a) == OK, "fresh snapshot can acknowledge the exact original before a different choice")
	_check(fresh.probe_receipt(_row(FIRST_ID, "tank")) == ERR_INVALID_DATA, "different retry disposition does not get original receipt")
	touched = FileAccess.get_sha256(path)
	_check(fresh.append(a) == OK and fresh.last_append_replayed and fresh.records.size() == 2, "uncertain prior delivery preserved exactly once")
	_check(fresh.read_reward_outbox().receipts.size() == 1 and FileAccess.get_sha256(path) == touched, "already committed single outbox receipt, no repeat write")

	path = _folder.path_join("wrong.json")
	_write(path, LEGACY)
	var wrong := WrongPromotion.new(path, 5)
	_check(wrong.append(a) == ERR_BUSY and wrong.records.size() == 1, "moved wrong bytes after staged proof never publishes proposed catch")
	_check(wrong.read_reward_outbox().error == ERR_BUSY and Journal.new(path, 5).read_reward_outbox().receipts.is_empty(), "wrong primary never earns a receipt")


func _bad_metadata() -> void:
	var path := _folder.path_join("invalid.json")
	var good := _row(FIRST_ID)
	var row := JSON.stringify(_row(SECOND_ID), "", true, true)
	var duplicate_key := row.replace('"place":"bag"', r'"place":"tank","pl\u0061ce":"bag"')
	var duplicate_opaque := row.replace('"receipt_id"', '"receipt_id":"%s","receipt_id"' % FIRST_ID)
	for raw in [
		JSON.stringify([good, _row(FIRST_ID)]),
		JSON.stringify([good, _row(FIRST_ID, "tank")]),
		JSON.stringify([good, _row(SECOND_ID, "release")]),
		JSON.stringify([good, _row("Z".repeat(32))]),
		JSON.stringify([good, _row(SECOND_ID).merged({"grams": 10.5}, true)]),
		JSON.stringify([good, {"id": 4, "cm": 36.6, "place": "bag", "receipt_id": SECOND_ID}]),
		JSON.stringify([good, _row(SECOND_ID).merged({"new_field": "unknown"})]),
		"[" + JSON.stringify(good) + "," + duplicate_key + "]",
		"[" + JSON.stringify(good) + "," + duplicate_opaque + "]",
		"[" + JSON.stringify(good) + "," + row + ",]",
		"[" + JSON.stringify(good) + "," + row.replace('"id":4', '"id":04') + "]",
		JSON.stringify([good, false]),
	]:
		_write(path, raw)
		var j := Journal.new(path, 5)
		var out := j.read_reward_outbox()
		_check(out.error != OK and out.receipts.is_empty(), "bad receipt/ambiguous primary blocks the entire batch: " + raw)
		_check(not j.records.is_empty() and FileAccess.get_file_as_string(path) == raw, "wallet validation does not rewrite legacy/readable rows")
	_write(path, "[\n" + JSON.stringify(good) + "\n]\n")
	_check(Journal.new(path, 5).read_reward_outbox().error == OK, "unambiguous whitespace is valid")
	var backup := _folder.path_join("backup-only.json")
	_put(backup + ".bak", [good])
	_put(backup + ".tmp", [_row(THIRD_ID)])
	var j := Journal.new(backup, 5)
	_check(j.records.size() == 1 and j.read_reward_outbox().error == ERR_FILE_NOT_FOUND
		and j.read_reward_outbox().receipts.is_empty(), "recovered backup and temporary proposal are not outbox sources")
	_put(backup, [good, null])
	_check(Journal.new(backup, 5).read_reward_outbox().error == ERR_FILE_CORRUPT, "salvage cannot grant")
	_put(path, [good, _row(SECOND_ID)])
	var changed := ShiftedDuringScan.new(path, 5)
	changed.change = true
	_check(changed.read_reward_outbox().error == ERR_BUSY and FileAccess.get_file_as_string(path) == "[]", "source change during scan blocks all delivery")


func _recovered_receipts() -> void:
	var path := _folder.path_join("fenced-salvage.json")
	var prior := _row(FIRST_ID)
	var new_bag := _row(SECOND_ID)
	_put(path, [prior, false])
	var damaged_bytes := FileAccess.get_file_as_string(path)
	var j := Journal.new(path, 5)
	var preserved: Dictionary = j.records[0].duplicate(true)
	_check(j.read_reward_outbox().error != OK and j.records.size() == 1, "visible fish salvage is not a reward source")
	_check(j.append(new_bag) == OK and j.records.size() == 2, "new bag explicitly repairs the primary with a receipt fence")
	_check(j.records[0] == preserved and j.records[1].receipt_fence_v1 == true, "only the new row carries fence; old row unchanged")
	_check(FileAccess.get_file_as_string(path + ".corrupt-" + damaged_bytes.sha256_text()) == damaged_bytes, "preserve exact ambiguous original archive")
	j = Journal.new(path, 5)
	var out := j.read_reward_outbox()
	_check(out.error == OK and out.receipts == [{"receipt_id": SECOND_ID, "disposition": "bag"}], "repair and reopen cannot launder salvaged metadata; new receipt qualifies")
	var rescued_bytes := FileAccess.get_sha256(path)
	_check(j.probe_receipt(prior) == OK and j.append(prior) == OK and j.last_append_replayed and j.records.size() == 2, "physically stored exact old row can be acknowledged without minting")
	_check(j.append(_row(FIRST_ID, "tank")) == ERR_INVALID_DATA and FileAccess.get_sha256(path) == rescued_bytes, "fenced ID cannot be reused with a different disposition")
	_put(path, [j.records[0], j.records[1], prior])
	_check(Journal.new(path, 5).read_reward_outbox().error == ERR_FILE_CORRUPT, "primary cannot mint a suffix ID reserved by fenced prefix")

	path = _folder.path_join("clean-backup.json")
	_put(path + ".bak", [prior])
	_write(path, "unreadable old bytes")
	j = Journal.new(path, 5)
	_check(j.records.size() == 1 and j.read_reward_outbox().receipts.is_empty(), "clean backup is not directly an outbox")
	var backup_bytes := FileAccess.get_sha256(path + ".bak")
	_check(j.append(new_bag) == OK and not j.records[1].has("receipt_fence_v1"), "strict complete backup keeps genuine receipts, no unnecessary fence")
	out = Journal.new(path, 5).read_reward_outbox()
	_check(out.error == OK and out.receipts == [{"receipt_id": FIRST_ID, "disposition": "bag"},
		{"receipt_id": SECOND_ID, "disposition": "bag"}] and FileAccess.get_sha256(path + ".bak") == backup_bytes,
		"only after verified current-primary restoration can genuine backup receipts reconcile")

	path = _folder.path_join("fenced-syntax.json")
	var raw := JSON.stringify(prior).replace('"place":"bag"', r'"place":"tank","place":"bag"')
	_write(path, "[" + raw + "]")
	j = Journal.new(path, 5)
	_check(j.records.size() == 1 and j.read_reward_outbox().error == ERR_FILE_CORRUPT, "v1 parser can read old fish without trusting collapsed receipt keys")
	var loose := FileAccess.get_sha256(path)
	var release := _row(THIRD_ID, "release")
	release.erase("receipt_id")
	_check(j.append(release) == OK and j.records[1].receipt_fence_v1 == true and not j.records[1].has("receipt_id"), "ordinary release may restore provenance fence but pays zero")
	j = Journal.new(path, 5)
	_check(j.read_reward_outbox().error == OK and j.read_reward_outbox().receipts.is_empty()
		and FileAccess.get_sha256(path + ".bak") == loose, "syntax normalization never credits old ambiguous row and raw backup is unchanged")
	_check(j.append(_row(SECOND_ID, "tank")) == OK and j.read_reward_outbox().receipts.size() == 1, "verified new row after release not fenced again")
	var bad_marker := _row(THIRD_ID)
	bad_marker["receipt_fence_v1"] = 1
	_check(j.append(bad_marker) == ERR_INVALID_DATA, "external callers cannot inject internal fence")
	_put(path, [prior, bad_marker])
	_check(Journal.new(path, 5).read_reward_outbox().error == ERR_FILE_CORRUPT, "typed fence requires true, not a truthy integer")
	j = Journal.new(path, 5)
	_check(j.append(new_bag) == OK and Journal.new(path, 5).read_reward_outbox().receipts == [
		{"receipt_id": SECOND_ID, "disposition": "bag"}], "new committed fence covers an earlier malformed marker without paying it")


func _wallet_reconciliation() -> void:
	var source := _folder.path_join("reconcile.json")
	var j := Journal.new(source, 5)
	_check(j.append(_row(FIRST_ID)) == OK and j.append(_row(SECOND_ID, "tank")) == OK, "durable source seeded solely by actual appends")
	_wallet = Wallet.new(_folder)
	_check(_wallet.initialize_empty() == Wallet.OK_STATUS and _wallet.snapshot().balance == 0, "a genuine QA wallet starts at zero")
	# Simulate a stop between journal save and delivery by reopening both stores.
	j = Journal.new(source, 5)
	_wallet = Wallet.new(_folder)
	for receipt in j.read_reward_outbox().receipts:
		var result := _wallet.grant_receipt(receipt.receipt_id, receipt.disposition)
		_check(result.status == Wallet.OK_STATUS, "durable receipt delivered after restart: " + receipt.receipt_id)
	_check(_wallet.snapshot().balance == 13, "8 bag + 5 tank, fish stay in source records")
	_wallet = Wallet.new(_folder)
	for receipt in j.read_reward_outbox().receipts:
		_check(_wallet.grant_receipt(receipt.receipt_id, receipt.disposition).status == Wallet.DUPLICATE, "outbox replay is acknowledged without duplicate credit")
	_check(_wallet.snapshot().balance == 13, "wallet balance not repeated")
	var trim := j.records.slice(0, 1)
	_put(source, trim)
	j = Journal.new(source, 5)
	_check(j.read_reward_outbox().receipts.size() == 1 and _wallet.snapshot().balance == 13, "valid restored prefix does not recompute or reduce earnings")
	_check(j.append(_row(THIRD_ID)) == OK and j.append(_row("00000000000000000000000000000004")) == OK, "new typed rows may follow restored history")
	for receipt in j.read_reward_outbox().receipts:
		_wallet.grant_receipt(receipt.receipt_id, receipt.disposition)
	_check(_wallet.snapshot().balance == 29, "only previously unseen restored-segment additions earn")
	_check(_wallet.buy(Catalog.SHRIMP_PACK, PURCHASE_ID).charged == 5, "buy real 3-pack")
	_check(_wallet.buy(Catalog.REINFORCED_LINE, LINE_ID).charged == 24, "buy and equip real reinforced line")
	_check(_wallet.select_loadout(Catalog.SHRIMP, Catalog.REINFORCED_LINE) == Wallet.OK_STATUS and
		_wallet.snapshot().shrimp == 3 and _wallet.snapshot().balance == 0, "known starting cast inventory")


func _wallet_resolve() -> Dictionary:
	_resolver_calls += 1
	return _wallet.authorize_accepted_cast(_wallet.issue_cast_token())


## Keeps the line at a tension past the while an overloaded part holds.
func _hold_at(tension: float, player: Node3D) -> void:
	for i in 100:
		if _angler.phase != "fight": return
		_angler.held = false
		_angler.pulling = false
		_angler.state.tension = tension
		_angler.tick(1.0 / 60.0, player)


func _casts() -> void:
	var player := WalkerFixture.new()
	root.add_child(player)
	var world := World.new()
	world.noise.seed = 1287
	world.noise.frequency = .061
	_angler = Angling.new()
	root.add_child(_angler)
	# The stock beginner assist can cap held tension at 78; exercise the
	# existing unassisted fight where the line strength can decide a break.
	_angler.beginner = false
	_angler.set_cast_resolver(_wallet_resolve)
	player.position = Vector3(8, .62, 27)
	_angler.click(true, player, world)
	_angler.click(false, player, world)
	_check(_angler.phase == "idle" and not _angler.held and _resolver_calls == 0
		and _wallet.snapshot().shrimp == 3, "closed bail refuses even legal water before debit")
	_angler.toggle_bail()
	# Hook the unmodified reservoir queries without building the visual map.
	player.position = Vector3(8, .62, 36)
	player.rotation.y = PI
	_check(world.height(8, 50) > -.12 and world.shore(8, 36) <= 6, "land fixture is near shore facing away")
	_launch(player, world)
	_check(_angler.phase == "idle", "land target refused")
	player.position = Vector3(50, .62, 8)
	player.rotation.y = PI / 2
	_check(world.height(24, 8) <= -.12 and world.shore(50, 8) > 6, "shore fixture faces water from prohibited range")
	_launch(player, world, 1)
	_check(_angler.phase == "idle", "too far from bank refused")
	player.position = Vector3(.3, .62, 38)
	player.rotation.y = 0
	_check(world.height(.3, 24) <= -.12 and world.shore(.3, 38) <= 6, "dock exclusion fixture isolates dock rule")
	_launch(player, world)
	_check(_angler.phase == "idle", "dock structure exclusion still refuses")
	player.position = Vector3(8, .62, 27)
	_angler.click(true, player, world)
	_angler.tick(.3, player)
	_angler.cancel()  # Lake cancels a charge when it transitions to drag/pause.
	_angler.click(false, player, world)
	_check(_resolver_calls == 0 and _wallet.snapshot().shrimp == 3, "rejected targets and canceled hold never call debit")
	_launch(player, world)
	_check(_angler.phase == "flight" and _resolver_calls == 1 and _wallet.snapshot().shrimp == 2, "one actual accepted flight authorizes exactly one shrimp debit")
	_angler.click(false, player, world)
	_check(_resolver_calls == 1 and _wallet.snapshot().shrimp == 2, "duplicate mouse release cannot spend")
	# The plain catalogue pool (no spot condition), then the pool this dock
	# cast really draws from, spot included.
	var held_spot: Dictionary = _angler.spot_conditions.duplicate()
	_angler.spot_conditions = {}
	var worm := _angler._species_pool("worm")
	var shrimp := _angler._species_pool("shrimp")
	var expected := {"worm": [], "shrimp": []}
	for i in _angler.catalog.size():
		for kind in expected:
			expected[kind].append(i)
			if kind in _angler.catalog[i].baits:
				expected[kind].append(i)
	_check(worm == expected.worm and shrimp == expected.shrimp, "species pool follows the catalogue: each fish once, twice on its bait")
	_angler.spot_conditions = held_spot
	worm = _angler._species_pool("worm")
	shrimp = _angler._species_pool("shrimp")
	var chosen := 0
	var force_shrimp: Variant
	var force_worm: Variant
	for i in 100:
		seed(i)
		randf_range(11.0, 34.0)
		force_shrimp = shrimp.pick_random()
		seed(i)
		randf_range(11.0, 34.0)
		force_worm = worm.pick_random()
		if force_shrimp != force_worm:
			chosen = i
			break
	_check(force_shrimp != force_worm, "chosen seed distinguishes bait tables")
	_wallet.select_loadout(Catalog.WORM, Catalog.STARTER_LINE)
	_angler.set_cast_resolver(Callable())
	_angler.bait = 0
	seed(chosen)
	_angler.tick(_angler.FLIGHT_S, player)
	_check(_angler.phase == "wait" and _angler.index == force_shrimp, "mid-flight wallet/adapter changes cannot change the snapshotted bait pool")
	_angler.toggle_bail()
	_angler.story.ends = _angler.FloatBite.TAKE
	_angler.coming = 0.0
	_angler.timer = -0.02
	_angler.tick(0.05, player)
	_angler.timer = maxf(_angler.timer, _angler.strike_window().x + 0.01)
	_angler.click(true, player, world)
	_hold_at(110.0, player)
	_check(_angler.phase == "fight" and _angler.state.result != "line_break", "snapshotted 108 line survives 110 tension from actual fight")
	_hold_at(120.0, player)
	_check(_angler.phase == "idle" and _angler.state.result == "line_break", "premium line still breaks at 120")
	_angler.toggle_bail()
	_launch(player, world)
	# Slip B in flight to demonstrate exact legacy late-selection behavior.
	_angler.bait = 1
	seed(chosen)
	_angler.tick(_angler.FLIGHT_S, player)
	_check(_angler.index == force_shrimp and _resolver_calls == 1, "no adapter retains historical B/late bait behavior")
	_angler.toggle_bail()
	_angler.story.ends = _angler.FloatBite.TAKE
	_angler.coming = 0.0
	_angler.timer = -0.02
	_angler.tick(0.05, player)
	_angler.timer = maxf(_angler.timer, _angler.strike_window().x + 0.01)
	_angler.click(true, player, world)
	_hold_at(110.0, player)
	_check(_angler.phase == "idle" and _angler.state.result == "line_break", "default 102 line still breaks at 110")
	_angler.toggle_bail()
	_angler.set_cast_resolver(func(): return {
		"may_cast": true, "loadout": Catalog.free_loadout()
	})
	_launch(player, world)
	_check(_angler.phase == "flight" and _angler._cast_loadout == Catalog.free_loadout(), "unavailable wallet still permits free worm and line")
	_angler.cancel()
	_angler.set_cast_resolver(func(): return {
		"may_cast": true, "loadout": Catalog.loadout(Catalog.SHRIMP, Catalog.REINFORCED_LINE)
	})
	_launch(player, world)
	_check(_angler._cast_loadout.bait == Catalog.WORM, "selected shrimp without debit proof never improves the physical cast")
	_angler.cancel()
	var token := _wallet.issue_cast_token()
	_wallet.authorize_accepted_cast(token)
	_angler.set_cast_resolver(func(): return _wallet.authorize_accepted_cast(token))
	_launch(player, world)
	_check(_angler.phase == "idle" and _wallet.snapshot().shrimp == 2, "real consumed-token replay cannot authorize another physical cast")
	_angler.free()
	player.free()
	world.mirror.free()
	world.reflection.free()
	world.sun.free()
	world.free()


func _launch(player: Node3D, world: Node3D, power: float = 0) -> void:
	_angler.click(true, player, world)
	_angler.power = power
	_angler.click(false, player, world)
