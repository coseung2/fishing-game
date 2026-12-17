extends RefCounted
## Admission, not ownership acquisition. Only a trusted caller that already
## controls this exact profile may opt in. Nothing here locks an OS process,
## establishes a browser identity, or acknowledges an IndexedDB flush.
const Wallet := preload("res://scripts/shop/ShopWallet.gd")
const Catalog := preload("res://scripts/shop/ShopCatalog.gd")
const MARKER := "sanbit_shop_established_v1.json"
const TEMP := MARKER + ".tmp"
const READY := Wallet.READY
const UNOWNED := "unowned"
const UNSAFE_PROFILE := "unsafe_profile"
const PROFILE_UNAVAILABLE := "profile_unavailable"
const UNSAFE_ENTRY := "unsafe_shop_entry"
const PARTIAL := "shop_staging_present"
const FRESH := "activation_required"
const SEED_ONLY := "activation_marker_required"
const MARKER_INVALID := "activation_marker_invalid"
const WALLET_MISSING := "established_wallet_unavailable"
const LIVE_UNMARKED := "unmarked_wallet_unavailable"
const WRITE_REFUSED := "activation_write_refused"
const COMMIT_UNKNOWN := "activation_unknown"
const ALLOWED := "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-"
const PART_LENGTH := 64

var _profile: String
var _owner_proven: bool


func _init(profile_dir: String = "user://", owner_proven: bool = false) -> void:
	_profile = profile_dir
	_owner_proven = owner_proven


## This never creates a directory, wallet, marker, or temporary file.
## A Wallet object is returned only for admitted use by the existing owner.
func inspect() -> Dictionary:
	if not _owner_proven:
		return _answer(UNOWNED)
	var checked := _context()
	if checked["status"] != READY:
		return _answer(checked["status"])
	var root: String = checked["path"]
	var entries: Dictionary = checked["entries"]
	var marker_present: bool = entries[MARKER]
	if marker_present and not _matches_file(root.path_join(MARKER), _marker_bytes()):
		return _answer(MARKER_INVALID)
	var wallet := Wallet.new(_profile)
	var snapshot := wallet.snapshot()
	if marker_present:
		if snapshot["status"] != Wallet.READY:
			return _answer(WALLET_MISSING)
		return _answer(READY, wallet)
	if snapshot["status"] == Wallet.UNINITIALIZED and not entries[Wallet.FILE_A] and not entries[Wallet.FILE_B]:
		return _answer(FRESH, null, true)
	if snapshot["status"] == Wallet.READY and snapshot.get("generation",-1)==0 and _exact_seed_pair(root):
		# This handles a stop after the exact initial pair was established, but
		# before its marker. There has been no receipt, purchase or paid cast.
		return _answer(SEED_ONLY, null, true)
	return _answer(LIVE_UNMARKED)


## Explicit activation only. The caller must not infer a first launch merely
## because all wallet files were erased. Never use this to repair an old pair.
func establish() -> Dictionary:
	var initial := inspect()
	if initial["can_write"] or not initial["can_activate"]:
		return initial
	var checked := _context()
	if checked["status"] != READY:
		return _answer(checked["status"])
	var root: String = checked["path"]
	var entries: Dictionary = checked["entries"]
	if entries[MARKER] or (initial["status"]==FRESH and (entries[Wallet.FILE_A] or entries[Wallet.FILE_B])):
		return _answer(COMMIT_UNKNOWN)
	if initial["status"] == FRESH:
		var wallet := Wallet.new(_profile)
		if wallet.snapshot()["status"] != Wallet.UNINITIALIZED:
			return _answer(COMMIT_UNKNOWN)
		var seed_result := wallet.initialize_empty()
		if seed_result != Wallet.OK_STATUS:
			return _answer(WRITE_REFUSED if seed_result == Wallet.UNSAVED else COMMIT_UNKNOWN)
	var fresh := inspect()
	if fresh["status"] != SEED_ONLY:
		# Do not claim success if another timestamp/entry appeared between steps.
		return _answer(COMMIT_UNKNOWN)
	checked = _context()
	if checked["status"] != READY or checked["path"] != root or checked["entries"][MARKER]:
		return _answer(COMMIT_UNKNOWN)
	var staged := root.path_join(TEMP)
	var expected := _marker_bytes()
	if not _write_marker_temporary(staged, expected):
		return _answer(WRITE_REFUSED)
	# This particular temp must be verified in place. Other leftovers are an
	# unresolved journal, not files the admission code is allowed to delete.
	checked = _context(true)
	if checked["status"] != READY or checked["path"] != root or checked["entries"][MARKER] \
			or not checked["entries"][TEMP] or not _matches_file(staged, expected) or not _exact_seed_pair(root):
		return _answer(COMMIT_UNKNOWN)
	if _promote_marker(staged, root.path_join(MARKER)) != OK:
		return _answer(COMMIT_UNKNOWN)
	var after := inspect()
	if after["status"] != READY or after["wallet"].snapshot().get("generation",-1) != 0:
		return _answer(COMMIT_UNKNOWN)
	return after


func _answer(status: String, wallet: Wallet = null, can_activate := false) -> Dictionary:
	return {"status":status, "wallet":wallet, "can_activate":can_activate,
		"can_write":status==READY and wallet!=null}


func _profile_is_lexical() -> bool:
	if not _profile.begins_with("user://") or _profile.length()>239:
		return false
	var tail := _profile.substr(7)
	if tail.is_empty():
		return _profile=="user://"
	for part in tail.split("/",true):
		if part.is_empty() or part.length()>PART_LENGTH:
			return false
		for character in part:
			if character not in ALLOWED:
				return false
		var upper := part.to_upper()
		if upper in ["CON","PRN","AUX","NUL"] or (
				upper.length()==4 and (upper.begins_with("COM") or upper.begins_with("LPT"))
				and upper[3] in "123456789"):
			return false
	return true


func _context(expect_this_temp := false) -> Dictionary:
	if not _profile_is_lexical():
		return {"status":UNSAFE_PROFILE}
	var absolute := ProjectSettings.globalize_path(_profile).replace("\\","/")
	if absolute.ends_with("/") and absolute.length()>3:
		absolute = absolute.left(-1)
	var folder := _ordinary_directory(absolute)
	if folder == null:
		return {"status":PROFILE_UNAVAILABLE}
	folder.include_hidden = true
	if folder.list_dir_begin()!=OK:
		return {"status":PROFILE_UNAVAILABLE}
	var entries := {MARKER:false,TEMP:false,Wallet.FILE_A:false,Wallet.FILE_B:false}
	var denied := ""
	var name := folder.get_next()
	while not name.is_empty():
		var canonical := name.to_lower()
		if entries.has(canonical):
			if canonical!=name or folder.is_link(name) or not folder.file_exists(name) or folder.dir_exists(name):
				denied=UNSAFE_ENTRY
				break
			entries[name]=true
			if name==TEMP and not expect_this_temp:
				denied=PARTIAL
				break
		elif canonical==Wallet.FILE_A+".tmp" or canonical==Wallet.FILE_B+".tmp" \
				or (canonical.begins_with("sanbit_shop_v1-stage-") and canonical.ends_with(".tmp")):
			denied=PARTIAL
			break
		name = folder.get_next()
	folder.list_dir_end()
	if not denied.is_empty():
		return {"status":denied}
	return {"status":READY,"path":absolute,"entries":entries}


func _ordinary_directory(absolute: String) -> DirAccess:
	# Check each component before descending; a linked profile or ancestor must
	# not redirect even the preliminary wallet probe. UNC/device paths are not
	# admitted by this deliberately local profile helper.
	if absolute.simplify_path()!=absolute or absolute.begins_with("//"):
		return null
	var current := ""
	var tail := ""
	if absolute.begins_with("/"):
		current = "/"
		tail = absolute.substr(1)
	elif absolute.length()>=3 and absolute.substr(1,2)==":/" \
			and absolute[0].to_upper() in "ABCDEFGHIJKLMNOPQRSTUVWXYZ":
		current = absolute.substr(0,3)
		tail = absolute.substr(3)
	else:
		return null
	var handle := DirAccess.open(current)
	for part in tail.split("/",false):
		if handle == null or handle.is_link(part) or not handle.dir_exists(part):
			return null
		current = current.path_join(part)
		handle = DirAccess.open(current)
	return handle


func _exact_seed_pair(root: String) -> bool:
	var raw := _seed_bytes()
	return _matches_file(root.path_join(Wallet.FILE_A),raw) and _matches_file(root.path_join(Wallet.FILE_B),raw)


func _seed_bytes() -> PackedByteArray:
	# Frozen Wallet v1 canonical zero-generation envelope. Pin this narrowly; a
	# valid but different unmarked wallet is still not known first activation.
	var payload := JSON.stringify({"version":Catalog.ECONOMY_VERSION,"generation":0,"parent":"",
		"data":{"receipts":{},"purchases":{},"paid_casts":{},"bait":Catalog.WORM,"line":Catalog.STARTER_LINE}},
		"",true,true)
	return JSON.stringify({"payload":payload,"sha256":payload.sha256_text()},"",true,true).to_utf8_buffer()


func _marker_bytes() -> PackedByteArray:
	# Profile binding is a local sentinel, not a secret or owner credential.
	var seed_digest := _seed_bytes().get_string_from_utf8().sha256_text()
	var payload := JSON.stringify({"version":1,"established":true,"scope":_profile.sha256_text(),
		"seed_sha256":seed_digest},"",true,true)
	return JSON.stringify({"payload":payload,"sha256":payload.sha256_text()},"",true,true).to_utf8_buffer()


func _matches_file(absolute: String, expected: PackedByteArray) -> bool:
	var folder := DirAccess.open(absolute.get_base_dir())
	var leaf := absolute.get_file()
	if folder == null or folder.is_link(leaf) or folder.dir_exists(leaf) or not folder.file_exists(leaf):
		return false
	var f := FileAccess.open(absolute,FileAccess.READ)
	if f==null:
		return false
	if f.get_length()!=expected.size():
		f.close()
		return false
	var read := f.get_buffer(expected.size())
	var state := f.get_error()
	f.close()
	return (state==OK or state==ERR_FILE_EOF) and read==expected


func _write_marker_temporary(path: String, expected: PackedByteArray) -> bool:
	var folder := DirAccess.open(path.get_base_dir())
	var leaf := path.get_file()
	if folder==null or folder.is_link(leaf) or folder.file_exists(leaf) or folder.dir_exists(leaf):
		return false
	var f := FileAccess.open(path,FileAccess.WRITE)
	if f==null:
		return false
	var written := f.store_buffer(expected)
	f.flush()
	var state := f.get_error()
	f.close()
	# A failed write also leaves its own evidence. Never clean a leftover temp.
	return written and state==OK and _matches_file(path,expected)


func _promote_marker(staged: String, target: String) -> Error:
	# Same-directory rename after readback and the marker-absence recheck. This
	# depends on the caller's existing exclusive profile owner, not a CAS lock.
	return DirAccess.rename_absolute(staged,target)
