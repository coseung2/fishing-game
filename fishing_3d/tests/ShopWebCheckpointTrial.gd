extends SceneTree
## Real frozen wallet/marker/journal FileAccess in an explicitly isolated
## root; only lease/clock/completed readonly replies are synthetic here.
const Checkpoint := preload("res://scripts/shop/ShopWebCheckpoint.gd")
const Wallet := preload("res://scripts/shop/ShopWallet.gd")
const Admission := preload("res://scripts/shop/ShopWalletAdmission.gd")
const Catalog := preload("res://scripts/shop/ShopCatalog.gd")
const Journal := preload("res://scripts/save/CatchJournal.gd")
const EPOCH := "a1010101010101010101010101010101"
const OTHER := "b2020202020202020202020202020202"
const THIRD := "c3030303030303030303030303030303"
const CATCH := "user://reservoir_demo_v1.json"
const KNOWN_CATCH := "fixture current witness"
const RAW_KEYS := ["marker", "slot_a", "slot_b"]
const SOURCE_PATHS := {
	"marker": "user://" + Admission.MARKER,
	"slot_a": "user://" + Wallet.FILE_A,
	"slot_b": "user://" + Wallet.FILE_B,
}

var _passed := 0
var _failed := 0
var _time := 1000
var _checkpoint: Checkpoint
var _wallet: Wallet
var _empty: Dictionary
var _zero: Dictionary
var _three: Dictionary
var _four: Dictionary
var _five: Dictionary
var _six: Dictionary
var _last_catch: PackedByteArray
var _last_outbox: Dictionary
var _witness_catch: Variant = null


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var actual := ProjectSettings.globalize_path("user://").simplify_path().trim_suffix("/")
	var isolate := OS.get_environment("SANBIT_CHECKPOINT_QA_ROOT")
	if isolate != actual or not "/checkpoint-profile-" in actual:
		push_error("Require the exact separate SANBIT_CHECKPOINT_QA_ROOT")
		quit(2)
		return
	for path in SOURCE_PATHS.values():
		if FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
			push_error("Fixture must begin with an unused wallet profile")
			quit(2)
			return
	if FileAccess.file_exists(CATCH) or DirAccess.dir_exists_absolute(CATCH):
		push_error("Fixture must not touch preexisting catches")
		quit(2)
		return
	_activation()
	_grants()
	_recorded_release()
	_catch_transition_negatives()
	_purchase_and_equip()
	_reopens_and_negatives()
	print("SHOP_WEB_CHECKPOINT_TRIAL: %d checks, %d failures (simulated witnesses; real isolated files)" % [_passed + _failed, _failed])
	quit(0 if _failed == 0 else 1)


func _expect(passed: Variant, label: String) -> void:
	if passed:
		_passed += 1
	else:
		_failed += 1
		push_error(label)


func _local() -> Dictionary:
	var raw := {}
	for key in RAW_KEYS:
		var path: String = SOURCE_PATHS[key]
		raw[key] = FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else null
	return raw


func _digest(raw: PackedByteArray) -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(raw)
	return h.finish().hex_encode()


func _file(raw: Variant) -> Dictionary:
	return {"present": raw != null, "sha256": "" if raw == null else _digest(raw)}


func _reply(request: Dictionary, raw: Dictionary, caught: Variant = KNOWN_CATCH,
		status: String = "ok") -> Dictionary:
	var files := {}
	if status == "ok":
		for key in RAW_KEYS:
			files[key] = _file(raw[key])
		if request.get("include_catch", false):
			files["catch"] = _file(_witness_catch if caught is String and caught == KNOWN_CATCH else caught)
	return {"version": 1, "seq": request.get("seq", -1), "status": status, "files": files}


func _known_hash() -> Variant:
	return null if _witness_catch == null else _digest(_witness_catch)


func _view() -> Dictionary:
	return _checkpoint.view(EPOCH, _time)


func _request() -> Dictionary:
	return _checkpoint.next_witness(EPOCH, _time)


func _observe(request: Dictionary, raw: Dictionary, caught: Variant = KNOWN_CATCH) -> bool:
	return _checkpoint.observe(_reply(request, raw, caught), EPOCH, _time)


func _activation() -> void:
	_checkpoint = Checkpoint.new()
	_empty = _local()
	_expect(_checkpoint.open(_empty, EPOCH, _time, _witness_catch), "open only claims initial readonly check")
	_expect(not _view().acknowledged and _view().cast_loadout == Catalog.free_loadout(), "freely fish before proof; no wallet projection")
	_expect(not _checkpoint.request_activation(true, EPOCH, _time) and _local() == _empty, "no activation before boot proof")
	var read := _request()
	_expect(read == {"seq": 1, "include_catch": true}, "fixed observer request exposes no configured paths or expected hashes")
	_expect(_request().is_empty(), "only one read may be outstanding")
	var stale := _reply(read, _empty)
	stale.seq = read.seq + 1
	_expect(not _checkpoint.observe(stale, EPOCH, _time) and _view().phase == Checkpoint.BOOT, "foreign sequence cannot consume active read")
	_expect(_observe(read, _empty) and _view().phase == Checkpoint.ACTIVATE, "all three acknowledged missing, but still explicit")
	_expect(not _checkpoint.request_activation(false, EPOCH, _time), "declining first activation changes nothing")
	_expect(_checkpoint.request_activation(true, EPOCH, _time), "explicit trusted activation claims sole command")
	_expect(_checkpoint.take_local_command(_empty, EPOCH, _time, _known_hash()).is_empty(), "can't mutate while base witness is pending")
	read = _request()
	_expect(_observe(read, _empty), "fresh activation has exact completed previous evidence")
	var action := _checkpoint.take_local_command(_empty, EPOCH, _time, _known_hash())
	_expect(action.kind == "activate" and action.id.length() == 32, "single activation permit has internally allocated opaque ID")
	_expect(_checkpoint.take_local_command(_empty, EPOCH, _time, _known_hash()).is_empty(), "duplicate permit cannot change wallet")
	var result := Admission.new("user://", true).establish()
	_expect(result.status == Admission.READY and result.can_write, "actual v1 local marker plus both seeds written by frozen code")
	_wallet = result.wallet
	_zero = _local()
	_expect(_checkpoint.report_local(_zero, EPOCH, _time, _known_hash()), "immutable before-written seed ticket exactly matches real files")
	_expect(not _view().acknowledged and _view().cast_loadout == Catalog.free_loadout(), "raw newborn wallet still hidden before witness")
	read = _request()
	_expect(_observe(read, _empty) and _view().phase == Checkpoint.POST, "completed old absence waits, not a refund or new seed")
	_expect(_request().is_empty() and _checkpoint.take_confirmation(EPOCH, _time).is_empty(), "poll rate/threaded re-entry doesn't reveal a result")
	_time += Checkpoint.POLL_MS
	read = _request()
	_expect(_observe(read, _zero) and _view().snapshot.generation == 0 and _view().snapshot.balance == 0, "full actual marker and two seeds acknowledged")
	_expect(_checkpoint.take_confirmation(EPOCH, _time).kind == "activate" and _checkpoint.take_confirmation(EPOCH, _time).is_empty(), "acknowledgement consumed once")
	_expect(not _checkpoint.request_line_purchase(EPOCH, _time), "can't purchase without earned points")
	_expect(not _checkpoint.request_line_equip(Catalog.SHRIMP, EPOCH, _time) and not _view().shrimp_available, "no shrimp command or lure selection")


func _record(journal: Journal, row: Dictionary) -> PackedByteArray:
	var before := _local()
	var old: Variant = _witness_catch
	var permit := _checkpoint.begin_catch_record(before, old, row, EPOCH, _time)
	_expect(permit.length() == 32, "one explicit pre-record permit")
	_expect(_checkpoint.begin_catch_record(before, old, row, EPOCH, _time).is_empty()
		and not _checkpoint.request_line_purchase(EPOCH, _time) and _request().is_empty(),
		"reserved record blocks another mutation before the synchronous report")
	_expect(journal.append(row) == OK, "actual pinned CatchJournal accepted one row")
	var raw := FileAccess.get_file_as_bytes(CATCH)
	var proof := journal.read_reward_outbox()
	_expect(_checkpoint.finish_catch_record(permit, true, _local(), raw, proof, EPOCH, _time),
		"actual unchanged prefix plus exact appended row staged for durability")
	_expect(not _checkpoint.finish_catch_record(permit, true, _local(), raw, proof, EPOCH, _time)
		and _checkpoint.take_confirmation(EPOCH, _time).is_empty(), "same permit cannot report twice or publish early")
	_expect(not _checkpoint.request_next_grant(raw, proof, EPOCH, _time)
		and _view().cast_loadout == Catalog.free_loadout(), "local catch bytes never authorize a grant or paid loadout")
	var read := _request()
	_expect(_observe(read, before, old) and _view().phase == Checkpoint.RECORD_POST,
		"only the exact immediately previous whole state may wait; known absence is explicit")
	_time += Checkpoint.POLL_MS
	read = _request()
	_expect(_observe(read, before, raw) and _view().phase == Checkpoint.READY, "exact next catch plus untouched wallet acknowledged")
	var event := _checkpoint.take_confirmation(EPOCH, _time)
	_expect(event.kind == "record_catch" and event.id == permit and event.generation == _view().snapshot.generation
		and _checkpoint.take_confirmation(EPOCH, _time).is_empty(), "catch-only ACK once without a wallet generation")
	_witness_catch = raw
	return raw


func _grants() -> void:
	var journal := Journal.new(CATCH, preload("res://scripts/data/SanbitCatchProfile.gd").species_count())
	for i in 3:
		var id := "%032x" % (i + 1)
		var catch_row := {"id": preload("res://scripts/data/SanbitCatchProfile.gd").species_count() - 1, "appearance_seed": 101, "cm": 36.6, "grams": 522, "place": "bag", "receipt_id": id}
		var raw := _record(journal, catch_row)
		var proof := journal.read_reward_outbox()
		var fake := proof.duplicate(true)
		fake.receipts[0].receipt_id = "deadbeefdeadbeefdeadbeefdeadbeef"
		_expect(not _checkpoint.request_next_grant(raw, fake, EPOCH, _time), "source bytes bind actual ID; no configurable award")
		_expect(_checkpoint.request_next_grant(raw, proof, EPOCH, _time), "acknowledged outbox queues previously unseen exact ID")
		_expect(not _checkpoint.request_next_grant(raw, proof, EPOCH, _time), "in-flight grant cannot duplicate")
		var before := _local()
		var read := _request()
		_expect(read.include_catch and _observe(read, before, raw), "base witnesses fixed catch key and the verified wallet in the same transaction")
		var action := _checkpoint.take_local_command(before, EPOCH, _time, _known_hash())
		_expect(action.kind == "grant" and action.id == id and action.disposition == "bag", "only the canonical stable ID and disposition")
		var out := _wallet.grant_receipt(action.id, action.disposition)
		_expect(out.status == Wallet.OK_STATUS and out.credited == 8, "ordinary actual wallet commit")
		_expect(_wallet.snapshot().balance == (i + 1) * 8 and _view().snapshot.balance == i * 8, "local point total hidden before the post witness")
		var after := _local()
		_expect(_checkpoint.report_local(after, EPOCH, _time, _known_hash()), "precomputed next raw SHA matches real receipt")
		read = _request()
		_expect(read.include_catch and _observe(read, before, raw) and _view().phase == Checkpoint.POST,
			"grant after read waits only with the confirmed catch AND exact previous wallet")
		_time += Checkpoint.POLL_MS
		read = _request()
		_expect(_observe(read, after, raw), "same confirmed catch plus exact next wallet acknowledges grant")
		_expect(_view().snapshot.balance == (i + 1) * 8 and _view().snapshot.generation == i + 1, "exact points and generation")
		var notice := _checkpoint.take_confirmation(EPOCH, _time)
		_expect(notice.id == id and notice.generation == i + 1, "same single opaque receipt only")
		_expect(not _observe(read, after), "late duplicate callback cannot republish confirmation")
		_last_catch = raw
		_last_outbox = proof
	_three = _local()
	_expect(not _checkpoint.request_next_grant(_last_catch, _last_outbox, EPOCH, _time), "three reconciled receipts cannot be re-awarded")


func _recorded_release() -> void:
	var prior: PackedByteArray = _witness_catch
	var available: int = _view().snapshot.balance
	var journal := Journal.new(CATCH, preload("res://scripts/data/SanbitCatchProfile.gd").species_count())
	var release := {"id": 2, "cm": 47.0, "grams": 750, "place": "release"}
	_last_catch = _record(journal, release)
	_last_outbox = journal.read_reward_outbox()
	_expect(_last_catch != prior and _last_outbox.receipts.size() == 3 and _view().snapshot.balance == available
		and _local() == _three and not _checkpoint.request_next_grant(_last_catch, _last_outbox, EPOCH, _time),
		"recorded release advances canonical baseline with zero receipt or wallet change")
	var permit := _checkpoint.begin_catch_record(_three, _last_catch, release, EPOCH, _time)
	_expect(not _checkpoint.finish_catch_record(permit, false, _three, _last_catch, {}, EPOCH, _time)
		and _view().phase == Checkpoint.RECORD_UNCHANGED, "reported failure does not claim success; exact local old can only schedule a new readonly check")
	var read := _request()
	_expect(_observe(read, _three, _last_catch) and _view().phase == Checkpoint.READY
		and _checkpoint.take_confirmation(EPOCH, _time).is_empty(), "fresh completed unchanged whole state releases pending without positive event")


func _catch_transition_negatives() -> void:
	var old: PackedByteArray = _last_catch
	var rows: Array = JSON.parse_string(old.get_string_from_utf8())
	var release := {"id": 1, "cm": 29.0, "grams": 501, "place": "release"}
	var candidate: Array = rows.duplicate(true)
	candidate.append(release)
	var next := JSON.stringify(candidate, "", true, true).to_utf8_buffer()
	for variant in ["foreign", "missing", "partial", "wallet_mixed", "abort", "revoked"]:
		var point := _boot(_three, variant)
		var permit := point.begin_catch_record(_three, old, release, THIRD, _time)
		_expect(not permit.is_empty() and point.finish_catch_record(permit, true, _three, next, _last_outbox, THIRD, _time),
			"prepared exact record for negative witness: " + variant)
		var read := point.next_witness(THIRD, _time)
		var reply := _reply(read, _three, next)
		match variant:
			"foreign": reply.files.catch = _file("[{}]".to_utf8_buffer())
			"missing": reply.files.catch = _file(null)
			"partial": reply.files.erase("slot_b")
			"wallet_mixed": reply.files.slot_a = _file(_zero.slot_a)
			"abort": reply.status = "aborted"
		var lease := EPOCH if variant == "revoked" else THIRD
		_expect(not point.observe(reply, lease, _time) and point.view(lease, _time).phase == Checkpoint.UNKNOWN
			and point.take_confirmation(lease, _time).is_empty(), "reject foreign/partial/revoked whole state: " + variant)
	for mode in ["prefix", "extra", "fence", "false_changed"]:
		var point := _boot(_three, mode)
		var local: Array = candidate.duplicate(true)
		match mode:
			"prefix": local[0]["cm"] = 999.0
			"extra": local.append(release)
			"fence": local.back()["receipt_fence_v1"] = true
		var permit := point.begin_catch_record(_three, old, release, THIRD, _time)
		var raw := JSON.stringify(local, "", true, true).to_utf8_buffer()
		_expect(not point.finish_catch_record(permit, mode != "false_changed", _three, raw, _last_outbox, THIRD, _time)
			and point.view(THIRD, _time).phase == Checkpoint.UNKNOWN, "refuse nonmatching local append or uncertain advanced bytes: " + mode)
	var invalid := _boot(_three, "forged record parameters")
	var wrong: Dictionary = release.duplicate()
	wrong["receipt_id"] = "1".repeat(32)
	_expect(invalid.begin_catch_record(_three, old, wrong, THIRD, _time).is_empty()
		and invalid.view(THIRD, _time).phase == Checkpoint.READY,
		"release never authorizes a reward-bearing row or changes trusted state")
	var pre := _boot(_three, "no fresh permit against divergent local state")
	_expect(pre.begin_catch_record(_three, null, release, THIRD, _time).is_empty()
		and pre.view(THIRD, _time).phase == Checkpoint.UNKNOWN, "known-present old catch never becomes absent for a permit")


func _purchase_and_equip() -> void:
	_expect(_checkpoint.request_line_purchase(EPOCH, _time), "intentional reinforced purchase")
	var read := _request()
	_expect(_observe(read, _three), "completed read confirms entire paid base")
	var action := _checkpoint.take_local_command(_three, EPOCH, _time, _known_hash())
	_expect(action.kind == "buy_line" and action.size() == 2 and action.id.length() == 32, "no UI order ID/SKU/path enters the sole line purchase")
	_expect(_wallet.buy(Catalog.REINFORCED_LINE, action.id).status == Wallet.OK_STATUS, "actual fixed reinforced purchase locally succeeds")
	_four = _local()
	_expect(_checkpoint.report_local(_four, EPOCH, _time, _known_hash()), "exact byte prediction for auto-equipped line")
	_expect(_wallet.snapshot().balance == 0 and _wallet.snapshot().owns_reinforced and _view().snapshot.balance == 24 \
		and not _view().snapshot.owns_reinforced and _view().cast_loadout.line_strength == 102, "raw success/line are still hidden with free worm cast")
	read = _request()
	_expect(_observe(read, _three) and _view().phase == Checkpoint.POST, "old durable trio stays pending, no retry")
	_expect(not _checkpoint.request_line_purchase(EPOCH, _time) and not _checkpoint.request_line_equip(Catalog.STARTER_LINE, EPOCH, _time), "other mutation cannot overtake purchase")
	_time += Checkpoint.POLL_MS
	read = _request()
	_expect(_observe(read, _four) and _view().snapshot.balance == 0 and _view().snapshot.owns_reinforced, "only expected purchased state becomes displayed")
	var confirmation := _checkpoint.take_confirmation(EPOCH, _time)
	_expect(confirmation.id == action.id and confirmation.generation == 4, "positive reported exactly original internally assigned order")
	_expect(_view().cast_loadout.bait == Catalog.WORM and _view().cast_loadout.line_strength == 108, "acknowledged equipped line is available for normal worm cast without an economic command")
	_expect(not _checkpoint.request_line_purchase(EPOCH, _time), "permanent line purchase cannot become a second debit")
	for target in [Catalog.STARTER_LINE, Catalog.REINFORCED_LINE]:
		var before := _local()
		var active: String = _view().snapshot.equipped_line
		_expect(_checkpoint.request_line_equip(target, EPOCH, _time), "explicit equip command")
		read = _request()
		_expect(_observe(read, before), "equip cannot mutate before exact base witness")
		action = _checkpoint.take_local_command(before, EPOCH, _time, _known_hash())
		_expect(action.kind == "equip_line" and action.line == target, "only typed worm-line loadout intent")
		_expect(_wallet.select_loadout(Catalog.WORM, action.line) == Wallet.OK_STATUS, "native frozen loadout record written once")
		var after := _local()
		if target == Catalog.STARTER_LINE:
			_five = after
		_expect(_checkpoint.report_local(after, EPOCH, _time, _known_hash()), "predicted deterministic target differs just at next confirmed slot")
		_expect(_view().snapshot.equipped_line == active and _view().cast_loadout == Catalog.free_loadout(), "effective paywalled line hidden while equipping")
		read = _request()
		_expect(_observe(read, after) and _view().snapshot.equipped_line == target, "exact acknowledged equip")
	_expect(_view().snapshot.generation == 6 and _view().cast_loadout.line_strength == 108, "line-first fixture ends on worm/reinforced g6")
	_six = _local()


func _boot(raw: Dictionary, label: String) -> Checkpoint:
	var point := Checkpoint.new()
	_expect(point.open(raw, THIRD, _time, _witness_catch), "read-only boot: " + label)
	var req := point.next_witness(THIRD, _time)
	_expect(point.observe(_reply(req, raw), THIRD, _time), "boot needs completed exact evidence: " + label)
	return point


func _reopens_and_negatives() -> void:
	var restored := _boot(_six, "full exact restart")
	_expect(restored.view(THIRD, _time).cast_loadout.line_strength == 108 \
		and restored.view(THIRD, _time).snapshot.balance == 0, "fresh exclusive owner shows exact durable stock/line")
	_expect(restored.take_confirmation(THIRD, _time).is_empty() and not restored.request_line_purchase(THIRD, _time), "no replay or fictitious confirmation across restart")
	_expect(not restored.request_next_grant(_last_catch, _last_outbox, THIRD, _time), "restart never grants the exact same journal IDs")
	var old := _boot(_three, "valid prior persisted generations")
	_expect(old.view(THIRD, _time).snapshot.balance == 24 and old.view(THIRD, _time).cast_loadout.line_strength == 102, "exact old base reload is distinct from successful buy")
	_expect(old.take_confirmation(THIRD, _time).is_empty(), "no prior speculative action replay from old base")

	var broken := _six.duplicate()
	broken["slot_a"] = _zero["slot_a"]
	var refused := Checkpoint.new()
	_expect(not refused.open(broken, OTHER, _time, _witness_catch) and refused.view(OTHER, _time).phase == Checkpoint.UNKNOWN, "torn generation at boot does not reset known setup")
	broken = _six.duplicate()
	broken["marker"] = null
	refused = Checkpoint.new()
	_expect(not refused.open(broken, EPOCH, _time, _witness_catch), "unmarked existing funded generations never become new wallet")
	var seed_only := _zero.duplicate()
	seed_only["marker"] = null
	var possible_seed := _boot(seed_only, "exact interrupted seed")
	_expect(possible_seed.view(THIRD, _time).phase == Checkpoint.ACTIVATE and possible_seed.take_confirmation(THIRD, _time).is_empty(), "only exact g0 pair can explicitly resume marker")

	var wrong := Checkpoint.new()
	_expect(wrong.open(_six, EPOCH, _time, _witness_catch), "local full legal pair alone isn't authority")
	var read := wrong.next_witness(EPOCH, _time)
	_expect(not wrong.observe(_reply(read, _three), EPOCH, _time) and not wrong.view(EPOCH, _time).acknowledged, "fresh mount vs persisted wrong generation not equivalent")
	broken = _six.duplicate()
	broken["slot_a"] = (" " + broken["slot_a"].get_string_from_utf8()).to_utf8_buffer()
	_expect(not Checkpoint.new().open(broken, OTHER, _time, _witness_catch), "raw bytes must be the exact frozen canonical wallet serialization")

	var abort := _boot(_three, "later aborted read")
	_expect(abort.request_line_purchase(THIRD, _time), "stage intent for abort")
	read = abort.next_witness(THIRD, _time)
	var reply := _reply(read, _three)
	reply.status = "aborted"  # Matching get results can't stand in for oncomplete.
	_expect(not abort.observe(reply, THIRD, _time) and abort.view(THIRD, _time).phase == Checkpoint.UNKNOWN, "abort after matching gets never permits the wallet")
	_expect(abort.take_local_command(_three, THIRD, _time, _known_hash()).is_empty(), "no fallback write after abort")
	_expect(not abort.open(_three, THIRD, _time, _witness_catch), "same dead session cannot silently restart")
	_expect(abort.open(_six, OTHER, _time, _witness_catch), "fresh lease can verify canonical persisted state read-only")
	read = abort.next_witness(OTHER, _time)
	_expect(abort.observe(_reply(read, _six), OTHER, _time) and abort.view(OTHER, _time).snapshot.generation == 6, "new proof reconciles what persisted; not an automatic new order")
	_expect(abort.take_confirmation(OTHER, _time).is_empty(), "restart reconciliation is not a transaction replay")

	var changed := _boot(_three, "changed locally")
	_expect(changed.request_line_purchase(THIRD, _time), "stage one")
	read = changed.next_witness(THIRD, _time)
	_expect(changed.observe(_reply(read, _three), THIRD, _time), "trusted previous generation")
	_expect(changed.take_local_command(_four, THIRD, _time, _known_hash()).is_empty() and changed.view(THIRD, _time).phase == Checkpoint.UNKNOWN, "local hashes rechecked immediately before mutation")
	var revoked := _boot(_three, "revoked")
	_expect(revoked.request_line_purchase(THIRD, _time), "pending command")
	read = revoked.next_witness(THIRD, _time)
	_expect(not revoked.observe(_reply(read, _three), "", _time) and revoked.take_local_command(_three, THIRD, _time, _known_hash()).is_empty(), "loss of lease suppresses apparently completed transaction")
	var expired := _boot(_three, "deadline")
	_expect(expired.request_line_purchase(THIRD, _time), "timer starts at intent")
	read = expired.next_witness(THIRD, _time)
	var end := _time + Checkpoint.DEADLINE_MS
	_expect(not expired.observe(_reply(read, _three), THIRD, end) and expired.view(THIRD, end).phase == Checkpoint.UNKNOWN, "deadline exact, no hidden retry")
	var rewind := _boot(_six, "clock")
	_expect(rewind.view(THIRD, _time - 1).phase == Checkpoint.UNKNOWN and rewind.view(THIRD, _time).cast_loadout.line_strength == 102, "clock rollback invalidates spending authority")
	_post_result_negatives()
	_expect(_local() == _six, "negative controls never mutate actual persistent fixture")


func _pending_equip(label: String) -> Checkpoint:
	var point := _boot(_four, label)
	_expect(point.request_line_equip(Catalog.STARTER_LINE, THIRD, _time), "model existing acknowledged reinforced state and next deterministic starter equip")
	var read := point.next_witness(THIRD, _time)
	_expect(point.observe(_reply(read, _four), THIRD, _time), "correct complete preflight before simulated post loss")
	var command := point.take_local_command(_four, THIRD, _time, _known_hash())
	_expect(command.kind == "equip_line" and command.line == Catalog.STARTER_LINE, "one known local permit")
	# Re-use the exact bytes of the witnessed real g4→g5 equip above. The
	# intent ID is not encoded in an equip, so this deterministic byte result
	# is independent of its freshly allocated opaque in-memory token.
	_expect(point.report_local(_five, THIRD, _time, _known_hash()), "actual g5 bytes exactly match post ticket")
	return point


func _post_result_negatives() -> void:
	var aborted := _pending_equip("locally successful but post witness aborted")
	var read := aborted.next_witness(THIRD, _time)
	var reply := _reply(read, _five)
	reply.status = "aborted"
	_expect(not aborted.observe(reply, THIRD, _time), "exact new bytes in aborted gets are no committed witness")
	var view := aborted.view(THIRD, _time)
	_expect(view.phase == Checkpoint.UNKNOWN and view.snapshot.generation == 4 		and view.snapshot.equipped_line == Catalog.REINFORCED_LINE and view.cast_loadout == Catalog.free_loadout(),
		"unknown post keeps only old acknowledged display and falls back to free gear")
	_expect(not aborted.request_line_equip(Catalog.STARTER_LINE, THIRD, _time) and aborted.take_confirmation(THIRD, _time).is_empty(), "no spend or affirmative status on uncertainty")

	var mixed := _pending_equip("locally successful but new canonical generation doesn't match")
	read = mixed.next_witness(THIRD, _time)
	_expect(not mixed.observe(_reply(read, _six), THIRD, _time) and mixed.view(THIRD, _time).phase == Checkpoint.UNKNOWN,
		"entirely coherent but wrong generation isn't the single predicted intent")
	var partial := _pending_equip("locally successful but partial post")
	read = partial.next_witness(THIRD, _time)
	reply = _reply(read, _five)
	reply.files.erase("slot_a")
	_expect(not partial.observe(reply, THIRD, _time) and partial.take_confirmation(THIRD, _time).is_empty(), "all three records required in a single completion")

	var old_reopen := _boot(_four, "interrupted action only base actually persisted")
	var post_reopen := _boot(_five, "interrupted action's exact post actually persisted")
	_expect(old_reopen.view(THIRD, _time).snapshot.generation == 4 and old_reopen.view(THIRD, _time).cast_loadout.line_strength == 108
		and post_reopen.view(THIRD, _time).snapshot.generation == 5 and post_reopen.view(THIRD, _time).cast_loadout.line_strength == 102,
		"old and new restart recovery expose different certified results, never a guessed rollback")
	_expect(old_reopen.take_confirmation(THIRD, _time).is_empty() and post_reopen.take_confirmation(THIRD, _time).is_empty(),
		"fresh read-only restart honors canonical equipment, not previous UI click")
	var expired := _pending_equip("revoked before exact new complete")
	read = expired.next_witness(THIRD, _time)
	_expect(not expired.observe(_reply(read, _five), EPOCH, _time) and expired.view(EPOCH, _time).cast_loadout.line_strength == 102,
		"a genuine expected post in a different lease can never authorize gear")
