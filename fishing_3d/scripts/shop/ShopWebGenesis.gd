extends RefCounted
## Contract only: trusted private profile, canonical local reads and true
## completed read-only browser witnesses are supplied by a later adapter.
## No FileAccess, JavaScript, profile acquisition, repair or wallet effects here.
const Checkpoint := preload("res://scripts/shop/ShopWebCheckpoint.gd")
const GENESIS_FILE := "sanbit_shop_genesis_v1.json"
const KEYS := ["genesis", "marker", "slot_a", "slot_b", "catch"]
const LIMIT_SMALL := 4096
const LIMIT_SLOT := 2 * 1024 * 1024
const LIMIT_CATCH := 8 * 1024 * 1024
const TIMEOUT_MS := 15000
const POLL_MS := 180
const VERSION := 1
const WITNESS_VERSION := 2
const OFF := "off"
const OPENING := "opening"
const FRESH := "explicit_fresh_required"
const WRITE := "permit_once"
const LOCAL := "waiting_local_result"
const POST := "waiting_storage_proof"
const SEALED := "verified_seal"
const BLOCKED := "blocked"

var _phase := OFF
var _epoch := ""
var _scope := ""
var _known_fresh := false
var _now := -1
var _deadline := -1
var _due := 0
var _seq := 0
var _read := 0
var _current: Dictionary = {}
var _hashes: Dictionary = {}
var _plan: Dictionary = {}
var _intent: Dictionary = {}


## The future trusted caller supplies a hardened local path check (including
## no unsafe/temp entries), an immutable dedicated profile/origin binding,
## and independently known first-origin status. Absence doesn't establish that.
func open(local: Dictionary, safe_local: bool, trusted_binding: String,
		known_fresh_origin: bool, live_epoch: String, now_ms: int) -> bool:
	if _phase not in [OFF, BLOCKED] or not _hex(trusted_binding, 64) or not _hex(live_epoch, 32) \
			or live_epoch == _epoch or now_ms < 0 or now_ms > (1 << 60):
		return false
	_epoch = live_epoch
	_scope = trusted_binding
	_known_fresh = known_fresh_origin
	_now = now_ms
	_read = 0
	_current = {}
	_hashes = {}
	_plan = {}
	_intent = {}
	var measured := _measure(local)
	if not safe_local or measured.is_empty():
		_block()
		return false
	_current = local.duplicate(true)
	_hashes = measured
	_phase = OPENING
	_due = now_ms
	_deadline = now_ms + TIMEOUT_MS
	return true


## Tests/presentation never receive hashes or copied file contents from here.
func phase(live_epoch: String, now_ms: int) -> String:
	_live(live_epoch, now_ms)
	return _phase


## This is necessary, not sufficient: the unchanged checkpoint still has
## to independently mount and verify the exact current v1 owner wallet.
func permits_read_only_checkpoint(live_epoch: String, now_ms: int) -> bool:
	return _live(live_epoch, now_ms) and _phase == SEALED


## Only for a deliberate first activation after certified empty storage.
## No UI parameter can select an action ID, arbitrary name or expected hash.
func request_first(live_epoch: String, now_ms: int) -> bool:
	if not _live(live_epoch, now_ms) or _phase != FRESH or not _known_fresh:
		return false
	var random := Crypto.new().generate_random_bytes(16)
	if random.size() != 16:
		_block()
		return false
	_intent = {"id": random.hex_encode(), "history": _hashes["catch"], "state": "pending"}
	return _plan_write("genesis", _record(_intent), false)


func next_witness(live_epoch: String, now_ms: int) -> Dictionary:
	if not _live(live_epoch, now_ms) or _phase not in [OPENING, POST] or _read != 0 or now_ms < _due:
		return {}
	if _seq >= 2147483647:
		_block()
		return {}
	_seq += 1
	_read = _seq
	return {"seq": _seq, "include_genesis": true, "include_catch": true}


func observe(reply: Dictionary, live_epoch: String, now_ms: int) -> bool:
	if not _live(live_epoch, now_ms) or _read == 0:
		return false
	var seq: Variant = reply.get("seq")
	if not seq is int or seq != _read:
		return false
	_read = 0
	var observed := _completed(reply)
	if observed.is_empty():
		_block()
		return false
	match _phase:
		OPENING:
			if observed != _hashes:
				_block()
				return false
		POST:
			if observed == _hashes:
				_due = now_ms + POLL_MS
				return true  # Existing persistent values are not a success.
			if observed != _plan["after_hashes"]:
				_block()
				return false  # No conditional retries for a mixed result.
			_current = _plan["after"]
			_hashes = observed
			_plan = {}
		_:
			_block()
			return false
	return _classify()


## Fixed one-use permit. Actual adapter must create only an absent file,
## except the seal may replace only the exact already-certified pending
## Genesis record. Refuse links, aliases, temp debris or conflicting bytes.
func take_local_write(local: Dictionary, safe_local: bool, live_epoch: String, now_ms: int) -> Dictionary:
	if not _live(live_epoch, now_ms) or _phase != WRITE:
		return {}
	if not safe_local or _measure(local) != _hashes:
		_block()
		return {}
	_phase = LOCAL
	var target: String = _plan["target"]
	var payload: PackedByteArray = _plan["after"][target]
	return {"target": target, "bytes": payload.duplicate(), "replace_only_sha256": _hashes[target]}


## Don't trust platform rename success/failure alone. Exact expected mounted
## bytes are preconditions for a new readonly witness, never that witness.
func report_local(local: Dictionary, safe_local: bool, live_epoch: String, now_ms: int) -> bool:
	if not _live(live_epoch, now_ms) or _phase != LOCAL:
		return false
	if not safe_local or _measure(local) != _plan["after_hashes"]:
		_block()
		return false
	_phase = POST
	_due = now_ms
	return true


func _classify() -> bool:
	if _current["genesis"] == null:
		if not _known_fresh or _current["marker"] != null or _current["slot_a"] != null \
				or _current["slot_b"] != null or not _empty_history():
			_block()
			return false
		_phase = FRESH
		_deadline = -1
		return true
	_intent = _decode(_current["genesis"])
	if _intent.is_empty():
		_block()
		return false
	if _intent["state"] == "complete":
		# An old complete wallet can now have nonzero generations/history,
		# but never a missing/corrupt marker or pair. Reuse the frozen reader
		# for canonical wallet shape only; don't invent payout authority.
		var verifier := Checkpoint.new()
		if _current["marker"] != _marker() or _current["slot_a"] == null or _current["slot_b"] == null \
				or not verifier.open({"marker": _current["marker"], "slot_a": _current["slot_a"],
					"slot_b": _current["slot_b"]}, _epoch, _now):
			_block()
			return false
		_phase = SEALED
		_deadline = -1
		_current = {}
		_hashes = {}
		return true
	# A supported partial state has a live, exact persisted intent, no
	# earlier wallet history, and no already-published marker missing a seed.
	if not _empty_history() or _hashes["catch"] != _intent["history"]:
		_block()
		return false
	var seed := _seed()
	var a_ok: bool = _current["slot_a"] == seed
	var b_ok: bool = _current["slot_b"] == seed
	if (_current["slot_a"] != null and not a_ok) or (_current["slot_b"] != null and not b_ok) \
			or (_current["marker"] != null and (_current["marker"] != _marker() or not a_ok or not b_ok)):
		_block()
		return false
	if not a_ok:
		return _plan_write("slot_a", seed, false)
	if not b_ok:
		return _plan_write("slot_b", seed, false)
	if _current["marker"] == null:
		return _plan_write("marker", _marker(), false)
	var sealed := _intent.duplicate()
	sealed["state"] = "complete"
	return _plan_write("genesis", _record(sealed), true)


func _plan_write(target: String, payload: PackedByteArray, seal: bool) -> bool:
	if target == "catch" or target not in KEYS or payload.is_empty() or (not seal and _current[target] != null) \
			or (seal and (target != "genesis" or _current[target] == null)):
		_block()
		return false
	var after := _current.duplicate(true)
	after[target] = payload
	var predicted := _measure(after)
	if predicted.is_empty():
		_block()
		return false
	_plan = {"target": target, "after": after, "after_hashes": predicted}
	_phase = WRITE
	_deadline = _now + TIMEOUT_MS
	return true


func _empty_history() -> bool:
	return _current["catch"] == null or _current["catch"] == "[]".to_utf8_buffer()


func _decode(raw: PackedByteArray) -> Dictionary:
	var envelope: Variant = JSON.parse_string(raw.get_string_from_utf8())
	if not envelope is Dictionary or not _shape(envelope, ["payload", "sha256"]) or not envelope["payload"] is String:
		return {}
	var body: Variant = JSON.parse_string(envelope["payload"])
	if not body is Dictionary or not _shape(body, ["version", "scope", "intent_id", "state",
			"initial_catch_sha256", "initial_seed_sha256", "initial_marker_sha256"]):
		return {}
	var state: Variant = body["state"]
	var id: Variant = body["intent_id"]
	var history: Variant = body["initial_catch_sha256"]
	if not state is String or state not in ["pending", "complete"] or not _hex(id, 32) \
			or (history != null and history != "[]".sha256_text()):
		return {}
	var read := {"id": id, "state": state, "history": history}
	# Strict exact bytes additionally enforce the checksum, scopes, both
	# frozen v1 digests, version, and no extra/duplicate JSON keys.
	return read if raw == _record(read) else {}


func _record(intent: Dictionary) -> PackedByteArray:
	return _wrap({"version": VERSION, "scope": _scope, "intent_id": intent["id"], "state": intent["state"],
		"initial_catch_sha256": intent["history"], "initial_seed_sha256": _sha(_seed()),
		"initial_marker_sha256": _sha(_marker())})


func _marker() -> PackedByteArray:
	return _wrap({"version": 1, "established": true, "scope": "user://".sha256_text(),
		"seed_sha256": _sha(_seed())})


func _seed() -> PackedByteArray:
	return _wrap({"version": 1, "generation": 0, "parent": "", "data":
		{"receipts": {}, "purchases": {}, "paid_casts": {}, "bait": "worm", "line": "starter_line"}})


func _wrap(body: Dictionary) -> PackedByteArray:
	var text := JSON.stringify(body, "", true, true)
	return JSON.stringify({"payload": text, "sha256": text.sha256_text()}, "", true, true).to_utf8_buffer()


func _completed(reply: Dictionary) -> Dictionary:
	if not _shape(reply, ["version", "seq", "status", "files"]) or not reply["version"] is int \
			or reply["version"] != WITNESS_VERSION or not reply["status"] is String or reply["status"] != "ok" \
			or not reply["files"] is Dictionary or not _shape(reply["files"], KEYS):
		return {}
	var hashes := {}
	for key in KEYS:
		var entry: Variant = reply["files"][key]
		if not entry is Dictionary or not _shape(entry, ["present", "sha256"]) \
				or not entry["present"] is bool or not entry["sha256"] is String:
			return {}
		if entry["present"]:
			if not _hex(entry["sha256"], 64):
				return {}
			hashes[key] = entry["sha256"]
		else:
			if not entry["sha256"].is_empty():
				return {}
			hashes[key] = null
	return hashes


func _measure(local: Dictionary) -> Dictionary:
	if not _shape(local, KEYS):
		return {}
	var hashes := {}
	for key in KEYS:
		var bytes: Variant = local[key]
		var size := LIMIT_CATCH if key == "catch" else (LIMIT_SMALL if key in ["genesis", "marker"] else LIMIT_SLOT)
		if bytes == null:
			hashes[key] = null
		elif bytes is PackedByteArray and bytes.size() <= size:
			hashes[key] = _sha(bytes)
		else:
			return {}
	return hashes


func _shape(value: Dictionary, fields: Array) -> bool:
	if value.size() != fields.size():
		return false
	for key in fields:
		if not value.has(key):
			return false
	return true


func _hex(value: Variant, width: int) -> bool:
	if not value is String or value.length() != width:
		return false
	for c in value:
		if c not in "0123456789abcdef":
			return false
	return true


func _sha(bytes: PackedByteArray) -> String:
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	if not bytes.is_empty():
		digest.update(bytes)
	return digest.finish().hex_encode()


func _live(live_epoch: String, now_ms: int) -> bool:
	if _phase in [OFF, BLOCKED]:
		return false
	if live_epoch != _epoch or now_ms < _now or now_ms > (1 << 60) or (_deadline >= 0 and now_ms >= _deadline):
		_block()
		return false
	_now = now_ms
	return true


func _block() -> void:
	_phase = BLOCKED
	_read = 0
	_deadline = -1
	_current = {}
	_hashes = {}
	_plan = {}
	_intent = {}
