extends RefCounted
## Platform admission for only the separately selected protected Web preset.
## This is an exclusive live session + populated FS check, not a wallet grant
## or a per-write acknowledgement from IndexedDB.
const FEATURE := "sanbit_guarded_profile_v1"
const POINTS_FEATURE := "sanbit_protected_points_v1"
const PROTOCOL := "sanbit-profile-4.6.1-v1"
const ARGUMENT := "sanbit-profile-grant="
const HEX := "0123456789abcdef"
const USERFS := "/userfs/godot/app_userdata/Evening Angler"
const MAX_WITNESS_SEQ := 2147483647
const WITNESS_WALLET_VERSION := 1
const WITNESS_GENESIS_VERSION := 2
const WITNESS_FAILURES := ["inactive","unavailable","schema","blocked","aborted","malformed","unknown"]
enum Mode { NORMAL, OWNER, TEMPORARY, BLOCKED }

var mode := Mode.NORMAL
var _lease: JavaScriptObject
var _suspend_callback: JavaScriptObject
var _witness_callback: JavaScriptObject
var _witness_receiver: Callable
var _witness_pending := 0
var _witness_last := 0
var _witness_version := WITNESS_WALLET_VERSION
var _witness_include_catch := false
var _witness_armed := false
var _witness_detached := false


func _init() -> void:
	if not OS.has_feature("web") or not OS.has_feature(FEATURE):
		return
	mode=Mode.BLOCKED
	var build := Engine.get_version_info()
	if build.major!=4 or build.minor!=6 or build.patch!=1 or build.status!="stable" 			or build.build!="official" or build.hash!="14d19694e0c88a3f9e82d899a0400f27a24c176e":
		return
	var ticket := ""
	var ticket_seen := false
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with(ARGUMENT):
			if ticket_seen:
				return
			ticket_seen=true
			ticket=argument.trim_prefix(ARGUMENT)
	if not _token_ok(ticket):
		return
	var bridge := JavaScriptBridge.get_interface("SanbitProfileBootV1")
	if bridge==null:
		return
	var claim: Variant=bridge.claim(ticket,PROTOCOL)
	if not claim is JavaScriptObject:
		return
	_lease=claim
	if _lease.isLive()!=true:
		_lease.reject()
		return
	var kind: Variant=_lease.kind()
	var root := OS.get_user_data_dir().simplify_path().trim_suffix("/")
	var mapped := ProjectSettings.globalize_path("user://").simplify_path().trim_suffix("/")
	if kind=="owner" and OS.is_userfs_persistent() and root==USERFS and mapped==USERFS:
		mode=Mode.OWNER
	elif kind=="temporary" and not OS.is_userfs_persistent():
		mode=Mode.TEMPORARY
	else:
		_lease.reject()
		return
	var seen: Variant=_lease.ready()
	if not (seen is bool and seen):
		mode=Mode.BLOCKED
		_lease.reject()


func permits_game_records() -> bool:
	if mode==Mode.NORMAL:
		return true
	if mode!=Mode.OWNER or _lease==null or not OS.is_userfs_persistent():
		return false
	var live: Variant=_lease.isLive()
	return live is bool and live


## A positive proof of the matched private Web variant and live paired
## profile; no permission to mutate saves, wallet or tackle on its own.
func permits_protected_points() -> bool:
	if not OS.has_feature("web") or not OS.has_feature(POINTS_FEATURE) or mode!=Mode.OWNER or not permits_game_records():
		return false
	# Legacy regular protected shells have no such immutable property.
	var paired: Variant=_lease.pointsVariant
	return paired is bool and paired


func observe_suspension(callback: Callable) -> void:
	if mode==Mode.OWNER and _lease!=null and callback.is_valid() and _suspend_callback==null:
		_suspend_callback=JavaScriptBridge.create_callback(callback)
		if _suspend_callback!=null:
			_lease.watchSuspension(_suspend_callback)


func detach() -> void:
	_witness_detached=true
	if _lease!=null and _witness_pending!=0:
		_lease.cancelWalletWitness(_witness_pending)
	_clear_wallet_witness()
	if _lease!=null and _suspend_callback!=null:
		_lease.watchSuspension(null)
	_suspend_callback=null


## A witnessed one-transaction persisted snapshot, not authority to mutate.
## This is asynchronous and only accepted on a paired live protected lease.
## The consumer must bind its coordinator to this profile instance.
func request_wallet_witness(seq: int, include_catch: bool, receiver: Callable) -> bool:
	return _request_profile_witness(seq,WITNESS_WALLET_VERSION,include_catch,receiver)


## v2 always observes the fixed genesis, both slots, marker and catch
## in the same completed readonly transaction. It does not parse or
## accept a genesis seal, create data, or authorize a wallet operation.
func request_genesis_witness(seq: int, receiver: Callable) -> bool:
	return _request_profile_witness(seq,WITNESS_GENESIS_VERSION,true,receiver)


func _request_profile_witness(seq: int, version: int, include_catch: bool, receiver: Callable) -> bool:
	if not _may_witness() or not receiver.is_valid() or _witness_pending!=0 or seq<=_witness_last or seq>MAX_WITNESS_SEQ:
		return false
	_witness_pending=seq
	_witness_version=version
	_witness_include_catch=include_catch
	_witness_receiver=receiver
	_witness_callback=JavaScriptBridge.create_callback(_receive_wallet_witness.bind(seq))
	if _witness_callback==null:
		_clear_wallet_witness()
		return false
	var accepted: Variant
	if version==WITNESS_GENESIS_VERSION:
		accepted=_lease.witnessGenesis(seq,_witness_callback)
	else:
		accepted=_lease.witnessWallet(seq,include_catch,_witness_callback)
	if not (accepted is bool and accepted):
		_clear_wallet_witness()
		return false
	_witness_last=seq
	_witness_armed=true
	return true


func _may_witness() -> bool:
	return not _witness_detached and mode==Mode.OWNER and permits_game_records()


func _receive_wallet_witness(args: Array, issued_seq: int) -> void:
	# Old JS invocations cannot complete a later request, and a malformed
	# bridge cannot synchronously report success before it accepted a request.
	if not _witness_armed or _witness_pending!=issued_seq:
		return
	var deliver := _witness_receiver
	var _keep_callback_alive := _witness_callback
	var result := _read_witness_reply(args,issued_seq,_witness_include_catch,_witness_version)
	if not _may_witness():
		result=_failed_witness(issued_seq,"inactive",_witness_version)
	_clear_wallet_witness()
	if deliver.is_valid():
		deliver.call(result)


func _clear_wallet_witness() -> void:
	_witness_pending=0
	_witness_armed=false
	_witness_version=WITNESS_WALLET_VERSION
	_witness_include_catch=false
	_witness_receiver=Callable()
	_witness_callback=null


static func _failed_witness(seq: int, status: String, version: int) -> Dictionary:
	return {"version":version,"seq":seq,"status":status,"files":{}}


static func _read_witness_reply(args: Array, seq: int, include_catch: bool, version := WITNESS_WALLET_VERSION) -> Dictionary:
	var unknown := _failed_witness(seq,"unknown",version)
	if version!=WITNESS_WALLET_VERSION and version!=WITNESS_GENESIS_VERSION:
		return unknown
	if args.size()!=1 or not args[0] is String or args[0].length()>1024:
		return unknown
	var parser := JSON.new()
	if parser.parse(args[0])!=OK or not parser.data is Dictionary:
		return unknown
	var reply: Dictionary=parser.data
	if reply.size()!=4 or not _same_witness_number(reply.get("version"),version) \
			or not _same_witness_number(reply.get("seq"),seq):
		return unknown
	var status: Variant=reply.get("status")
	var entries: Variant=reply.get("files")
	if not status is String or not entries is Dictionary:
		return unknown
	if status in WITNESS_FAILURES:
		return _failed_witness(seq,status,version) if entries.is_empty() else unknown
	var keys := ["marker","slot_a","slot_b","catch"] if include_catch else ["marker","slot_a","slot_b"]
	if version==WITNESS_GENESIS_VERSION:
		keys=["genesis","marker","slot_a","slot_b","catch"]
	if status!="ok" or entries.size()!=keys.size():
		return unknown
	var clean := {}
	for key: String in keys:
		var entry: Variant=entries.get(key)
		if not entry is Dictionary or entry.size()!=2:
			return unknown
		var present: Variant=entry.get("present")
		var hash: Variant=entry.get("sha256")
		if not present is bool or not hash is String:
			return unknown
		if (present and not _witness_digest_ok(hash)) or (not present and not hash.is_empty()):
			return unknown
		clean[key]={"present":present,"sha256":hash}
	return {"version":version,"seq":seq,"status":"ok","files":clean}


static func _same_witness_number(value: Variant, expected: int) -> bool:
	return (value is float or value is int) and is_finite(value) and value==expected


static func _witness_digest_ok(value: String) -> bool:
	if value.length()!=64:
		return false
	for character: String in value:
		if character not in HEX:
			return false
	return true


static func _token_ok(value: String) -> bool:
	if value.length()!=32:
		return false
	for character: String in value:
		if character not in HEX:
			return false
	return true
