extends SceneTree
## CI: (?m)^AQUARIUM_ORDER_TRIAL [1-9]\d* checks / 0 failures$
## No real profile, renderer, IndexedDB or Points provider is needed here.
## AquariumFeatureTrial separately exercises the Lake scene and resident models.
const Journal := preload("res://scripts/save/CatchJournal.gd")
const Collection := preload("res://scripts/save/ExtendedCollectionStore.gd")
const Order := preload("res://scripts/aquarium/AquariumResidentOrder.gd")
const RECEIPT := "0123456789abcdef0123456789abcdef"
const EXT_ID := 9
const PREFIX := "user://aquarium-order-trial-"
const OLD_TANK := {"id":1,"cm":41.2,"grams":700}
var home := ""
var path := ""
var extended_path := ""
var order_path := ""
var keys: PackedStringArray
var journal: Journal
var extended: Collection
var order: Order
var checked := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> bool:
	checked += 1
	if not ok:
		failures += 1
		push_error(label)
	return ok


func _use(name: String) -> void:
	path = home.path_join(name + ".json")
	extended_path = Collection.path_for(path)
	order_path = Order.path_for(path)
	_reopen()


func _digests() -> Array:
	return [journal.display_snapshot_digest(), extended.display_snapshot_digest()]


func _reopen() -> void:
	journal = Journal.new(path, Collection.LEGACY_CAP)
	extended = Collection.new(extended_path, keys)
	order = Order.new(order_path, _digests(), journal.records, extended.view())


func _projection() -> Dictionary:
	return order.project(journal.records, extended.view())


func _tokens(rows: Array) -> Array:
	var out := []
	for row in rows:
		out.append([int(row.id), roundi(float(row.cm) * 10.0), int(row.get("appearance_seed", 0))])
	return out


func _append(id: int, cm10: int, place: String, use_order := true, receipt := "", seed_ := 0) -> bool:
	var row := {"id":id, "cm":cm10 * 0.1, "grams":512, "place":place}
	if seed_ > 0:
		row.appearance_seed = seed_
	if not receipt.is_empty():
		row.receipt_id = receipt
	if Collection.is_extended(id):
		if not check(extended.append(extended.row_for(row, place)) == OK, "Extended append"):
			return false
		if use_order:
			order.committed(_digests(), Order.EXTENDED if place == "tank" else "", false)
	else:
		if not check(journal.append(row) == OK, "Legacy append"):
			return false
		if use_order:
			order.committed(_digests(), Order.LEGACY if place == "tank" and not journal.last_append_replayed else "", false)
	return true


func _new_order() -> void:
	_use("new")
	if not _append(EXT_ID, 200, "tank"):
		return
	check(not FileAccess.file_exists(order_path), "No sidecar for one journal")
	if not _append(0, 210, "tank"):
		return
	check(_tokens(_projection().fish) == [[EXT_ID, 200, 0], [0, 210, 0]], "Extended then legacy")
	_reopen()
	check(_tokens(_projection().fish) == [[EXT_ID, 200, 0], [0, 210, 0]], "Mixed order on reopen")
	var wanted := []
	for i in 11:
		# Even equal-looking rows are different catches. Never dedupe by ID or shape.
		var cm := 260 + i if i < 9 else 270
		if not _append(1, cm, "tank", true, "", 698):
			return
		wanted.append([1, cm, 698])
	wanted = wanted.slice(1)
	check(_tokens(_projection().fish) == wanted and not _projection().uncertain, "Early extended fish evicted after 12 later legacy catches")
	var cache := JSON.parse_string(FileAccess.get_file_as_string(order_path)) as Dictionary
	check(cache.order == "1111111111" and FileAccess.get_file_as_bytes(order_path).size() <= Order.MAX_BYTES, "Bounded ten marks")
	var raw_v1 := FileAccess.get_file_as_bytes(path)
	var raw_v2 := FileAccess.get_file_as_bytes(extended_path)
	var raw_sidecar := FileAccess.get_file_as_bytes(order_path)
	var expected: Array = journal.records.duplicate()
	check(journal.records.size() == 12 and extended.rows.size() == 1, "Display eviction didn't delete the catch")
	# Exact old witness. This must disagree with the correct newest ten.
	var old_order := expected + extended.view()
	check(_tokens(old_order.slice(-10)) != wanted, "Unpatched concatenation still pins the early extended catch")
	_reopen()
	check(_tokens(_projection().fish) == wanted and not _projection().uncertain, "Latest ten after reopening")
	check(FileAccess.get_file_as_bytes(path) == raw_v1 and FileAccess.get_file_as_bytes(extended_path) == raw_v2
		and FileAccess.get_file_as_bytes(order_path) == raw_sidecar, "Reopening didn't rewrite any file")
	_append(0, 307, "bag")
	_append(EXT_ID, 103, "release")
	_reopen()
	check(_tokens(_projection().fish) == wanted and not _projection().uncertain, "Bag and release preserve chronological display")
	_append(10, 390, "tank", true, "", 901)
	wanted.pop_front()
	wanted.append([10, 390, 901])
	_append(4, 660, "tank", true, RECEIPT)
	wanted.pop_front()
	wanted.append([4, 660, 0])
	var saved := FileAccess.get_file_as_bytes(order_path)
	_append(4, 660, "tank", true, RECEIPT)
	check(journal.last_append_replayed and FileAccess.get_file_as_bytes(order_path) == saved, "Receipt replay does not repeat a mark")
	check(journal.read_reward_outbox().receipts == [{"receipt_id":RECEIPT,"disposition":"tank"}], "Points receipt projection unchanged")
	_reopen()
	check(_tokens(_projection().fish) == wanted and not _projection().uncertain, "Further alternating catches after cap")


func _old_order() -> void:
	_use("old")
	_append(EXT_ID, 441, "tank", false)
	check(journal.append(OLD_TANK) == OK, "Default-tank legacy record")
	_append(2, 190, "tank", false)
	_reopen()
	var initial := _projection()
	check(initial.uncertain and _tokens(initial.fish) == [[1,412,0],[2,190,0],[EXT_ID,441,0]], "Old mixed history preserves grouping without claiming chronology")
	check(not FileAccess.file_exists(order_path), "Unstamped old profile is not rewritten")
	_append(3, 540, "tank")
	_reopen()
	check(_projection().uncertain and _tokens(_projection().fish).back() == [3,540,0], "Known suffix after unorderable older history")
	for i in 9:
		_append(EXT_ID if i % 2 == 0 else 7, 300 + i, "tank")
	_reopen()
	check(not _projection().uncertain and _tokens(_projection().fish).front() == [3,540,0], "Full known suffix clears the warning")
	var stale := FileAccess.get_file_as_bytes(order_path)
	var unrelated := Collection.new(extended_path, keys)
	check(unrelated.append(unrelated.row_for({"id":EXT_ID,"cm":85.0,"grams":900}, "tank")) == OK, "Other instance advances a journal alone")
	extended = unrelated
	order.committed(_digests(), "", true)
	check(_projection().uncertain, "Unordered adoption never moves a replay to the end")
	_reopen()
	check(_projection().uncertain and FileAccess.get_file_as_bytes(order_path) == stale, "Mismatched checkpoint never infers date from path or mtime")
	_append(1, 440, "tank")
	_reopen()
	check(_projection().uncertain and _tokens(_projection().fish).back() == [1,440,0], "Stale but valid checkpoint may restart on the next confirmed catch")


func _blocked_cache() -> void:
	_use("blocked")
	_append(EXT_ID, 340, "tank", false)
	_append(2, 400, "tank", false)
	var headers := {"format":Order.FORMAT,"legacy":_digests()[0],"extended":_digests()[1],"order":"222"}
	for payload in [JSON.stringify(headers).to_utf8_buffer(), '{"format":"future"}'.to_utf8_buffer(),
		"{not json".to_utf8_buffer(), "x".repeat(Order.MAX_BYTES + 1).to_utf8_buffer(), PackedByteArray([255])]:
		var file := FileAccess.open(order_path, FileAccess.WRITE)
		if not check(file != null, "Malformed fixture created"):
			return
		file.store_buffer(payload)
		file.close()
		_reopen()
		check(_projection().uncertain, "Malformed cache does not claim chronology")
		_append(1, 303, "tank")
		check(FileAccess.get_file_as_bytes(order_path) == payload, "Malformed/future/oversize cache left alone")
		check(_tokens(_projection().fish).back() == [1,303,0], "Cache failure does not block current display or catch")
	check(journal.records.size() == 6 and extended.rows.size() == 1, "Cache failure did not lose catches")
	_use("readonly")
	_append(EXT_ID, 450, "tank", false)
	_append(1, 200, "tank", false)
	check(DirAccess.make_dir_absolute(order_path) == OK, "Sidecar path obstructed")
	_reopen()
	_append(4, 511, "tank")
	check(DirAccess.dir_exists_absolute(order_path) and _tokens(_projection().fish).back() == [4,511,0],
		"Unavailable cache leaves catch path working")
	check(DirAccess.remove_absolute(order_path) == OK, "Remove only the synthetic obstacle")


func _authority_files() -> Array:
	var copies := []
	for name in [path, path+".bak", extended_path, extended_path+".bak"]:
		copies.append([FileAccess.get_file_as_bytes(name), FileAccess.get_sha256(name)])
	return copies


func _cache_conflict() -> void:
	_use("two-snapshots")
	_append(EXT_ID, 340, "tank")
	_append(0, 271, "tank")
	_append(10, 421, "tank")
	_append(1, 385, "tank")
	var original := FileAccess.get_file_as_bytes(order_path)
	var prior := _authority_files()
	check(prior.all(func(item): return not item[0].is_empty() and not item[1].is_empty()),
		"Two primary and two backup fixtures before conflict")
	var peer_journal := Journal.new(path, Collection.LEGACY_CAP)
	var peer_extended := Collection.new(extended_path, keys)
	var peer_base := [peer_journal.display_snapshot_digest(), peer_extended.display_snapshot_digest()]
	var peer := Order.new(order_path, peer_base, peer_journal.records, peer_extended.view())
	# A second basename lets the real writer generate the competing staged
	# payload without a timing hook or any change to production code.
	var staged_path := home.path_join("two-snapshots-late.cache")
	var file := FileAccess.open(staged_path, FileAccess.WRITE)
	if not check(file != null, "Conflicting stage fixture"):
		return
	file.store_buffer(original)
	file.close()
	var staged := Order.new(staged_path, peer_base, peer_journal.records, peer_extended.view())
	check(_tokens(peer.project(peer_journal.records, peer_extended.view()).fish).back() == [1,385,0],
		"Peer sees the original confirmed order")

	# Two independent snapshots. A advances only v1; B can still advance v2.
	_append(4, 590, "tank")
	var a_cache := FileAccess.get_file_as_bytes(order_path)
	var after_a := _authority_files()
	check(a_cache != original and after_a[1] == prior[0] and after_a[2] == prior[2] and after_a[3] == prior[3],
		"A checkpoint did not rewrite the v2 primary/backup and v1 backup is the prior primary")
	var peer_new := peer_extended.row_for({"id":10,"cm":49.0,"grams":912}, "tank")
	if not check(peer_extended.append(peer_new) == OK, "B may independently commit in v2"):
		return
	var after_b := _authority_files()
	check(after_b[0] == after_a[0] and after_b[1] == after_a[1] and after_b[3] == after_a[2],
		"B left v1 primary/backup alone and v2 backup is the prior primary")
	var peer_current := [peer_journal.display_snapshot_digest(), peer_extended.display_snapshot_digest()]
	peer.committed(peer_current, Order.EXTENDED, false)
	check(FileAccess.get_file_as_bytes(order_path) == a_cache and _authority_files() == after_b,
		"Stale sidecar writer is refused without touching the two primaries or backups")
	_reopen()
	check(_projection().uncertain and _projection().fish.size() == 6 and _authority_files() == after_b,
		"A-side checkpoint is stale on merged review; all six fish still read")

	# Simulate the other outcome of an optimistic check-then-rename: B had
	# already staged and checked, and its rename won after A's. This is a
	# deterministic sidecar-only injection, NOT a cross-process lock proof.
	staged.committed(peer_current, Order.EXTENDED, false)
	var competing := FileAccess.get_file_as_bytes(staged_path)
	if not check(competing != original and competing != a_cache, "Distinct canonical B-side staged payload"):
		return
	if not check(DirAccess.rename_absolute(staged_path, order_path) == OK, "Inject the late sidecar rename only"):
		return
	_reopen()
	var visible := _tokens(_projection().fish)
	check(_projection().uncertain and visible == [[0,271,0],[1,385,0],[4,590,0],[EXT_ID,340,0],[10,421,0],[10,490,0]],
		"A late stale winner still cannot claim chronology or hide either catch")
	check(_authority_files() == after_b and FileAccess.get_file_as_bytes(order_path) == competing,
		"Conflict and reopen preserve exact primary and backup bytes for v1/v2")


func _damage() -> void:
	_use("damaged")
	_append(EXT_ID, 300, "tank")
	_append(1, 250, "tank")
	_append(2, 251, "tank")
	var saved := FileAccess.get_file_as_bytes(order_path)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not check(file != null, "Synthetic v1 corruption fixture"):
		return
	file.store_string("not a catch file")
	file.close()
	_reopen()
	check(journal.display_snapshot_digest() == null and _projection().uncertain, "Backup cannot assert corrupt primary's chrono stamp")
	check(FileAccess.get_file_as_string(path) == "not a catch file" and FileAccess.get_file_as_bytes(order_path) == saved,
		"Read preserved corrupt primary and old sidecar")
	var other := FileAccess.open(extended_path, FileAccess.WRITE)
	if not check(other != null, "Synthetic v2 corruption fixture"):
		return
	other.store_string("not an extended file")
	other.close()
	_reopen()
	check(extended.display_snapshot_digest() == null and _tokens(_projection().fish) == [[1,250,0]], "Unreadable v2 cannot invent a resident")


func _run() -> void:
	home = PREFIX + "%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	if DirAccess.dir_exists_absolute(home) or FileAccess.file_exists(home) or DirAccess.make_dir_absolute(home) != OK:
		push_error("Refusing to read an existing or unavailable profile")
		quit(1)
		return
	keys = Collection.keys_for(JSON.parse_string(FileAccess.get_file_as_string("res://catalog.json")))
	_new_order()
	_old_order()
	_blocked_cache()
	_cache_conflict()
	_damage()
	for basename in DirAccess.get_files_at(home):
		DirAccess.remove_absolute(home.path_join(basename))
	DirAccess.remove_absolute(home)
	print("AQUARIUM_ORDER_TRIAL ", checked, " checks / ", failures, " failures")
	quit(0 if failures == 0 else 1)
