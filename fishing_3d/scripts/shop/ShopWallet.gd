extends RefCounted
## One logical shop wallet. Only explicit, already-committed catch receipts enter
## it; this script does not inspect the legacy catch journal or any other save.
## Two verified generations are crash containment, not a cross-process lock or
## browser IndexedDB acknowledgement. Use only within the active profile owner.
const Catalog = preload("res://scripts/shop/ShopCatalog.gd")
const FILE_A := "sanbit_shop_v1-a.json"
const FILE_B := "sanbit_shop_v1-b.json"
const MAX_BYTES := 2 * 1024 * 1024
const MAX_RECEIPTS := 4096
const MAX_PURCHASES := 4096
const MAX_PAID_CASTS := 8192
const MAX_GENERATION := 1000000
const MAX_OPEN_CASTS := 64
const MAX_RECENT_CASTS := 512
const HEX := "0123456789abcdef"
const READY := "ready"
const OK_STATUS := "ok"
const UNINITIALIZED := "not_initialized"
const DEGRADED := "recovery_required"
const STALE := "stale"
const UNSAVED := "write_refused"
const UNCERTAIN := "commit_unknown"
const LIMIT := "ledger_limit"
const INVALID := "invalid_request"
const DUPLICATE := "already_applied"

var _root := ""
var _status := UNINITIALIZED
var _known: Array = []
var _active := -1
var _generation := 0
var _digest := ""
var _data: Dictionary = {}
var _open_casts: Dictionary = {}
var _recent_casts: Dictionary = {}


func _init(profile_dir: String = "user://") -> void:
	var tail := profile_dir.substr(7) if profile_dir.begins_with("user://") else ""
	if not profile_dir.begins_with("user://") or "\\" in tail or ":" in tail or tail.begins_with("/"):
		_status = INVALID
		return
	for part in tail.split("/", false):
		if part == "." or part == "..":
			_status = INVALID
			return
	_root = ProjectSettings.globalize_path(profile_dir)
	var pair := _inspect()
	_status = pair["status"]
	if _status == READY:
		_adopt(pair)


func snapshot() -> Dictionary:
	if _status != READY:
		return {"status": _status, "balance": null, "earned": null, "spent": null,
			"shrimp": null, "owns_reinforced": null, "effective_loadout": Catalog.free_loadout()}
	var m := _measure(_data)
	return {"status": READY, "generation": _generation, "balance": m["balance"],
		"earned": m["earned"], "spent": m["spent"], "shrimp": m["shrimp"],
		"owns_reinforced": m["owns_reinforced"], "desired_bait": _data["bait"],
		"equipped_line": _data["line"],
		"effective_loadout": Catalog.loadout(Catalog.WORM if m["shrimp"] == 0 else _data["bait"], _data["line"])}


## The caller must explicitly establish a first wallet activation. A missing
## wallet is not proof of a fresh game, and no legacy credit is minted here.
func initialize_empty() -> String:
	if _status != UNINITIALIZED:
		return DUPLICATE if _status == READY else _status
	var observed := _inspect()
	if observed["status"] != UNINITIALIZED:
		_status = STALE
		return STALE
	var data := {"receipts": {}, "purchases": {}, "paid_casts": {},
		"bait": Catalog.WORM, "line": Catalog.STARTER_LINE}
	var seed := _encode(0, "", data)
	var first := _stage(seed)
	if first.is_empty():
		return UNSAVED
	var second := _stage(seed)
	if second.is_empty():
		_cleanup(first)
		return UNSAVED
	if _inspect()["status"] != UNINITIALIZED:
		_cleanup(first)
		_cleanup(second)
		_status = STALE
		return STALE
	_promote(first, _slot(0))
	var initial := _read_slot(_slot(0))
	if initial["mark"] == "valid" and initial["digest"] == seed["digest"] and not _exists(_slot(1)):
		_promote(second, _slot(1))
	_cleanup(first)
	_cleanup(second)
	var after := _inspect()
	if after["status"] == READY and after["current"]["digest"] == seed["digest"]:
		_adopt(after)
		return OK_STATUS
	_status = after["status"] if after["status"] != READY else STALE
	return UNSAVED if _status == UNINITIALIZED else _status


## Adapter must supply the same opaque durable receipt for every retry.
## Failed/unsaved catches have no receipt and must not call this method.
func grant_receipt(receipt_id: String, disposition: String) -> Dictionary:
	var value := Catalog.receipt_value(disposition)
	if not _id(receipt_id) or value < 0:
		return {"status": INVALID, "credited": 0}
	var gate := _current()
	if gate != READY:
		return {"status": gate, "credited": 0}
	var prior: Dictionary = _data["receipts"]
	if prior.has(receipt_id):
		return {"status": DUPLICATE if prior[receipt_id] == disposition else "conflicting_id", "credited": 0}
	if prior.size() >= MAX_RECEIPTS:
		return {"status": LIMIT, "credited": 0}
	var next := _data.duplicate(true)
	next["receipts"][receipt_id] = disposition
	var result := _commit(next)
	return {"status": result, "credited": null if result == UNCERTAIN else (value if result == OK_STATUS else 0)}


## Plan a restart replay from the caller's proof of a current durable outbox.
## This reads and verifies the current pair once; it never initializes, grants
## or acknowledges a catch. An OK plan returns only unseen, ordered bag/tank
## rows. The caller must still commit each via the normal single-receipt path.
func plan_receipt_replay(items: Variant) -> Dictionary:
	var gate := _current()
	if gate != READY:
		return _replay_refusal(gate)
	if not items is Array:
		return _replay_refusal(INVALID)
	if items.size() > MAX_RECEIPTS:
		return _replay_refusal(LIMIT)
	var prior: Dictionary = _data["receipts"]
	var seen := {}
	var unseen: Array[Dictionary] = []
	for row in items:
		if not (row is Dictionary and _shape(row, ["receipt_id", "disposition"])
				and row["receipt_id"] is String and row["disposition"] is String):
			return _replay_refusal(INVALID)
		var id: String = row["receipt_id"]
		var disposition: String = row["disposition"]
		if not _id(id) or Catalog.receipt_value(disposition) < 0 or seen.has(id):
			return _replay_refusal(INVALID)
		seen[id] = true
		if prior.has(id):
			if prior[id] != disposition:
				return _replay_refusal("conflicting_id")
		else:
			# An exact historical release can be skipped, but the current
			# adapter never emits a new release into the replay backlog.
			if disposition == "release":
				return _replay_refusal(INVALID)
			unseen.append({"receipt_id": id, "disposition": disposition})
	if prior.size() + unseen.size() > MAX_RECEIPTS or _generation + unseen.size() > MAX_GENERATION:
		return _replay_refusal(LIMIT)
	return {"status": OK_STATUS, "unseen": unseen}


func _replay_refusal(status: String) -> Dictionary:
	var empty: Array[Dictionary] = []
	return {"status": status, "unseen": empty}


func buy(sku: String, action_id: String) -> Dictionary:
	var cost := Catalog.price(sku)
	if not _id(action_id) or cost < 0:
		return {"status": INVALID, "charged": 0}
	var gate := _current()
	if gate != READY:
		return {"status": gate, "charged": 0}
	var prev: Dictionary = _data["purchases"]
	if prev.has(action_id):
		return {"status": DUPLICATE if prev[action_id] == sku else "conflicting_id", "charged": 0}
	if _data["paid_casts"].has(action_id):
		return {"status": "conflicting_id", "charged": 0}
	var m := _measure(_data)
	if sku == Catalog.REINFORCED_LINE and m["owns_reinforced"]:
		return {"status": "already_owned", "charged": 0}
	if sku == Catalog.SHRIMP_PACK and m["shrimp"] > Catalog.SHRIMP_STOCK_LIMIT - Catalog.SHRIMP_PER_PACK:
		return {"status": "bait_capacity", "charged": 0}
	if m["balance"] < cost:
		return {"status": "insufficient_credits", "charged": 0}
	if prev.size() >= MAX_PURCHASES:
		return {"status": LIMIT, "charged": 0}
	var next := _data.duplicate(true)
	next["purchases"][action_id] = sku
	if sku == Catalog.REINFORCED_LINE:
		next["line"] = Catalog.REINFORCED_LINE
	var result := _commit(next)
	return {"status": result, "charged": null if result == UNCERTAIN else (cost if result == OK_STATUS else 0)}


func select_loadout(bait: String, line: String) -> String:
	if not Catalog.valid_bait(bait) or not Catalog.valid_line(line):
		return INVALID
	var gate := _current()
	if gate != READY:
		return gate
	if line == Catalog.REINFORCED_LINE and not _measure(_data)["owns_reinforced"]:
		return "item_not_owned"
	if _data["bait"] == bait and _data["line"] == line:
		return DUPLICATE
	var next := _data.duplicate(true)
	next["bait"] = bait
	next["line"] = line
	return _commit(next)


## Issue this only after the gameplay adapter has accepted the cast geometry.
## A failed/empty token never prevents a free cast in the adapter.
func issue_cast_token() -> String:
	if _open_casts.size() >= MAX_OPEN_CASTS:
		return ""
	for attempt in 4:
		var bytes := Crypto.new().generate_random_bytes(16)
		var value := bytes.hex_encode()
		if _id(value) and not _open_casts.has(value) and not _recent_casts.has(value):
			if not _data.get("paid_casts", {}).has(value) and not _data.get("purchases", {}).has(value):
				_open_casts[value] = true
				return value
	return ""


func discard_cast_token(token: String) -> void:
	_open_casts.erase(token)


## A token consumed (or falling back) never authorizes a second physical cast.
## Accepted paid IDs are persisted. Expired free/unknown IDs cannot spend in
## any later process. A fresh valid token always permits the free fallback.
func authorize_accepted_cast(token: String) -> Dictionary:
	if not _id(token):
		return _cast_result(INVALID, false, Catalog.WORM, Catalog.STARTER_LINE, 0)
	if _recent_casts.has(token):
		var prior: Dictionary = _recent_casts[token]
		# Refused replays never return premium bait even to an adapter that
		# mistakenly ignores may_cast. An uncertain earlier debit stays explicit.
		return _cast_result(DUPLICATE, false, Catalog.WORM, Catalog.STARTER_LINE,
			null if prior["shrimp_debited"] == null else 0)
	if _data.get("paid_casts", {}).has(token):
		return _cast_result(DUPLICATE, false, Catalog.WORM, Catalog.STARTER_LINE, 0)
	if not _open_casts.erase(token):
		return _cast_result("unknown_cast", false, Catalog.WORM, Catalog.STARTER_LINE, 0)
	var gate := _current()
	if gate != READY:
		return _remember(token, _cast_result(gate, true, Catalog.WORM, Catalog.STARTER_LINE, 0))
	if _data["purchases"].has(token):
		return _remember(token, _cast_result("conflicting_id", true, Catalog.WORM, _data["line"], 0))
	var line: String = _data["line"]
	if _data["bait"] == Catalog.WORM:
		return _remember(token, _cast_result(OK_STATUS, true, Catalog.WORM, line, 0))
	if _measure(_data)["shrimp"] < 1:
		return _remember(token, _cast_result("bait_empty", true, Catalog.WORM, line, 0))
	if _data["paid_casts"].size() >= MAX_PAID_CASTS:
		return _remember(token, _cast_result(LIMIT, true, Catalog.WORM, line, 0))
	var next := _data.duplicate(true)
	next["paid_casts"][token] = line
	var result := _commit(next)
	if result == OK_STATUS:
		return _remember(token, _cast_result(OK_STATUS, true, Catalog.SHRIMP, line, 1))
	var fallback_line := line if _status == READY else Catalog.STARTER_LINE
	return _remember(token, _cast_result(result, true, Catalog.WORM, fallback_line, null if result == UNCERTAIN else 0))


func _remember(token: String, result: Dictionary) -> Dictionary:
	if _recent_casts.size() >= MAX_RECENT_CASTS:
		_recent_casts.erase(_recent_casts.keys()[0])
	_recent_casts[token] = result.duplicate(true)
	return result


func _cast_result(state: String, may_cast: bool, bait: String, line: String, debit: Variant) -> Dictionary:
	return {"status": state, "may_cast": may_cast, "shrimp_debited": debit,
		"loadout": Catalog.loadout(bait, line)}


func _current() -> String:
	if _status != READY:
		return _status
	var now := _inspect()
	if now["status"] != READY or now.get("fingerprint", []) != _known:
		_status = STALE if now["status"] == READY else DEGRADED
	return _status


func _commit(next: Dictionary) -> String:
	if _generation >= MAX_GENERATION:
		return LIMIT
	if not _valid_data(next) or not _immediate_history(_data, next):
		return INVALID
	var candidate := _encode(_generation + 1, _digest, next)
	var tmp := _stage(candidate)
	if tmp.is_empty():
		return UNSAVED
	if _current() != READY:
		_cleanup(tmp)
		return _status
	# Only the inactive generation may be replaced. A Windows replacement
	# failure must never delete or bless the already accepted active snapshot.
	var dest := _slot(1 - _active)
	_promote(tmp, dest)
	_cleanup(tmp)
	var after := _inspect()
	if after["status"] == READY and after["current"]["digest"] == candidate["digest"] and after["index"] == 1 - _active:
		_adopt(after)
		return OK_STATUS
	if after["status"] == READY and after["fingerprint"] == _known:
		return UNSAVED
	_status = STALE if after["status"] == READY else DEGRADED
	var surviving := _read_slot(_slot(_active))
	if _read_slot(dest)["mark"] == "missing" and surviving.get("raw_digest", "") == _known[_active]:
		return DEGRADED  # Old active survived; failed replacement left no new generation.
	return UNCERTAIN  # Do not promise a charge/refund when the committing bytes cannot be proved.


func _adopt(pair: Dictionary) -> void:
	var snapshot_: Dictionary = pair["current"]
	_active = pair["index"]
	_known = pair["fingerprint"]
	_digest = snapshot_["digest"]
	_generation = snapshot_["generation"]
	_data = snapshot_["data"]
	_status = READY


func _inspect() -> Dictionary:
	if _root.is_empty() or DirAccess.open(_root) == null:
		return {"status": DEGRADED}
	var a := _read_slot(_slot(0))
	var b := _read_slot(_slot(1))
	if a["mark"] == "missing" and b["mark"] == "missing":
		return {"status": UNINITIALIZED}
	if a["mark"] != "valid" or b["mark"] != "valid":
		return {"status": DEGRADED}
	var marks := [a["raw_digest"], b["raw_digest"]]
	if a["generation"] == 0 and b["generation"] == 0 and a["digest"] == b["digest"]:
		return {"status": READY, "current": a, "index": 0, "fingerprint": marks}
	var high: Dictionary = a if a["generation"] > b["generation"] else b
	var low: Dictionary = b if a["generation"] > b["generation"] else a
	if high["generation"] != low["generation"] + 1 or high["parent"] != low["digest"]:
		return {"status": DEGRADED}
	if not _immediate_history(low["data"], high["data"]):
		return {"status": DEGRADED}
	return {"status": READY, "current": high, "index": 0 if high == a else 1, "fingerprint": marks}


func _slot(index: int) -> String:
	return _root.path_join(FILE_A if index == 0 else FILE_B)


func _exists(path: String) -> bool:
	var directory := DirAccess.open(_root)
	return FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path) or (directory != null and directory.is_link(path.get_file()))


func _read_slot(path: String) -> Dictionary:
	var directory := DirAccess.open(_root)
	if directory == null or DirAccess.dir_exists_absolute(path) or directory.is_link(path.get_file()):
		return {"mark": "invalid"}
	if not FileAccess.file_exists(path):
		return {"mark": "missing"}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"mark": "invalid"}
	var size := f.get_length()
	if size <= 0 or size > MAX_BYTES:
		f.close()
		return {"mark": "invalid"}
	var bytes := f.get_buffer(size)
	f.close()
	if bytes.size() != size:
		return {"mark": "invalid"}
	var wrapper := JSON.new()
	if wrapper.parse(bytes.get_string_from_utf8()) != OK:
		return {"mark": "invalid"}
	var envelope: Variant = wrapper.data
	if not (envelope is Dictionary and _shape(envelope, ["payload", "sha256"]) and envelope["payload"] is String and envelope["sha256"] is String):
		return {"mark": "invalid"}
	var payload: String = envelope["payload"]
	var digest: String = envelope["sha256"]
	if not _hex(digest, 64) or payload.sha256_text() != digest:
		return {"mark": "invalid"}
	var parser := JSON.new()
	if parser.parse(payload) != OK:
		return {"mark": "invalid"}
	var body: Variant = parser.data
	if not (body is Dictionary and _shape(body, ["version", "generation", "parent", "data"])):
		return {"mark": "invalid"}
	if not _count(body["version"], Catalog.ECONOMY_VERSION) or int(body["version"]) != Catalog.ECONOMY_VERSION:
		return {"mark": "invalid"}
	if not _count(body["generation"], MAX_GENERATION) or not body["parent"] is String or not body["data"] is Dictionary:
		return {"mark": "invalid"}
	var g := int(body["generation"])
	var parent: String = body["parent"]
	var data: Dictionary = body["data"]
	if not _valid_data(data):
		return {"mark": "invalid"}
	if g == 0:
		if not parent.is_empty() or not data["receipts"].is_empty() or not data["purchases"].is_empty() or not data["paid_casts"].is_empty():
			return {"mark": "invalid"}
		if data["bait"] != Catalog.WORM or data["line"] != Catalog.STARTER_LINE:
			return {"mark": "invalid"}
	elif not _hex(parent, 64):
		return {"mark": "invalid"}
	var raw_hash := HashingContext.new()
	raw_hash.start(HashingContext.HASH_SHA256)
	raw_hash.update(bytes)
	return {"mark": "valid", "generation": g, "parent": parent, "digest": digest,
		"raw_digest": raw_hash.finish().hex_encode(), "data": data}


func _encode(generation: int, parent: String, data: Dictionary) -> Dictionary:
	var payload := JSON.stringify({"version": Catalog.ECONOMY_VERSION, "generation": generation,
		"parent": parent, "data": data}, "", true, true)
	var digest := payload.sha256_text()
	return {"digest": digest, "raw": JSON.stringify({"payload": payload, "sha256": digest}, "", true, true)}


func _stage(candidate: Dictionary) -> String:
	var suffix := Crypto.new().generate_random_bytes(16).hex_encode()
	if not _id(suffix):
		return ""
	var tmp := _root.path_join("sanbit_shop_v1-stage-" + suffix + ".tmp")
	if _exists(tmp):
		return ""
	var raw: String = candidate["raw"]
	if raw.to_utf8_buffer().size() > MAX_BYTES:
		return ""
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return ""
	var written := f.store_string(raw)
	f.flush()
	var io := f.get_error()
	f.close()
	var verify := _read_slot(tmp)
	if not written or io != OK or verify["mark"] != "valid" or verify["digest"] != candidate["digest"] or verify["raw_digest"] != raw.sha256_text():
		_cleanup(tmp)
		return ""
	return tmp


func _promote(staged: String, dest: String) -> Error:
	return DirAccess.rename_absolute(staged, dest)


func _cleanup(tmp: String) -> void:
	if FileAccess.file_exists(tmp):
		DirAccess.remove_absolute(tmp)


func _shape(value: Dictionary, fields: Array) -> bool:
	if value.size() != fields.size():
		return false
	for label in fields:
		if not value.has(label):
			return false
	return true


func _hex(value: String, width: int) -> bool:
	if value.length() != width:
		return false
	for letter in value:
		if letter not in HEX:
			return false
	return true


func _id(value: String) -> bool:
	return _hex(value, 32)


func _count(value: Variant, top: int) -> bool:
	return (typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT) and is_finite(float(value)) and value >= 0 and value <= top and floorf(value) == value


func _measure(data: Dictionary) -> Dictionary:
	var earned := 0
	var spent := 0
	var inventory := 0
	var owned := 0
	for disposition in data["receipts"].values():
		earned += Catalog.receipt_value(disposition)
	for sku in data["purchases"].values():
		spent += Catalog.price(sku)
		if sku == Catalog.SHRIMP_PACK:
			inventory += Catalog.SHRIMP_PER_PACK
		else:
			owned += 1
	inventory -= data["paid_casts"].size()
	return {"earned": earned, "spent": spent, "balance": earned - spent,
		"shrimp": inventory, "reinforced_orders": owned, "owns_reinforced": owned == 1}


func _valid_data(data: Dictionary) -> bool:
	if not _shape(data, ["receipts", "purchases", "paid_casts", "bait", "line"]):
		return false
	if not (data["receipts"] is Dictionary and data["purchases"] is Dictionary and data["paid_casts"] is Dictionary):
		return false
	if not (data["bait"] is String and Catalog.valid_bait(data["bait"]) and data["line"] is String and Catalog.valid_line(data["line"])):
		return false
	var receipts: Dictionary = data["receipts"]
	var purchases: Dictionary = data["purchases"]
	var casts: Dictionary = data["paid_casts"]
	if receipts.size() > MAX_RECEIPTS or purchases.size() > MAX_PURCHASES or casts.size() > MAX_PAID_CASTS:
		return false
	for rid in receipts:
		if not (rid is String and _id(rid) and receipts[rid] is String and Catalog.receipt_value(receipts[rid]) >= 0):
			return false
	for pid in purchases:
		if not (pid is String and _id(pid) and purchases[pid] is String and Catalog.price(purchases[pid]) > 0):
			return false
	for cid in casts:
		if not (cid is String and _id(cid) and not purchases.has(cid) and casts[cid] is String and Catalog.valid_line(casts[cid])):
			return false
	var m := _measure(data)
	if m["balance"] < 0 or m["shrimp"] < 0 or m["shrimp"] > Catalog.SHRIMP_STOCK_LIMIT or m["reinforced_orders"] > 1:
		return false
	if data["line"] == Catalog.REINFORCED_LINE or Catalog.REINFORCED_LINE in casts.values():
		return m["owns_reinforced"]
	return true


func _immediate_history(previous: Dictionary, next: Dictionary) -> bool:
	var added := 0
	for key in ["receipts", "purchases", "paid_casts"]:
		var older: Dictionary = previous[key]
		var newer: Dictionary = next[key]
		if newer.size() < older.size():
			return false
		added += newer.size() - older.size()
		for id in older:
			if not newer.has(id) or older[id] != newer[id]:
				return false
	return added == 1 or (added == 0 and (previous["bait"] != next["bait"] or previous["line"] != next["line"]))
