extends RefCounted
## Trusted line-only Web executor. The base is intentionally inert: a later
## private guarded adapter must implement the protected owner/witness methods.
## No UI-supplied profile, IDs, prices, txn data, filenames or authority.
const Store := preload("res://scripts/shop/WebShopFileStore.gd")
const Genesis := preload("res://scripts/shop/ShopWebGenesis.gd")
const Point := preload("res://scripts/shop/ShopWebCheckpoint.gd")
const Admission := preload("res://scripts/shop/ShopWalletAdmission.gd")
const Catalog := preload("res://scripts/shop/ShopCatalog.gd")
const Journal := preload("res://scripts/save/CatchJournal.gd")
const MAX_WITNESS := 2147483647
const OFF := "off"
const GEN := "genesis"
const MARKET := "market"
const BLOCK := "blocked"

var _started := false
var _mode := OFF
var _epoch := ""
var _binding := ""
var _lease_id := ""
var _seq := 0
var _store: Store
var _genesis: Genesis
var _point: Point
var _dispatch: Dictionary = {}
var _queued: Variant
var _armed_reply := false
var _final_witness: Dictionary = {}
var _sealed_hash := ""
var _record_permit := ""
var _record_expected: Dictionary = {}
var _last_wallet: Dictionary = {}
var _unsettled := false


func start() -> bool:
	if _started:
		return false
	_started = true
	if not _owner_active():
		return false
	var binding := _scope_binding()
	var live_lease_id := _live_lease_id()
	if not _hex(binding, 64) or not _hex(live_lease_id, 32):
		return false
	var token := Crypto.new().generate_random_bytes(16)
	if token.size() != 16:
		return false
	_binding = binding
	_lease_id = live_lease_id
	_epoch = token.hex_encode()
	_mode = GEN
	_store = _make_store()
	_genesis = Genesis.new()
	var raw := _store.capture()
	if raw.is_empty() or not _check_owner() or not _genesis.open(raw["files"], true,
			_binding, _first_origin_allowed(), _epoch, _clock()):
		_block()
		return false
	return true


## Both observer protocols share the one outstanding read and the one
## monotonic transport sequence. Calling pump is never a UI effect.
func pump() -> void:
	if not _check_owner():
		return
	if not _dispatch.is_empty():
		if _armed_reply and _queued != null:
			_consume()
		else:
			_refresh()  # Enforce the reducer deadline even if no callback.
		return
	_refresh()
	match _mode:
		GEN:
			match _genesis.phase(_epoch, _clock()):
				Genesis.WRITE:
					_apply_genesis()
					return
				Genesis.SEALED:
					_enter_market()
					return
			_issue(_genesis.next_witness(_epoch, _clock()), Genesis.WITNESS_VERSION)
		MARKET:
			if _point.view(_epoch, _clock())["phase"] == Point.PERMIT:
				_apply_wallet()
				return
			_issue(_point.next_witness(_epoch, _clock()), Point.VERSION)


func request_first_activation() -> bool:
	if not _check_owner() or _mode != GEN or not _first_origin_allowed():
		return false
	if not _genesis.request_first(_epoch, _clock()):
		return false
	_unsettled = true
	return true


func request_line_purchase() -> bool:
	if not _market_ready() or not _point.request_line_purchase(_epoch, _clock()):
		return false
	_unsettled = true
	return true


func request_line_equip(line: String) -> bool:
	if not _market_ready() or not _point.request_line_equip(line, _epoch, _clock()):
		return false
	_unsettled = true
	return true


## Trusted world adapter only. Reserve the already chosen typed Journal row
## immediately before its one synchronous CatchJournal.append call.
func begin_catch_record(expected_record: Dictionary) -> String:
	if not _market_ready():
		return ""
	var previous := _read_with_seal()
	if previous.is_empty():
		_block()
		return ""
	var permit := _point.begin_catch_record(_wallet_files(previous["files"]), previous["files"]["catch"],
			expected_record, _epoch, _clock())
	if permit.is_empty():
		_refresh()
		return ""
	if not _check_owner():
		return ""
	_record_permit = permit
	_unsettled = true
	return permit


## The caller knows whether the exact Journal call committed (including an
## exact already-committed receipt probe). The controller, not the caller,
## reads the sole canonical path and its typed complete outbox.
func finish_catch_record(permit: String, exact_committed: bool) -> bool:
	if not _check_owner() or _mode != MARKET or permit.is_empty() or permit != _record_permit:
		return false
	_record_permit = ""
	var after := _read_with_seal()
	if after.is_empty():
		_block()
		return false
	var outbox := {}
	if exact_committed:
		var journal := Journal.new(Store.CATCH_PATH, 5)
		outbox = journal.read_reward_outbox()
		var checked := _read_with_seal()
		if checked.get("hashes", {}) != after["hashes"]:
			_block()
			return false
	if not _check_owner():
		return false
	var accepted := _point.finish_catch_record(permit, exact_committed,
			_wallet_files(after["files"]), after["files"]["catch"], outbox, _epoch, _clock())
	_refresh()
	if _mode == MARKET and _point.view(_epoch, _clock())["phase"] in [Point.RECORD_POST, Point.RECORD_UNCHANGED]:
		_record_expected = after["hashes"].duplicate()
	return accepted and _check_owner()


## Only actual complete current-primary canonical catch bytes enter this
## path. The stable receipt and disposition come from CatchJournal, not UI.
func request_next_grant() -> bool:
	if not _market_ready():
		return false
	var initial := _read_with_seal()
	if initial.is_empty():
		_block()
		return false
	var raw: Variant = initial["files"]["catch"]
	if raw == null:
		_point.request_next_grant(null, {}, _epoch, _clock())
		_refresh()  # A previously verified present file disappearing is not "no rewards."
		return false
	var journal := Journal.new(Store.CATCH_PATH, 5)
	var proof := journal.read_reward_outbox()
	var after := _read_with_seal()
	if after.get("hashes", {}) != initial["hashes"] or not _check_owner():
		_block()
		return false
	if not _point.request_next_grant(raw, proof, _epoch, _clock()):
		_refresh()
		return false
	_unsettled = true
	return true


## Never expose the mutable Wallet, a local commit result or unobserved gear.
func view() -> Dictionary:
	_refresh()
	var status := _mode
	var available := false
	var activate := false
	var gear := Catalog.free_loadout()
	match _mode:
		GEN:
			activate = _genesis.phase(_epoch, _clock()) == Genesis.FRESH and _first_origin_allowed()
			status = "activation_required" if activate else "initializing"
		MARKET:
			var point := _point.view(_epoch, _clock())
			available = point["phase"] == Point.READY
			status = "ready" if available else "pending"
			gear = point["cast_loadout"]
	return {"phase": status, "can_activate": activate, "can_transact": available,
		"wallet": _last_wallet.duplicate(true), "cast_loadout": gear, "shrimp_available": false,
		"outcome_unknown": _mode == BLOCK and _unsettled}


func take_confirmation() -> Dictionary:
	_refresh()
	if _mode != MARKET or not _check_owner():
		return {}
	return _point.take_confirmation(_epoch, _clock())


func _market_ready() -> bool:
	_refresh()
	return _mode == MARKET and _check_owner() and _point.view(_epoch, _clock())["phase"] == Point.READY


func _issue(request: Dictionary, protocol: int) -> void:
	if request.is_empty() or not _check_owner():
		return
	if _seq >= MAX_WITNESS or not _dispatch.is_empty():
		_block()
		return
	_seq += 1
	var id := _seq
	_dispatch = {"transport": id, "local": request["seq"], "version": protocol, "epoch": _epoch}
	_armed_reply = false
	_queued = null
	var callback := Callable(self, "_queue_reply").bind(id, protocol, _epoch)
	var accepted: bool
	if protocol == Genesis.WITNESS_VERSION:
		accepted = _request_genesis(id, callback)
	else:
		accepted = _request_wallet(id, request["include_catch"], callback)
	# A reentrant callback never makes a local mutation; consume only after
	# the provider actually returns that it accepted this exact read.
	if not accepted or not _check_owner():
		_block()
		return
	_armed_reply = true


func _queue_reply(reply: Variant, bound: int, protocol: int, epoch: String) -> void:
	if _dispatch.get("transport") != bound or _dispatch.get("version") != protocol \
			or _dispatch.get("epoch") != epoch or _queued != null:
		return
	# Malformed results are remembered as a denial, never a positive reply.
	_queued = reply.duplicate(true) if reply is Dictionary else false


func _consume() -> void:
	var request := _dispatch
	var reply: Variant = _queued
	_dispatch = {}
	_queued = null
	_armed_reply = false
	if not _check_owner() or request["epoch"] != _epoch or not reply is Dictionary \
			or not reply.get("version") is int or reply["version"] != request["version"] \
			or not reply.get("seq") is int or reply["seq"] != request["transport"]:
		_block()
		return
	reply["seq"] = request["local"]  # Only bound seq changes; all file evidence stays exact.
	if _mode == GEN and request["version"] == Genesis.WITNESS_VERSION:
		if not _genesis.observe(reply, _epoch, _clock()) or not _check_owner():
			_block()
			return
		if _genesis.permits_read_only_checkpoint(_epoch, _clock()):
			_final_witness = reply["files"].duplicate(true)
	elif _mode == MARKET and request["version"] == Point.VERSION:
		# Once our same-session append/unchanged result is captured, a later
		# IDB match cannot bless newly divergent mounted bytes for this owner.
		if not _record_expected.is_empty() and _read_with_seal().get("hashes", {}) != _record_expected:
			_block()
			return
		if not _point.observe(reply, _epoch, _clock()) or not _check_owner():
			_block()
			return
		if _point.view(_epoch, _clock())["phase"] == Point.READY:
			_record_expected = {}
			_unsettled = false
	else:
		_block()
		return
	_refresh()


func _apply_genesis() -> void:
	var before := _store.capture()
	if before.is_empty() or not _check_owner():
		_block()
		return
	var permit := _genesis.take_local_write(before["files"], true, _epoch, _clock())
	if permit.is_empty() or not _check_owner():
		_block()
		return
	_unsettled = true
	_store.promote_genesis(permit, before["hashes"], Callable(self, "_same_owner"))
	# Exact bytes may have landed despite a false rename error. The pure
	# reducer will only request an independent witness, never present success.
	if not _check_owner():
		return
	var after := _store.capture()
	if after.is_empty() or not _check_owner() or not _genesis.report_local(after["files"], true, _epoch, _clock()):
		_block()


func _enter_market() -> void:
	var initial := _store.capture()
	if initial.is_empty() or not _check_owner() or _final_witness.is_empty() \
			or not _same_witness(initial["hashes"], _final_witness) or initial["hashes"]["genesis"] == null:
		_block()
		return
	_sealed_hash = initial["hashes"]["genesis"]
	_point = Point.new()
	if not _point.open(_wallet_files(initial["files"]), _epoch, _clock(), initial["files"]["catch"]):
		_block()
		return
	_final_witness = {}
	_mode = MARKET


func _apply_wallet() -> void:
	var before := _read_with_seal()
	if before.is_empty() or not _check_owner():
		_block()
		return
	var command := _point.take_local_command(_wallet_files(before["files"]), _epoch, _clock(), before["hashes"]["catch"])
	if command.is_empty() or not _check_owner():
		_block()
		return
	# Activation is exclusively the certified Genesis protocol. A v1 point
	# permit can never initialize, recreate or migrate the wallet.
	if command["kind"] not in ["grant", "buy_line", "equip_line"]:
		_block()
		return
	var admitted := Admission.new("user://", true).inspect()
	var guarded := _read_with_seal()
	if not admitted.get("can_write", false) or guarded.get("hashes", {}) != before["hashes"] or not _check_owner():
		_block()
		return
	match command["kind"]:
		"grant":
			admitted["wallet"].grant_receipt(command["id"], command["disposition"])
		"buy_line":
			admitted["wallet"].buy(Catalog.REINFORCED_LINE, command["id"])
		"equip_line":
			admitted["wallet"].select_loadout(Catalog.WORM, command["line"])
	# Don't let the synchronous Wallet outcome escape or bypass witness.
	if not _check_owner():
		return
	var after := _read_with_seal()
	if after.is_empty() or not _check_owner() or not _point.report_local(
			_wallet_files(after["files"]), _epoch, _clock(), after["hashes"]["catch"]):
		_block()


func _read_with_seal() -> Dictionary:
	if _sealed_hash.is_empty() or not _check_owner():
		return {}
	var found := _store.capture()
	return found if found.get("hashes", {}).get("genesis") == _sealed_hash else {}


func _wallet_files(files: Dictionary) -> Dictionary:
	return {"marker": files["marker"], "slot_a": files["slot_a"], "slot_b": files["slot_b"]}


func _same_witness(hashes: Dictionary, entries: Dictionary) -> bool:
	if hashes.size() != entries.size():
		return false
	for key in hashes:
		var record: Variant = entries.get(key)
		if not record is Dictionary or not record.get("present") is bool:
			return false
		if record["present"] and hashes[key] != record.get("sha256"):
			return false
		if not record["present"] and (hashes[key] != null or record.get("sha256") != ""):
			return false
	return true


func _refresh() -> void:
	if not _check_owner():
		return
	if _mode == GEN:
		if _genesis.phase(_epoch, _clock()) == Genesis.BLOCKED:
			_block()
	elif _mode == MARKET:
		var point := _point.view(_epoch, _clock())
		if point["phase"] == Point.UNKNOWN:
			_block()
		elif point["acknowledged"] and _check_owner():
			_last_wallet = point["snapshot"].duplicate(true)


func _same_owner() -> bool:
	return (_mode in [GEN, MARKET] and not _epoch.is_empty() and _owner_active()
		and _scope_binding() == _binding and _live_lease_id() == _lease_id)


func _check_owner() -> bool:
	if _mode in [OFF, BLOCK]:
		return false
	if not _same_owner():
		_block()
		return false
	return true


func _block() -> void:
	_mode = BLOCK
	_dispatch = {}
	_queued = null
	_armed_reply = false
	_final_witness = {}
	_record_permit = ""
	_record_expected = {}


func _hex(value: String, length: int) -> bool:
	if value.length() != length:
		return false
	for c in value:
		if c not in "0123456789abcdef":
			return false
	return true


# Private wiring points. Nothing can turn this inert base into a trusted
# owner with a flag; a guarded product adapter implements these later.
func _make_store() -> Store:
	return Store.new()


func _owner_active() -> bool:
	return false


func _scope_binding() -> String:
	return ""


# Independent opaque identity of this exact owner lifetime, supplied by the
# trusted adapter. Never expose or reuse the startup claim ticket.
func _live_lease_id() -> String:
	return ""


func _first_origin_allowed() -> bool:
	return false


func _clock() -> int:
	return Time.get_ticks_msec()


func _request_wallet(_seq_num: int, _include_catch: bool, _receiver: Callable) -> bool:
	return false


func _request_genesis(_seq_num: int, _receiver: Callable) -> bool:
	return false
