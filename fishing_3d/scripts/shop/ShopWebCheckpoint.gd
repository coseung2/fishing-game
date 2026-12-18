extends RefCounted
## Pure, line-only Web checkpoint. No filesystem, browser, scene or wallet
## mutation APIs. Trusted adapters supply exact local file bytes, a live owner
## epoch and witness replies from completed read-only storage transactions.
const Catalog := preload("res://scripts/shop/ShopCatalog.gd")
const Receipt := preload("res://scripts/save/CatchReceiptShape.gd")
const FILES := ["marker", "slot_a", "slot_b"]
const SLOTS := ["slot_a", "slot_b"]
const VERSION := 1
const SCOPE := "user://"
const MAX_FILE := 2 * 1024 * 1024
const MAX_CATCH := 8 * 1024 * 1024
const MAX_LEDGER := 4096
const MAX_GENERATION := 1000000
const MAX_SEQUENCE := 2147483647
const DEADLINE_MS := 15000
const POLL_MS := 180
const OFF := "off"
const BOOT := "checking_open"
const ACTIVATE := "activation_required"
const READY := "ready"
const BASE := "checking_previous"
const PERMIT := "may_write_once"
const LOCAL := "waiting_local_result"
const POST := "checking_new"
const RECORD_LOCAL := "waiting_catch_append"
const RECORD_POST := "checking_catch_append"
const RECORD_UNCHANGED := "checking_catch_unchanged"
const UNKNOWN := "unknown"

var _phase := OFF
var _epoch := ""
var _clock := -1
var _seq := 0
var _outstanding := 0
var _due := 0
var _expires := -1
var _checked: Dictionary = {}
var _committed: Dictionary = {}
var _intent: Dictionary = {}
var _result: Dictionary = {}


## Caller must have freshly mounted canonical user:// under a new exclusive
## owner. Never auto-activate, refund, reissue or launch a previous intent.
func open(raw: Dictionary, live_epoch: String, now_ms: int, certified_catch: Variant = null) -> bool:
	if _phase not in [OFF, UNKNOWN] or not _hex(live_epoch, 32) or live_epoch == _epoch:
		return false
	if now_ms < 0 or now_ms > (1 << 60):
		return false
	var candidate := _snapshot(raw)
	var history := _catch_rows(certified_catch)
	if not candidate.is_empty() and not history.is_empty():
		candidate["catch"] = history["hash"]
	else:
		candidate = {}
	_epoch = live_epoch
	_clock = now_ms
	_outstanding = 0
	_committed = {}
	_result = {}
	_intent = {}
	_checked = candidate
	_phase = BOOT
	_due = now_ms
	_expires = now_ms + DEADLINE_MS
	if candidate.is_empty():
		_unknown()
		return false
	return true


func view(live_epoch: String, now_ms: int) -> Dictionary:
	_check(live_epoch, now_ms)
	var display: Dictionary = _committed.get("projection", {})
	var loadout := Catalog.free_loadout()
	if _phase == READY:
		loadout = Catalog.loadout(Catalog.WORM, display["equipped_line"])
	return {"phase": _phase, "acknowledged": not display.is_empty(),
		"snapshot": display.duplicate(true), "cast_loadout": loadout, "shrimp_available": false}


## Only an explicit first activation on a trusted new profile may call this.
## Drive-by reads and missing established files do not auto-reseed anything.
func request_activation(explicit_new_profile: bool, live_epoch: String, now_ms: int) -> bool:
	if not _check(live_epoch, now_ms) or _phase != ACTIVATE or not explicit_new_profile:
		return false
	var id := _new_id()
	if id.is_empty():
		return false
	var seed := _seed_raw()
	var after := _snapshot({"marker": _marker_raw(), "slot_a": seed, "slot_b": seed})
	after["catch"] = _checked["catch"]
	return _start({"kind": "activate", "id": id}, after, now_ms)


func request_line_purchase(live_epoch: String, now_ms: int) -> bool:
	if not _check(live_epoch, now_ms) or _phase != READY:
		return false
	var display: Dictionary = _committed["projection"]
	if display["owns_reinforced"] or display["balance"] < Catalog.price(Catalog.REINFORCED_LINE):
		return false
	var id := _new_id()
	if id.is_empty():
		return false
	var next: Dictionary = _committed["data"].duplicate(true)
	next["purchases"][id] = Catalog.REINFORCED_LINE
	next["line"] = Catalog.REINFORCED_LINE
	return _start({"kind": "buy_line", "id": id}, _next(next), now_ms)


func request_line_equip(line: String, live_epoch: String, now_ms: int) -> bool:
	if not _check(live_epoch, now_ms) or _phase != READY or not Catalog.valid_line(line):
		return false
	var display: Dictionary = _committed["projection"]
	if display["equipped_line"] == line or (line == Catalog.REINFORCED_LINE and not display["owns_reinforced"]):
		return false
	var id := _new_id()
	if id.is_empty():
		return false
	var next: Dictionary = _committed["data"].duplicate(true)
	next["line"] = line
	return _start({"kind": "equip_line", "id": id, "line": line}, _next(next), now_ms)


## Synchronous, one-use permit for the trusted game's *already built* row.
## It reserves the proof, not an arbitrary path, record write, or receipt.
func begin_catch_record(raw_wallet: Dictionary, raw_old: Variant, expected: Dictionary,
		live_epoch: String, now_ms: int) -> String:
	if not _check(live_epoch, now_ms) or _phase != READY:
		return ""
	var wallet := _snapshot(raw_wallet)
	var history := _catch_rows(raw_old)
	if wallet.is_empty() or history.is_empty() or wallet["hashes"] != _committed["hashes"] \
			or history["hash"] != _committed["catch"]:
		_unknown()
		return ""
	var row := _record_row(expected)
	if row.is_empty():
		return ""
	if row.has("receipt_id"):
		if _committed["data"]["receipts"].has(row["receipt_id"]):
			return ""
		for previous: Dictionary in history["rows"]:
			if previous.get("receipt_id") == row["receipt_id"]:
				return ""
	var permit := _new_id()
	if permit.is_empty():
		return ""
	_result = {}
	_intent = {"command": {"kind": "record_catch", "id": permit}, "base": _committed,
		"old_rows": history["rows"], "record": row}
	_phase = RECORD_LOCAL
	_expires = now_ms + DEADLINE_MS
	return permit


## Only the same synchronous Journal call may finish that reservation. A
## local commit is not a durable success. False-looking writes never become
## success and can unlock only after an independently completed unchanged read.
func finish_catch_record(permit: String, committed: bool, raw_wallet: Dictionary, raw_catch: Variant,
		verified_outbox: Dictionary, live_epoch: String, now_ms: int) -> bool:
	if not _check(live_epoch, now_ms) or _phase != RECORD_LOCAL or permit != _intent["command"]["id"]:
		return false
	var wallet := _snapshot(raw_wallet)
	var history := _catch_rows(raw_catch)
	if wallet.is_empty() or history.is_empty() or wallet["hashes"] != _intent["base"]["hashes"]:
		_unknown()
		return false
	_due = now_ms
	if not committed:
		if history["hash"] != _intent["base"]["catch"]:
			_unknown()
			return false
		_intent = {"base": _intent["base"]}
		_phase = RECORD_UNCHANGED
		return false

	var previous: Array = _intent["old_rows"]
	var rows: Array = history["rows"]
	if not raw_catch is PackedByteArray or history["hash"] == _intent["base"]["catch"] \
			or rows.size() != previous.size() + 1 or rows.back() != _intent["record"]:
		_unknown()
		return false
	for i in range(previous.size()):
		if previous[i] != rows[i]:
			_unknown()
			return false
	if _catch_proof(raw_catch, verified_outbox).is_empty():
		_unknown()
		return false
	# One whole old/new pair. A release changes only the verified catch identity.
	var after: Dictionary = _intent["base"].duplicate()
	after["catch"] = history["hash"]
	_intent = {"base": _intent["base"], "after": after, "command": _intent["command"]}
	_phase = RECORD_POST
	return true


func _record_row(raw: Dictionary) -> Dictionary:
	var keys := ["id", "cm", "grams", "place"]
	if raw.has("appearance_seed"):
		keys.append("appearance_seed")
	var disposition: Variant = raw.get("place")
	if disposition in ["bag", "tank"]:
		keys.append("receipt_id")
	elif disposition != "release":
		return {}
	if not _shape(raw, keys) or not _valid_catch(raw) or floorf(raw["grams"]) != raw["grams"] \
			or (disposition != "release" and not Receipt.valid_row(raw)):
		return {}
	# Identical to CatchJournal's numeric/JSON representation on reread.
	return JSON.parse_string(JSON.stringify(raw, "", true, true))


## Only the game adapter passes the exact same raw primary it just verified
## through CatchJournal's typed complete-current-primary outbox. The caller
## does not choose a reward ID or any file key; the next verified unseen
## receipt is taken in journal order, and the whole source must agree.
func request_next_grant(raw_catch: Variant, verified_outbox: Dictionary,
		live_epoch: String, now_ms: int) -> bool:
	if not _check(live_epoch, now_ms) or _phase != READY:
		return false
	if raw_catch == null:
		if _committed["catch"] != null:
			_unknown()
		return false
	if not raw_catch is PackedByteArray or raw_catch.is_empty() or raw_catch.size() > MAX_CATCH \
			or _raw_hash(raw_catch) != _committed["catch"]:
		_unknown()
		return false
	var proof := _catch_proof(raw_catch, verified_outbox)
	if proof.is_empty():
		return false
	var prior: Dictionary = _committed["data"]["receipts"]
	var unseen: Array[Dictionary] = []
	for row in proof["receipts"]:
		var id: String = row["receipt_id"]
		var disposition: String = row["disposition"]
		if prior.has(id):
			if prior[id] != disposition:
				return false
		else:
			unseen.append(row)
	if unseen.is_empty() or prior.size() + unseen.size() > MAX_LEDGER:
		return false
	var row := unseen[0]
	var next: Dictionary = _committed["data"].duplicate(true)
	next["receipts"][row["receipt_id"]] = row["disposition"]
	return _start({"kind": "grant", "id": row["receipt_id"], "disposition": row["disposition"]},
		_next(next), now_ms)


func _start(command: Dictionary, after: Dictionary, now_ms: int) -> bool:
	if after.is_empty():
		return false
	var base := _checked if _phase == ACTIVATE else _committed
	_intent = {"command": command, "base": base, "after": after}
	_result = {}
	_phase = BASE
	_due = now_ms
	_expires = now_ms + DEADLINE_MS
	return true


## Every line-only v1 read uses the same fixed catch key and sequence.
## No requested paths, expected hashes, provider token or UI data.
func next_witness(live_epoch: String, now_ms: int) -> Dictionary:
	if not _check(live_epoch, now_ms) or _phase not in [BOOT, BASE, POST, RECORD_POST, RECORD_UNCHANGED] \
			or _outstanding != 0 or now_ms < _due:
		return {}
	if _seq >= MAX_SEQUENCE:
		_unknown()
		return {}
	_seq += 1
	_outstanding = _seq
	return {"seq": _seq, "include_catch": true}


## The trusted platform emits status ok only after the actual transaction's
## oncomplete and exact-byte hashing; get/FS callback/elapsed time isn't proof.
func observe(report: Dictionary, live_epoch: String, now_ms: int) -> bool:
	if not _check(live_epoch, now_ms) or _outstanding == 0:
		return false
	var seq: Variant = report.get("seq")
	if not seq is int or seq != _outstanding:
		return false  # Stale or foreign callbacks cannot consume this read.
	_outstanding = 0
	if not _shape(report, ["version", "seq", "status", "files"]) or not report["version"] is int \
			or report["version"] != VERSION or not report["status"] is String or report["status"] != "ok" \
			or not report["files"] is Dictionary:
		_unknown()
		return false
	var observed := _witness_hashes(report["files"])
	if observed.is_empty():
		_unknown()
		return false
	match _phase:
		BOOT:
			if not _matches(observed, _checked):
				_unknown()
				return false
			_publish_open()
		BASE:
			if not _matches(observed, _intent["base"]):
				_unknown()
				return false
			_phase = PERMIT
		POST, RECORD_POST:
			if _matches(observed, _intent["after"]):
				_ack()
			elif _matches(observed, _intent["base"]):
				_due = now_ms + POLL_MS  # Only the immediately previous whole state may wait.
			else:
				_unknown()
				return false
		RECORD_UNCHANGED:
			if not _matches(observed, _intent["base"]):
				_unknown()
				return false
			_intent = {}
			_expires = -1
			_phase = READY  # No confirmation for an unchanged failed attempt.
		_:
			_unknown()
			return false
	return true


func _matches(observed: Dictionary, expected: Dictionary) -> bool:
	return observed["wallet"] == expected["hashes"] and observed["catch"] == expected["catch"]


## Single-use permission, after base readback, fresh local recheck and live
## epoch. Caller invokes exactly one existing frozen mutator synchronously,
## then reports newly read raw local bytes. UI never receives the Wallet.
func take_local_command(raw_previous: Dictionary, live_epoch: String, now_ms: int,
		catch_identity: Variant = null) -> Dictionary:
	if not _check(live_epoch, now_ms) or _phase != PERMIT:
		return {}
	var current := _snapshot(raw_previous)
	if current.is_empty() or current["hashes"] != _intent["base"]["hashes"] \
			or catch_identity != _intent["base"]["catch"]:
		_unknown()
		return {}
	_phase = LOCAL
	return _intent["command"].duplicate(true)


func report_local(raw_result: Dictionary, live_epoch: String, now_ms: int,
		catch_identity: Variant = null) -> bool:
	if not _check(live_epoch, now_ms) or _phase != LOCAL:
		return false
	var current := _snapshot(raw_result)
	if current.is_empty() or current["hashes"] != _intent["after"]["hashes"] \
			or catch_identity != _intent["after"]["catch"]:
		_unknown()
		return false
	_phase = POST
	_due = now_ms
	return true


func take_confirmation(live_epoch: String, now_ms: int) -> Dictionary:
	if not _check(live_epoch, now_ms) or _phase != READY:
		return {}
	var result := _result
	_result = {}
	return result


func _publish_open() -> void:
	_expires = -1
	if _checked["kind"] == "ready":
		_committed = _checked
		_phase = READY
	else:
		_phase = ACTIVATE


func _ack() -> void:
	_committed = _intent["after"]
	_checked = _committed
	_result = _intent["command"].duplicate(true)
	_result["generation"] = _committed["generation"]
	_intent = {}
	_expires = -1
	_phase = READY


func _unknown() -> void:
	_phase = UNKNOWN
	_outstanding = 0
	_expires = -1
	_intent = {}
	_result = {}
	_checked = {}


func _check(live_epoch: String, now_ms: int) -> bool:
	if _phase in [OFF, UNKNOWN]:
		return false
	if live_epoch != _epoch or now_ms < _clock or now_ms > (1 << 60) or (_expires >= 0 and now_ms >= _expires):
		_unknown()
		return false
	_clock = now_ms
	return true


func _next(data: Dictionary) -> Dictionary:
	if _committed["generation"] >= MAX_GENERATION:
		return {}
	var next_generation: int = _committed["generation"] + 1
	var next_active: int = 1 - _committed["active"]
	var raw := _encode(next_generation, _committed["payload_hash"], data)
	var hashes: Dictionary = _committed["hashes"].duplicate()
	hashes[SLOTS[next_active]] = _raw_hash(raw)
	var after := _ready_snapshot(hashes, next_generation, next_active, _payload_hash(raw), data)
	after["catch"] = _committed["catch"]
	return after


func _witness_hashes(files: Dictionary) -> Dictionary:
	var keys := FILES + ["catch"]
	if not _shape(files, keys):
		return {}
	var wallet := {}
	var catch_hash: Variant = null
	for key in keys:
		var entry: Variant = files[key]
		if not entry is Dictionary or not _shape(entry, ["present", "sha256"]) or not entry["present"] is bool \
				or not entry["sha256"] is String:
			return {}
		if entry["present"] and not _hex(entry["sha256"], 64):
			return {}
		if not entry["present"] and not entry["sha256"].is_empty():
			return {}
		var value: Variant = entry["sha256"] if entry["present"] else null
		if key == "catch":
			catch_hash = value
		else:
			wallet[key] = value
	return {"wallet": wallet, "catch": catch_hash}


func _snapshot(raw: Dictionary) -> Dictionary:
	if not _shape(raw, FILES):
		return {}
	var hashes := {}
	for key in FILES:
		if raw[key] == null:
			hashes[key] = null
		elif raw[key] is PackedByteArray and raw[key].size() > 0 and raw[key].size() <= MAX_FILE:
			hashes[key] = _raw_hash(raw[key])
		else:
			return {}
	if raw["marker"] == null:
		if raw["slot_a"] == null and raw["slot_b"] == null:
			return {"kind": "fresh", "hashes": hashes}
		var seed := _seed_raw()
		if raw["slot_a"] == seed and raw["slot_b"] == seed:
			return {"kind": "seed", "hashes": hashes}
		return {}
	if raw["marker"] != _marker_raw() or raw["slot_a"] == null or raw["slot_b"] == null:
		return {}
	var a := _decode(raw["slot_a"])
	var b := _decode(raw["slot_b"])
	if a.is_empty() or b.is_empty():
		return {}
	if a["generation"] == 0 and b["generation"] == 0:
		return _ready_snapshot(hashes, 0, 0, a["payload_hash"], a["data"])
	var active := 0 if a["generation"] > b["generation"] else 1
	var high := a if active == 0 else b
	var low := b if active == 0 else a
	if high["generation"] != low["generation"] + 1 or high["parent"] != low["payload_hash"] \
			or not _one_line_step(low["data"], high["data"]):
		return {}
	return _ready_snapshot(hashes, high["generation"], active, high["payload_hash"], high["data"])


func _ready_snapshot(hashes: Dictionary, generation: int, active: int, root: String, data: Dictionary) -> Dictionary:
	var amount := _amount(data)
	var spent := 0 if data["purchases"].is_empty() else Catalog.price(Catalog.REINFORCED_LINE)
	var display := {"status": "ready", "generation": generation, "balance": amount - spent,
		"earned": amount, "spent": spent, "shrimp": 0,
		"owns_reinforced": not data["purchases"].is_empty(), "desired_bait": Catalog.WORM,
		"equipped_line": data["line"], "effective_loadout": Catalog.loadout(Catalog.WORM, data["line"])}
	return {"kind": "ready", "hashes": hashes, "generation": generation, "active": active,
		"payload_hash": root, "data": data, "projection": display}


func _decode(raw: PackedByteArray) -> Dictionary:
	var text := raw.get_string_from_utf8()
	var body: Variant = JSON.parse_string(text)
	if not body is Dictionary or not _shape(body, ["payload", "sha256"]) \
			or not body["payload"] is String or not _hex(body["sha256"], 64):
		return {}
	var parsed: Variant = JSON.parse_string(body["payload"])
	if not parsed is Dictionary or not _shape(parsed, ["version", "generation", "parent", "data"]) \
			or not _int_between(parsed["version"], VERSION, VERSION) \
			or not _int_between(parsed["generation"], 0, MAX_GENERATION) or not parsed["parent"] is String \
			or not parsed["data"] is Dictionary or not _line_data(parsed["data"]):
		return {}
	var generation := int(parsed["generation"])
	var data: Dictionary = parsed["data"]
	if generation == 0:
		if raw != _seed_raw():
			return {}
	elif not _hex(parsed["parent"], 64):
		return {}
	if raw != _encode(generation, parsed["parent"], data):
		return {}  # Exact canonical UTF-8, checksum and unambiguous wrapper.
	return {"generation": generation, "parent": parsed["parent"], "data": data, "payload_hash": body["sha256"]}


func _line_data(data: Dictionary) -> bool:
	if not _shape(data, ["receipts", "purchases", "paid_casts", "bait", "line"]) \
			or not data["receipts"] is Dictionary or not data["purchases"] is Dictionary \
			or not data["paid_casts"] is Dictionary or not data["paid_casts"].is_empty() \
			or not data["bait"] is String or data["bait"] != Catalog.WORM \
			or not data["line"] is String or not Catalog.valid_line(data["line"]):
		return false
	if data["receipts"].size() > MAX_LEDGER or data["purchases"].size() > 1:
		return false
	for id in data["receipts"]:
		if not _hex(id, 32) or data["receipts"][id] not in ["bag", "tank"]:
			return false
	for id in data["purchases"]:
		if not _hex(id, 32) or data["purchases"][id] != Catalog.REINFORCED_LINE:
			return false
	if data["purchases"].is_empty():
		return data["line"] == Catalog.STARTER_LINE
	return _amount(data) >= Catalog.price(Catalog.REINFORCED_LINE)


func _one_line_step(low: Dictionary, high: Dictionary) -> bool:
	if not _preserved(low["receipts"], high["receipts"]) or not _preserved(low["purchases"], high["purchases"]):
		return false
	var grows_receipts: int = high["receipts"].size() - low["receipts"].size()
	var grows_orders: int = high["purchases"].size() - low["purchases"].size()
	if grows_receipts == 1 and grows_orders == 0:
		return high["line"] == low["line"]
	if grows_receipts == 0 and grows_orders == 1:
		return high["line"] == Catalog.REINFORCED_LINE
	return grows_receipts == 0 and grows_orders == 0 and high["line"] != low["line"]


func _preserved(before: Dictionary, after: Dictionary) -> bool:
	for key in before:
		if not after.has(key) or after[key] != before[key]:
			return false
	return true


func _catch_rows(raw: Variant) -> Dictionary:
	if raw == null:
		return {"hash": null, "rows": []}
	if not raw is PackedByteArray or raw.is_empty() or raw.size() > MAX_CATCH:
		return {}
	var text: String = raw.get_string_from_utf8()
	var rows: Variant = JSON.parse_string(text)
	if not rows is Array or text.to_utf8_buffer() != raw or not Receipt.unambiguous_json(text, rows):
		return {}
	for row in rows:
		if not row is Dictionary or not _valid_catch(row) or not Receipt.valid_fence(row):
			return {}
	return {"hash": _raw_hash(raw), "rows": rows}


func _catch_proof(raw: PackedByteArray, outbox: Dictionary) -> Dictionary:
	if not outbox.get("error") is int or outbox["error"] != OK \
			or not outbox.get("primary_exists") is bool or not outbox["primary_exists"] \
			or not outbox.get("receipts") is Array:
		return {}
	var history := _catch_rows(raw)
	if history.is_empty():
		return {}
	var rows: Array = history["rows"]
	var first := 0
	for i in range(rows.size() - 1, -1, -1):
		var row: Variant = rows[i]
		if not row is Dictionary:
			return {}
		if row.has(Receipt.FENCE):
			if not Receipt.valid_fence(row):
				return {}
			first = i
			break
	var seen := {}
	var typed: Array[Dictionary] = []
	for i in range(rows.size()):
		var row: Variant = rows[i]
		if not row is Dictionary or not _valid_catch(row):
			return {}
		if not row.has("receipt_id"):
			continue
		var id: Variant = row["receipt_id"]
		if i < first:
			if Receipt.valid_id(id):
				seen[id] = true
			continue
		if not Receipt.valid_row(row) or seen.has(id):
			return {}
		seen[id] = true
		typed.append({"receipt_id": id, "disposition": row["place"]})
	if typed != outbox["receipts"]:
		return {}
	return {"hash": history["hash"], "receipts": typed}


func _valid_catch(row: Dictionary) -> bool:
	var cm: Variant = row.get("cm")
	var grams: Variant = row.get("grams")
	return Receipt.valid_appearance(row) and _int_between(row.get("id"), 0, preload("res://scripts/data/SanbitCatchProfile.gd").species_count() - 1) and _positive(cm) \
		and (not row.has("grams") or _positive(grams)) and row.get("place", "tank") in ["bag", "tank", "release"]


func _positive(number: Variant) -> bool:
	return (number is int or number is float) and is_finite(number) and number > 0


func _amount(data: Dictionary) -> int:
	var result := 0
	for disposition in data["receipts"].values():
		result += Catalog.receipt_value(disposition)
	return result


func _int_between(value: Variant, minimum: int, maximum: int) -> bool:
	return (value is int or value is float) and is_finite(value) and value >= minimum and value <= maximum and floorf(value) == value


func _shape(value: Dictionary, keys: Array) -> bool:
	if value.size() != keys.size():
		return false
	for key in keys:
		if not value.has(key):
			return false
	return true


func _hex(value: Variant, count: int) -> bool:
	if not value is String or value.length() != count:
		return false
	for c in value:
		if c not in "0123456789abcdef":
			return false
	return true


func _new_id() -> String:
	var bytes := Crypto.new().generate_random_bytes(16)
	return bytes.hex_encode() if bytes.size() == 16 else ""


func _raw_hash(bytes: PackedByteArray) -> String:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(bytes)
	return hash.finish().hex_encode()


func _payload_hash(bytes: PackedByteArray) -> String:
	var envelope: Dictionary = JSON.parse_string(bytes.get_string_from_utf8())
	return envelope["sha256"]


func _encode(generation: int, parent: String, data: Dictionary) -> PackedByteArray:
	return _wrap({"version": VERSION, "generation": generation, "parent": parent, "data": data})


func _seed_raw() -> PackedByteArray:
	return _encode(0, "", {"receipts": {}, "purchases": {}, "paid_casts": {},
		"bait": Catalog.WORM, "line": Catalog.STARTER_LINE})


func _marker_raw() -> PackedByteArray:
	return _wrap({"version": 1, "established": true, "scope": SCOPE.sha256_text(),
		"seed_sha256": _raw_hash(_seed_raw())})


func _wrap(body: Dictionary) -> PackedByteArray:
	var payload := JSON.stringify(body, "", true, true)
	return JSON.stringify({"payload": payload, "sha256": payload.sha256_text()}, "", true, true).to_utf8_buffer()
