extends RefCounted
## Fixed profile adapter, not an owner check or browser storage witness.
## Runtime only supports exactly the pinned cooperative Web IDBFS profile.
## The only writes here are single-use Genesis permits from the controller.
const Genesis := preload("res://scripts/shop/ShopWebGenesis.gd")
const Wallet := preload("res://scripts/shop/ShopWallet.gd")
const Admission := preload("res://scripts/shop/ShopWalletAdmission.gd")
const WEB_ROOT := "/userfs/godot/app_userdata/Evening Angler"
const SLOT_STAGE := "sanbit_shop_genesis_stage_v1.tmp"
const CATCH_LEAF := "reservoir_demo_v1.json"
const CATCH_PATH := "user://" + CATCH_LEAF
const LEAVES := {"genesis": Genesis.GENESIS_FILE, "marker": Admission.MARKER,
	"slot_a": Wallet.FILE_A, "slot_b": Wallet.FILE_B, "catch": CATCH_LEAF}
const LIMITS := {"genesis": 4096, "marker": 4096, "slot_a": 2 * 1024 * 1024,
	"slot_b": 2 * 1024 * 1024, "catch": 8 * 1024 * 1024}


func capture() -> Dictionary:
	return _capture(false)


## Called only with the verified pure reducer's exact fixed permit and
## complete prior capture. A create never intentionally replaces a file;
## the sole replacement is the exact matching pending→complete envelope.
func promote_genesis(permit: Dictionary, expected: Dictionary, owner_live: Callable) -> Error:
	if not _owner(owner_live) or permit.size() != 3 or not permit.has("replace_only_sha256"):
		return ERR_UNAUTHORIZED
	var label: Variant = permit.get("target")
	var bytes: Variant = permit.get("bytes")
	if not label is String or label == "catch" or not LEAVES.has(label) \
			or not bytes is PackedByteArray or bytes.is_empty() or bytes.size() > LIMITS[label]:
		return ERR_INVALID_DATA
	var previous := capture()
	if previous.is_empty() or previous["hashes"] != expected:
		return ERR_BUSY
	var replacing: Variant = permit["replace_only_sha256"]
	if replacing != previous["hashes"][label]:
		return ERR_BUSY
	if not _valid_write(label, bytes, previous["files"], replacing):
		return ERR_INVALID_DATA

	var root := _runtime_profile_root()
	var temp := root.path_join(SLOT_STAGE)
	var target := root.path_join(LEAVES[label])
	# Exact bound root and absence checks are repeated before touching files.
	var immediately := capture()
	if root.is_empty() or root != _runtime_profile_root() or immediately.get("hashes", {}) != expected or not _owner(owner_live):
		return ERR_BUSY
	if not _store_temp(temp, bytes):
		return ERR_FILE_CANT_WRITE
	var staged := _capture(true)
	if staged.get("hashes", {}) != expected or staged.get("stage", null) != bytes or not _owner(owner_live):
		return ERR_BUSY  # Preserve any ambiguous stage bytes and existing files.
	# The supported Web caller has an exclusive lease, a single engine and a
	# synchronous promotion; checks are not an OS-wide compare-and-swap.
	var error := _rename(temp, target)
	if error != OK and _owner(owner_live):
		var still := _capture(true)
		if still.get("hashes", {}) == expected and still.get("stage", null) == bytes and _owner(owner_live):
			# Only remove this attempt's exact unpromoted verified temp.
			# An error after an actual rename leaves no temp and is verified
			# by the controller's ordinary expected-local-state check.
			DirAccess.remove_absolute(temp)
	return error


func _capture(expect_temp: bool) -> Dictionary:
	var root := _runtime_profile_root()
	if root.is_empty():
		return {}
	var dir := _ordinary_directory(root)
	if dir == null:
		return {}
	dir.include_hidden = true
	if dir.list_dir_begin() != OK:
		return {}
	var present := {}
	var exact_stage := false
	var safe := true
	var name := dir.get_next()
	while not name.is_empty():
		var canonical := name.to_lower()
		var label: Variant = LEAVES.find_key(canonical)
		if label != null or canonical == SLOT_STAGE:
			if name != canonical or dir.is_link(name) or dir.dir_exists(name) or not dir.file_exists(name):
				safe = false
				break
			if label != null:
				present[label] = true
			elif expect_temp:
				exact_stage = true
			else:
				safe = false
				break
		elif _is_foreign_stage(canonical):
			safe = false
			break
		name = dir.get_next()
	dir.list_dir_end()
	if not safe:
		return {}
	var raw := {}
	var hashes := {}
	for label in LEAVES:
		if not present.has(label):
			raw[label] = null
			hashes[label] = null
			continue
		var read := _read_exact(root.path_join(LEAVES[label]), LIMITS[label])
		if read.is_empty():
			return {}
		raw[label] = read["bytes"]
		hashes[label] = read["sha256"]
	var report := {"files": raw, "hashes": hashes}
	if exact_stage:
		var staged := _read_exact(root.path_join(SLOT_STAGE), 4096)
		if staged.is_empty():
			return {}
		report["stage"] = staged["bytes"]
	return report


func _is_foreign_stage(name: String) -> bool:
	return name.ends_with(".tmp") and (name.begins_with("sanbit_shop_") or name.begins_with(CATCH_LEAF + "."))


func _runtime_profile_root() -> String:
	if not OS.has_feature("web") or not OS.is_userfs_persistent():
		return ""
	if OS.get_user_data_dir().trim_suffix("/") != WEB_ROOT:
		return ""
	var global := ProjectSettings.globalize_path("user://").trim_suffix("/")
	return WEB_ROOT if global == WEB_ROOT else ""


func _ordinary_directory(root: String) -> DirAccess:
	# Only an absolute forward-slash root. Native/drive/UNC/junction paths
	# aren't supported by the actual Web adapter.
	if not root.begins_with("/") or root.begins_with("//") or root.simplify_path() != root or "\\" in root:
		return null
	var current := "/"
	var dir := DirAccess.open(current)
	for part in root.substr(1).split("/", false):
		if dir == null or dir.is_link(part) or not dir.dir_exists(part):
			return null
		current = current.path_join(part)
		dir = DirAccess.open(current)
	return dir


func _read_exact(path: String, maximum: int) -> Dictionary:
	var folder := DirAccess.open(path.get_base_dir())
	var leaf := path.get_file()
	if folder == null or folder.is_link(leaf) or folder.dir_exists(leaf) or not folder.file_exists(leaf):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var size := f.get_length()
	if size < 0 or size > maximum:
		f.close()
		return {}
	var bytes := f.get_buffer(size)
	var error := f.get_error()
	f.close()
	if bytes.size() != size or error not in [OK, ERR_FILE_EOF]:
		return {}
	var result := _sha(bytes)
	if FileAccess.get_sha256(path) != result:
		return {}
	return {"bytes": bytes, "sha256": result}


func _store_temp(path: String, bytes: PackedByteArray) -> bool:
	var folder := DirAccess.open(path.get_base_dir())
	var leaf := path.get_file()
	if folder == null or folder.is_link(leaf) or folder.file_exists(leaf) or folder.dir_exists(leaf):
		return false
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	var stored := f.store_buffer(bytes)
	f.flush()
	var error := f.get_error()
	f.close()
	var got := _read_exact(path, 4096)
	return stored and error == OK and got.get("bytes", null) == bytes


func _rename(staged: String, target: String) -> Error:
	return DirAccess.rename_absolute(staged, target)


func _owner(owner_live: Callable) -> bool:
	if not owner_live.is_valid():
		return false
	var result: Variant = owner_live.call()
	return result is bool and result


func _sha(bytes: PackedByteArray) -> String:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	if not bytes.is_empty():
		hash.update(bytes)
	return hash.finish().hex_encode()


func _body(raw: PackedByteArray) -> Dictionary:
	var w: Variant = JSON.parse_string(raw.get_string_from_utf8())
	if not w is Dictionary or w.size() != 2 or not w.get("payload") is String or not w.get("sha256") is String:
		return {}
	var payload: String = w["payload"]
	if w["sha256"] != payload.sha256_text() \
			or raw != JSON.stringify({"payload": payload, "sha256": w["sha256"]}, "", true, true).to_utf8_buffer():
		return {}
	var body: Variant = JSON.parse_string(payload)
	return body if body is Dictionary else {}


func _valid_write(label: String, bytes: PackedByteArray, old: Dictionary, replacing: Variant) -> bool:
	var seed := _seed()
	var marker := _marker(seed)
	if label == "genesis" and replacing == null:
		return (_valid_genesis(bytes, "pending", seed, marker) and old["marker"] == null
			and old["slot_a"] == null and old["slot_b"] == null and _same_initial_catch(bytes, old["catch"]))
	if (old["genesis"] == null or not _valid_genesis(old["genesis"], "pending", seed, marker)
			or not _same_initial_catch(old["genesis"], old["catch"])):
		return false
	if label == "genesis":
		if (not _valid_genesis(bytes, "complete", seed, marker) or old["marker"] != marker
				or old["slot_a"] != seed or old["slot_b"] != seed):
			return false
		var previous := _body(old["genesis"])
		var next := _body(bytes)
		previous.erase("state")
		next.erase("state")
		return previous == next
	if replacing != null or old["marker"] != null:
		return false
	if label == "marker":
		return bytes == marker and old["slot_a"] == seed and old["slot_b"] == seed
	return (bytes == seed and (old["slot_a"] == null or old["slot_a"] == seed)
		and (old["slot_b"] == null or old["slot_b"] == seed))


func _valid_genesis(bytes: PackedByteArray, state: String, seed: PackedByteArray, marker: PackedByteArray) -> bool:
	var doc := _body(bytes)
	if (doc.size() != 7 or doc.get("version") != 1 or doc.get("state") != state
			or not _hex(doc.get("scope"), 64) or not _hex(doc.get("intent_id"), 32)
			or not doc.has("initial_catch_sha256") or doc.get("initial_seed_sha256") != _sha(seed)
			or doc.get("initial_marker_sha256") != _sha(marker)):
		return false
	var initial: Variant = doc["initial_catch_sha256"]
	if initial != null and initial != "[]".sha256_text():
		return false
	doc["version"] = 1  # Godot JSON decoding uses float for numbers.
	return bytes == _canonical(doc)


func _same_initial_catch(genesis: PackedByteArray, catch_bytes: Variant) -> bool:
	var history: Variant = _body(genesis).get("initial_catch_sha256")
	if catch_bytes == null:
		return history == null
	return catch_bytes == "[]".to_utf8_buffer() and history == "[]".sha256_text()


func _seed() -> PackedByteArray:
	return _canonical({"version": 1, "generation": 0, "parent": "", "data":
		{"receipts": {}, "purchases": {}, "paid_casts": {}, "bait": "worm", "line": "starter_line"}})


func _marker(seed: PackedByteArray) -> PackedByteArray:
	return _canonical({"version": 1, "established": true, "scope": "user://".sha256_text(),
		"seed_sha256": _sha(seed)})


func _canonical(body: Dictionary) -> PackedByteArray:
	var value := JSON.stringify(body, "", true, true)
	return JSON.stringify({"payload": value, "sha256": value.sha256_text()}, "", true, true).to_utf8_buffer()


func _hex(value: Variant, length: int) -> bool:
	if not value is String or value.length() != length:
		return false
	for c in value:
		if c not in "0123456789abcdef":
			return false
	return true
