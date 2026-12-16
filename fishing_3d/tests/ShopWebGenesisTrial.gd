extends SceneTree
## Isolated real FileAccess scope, not an actual browser or product writer.
const Genesis := preload("res://scripts/shop/ShopWebGenesis.gd")
const Point := preload("res://scripts/shop/ShopWebCheckpoint.gd")
const Admission := preload("res://scripts/shop/ShopWalletAdmission.gd")
const Wallet := preload("res://scripts/shop/ShopWallet.gd")
const Journal := preload("res://scripts/save/CatchJournal.gd")
const A := "a1010101010101010101010101010101"
const B := "b2020202020202020202020202020202"
const C := "c3030303030303030303030303030303"
const SCOPE := "1234567890abcdef1234567890abcdef1234567890abcdef1234567890abcdef"
const FOREIGN := "fedcba0987654321fedcba0987654321fedcba0987654321fedcba0987654321"
const RECEIPT := "def123def123def123def123def123da"
const KEYS := ["genesis", "marker", "slot_a", "slot_b", "catch"]
const PATHS := {"genesis": "user://" + Genesis.GENESIS_FILE,
	"marker": "user://" + Admission.MARKER, "slot_a": "user://" + Wallet.FILE_A,
	"slot_b": "user://" + Wallet.FILE_B, "catch": "user://reservoir_demo_v1.json"}

var _time := 1000
var _count := 0
var _fail := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var root := ProjectSettings.globalize_path("user://").simplify_path().trim_suffix("/")
	var args := OS.get_cmdline_user_args()
	if root != OS.get_environment("SANBIT_GENESIS_QA_ROOT") or not "/genesis-profile-" in root or args.size() != 1:
		push_error("Require exact isolated genesis-profile and mode")
		quit(2)
		return
	match args[0]:
		"stage": _stage()
		"resume": _resume()
		"reopen": _reopen()
		_:
			quit(2)
			return
	print("SHOP_WEB_GENESIS_TRIAL: %s pid=%d checks=%d failures=%d; simulated browser observer" %
		[args[0], OS.get_process_id(), _count, _fail])
	quit(0 if _fail == 0 else 1)


func _expect(passed: Variant, label: String) -> void:
	_count += 1
	if not passed:
		_fail += 1
		push_error(label)


func _local() -> Dictionary:
	var raw := {}
	for key in KEYS:
		var path: String = PATHS[key]
		raw[key] = FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else null
	return raw


func _sha(bytes: PackedByteArray) -> String:
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	if not bytes.is_empty():
		digest.update(bytes)
	return digest.finish().hex_encode()


func _reply(request: Dictionary, raw: Dictionary, status: String = "ok") -> Dictionary:
	var files := {}
	for key in KEYS:
		if key == "genesis" and not request.get("include_genesis", false):
			continue
		if key == "catch" and not request.get("include_catch", false):
			continue
		files[key] = {"present": raw[key] != null, "sha256": "" if raw[key] == null else _sha(raw[key])}
	return {"version": Genesis.WITNESS_VERSION if request.get("include_genesis", false) else 1,
		"seq": request.get("seq", -1), "status": status, "files": files}


func _hashes(raw: Dictionary) -> Dictionary:
	var hashes := {}
	for key in raw:
		hashes[key] = null if raw[key] == null else _sha(raw[key])
	return hashes


func _open(raw: Dictionary, epoch: String, known_fresh: bool, expected: String) -> Genesis:
	var genesis := Genesis.new()
	_expect(genesis.open(raw, true, SCOPE, known_fresh, epoch, _time), "read initialized own dedicated lease")
	var read := genesis.next_witness(epoch, _time)
	_expect(read == {"seq": 1, "include_genesis": true, "include_catch": true}, "exact five fixed files in same initial witness")
	var passed := genesis.observe(_reply(read, raw), epoch, _time)
	_expect(passed == (expected != Genesis.BLOCKED) and genesis.phase(epoch, _time) == expected, "initial proof classification " + expected)
	return genesis


func _mutate(permit: Dictionary) -> bool:
	# Only this test has a writer, under the guarded isolated root above.
	if not permit.get("target") in ["genesis", "marker", "slot_a", "slot_b"] or not permit.get("bytes") is PackedByteArray:
		return false
	var target: String = PATHS[permit.target]
	var existing: Variant = _local()[permit.target]
	if existing == null:
		if permit.replace_only_sha256 != null:
			return false
	elif permit.target != "genesis" or permit.replace_only_sha256 != _sha(existing):
		return false
	var staged := target + ".test-tmp"
	if FileAccess.file_exists(staged):
		return false
	var file := FileAccess.open(staged, FileAccess.WRITE)
	if file == null or not file.store_buffer(permit.bytes):
		return false
	file.flush()
	file.close()
	return FileAccess.get_file_as_bytes(staged) == permit.bytes and DirAccess.rename_absolute(staged, target) == OK


func _one_write(gate: Genesis, epoch: String, name: String, wait_old := false) -> void:
	var prior := _local()
	var permit := gate.take_local_write(prior, true, epoch, _time)
	_expect(permit.target == name, "only expected local file " + name)
	_expect(gate.take_local_write(prior, true, epoch, _time).is_empty(), "duplicate can't get a second write")
	_expect(permit.replace_only_sha256 == (null if prior[name] == null else _sha(prior[name])), "create missing or replace exact pending seal only")
	_expect(_mutate(permit), "actual isolated test-only promotion " + name)
	var after := _local()
	_expect(after[name] == permit.bytes and after["catch"] == prior["catch"], "promoted exact expected bytes; history untouched")
	for key in KEYS:
		if key != name:
			_expect(after[key] == prior[key], "no other file changed " + key)
	_expect(gate.report_local(after, true, epoch, _time), "mounted exact bytes still only a local result")
	_expect(not gate.permits_read_only_checkpoint(epoch, _time) and gate.take_local_write(after, true, epoch, _time).is_empty(),
		"after local write no new permit or access before actual observation")
	var read := gate.next_witness(epoch, _time)
	_expect(not read.is_empty() and gate.next_witness(epoch, _time).is_empty(), "one five-file observer in flight")
	if wait_old:
		_expect(gate.observe(_reply(read, prior), epoch, _time) and gate.phase(epoch, _time) == Genesis.POST,
			"older complete storage image patiently waits, never resets")
		_expect(gate.next_witness(epoch, _time).is_empty(), "minimum poll spacing")
		_time += Genesis.POLL_MS
		read = gate.next_witness(epoch, _time)
	_expect(gate.observe(_reply(read, after), epoch, _time), "expected post truth observed for " + name)


func _body(raw: PackedByteArray) -> Dictionary:
	var envelope: Dictionary = JSON.parse_string(raw.get_string_from_utf8())
	return JSON.parse_string(envelope.payload)


func _stage() -> void:
	var clean := _local()
	if clean.values().any(func(v): return v != null):
		push_error("Refuse to write over any preexisting canonical fixture files")
		_fail += 1
		return
	var no_history_authority := _open(clean, A, false, Genesis.BLOCKED)
	_expect(not no_history_authority.request_first(A, _time), "all missing old profile is not a new authorization")
	var established_history := clean.duplicate()
	established_history["catch"] = '[{"id":2,"cm":31.0}]'.to_utf8_buffer()
	_open(established_history, A, true, Genesis.BLOCKED)
	var blank_corrupt := clean.duplicate()
	blank_corrupt["catch"] = PackedByteArray()
	_open(blank_corrupt, A, true, Genesis.BLOCKED)
	var gate := _open(clean, A, true, Genesis.FRESH)
	_expect(_local() == clean and gate.take_local_write(clean, true, A, _time).is_empty(), "fresh proof alone has no effect")
	_expect(gate.request_first(A, _time) and not gate.request_first(A, _time), "one deliberate activation")
	_one_write(gate, A, "genesis", true)
	var pending := _local()
	_expect(_body(pending.genesis).state == "pending" and pending.slot_a == null and pending.slot_b == null
		and pending.marker == null, "durable intent precedes wallet and marker")
	_one_write(gate, A, "slot_a")
	var interrupted := _local()
	_expect(interrupted.genesis == pending.genesis and interrupted.slot_a != null and interrupted.slot_b == null
		and not gate.permits_read_only_checkpoint(A, _time), "simulate process loss after exact A-only prefix")
	print("GENESIS_PENDING_A ", _hashes(interrupted))


func _resume() -> void:
	var interrupted := _local()
	var old := _body(interrupted.genesis)
	var gate := _open(interrupted, B, false, Genesis.WRITE)
	_expect(old.state == "pending" and interrupted.slot_b == null, "second Godot process starts with exact durable A-only partial")
	_one_write(gate, B, "slot_b")
	var seeds := _local()
	_expect(seeds.slot_a == seeds.slot_b and seeds.genesis == interrupted.genesis, "exact zero pair under original immutable pending intent")
	_one_write(gate, B, "marker")
	var no_seal := _local()
	_expect(Admission.new("user://", true).inspect().status == Admission.READY
		and not gate.permits_read_only_checkpoint(B, _time), "admission's locally ready wallet alone is not a Genesis grant")
	_one_write(gate, B, "genesis", true)
	var completed := _local()
	var seal := _body(completed.genesis)
	_expect(gate.permits_read_only_checkpoint(B, _time) and seal.state == "complete" and seal.intent_id == old.intent_id
		and seal.scope == old.scope and seal.initial_catch_sha256 == old.initial_catch_sha256
		and seal.initial_marker_sha256 == old.initial_marker_sha256 and seal.initial_seed_sha256 == old.initial_seed_sha256,
		"durable seal changes phase only, same immutable original trust and intent")
	_negatives(interrupted, seeds, no_seal, completed)
	_fund(gate, B)
	print("GENESIS_SEALED_FUNDED ", _hashes(_local()))


func _negatives(interrupted: Dictionary, seeds: Dictionary, unsealed: Dictionary, sealed: Dictionary) -> void:
	var b_only := interrupted.duplicate()
	b_only.slot_b = b_only.slot_a
	b_only.slot_a = null
	var recover := _open(b_only, C, false, Genesis.WRITE)
	var next := recover.take_local_write(b_only, true, C, _time)
	_expect(next.target == "slot_a" and next.bytes == b_only.slot_b and next.replace_only_sha256 == null,
		"B-only cause eligible only after exact pending scope/zero proof; never touch B")
	recover = _open(seeds, C, false, Genesis.WRITE)
	next = recover.take_local_write(seeds, true, C, _time)
	_expect(next.target == "marker" and next.replace_only_sha256 == null, "exact zero pair resumes only marker")
	recover = _open(unsealed, C, false, Genesis.WRITE)
	next = recover.take_local_write(unsealed, true, C, _time)
	_expect(next.target == "genesis" and next.bytes == sealed.genesis and next.replace_only_sha256 == _sha(unsealed.genesis),
		"marker plus exact seeds resumes only same-canonical seal")

	var missing := sealed.duplicate()
	for key in ["marker", "slot_a", "slot_b", "genesis"]:
		missing = sealed.duplicate()
		missing[key] = null
		var blocked := _open(missing, C, true, Genesis.BLOCKED)
		_expect(blocked.take_local_write(missing, true, C, _time).is_empty(), "complete missing " + key + " never repaired")
	missing = interrupted.duplicate()
	missing.genesis = null
	_open(missing, C, true, Genesis.BLOCKED)
	var corrupt := sealed.duplicate()
	corrupt.slot_b = "{}".to_utf8_buffer()
	_open(corrupt, C, true, Genesis.BLOCKED)
	corrupt = interrupted.duplicate()
	corrupt.slot_a = (" " + corrupt.slot_a.get_string_from_utf8()).to_utf8_buffer()
	_open(corrupt, C, true, Genesis.BLOCKED)
	corrupt = unsealed.duplicate()
	corrupt.slot_b = null
	_open(corrupt, C, true, Genesis.BLOCKED)
	corrupt = interrupted.duplicate()
	corrupt["catch"] = '[{"id":4,"cm":33.0}]'.to_utf8_buffer()
	_open(corrupt, C, true, Genesis.BLOCKED)
	corrupt["catch"] = "[]".to_utf8_buffer()
	_open(corrupt, C, true, Genesis.BLOCKED)  # Not the absent history bound by this intent.

	var foreign := Genesis.new()
	_expect(foreign.open(interrupted, true, FOREIGN, false, C, _time), "foreign proof checked independently")
	var read := foreign.next_witness(C, _time)
	_expect(not foreign.observe(_reply(read, interrupted), C, _time) and foreign.phase(C, _time) == Genesis.BLOCKED,
		"foreign canonical Genesis cannot license even exact seeds")
	_expect(not Genesis.new().open(interrupted, false, SCOPE, false, C, _time), "unsafe exact local path/temp evidence blocks before reads")
	var wrong_protocol := Genesis.new()
	_expect(wrong_protocol.open(interrupted, true, SCOPE, false, C, _time), "v1 DTO proof test")
	read = wrong_protocol.next_witness(C, _time)
	var legacy_reply := _reply(read, interrupted)
	legacy_reply.version = 1
	_expect(not wrong_protocol.observe(legacy_reply, C, _time) and wrong_protocol.phase(C, _time) == Genesis.BLOCKED,
		"the legacy v1 observer cannot certify even byte-exact Genesis data")

	var stopped := _open(seeds, C, false, Genesis.WRITE)
	_expect(stopped.take_local_write(seeds, false, C, _time).is_empty(), "local safety freshly rechecked before write")
	stopped = _open(seeds, C, false, Genesis.WRITE)
	_expect(stopped.take_local_write(unsealed, true, C, _time).is_empty(), "competing canonical contents before local permit lock state")
	stopped = _open(unsealed, C, false, Genesis.WRITE)
	_expect(not stopped.take_local_write(unsealed, true, C, _time).is_empty()
		and stopped.report_local(sealed, true, C, _time), "local sealed bytes without a storage result")
	read = stopped.next_witness(C, _time)
	var aborted := _reply(read, sealed, "aborted")
	_expect(not stopped.observe(aborted, C, _time) and not stopped.permits_read_only_checkpoint(C, _time), "exact gets with aborted transaction still never release points")
	stopped = _open(unsealed, C, false, Genesis.WRITE)
	_expect(not stopped.take_local_write(unsealed, true, C, _time).is_empty()
		and stopped.report_local(sealed, true, C, _time), "prepare lease-loss check")
	read = stopped.next_witness(C, _time)
	_expect(not stopped.observe(_reply(read, sealed), "", _time)
		and not stopped.permits_read_only_checkpoint(C, _time), "lost lease cannot authorize a real exact seal")
	var next_lease := _open(sealed, C, false, Genesis.SEALED)
	_expect(next_lease.take_local_write(sealed, true, C, _time).is_empty(), "true exact seal restarts read-only without new genesis commands")
	_expect(_local() == sealed, "negative cases didn't touch real fixture bytes")


func _checkpoint_files(raw: Dictionary) -> Dictionary:
	return {"marker": raw.marker, "slot_a": raw.slot_a, "slot_b": raw.slot_b}


func _point(gate: Genesis, epoch: String) -> Point:
	var raw := _local()
	var point := Point.new()
	_expect(gate.permits_read_only_checkpoint(epoch, _time) and point.open(_checkpoint_files(raw), epoch, _time, raw.catch),
		"after actual seal proof, strict points layer independently opens the same wallet and catch")
	var read := point.next_witness(epoch, _time)
	_expect(point.observe(_reply(read, raw), epoch, _time) and point.view(epoch, _time).phase == Point.READY,
		"actual valid v1 checkpoint independently matches canonical proofs")
	return point


func _fund(gate: Genesis, epoch: String) -> void:
	var point := _point(gate, epoch)
	# This separate reducer witnessed the same base but never reserved the
	# append. It can't grant newly found local catch bytes.
	var unreserved := _point(gate, epoch)
	var before := _local()
	var catch_row := {"id": 4, "cm": 37.2, "grams": 642, "place": "bag", "receipt_id": RECEIPT}
	var permit := point.begin_catch_record(_checkpoint_files(before), before.catch, catch_row, epoch, _time)
	_expect(not permit.is_empty(), "one exact record permit after certified genesis")
	if permit.is_empty():
		return
	var j := Journal.new(PATHS["catch"], 5)
	var appended := j.append(catch_row) == OK
	_expect(appended, "genuine isolated saved catch only after the explicit record reservation")
	if not appended:
		return
	var raw := _local()
	var out := j.read_reward_outbox()
	_expect(not unreserved.request_next_grant(raw.catch, out, epoch, _time)
		and unreserved.view(epoch, _time).phase == Point.UNKNOWN
		and unreserved.take_confirmation(epoch, _time).is_empty() and _local() == raw,
		"a separate reducer cannot grant an append it has not verified")
	var checkpointed := point.finish_catch_record(permit, true, _checkpoint_files(raw), raw.catch, out, epoch, _time)
	_expect(checkpointed, "strict local record result agrees with this reservation")
	if not checkpointed:
		return
	var read := point.next_witness(epoch, _time)
	var old_only: bool = read.get("include_catch") == true and point.observe(_reply(read, before), epoch, _time)
	_expect(old_only and point.view(epoch, _time).phase == Point.RECORD_POST
		and point.take_confirmation(epoch, _time).is_empty(), "exact prior whole state is only pending")
	_time += Point.POLL_MS
	read = point.next_witness(epoch, _time)
	var verified: bool = read.get("include_catch") == true and point.observe(_reply(read, raw), epoch, _time)
	var record := point.take_confirmation(epoch, _time)
	var matched: bool = (verified and record.get("kind") == "record_catch" and record.get("id") == permit
		and record.get("generation") == 0 and point.view(epoch, _time).snapshot.balance == 0)
	_expect(matched, "exact completed whole snapshot confirms the same catch without credit yet")
	if not matched:
		return
	var requested := point.request_next_grant(raw.catch, out, epoch, _time)
	_expect(requested, "one stable eligible grant after sealed genesis and the catch checkpoint")
	if not requested:
		return
	read = point.next_witness(epoch, _time)
	var granted: bool = read.get("include_catch") == true and point.observe(_reply(read, raw), epoch, _time)
	_expect(granted, "same wallet and catch bytes before local grant")
	if not granted:
		return
	var identity := _sha(raw.catch)
	var command := point.take_local_command(_checkpoint_files(raw), epoch, _time, identity)
	var exact: bool = command.get("kind") == "grant" and command.get("id") == RECEIPT and command.get("disposition") == "bag"
	_expect(exact, "ordinary typed receipt passes under exact same catch identity")
	if not exact:
		return
	var adapter := Admission.new("user://", true)
	var state := adapter.inspect()
	_expect(state.status == Admission.READY and state.wallet.grant_receipt(RECEIPT, "bag").credited == 8, "actual v1 wallet grant, no alternate money")
	var after := _local()
	_expect(point.report_local(_checkpoint_files(after), epoch, _time, identity) and point.view(epoch, _time).snapshot.balance == 0,
		"paid outcome still hidden until independent checkpoint proof")
	read = point.next_witness(epoch, _time)
	_expect(read.get("include_catch") == true and point.observe(_reply(read, after), epoch, _time) and point.view(epoch, _time).snapshot.balance == 8,
		"certified one grant from exact successor; Genesis seal still byte-identical")
	_expect(after.genesis == raw.genesis and after.marker == raw.marker and after.slot_a == raw.slot_a and after.slot_b != raw.slot_b
		and after.catch == raw.catch, "only inactive wallet generation changed; no genesis or catch rewrite after seal")


func _reopen() -> void:
	var raw := _local()
	var gate := _open(raw, C, false, Genesis.SEALED)
	var point := _point(gate, C)
	var j := Journal.new(PATHS["catch"], 5)
	_expect(point.view(C, _time).snapshot.generation == 1 and point.view(C, _time).snapshot.balance == 8,
		"third Godot process preserves exact funded generation under seal")
	_expect(not point.request_next_grant(raw.catch, j.read_reward_outbox(), C, _time)
		and point.take_confirmation(C, _time).is_empty() and _local() == raw, "readonly reopen never replays any intent or increases funds")
	print("GENESIS_SEALED_FUNDED ", _hashes(raw))
