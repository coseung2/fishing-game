extends RefCounted
## Automation uses game Input events (not travel()/menu() direct calls).
## Only provided quick-mode launcher may use this diagnostic path.
const Trace = preload("TravelTrace.gd")
static var requested := false
static var boot_ready := false
static var source := ""
static var destination := ""
static var rounds := 0
static var profile_root := ""

var ids: Array = []
var route: Array[String] = []
var started := false
var waiting := false
var leg_from := ""
var leg_to := ""
var last_seq := 0
var completed := 0
var warmup_left := false
var entered_at := 0
var ended := false

static func configure() -> bool:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--trace-quick="):
			requested = true
			destination = a.trim_prefix("--trace-quick=")
		elif a.begins_with("--trace-source="): source = a.trim_prefix("--trace-source=")
		elif a.begins_with("--trace-roundtrips="):
			var v := a.trim_prefix("--trace-roundtrips=")
			if v.is_valid_int(): rounds = int(v)
		elif a.begins_with("--trace-profile-root="): profile_root = a.trim_prefix("--trace-profile-root=")
	if not requested: return true
	if "--trace-disabled" in OS.get_cmdline_user_args(): return false
	return rounds >= 1 and rounds <= 20 and not source.is_empty() and source != destination and profile_ok()

static func profile_ok() -> bool:
	if profile_root.is_empty() or not profile_root.is_absolute_path(): return false
	if not DirAccess.dir_exists_absolute(profile_root): return false
	var base := profile_root.replace("\\", "/").simplify_path().trim_suffix("/")
	# Launcher creates a unique profile prefix, never reuse a live profile.
	if not base.get_file().begins_with("forest-trace-profile-"): return false
	var data := ProjectSettings.globalize_path("user://").replace("\\", "/").simplify_path().trim_suffix("/")
	if OS.get_name() == "Windows":
		base = base.to_lower()
		data = data.to_lower()
	return data.begins_with(base + "/")

func setup(map_ids: Array) -> void: ids = map_ids.duplicate()

func _key(code: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code as Key
	ev.physical_keycode = code as Key
	ev.pressed = true
	Input.parse_input_event(ev)
	var up := InputEventKey.new()
	up.keycode = code as Key
	up.physical_keycode = code as Key
	up.pressed = false
	Input.parse_input_event(up)
	Input.flush_buffered_events()

func _progress(kind: String, extra: Dictionary = {}) -> bool:
	var row := {"kind": kind, "completed_legs": completed, "requested_legs": rounds * 2, "source": source, "destination": destination}
	row.merge(extra)
	var file_path := profile_root.path_join("quick-progress.jsonl")
	var file := FileAccess.open(file_path, FileAccess.READ_WRITE if FileAccess.file_exists(file_path) else FileAccess.WRITE)
	if file == null: return false
	file.seek_end()
	var ok := file.store_line(JSON.stringify(row))
	file.flush()
	return ok and file.get_error() == OK

func _finish(g, ok: bool, why: String) -> void:
	if ended: return
	ended = true
	var stored := _progress("final", {"success": ok, "reason": why})
	g.get_tree().quit(0 if ok and stored else 2)

## Pure route helper, reused by synthetic tests; initial positioning not counted.
static func make_route(current: String, from_id: String, to_id: String, count: int) -> Array[String]:
	var out: Array[String] = []
	if current != from_id: out.append(from_id)
	for i in count: out.append_array([to_id, from_id])
	return out

## Require completed, validated bake and full fade/draw trace, not merely map_id.
static func leg_valid(record: Dictionary, old: String, new: String) -> bool:
	if record.get("from") != old or record.get("to") != new: return false
	var marks := {}
	var settles := []
	for e: Dictionary in record.get("events", []):
		if e.name == "settle_logical": settles.append(e.detail)
		elif marks.has(e.name): return false
		marks[e.name] = e.detail
	for name: String in ["travel_trigger", "catalog_create_end", "worker_make_end", "bake_key_accepted", "bake_variant_end", "bake_parts", "add_ready_end", "menu_play_end", "cover_input_gate_open", "fade_done", "uncovered_post_draw"]:
		if not marks.has(name): return false
	return not marks.has("bake_key_rejected") and int(marks.bake_parts) > 0 and settles == [1,2,3,4,5,6]

func tick(g) -> void:
	if ended or not requested or not boot_ready: return
	if not started:
		if not ids.has(source) or not ids.has(destination):
			_finish(g, false, "unknown_map")
			return
		route = make_route(g.map_id, source, destination, rounds)
		warmup_left = g.map_id != source
		started = true
		last_seq = Trace.completed_sequence
		if not _progress("start", {"boot_map": g.map_id, "warmup": warmup_left}):
			_finish(g, false, "progress_write")
			return
	# Passively wait while travel is in progress. No per-frame RS reads.
	if waiting:
		if Trace.completed_sequence == last_seq:
			if not Trace.active and Time.get_ticks_msec() - entered_at > 2000:
				_finish(g, false, "enter_not_routed")
			return
		last_seq = Trace.completed_sequence
		if not leg_valid(Trace.last_report, leg_from, leg_to) or g.map_id != leg_to or g.screen != "play" or g._cover_node == null or g._cover_node.visible:
			_finish(g, false, "incomplete_trip")
			return
		if not warmup_left: completed += 1
		var kind := "warmup" if warmup_left else "leg"
		warmup_left = false
		if not _progress(kind, {"from": leg_from, "to": leg_to, "trace": Trace.last_report}):
			_finish(g, false, "progress_write")
			return
		waiting = false
		if route.is_empty(): _finish(g, completed == rounds * 2, "route_done")
		return
	if route.is_empty(): return
	# Actual first play entry via Enter, not an internal menu() call.
	if g.screen == "intro" and g.map_id == source and g._travel_to == "":
		_key(KEY_ENTER)
		return
	if g.screen == "play":
		_key(KEY_ESCAPE)
		return
	if g.screen not in ["intro", "pause"]: return
	var target: String = route[0]
	var current: String = g._travel_to if g._travel_to != "" else g.map_id
	if current != target:
		var at := ids.find(current)
		var to := ids.find(target)
		if at < 0 or to < 0:
			_finish(g, false, "picker_invalid")
			return
		var right := posmod(to - at, ids.size())
		_key(KEY_RIGHT if right <= ids.size() - right else KEY_LEFT)
		return
	if g._travel_to != target:
		_finish(g, false, "no_selection")
		return
	leg_to = route.pop_front()
	leg_from = g.map_id
	waiting = true
	entered_at = Time.get_ticks_msec()
	_key(KEY_ENTER)
